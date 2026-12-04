// Copyright 2026 Google LLC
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
using Amathus.Common.FeedStore;
using Amathus.Common.Notifications;
using Microsoft.VisualStudio.TestTools.UnitTesting;

namespace Amathus.FuncTests
{
    [TestClass]
    public class NotificationScheduleTest
    {
        [TestMethod]
        public void ResolveLocalEdition_RespectsIanaTimeZonesAndDst()
        {
            var london = new NotificationSubscription
            {
                Token = "tok-london",
                Language = "en",
                Editions = new List<string> { "morning", "midday", "evening" },
                TimeZone = "Europe/London"
            };

            var nicosia = new NotificationSubscription
            {
                Token = "tok-nicosia",
                Language = "tr",
                Editions = new List<string> { "morning", "evening" },
                TimeZone = "Europe/Nicosia"
            };

            var newYork = new NotificationSubscription
            {
                Token = "tok-ny",
                Language = "el",
                Editions = new List<string> { "morning", "midday", "evening" },
                TimeZone = "America/New_York"
            };

            // Winter (Jan 15): London is UTC+0, Nicosia is UTC+2, New York is UTC-5.
            // At 06:10 UTC: Nicosia is 08:10 (morning), London is 06:10 (none), NY is 01:10 (none).
            var winter0610Utc = new DateTime(2026, 1, 15, 6, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(nicosia, winter0610Utc));
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(london, winter0610Utc));
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(newYork, winter0610Utc));

            // At 08:10 UTC: London is 08:10 (morning), Nicosia is 10:10 (none).
            var winter0810Utc = new DateTime(2026, 1, 15, 8, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(london, winter0810Utc));
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(nicosia, winter0810Utc));

            // At 11:10 UTC: Nicosia is 13:10, but Nicosia subscriber did not enable midday -> null.
            var winter1110Utc = new DateTime(2026, 1, 15, 11, 10, 0, DateTimeKind.Utc);
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(nicosia, winter1110Utc));

            // At 13:10 UTC: London is 13:10 (midday), New York is 08:10 (morning).
            var winter1310Utc = new DateTime(2026, 1, 15, 13, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("midday", FcmNotificationService.ResolveLocalEditionForHour(london, winter1310Utc));
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(newYork, winter1310Utc));

            // Summer (Jul 15): London is UTC+1 (BST), Nicosia is UTC+3 (EEST), New York is UTC-4 (EDT).
            // At 07:10 UTC: London is 08:10 (morning).
            var summer0710Utc = new DateTime(2026, 7, 15, 7, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(london, summer0710Utc));
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(nicosia, summer0710Utc));

            // At 16:10 UTC: Nicosia is 19:10 (evening), London is 17:10 (none).
            var summer1610Utc = new DateTime(2026, 7, 15, 16, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("evening", FcmNotificationService.ResolveLocalEditionForHour(nicosia, summer1610Utc));
            Assert.IsNull(FcmNotificationService.ResolveLocalEditionForHour(london, summer1610Utc));
        }

        [TestMethod]
        public void ResolveLocalEdition_HandlesHalfHourTimeZonesAndFallbacks()
        {
            // India (UTC+5:30): 03:10 UTC = 08:40 IST -> morning.
            var india = new NotificationSubscription
            {
                Token = "tok-in",
                Language = "en",
                Editions = new List<string> { "morning" },
                TimeZone = "Asia/Kolkata"
            };
            var utc0310 = new DateTime(2026, 1, 15, 3, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(india, utc0310));

            // Fallback to UtcOffsetMinutes when IANA TimeZone is absent (e.g. native client).
            var offsetOnly = new NotificationSubscription
            {
                Token = "tok-offset",
                Language = "en",
                Editions = new List<string> { "evening" },
                TimeZone = null,
                UtcOffsetMinutes = -300 // UTC-5
            };
            // 00:10 UTC = 19:10 UTC-5 -> evening.
            var utc0010 = new DateTime(2026, 1, 15, 0, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("evening", FcmNotificationService.ResolveLocalEditionForHour(offsetOnly, utc0010));

            // Fallback to Cyprus time when both TimeZone and UtcOffsetMinutes are absent.
            var legacy = new NotificationSubscription
            {
                Token = "tok-legacy",
                Language = "tr",
                Editions = new List<string> { "morning" }
            };
            var winter0610Utc = new DateTime(2026, 1, 15, 6, 10, 0, DateTimeKind.Utc);
            Assert.AreEqual("morning", FcmNotificationService.ResolveLocalEditionForHour(legacy, winter0610Utc));
        }

        [TestMethod]
        public async Task UpdatePreferences_PersistsAndDeletesSubscriptionsInStore()
        {
            var store = new InMemoryFeedStore();
            var service = new FcmNotificationService("test-project", logger: null, feedStore: store);

            var saved = await service.UpdatePreferencesAsync(
                token: "device-token-123",
                language: "TR",
                enabledEditions: new[] { "morning", "evening", "invalid" },
                timeZone: "Europe/London",
                utcOffsetMinutes: 0);

            Assert.IsNotNull(saved);
            Assert.AreEqual("tr", saved.Language);
            Assert.AreEqual("Europe/London", saved.TimeZone);
            Assert.AreEqual(0, saved.UtcOffsetMinutes);
            CollectionAssert.AreEquivalent(new[] { "morning", "evening" }, saved.Editions);

            var all = await store.ReadAllNotificationSubscriptionsAsync();
            Assert.AreEqual(1, all.Count);
            Assert.AreEqual("device-token-123", all[0].Token);

            // Unsubscribing (empty editions) deletes the subscription.
            var removed = await service.UpdatePreferencesAsync(
                token: "device-token-123",
                language: "en",
                enabledEditions: Array.Empty<string>());

            Assert.IsNull(removed);
            all = await store.ReadAllNotificationSubscriptionsAsync();
            Assert.AreEqual(0, all.Count);
        }
    }
}
