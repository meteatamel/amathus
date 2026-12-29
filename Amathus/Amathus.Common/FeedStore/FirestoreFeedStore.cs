// Copyright 2020 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Amathus.Common.Feeds;
using Amathus.Common.Notifications;
using Amathus.Common.Overview;
using Google.Apis.Auth.OAuth2;
using Google.Cloud.Firestore;

namespace Amathus.Common.FeedStore
{
    public class FirestoreFeedStore : IFeedStore
    {
        private readonly FirestoreDb _firestore;
        private readonly CollectionReference _feeds;
        private readonly CollectionReference _overviews;
        private readonly CollectionReference _overviewStories;
        private readonly CollectionReference _translations;
        private readonly CollectionReference _notificationSubscriptions;
        private static readonly TimeSpan OverviewStoryTtl = TimeSpan.FromDays(7);

        public FirestoreFeedStore(string projectId)
        {
            if (!string.IsNullOrEmpty(Environment.GetEnvironmentVariable("K_SERVICE")))
            {
                _firestore = new FirestoreDbBuilder
                {
                    ProjectId = projectId,
                    Credential = GoogleCredential.FromComputeCredential()
                }.Build();
            }
            else
            {
                _firestore = FirestoreDb.Create(projectId);
            }
            _feeds = _firestore.Collection("feeds");
            _overviews = _firestore.Collection("overviews");
            _overviewStories = _firestore.Collection("overview_stories");
            _translations = _firestore.Collection("translations");
            _notificationSubscriptions = _firestore.Collection("notification_subscriptions");
        }

        public async Task InsertAsync(Feed feed)
        {
            if (feed == null)
            {
                return;
            }

            var docRef = _feeds.Document(feed.Id.ToString());
            await docRef.SetAsync(feed, SetOptions.Overwrite);
        }

        public async Task<Feed> ReadAsync(string id)
        {
            var snapshot = await _feeds.Document(id).GetSnapshotAsync();
            if (!snapshot.Exists)
            {
                return null;
            }

            var feed = snapshot.ConvertTo<Feed>();
            return feed;
        }

        public async Task<List<Feed>> ReadAllAsync()
        {
            var feeds = new List<Feed>();

            var collection = await _feeds.GetSnapshotAsync();
            foreach (DocumentSnapshot document in collection.Documents)
            {
                var feed = document.ConvertTo<Feed>();
                feeds.Add(feed);
            }

            return feeds;
        }

        public async Task SaveOverviewAsync(NewsOverview overview)
        {
            if (overview == null)
            {
                return;
            }

            var id = string.IsNullOrWhiteSpace(overview.Id) ? "latest" : overview.Id;
            var expiresAt = DateTime.UtcNow.Add(OverviewStoryTtl);
            if (overview.Stories != null)
            {
                foreach (var story in overview.Stories)
                {
                    if (story == null) continue;
                    if (string.IsNullOrWhiteSpace(story.Id))
                    {
                        var firstUrl = story.Sources != null && story.Sources.Count > 0
                            ? story.Sources[0]?.Article?.Url?.AbsoluteUri
                            : null;
                        story.Id = OverviewStory.ComputeStableId(firstUrl, story.TitleEn);
                    }
                    story.ExpiresAt = expiresAt;
                }
            }

            var docRef = _overviews.Document(id);
            await docRef.SetAsync(overview, SetOptions.Overwrite);

            // Persist each story individually for 7 days so shared links remain
            // resolvable after the story rotates out of "latest".
            if (overview.Stories != null)
            {
                foreach (var story in overview.Stories)
                {
                    if (story == null || string.IsNullOrWhiteSpace(story.Id)) continue;
                    await _overviewStories.Document(story.Id).SetAsync(story, SetOptions.Overwrite);
                }
            }
        }

        public async Task<NewsOverview> ReadOverviewAsync(string id = "latest")
        {
            var docId = string.IsNullOrWhiteSpace(id) ? "latest" : id;
            var snapshot = await _overviews.Document(docId).GetSnapshotAsync();
            if (!snapshot.Exists)
            {
                return null;
            }

            return snapshot.ConvertTo<NewsOverview>();
        }

        public async Task<OverviewStory> ReadOverviewStoryAsync(string storyId)
        {
            if (string.IsNullOrWhiteSpace(storyId))
            {
                return null;
            }

            var snapshot = await _overviewStories.Document(storyId.Trim()).GetSnapshotAsync();
            if (!snapshot.Exists)
            {
                return null;
            }

            var story = snapshot.ConvertTo<OverviewStory>();
            if (story != null && story.ExpiresAt != default && story.ExpiresAt.ToUniversalTime() < DateTime.UtcNow)
            {
                return null;
            }

            return story;
        }

        public async Task<CachedTranslation> ReadTranslationAsync(string cacheKey)
        {
            if (string.IsNullOrWhiteSpace(cacheKey))
            {
                return null;
            }

            var snapshot = await _translations.Document(cacheKey).GetSnapshotAsync();
            if (!snapshot.Exists)
            {
                return null;
            }

            var cached = snapshot.ConvertTo<CachedTranslation>();
            if (cached != null && cached.ExpiresAt != default && cached.ExpiresAt.ToUniversalTime() < DateTime.UtcNow)
            {
                return null;
            }

            return cached;
        }

        public async Task SaveTranslationAsync(CachedTranslation translation)
        {
            if (translation == null || string.IsNullOrWhiteSpace(translation.Id))
            {
                return;
            }

            var now = DateTime.UtcNow;
            if (translation.CreatedAt == default)
            {
                translation.CreatedAt = now;
            }
            if (translation.ExpiresAt == default)
            {
                translation.ExpiresAt = now.AddDays(7);
            }

            await _translations.Document(translation.Id).SetAsync(translation, SetOptions.Overwrite);
        }

        public async Task SaveNotificationSubscriptionAsync(NotificationSubscription subscription)
        {
            if (subscription == null || string.IsNullOrWhiteSpace(subscription.Token))
            {
                return;
            }

            subscription.UpdatedAtUtc = DateTime.UtcNow;
            var docId = NotificationSubscription.ComputeDocumentId(subscription.Token);
            await _notificationSubscriptions.Document(docId).SetAsync(subscription, SetOptions.Overwrite);
        }

        public async Task DeleteNotificationSubscriptionAsync(string token)
        {
            if (string.IsNullOrWhiteSpace(token))
            {
                return;
            }

            var docId = NotificationSubscription.ComputeDocumentId(token);
            await _notificationSubscriptions.Document(docId).DeleteAsync();
        }

        public async Task<List<NotificationSubscription>> ReadAllNotificationSubscriptionsAsync()
        {
            var results = new List<NotificationSubscription>();
            var snapshot = await _notificationSubscriptions.GetSnapshotAsync();
            foreach (var doc in snapshot.Documents)
            {
                var sub = doc.ConvertTo<NotificationSubscription>();
                if (sub != null && !string.IsNullOrWhiteSpace(sub.Token))
                {
                    results.Add(sub);
                }
            }
            return results;
        }
    }
}
