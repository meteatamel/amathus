// Copyright 2019 Google LLC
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
using System.Linq;
using Amathus.Common.Feeds;

namespace Amathus.Common.Picker
{
    public class LimitedFeedItemPicker : IFeedItemPicker
    {
        private readonly List<Feed> _feeds;

        public LimitedFeedItemPicker(List<Feed> feeds)
        {
            _feeds = feeds;
        }

        public List<Feed> Pick(int limit)
        {
            var feedsWithItems = _feeds.Where(feed => feed.Items != null && feed.Items.Count != 0).ToList();
            if (feedsWithItems.Count == 0 || limit <= 0)
            {
                return new List<Feed>();
            }

            var quotas = ComputeWeightedQuotas(feedsWithItems, limit);
            var recentTechCutoff = DateTime.UtcNow.AddDays(-7);

            for (int idx = 0; idx < feedsWithItems.Count; idx++)
            {
                var feed = feedsWithItems[idx];
                var takeCount = quotas[idx];
                var allItems = feed.Items;
                var picked = allItems.Take(takeCount).ToList();

                if (picked.Count >= 2 &&
                    allItems.Count > picked.Count &&
                    !picked.Any(i => string.Equals(i?.Topic, "tech", StringComparison.OrdinalIgnoreCase)))
                {
                    var recentTechItem = allItems
                        .Skip(picked.Count)
                        .FirstOrDefault(i =>
                            i != null &&
                            !i.IsColumnist &&
                            string.Equals(i.Topic, "tech", StringComparison.OrdinalIgnoreCase) &&
                            i.PublishDate >= recentTechCutoff);

                    if (recentTechItem != null)
                    {
                        picked[picked.Count - 1] = recentTechItem;
                    }
                }

                feed.Items = picked;
            }

            return feedsWithItems.Where(feed => feed.Items != null && feed.Items.Count != 0).ToList();
        }

        private static int[] ComputeWeightedQuotas(List<Feed> feeds, int limit)
        {
            var count = feeds.Count;
            var quotas = new int[count];
            var capacities = feeds.Select(f => f.Items.Count).ToArray();
            var weights = feeds.Select(f => f.Weight > 0 ? f.Weight : 1).ToArray();

            var totalCapacity = capacities.Sum();
            if (totalCapacity <= limit)
            {
                return capacities;
            }

            var remaining = limit;
            while (remaining > 0)
            {
                var activeIndices = new List<int>();
                var totalWeight = 0;
                for (int i = 0; i < count; i++)
                {
                    if (quotas[i] < capacities[i])
                    {
                        activeIndices.Add(i);
                        totalWeight += weights[i];
                    }
                }

                if (activeIndices.Count == 0 || totalWeight == 0)
                {
                    break;
                }

                var allocatedThisRound = 0;
                foreach (var i in activeIndices)
                {
                    var share = (int)((long)remaining * weights[i] / totalWeight);
                    if (share > 0)
                    {
                        var room = capacities[i] - quotas[i];
                        var grant = Math.Min(share, room);
                        quotas[i] += grant;
                        allocatedThisRound += grant;
                    }
                }

                remaining -= allocatedThisRound;

                if (remaining > 0 && allocatedThisRound == 0)
                {
                    // Distribute leftover single items to highest-weight active feeds first
                    var orderedActive = activeIndices
                        .Where(i => quotas[i] < capacities[i])
                        .OrderByDescending(i => weights[i])
                        .ThenBy(i => i)
                        .ToList();

                    if (orderedActive.Count == 0)
                    {
                        break;
                    }

                    foreach (var i in orderedActive)
                    {
                        if (remaining <= 0)
                        {
                            break;
                        }
                        quotas[i]++;
                        remaining--;
                    }
                }
            }

            return quotas;
        }
    }
}
