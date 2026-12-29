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
using Amathus.Common.Feeds;
using Amathus.Common.Notifications;
using Amathus.Common.Overview;

namespace Amathus.Common.FeedStore
{
    public interface IFeedStore
    {
        Task InsertAsync(Feed feed);

        Task<Feed> ReadAsync(string feedId);

        Task<List<Feed>> ReadAllAsync();

        Task SaveOverviewAsync(NewsOverview overview);

        Task<NewsOverview> ReadOverviewAsync(string id = "latest");

        Task<OverviewStory> ReadOverviewStoryAsync(string storyId);

        Task<CachedTranslation> ReadTranslationAsync(string cacheKey);

        Task SaveTranslationAsync(CachedTranslation translation);

        Task SaveNotificationSubscriptionAsync(NotificationSubscription subscription);

        Task DeleteNotificationSubscriptionAsync(string token);

        Task<List<NotificationSubscription>> ReadAllNotificationSubscriptionsAsync();
    }
}
