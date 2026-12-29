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
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Linq;
using Amathus.Common.Feeds;
using Amathus.Common.Notifications;
using Amathus.Common.Overview;

namespace Amathus.Common.FeedStore
{
    public class InMemoryFeedStore : IFeedStore
    {
        private readonly Dictionary<string, Feed> _feeds;
        private readonly Dictionary<string, NewsOverview> _overviews = new();
        private readonly System.Collections.Concurrent.ConcurrentDictionary<string, OverviewStory> _overviewStories = new();
        private readonly System.Collections.Concurrent.ConcurrentDictionary<string, CachedTranslation> _translations = new();
        private readonly System.Collections.Concurrent.ConcurrentDictionary<string, NotificationSubscription> _notificationSubscriptions = new();
    
        public InMemoryFeedStore()
        {
            _feeds = new Dictionary<string, Feed>();
        }

        public Task InsertAsync(Feed feed)
        {
            if (feed != null)
            {
                _feeds[feed.Id] = feed;
            }
            return Task.CompletedTask;
        }

        public Task<Feed> ReadAsync(string id)
        {
            // Making a copy before returning, so filtering from contrllers
            // can work indepdently.
            var feed = _feeds.ContainsKey(id) ? _feeds[id].Copy(): null;
            return Task.FromResult(feed);
        }

        public Task<List<Feed>> ReadAllAsync()
        {
            var feeds = new List<Feed>();
            foreach(var feed in _feeds.Values)
            {
                feeds.Add(feed.Copy());
            }
            return Task.FromResult(feeds);
        }

        public Task SaveOverviewAsync(NewsOverview overview)
        {
            if (overview != null)
            {
                var id = string.IsNullOrWhiteSpace(overview.Id) ? "latest" : overview.Id;
                var expiresAt = System.DateTime.UtcNow.AddDays(7);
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
                        _overviewStories[story.Id] = story.Copy();
                    }
                }
                _overviews[id] = overview.Copy();
            }
            return Task.CompletedTask;
        }

        public Task<NewsOverview> ReadOverviewAsync(string id = "latest")
        {
            var docId = string.IsNullOrWhiteSpace(id) ? "latest" : id;
            var overview = _overviews.ContainsKey(docId) ? _overviews[docId].Copy() : null;
            return Task.FromResult(overview);
        }

        public Task<OverviewStory> ReadOverviewStoryAsync(string storyId)
        {
            if (string.IsNullOrWhiteSpace(storyId))
            {
                return Task.FromResult<OverviewStory>(null);
            }

            if (_overviewStories.TryGetValue(storyId.Trim(), out var story))
            {
                if (story.ExpiresAt != default && story.ExpiresAt.ToUniversalTime() < System.DateTime.UtcNow)
                {
                    _overviewStories.TryRemove(storyId.Trim(), out _);
                    return Task.FromResult<OverviewStory>(null);
                }
                return Task.FromResult(story.Copy());
            }

            return Task.FromResult<OverviewStory>(null);
        }

        public Task<CachedTranslation> ReadTranslationAsync(string cacheKey)
        {
            if (string.IsNullOrWhiteSpace(cacheKey))
            {
                return Task.FromResult<CachedTranslation>(null);
            }

            _translations.TryGetValue(cacheKey, out var cached);
            return Task.FromResult(cached);
        }

        public Task SaveTranslationAsync(CachedTranslation translation)
        {
            if (translation != null && !string.IsNullOrWhiteSpace(translation.Id))
            {
                _translations[translation.Id] = translation;
            }
            return Task.CompletedTask;
        }

        public Task SaveNotificationSubscriptionAsync(NotificationSubscription subscription)
        {
            if (subscription != null && !string.IsNullOrWhiteSpace(subscription.Token))
            {
                var docId = NotificationSubscription.ComputeDocumentId(subscription.Token);
                _notificationSubscriptions[docId] = subscription;
            }
            return Task.CompletedTask;
        }

        public Task DeleteNotificationSubscriptionAsync(string token)
        {
            if (!string.IsNullOrWhiteSpace(token))
            {
                var docId = NotificationSubscription.ComputeDocumentId(token);
                _notificationSubscriptions.TryRemove(docId, out _);
            }
            return Task.CompletedTask;
        }

        public Task<List<NotificationSubscription>> ReadAllNotificationSubscriptionsAsync()
        {
            return Task.FromResult(_notificationSubscriptions.Values.ToList());
        }
    }
}
