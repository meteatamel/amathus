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
using System.Linq;
using System.Threading.Tasks;
using Amathus.Common.FeedStore;
using Amathus.Common.Overview;
using FirebaseAdmin;
using FirebaseAdmin.Messaging;
using Google.Apis.Auth.OAuth2;
using Microsoft.Extensions.Logging;

namespace Amathus.Common.Notifications
{
    public class ScheduledNotificationResult
    {
        public DateTime UtcNow { get; set; }
        public int TotalSubscribers { get; set; }
        public int MatchedSubscribers { get; set; }
        public int SentCount { get; set; }
        public int FailedCount { get; set; }
        public int PrunedCount { get; set; }
        public Dictionary<string, int> SentByEditionLanguage { get; set; } = new();
    }

    public class FcmNotificationService
    {
        public static readonly string[] ValidEditions = { "morning", "midday", "evening" };
        public static readonly string[] ValidLanguages = { "en", "tr", "el" };

        public const int MorningLocalHour = 8;
        public const int MiddayLocalHour = 13;
        public const int EveningLocalHour = 19;
        public const string DefaultFallbackTimeZone = "Europe/Nicosia";

        private const int MaxMulticastBatchSize = 500;
        private const string DefaultClientUrl = "https://amathus-client-1086570528700.europe-west1.run.app/";

        private static readonly object InitLock = new();
        private static FirebaseApp _firebaseApp;
        private static bool _initAttempted;

        private readonly string _projectId;
        private readonly string _clientUrl;
        private readonly IFeedStore _feedStore;
        private readonly ILogger<FcmNotificationService> _logger;

        public FcmNotificationService(
            string projectId,
            ILogger<FcmNotificationService> logger,
            string clientUrl = null,
            IFeedStore feedStore = null)
        {
            _projectId = string.IsNullOrWhiteSpace(projectId) ? "events-atamel" : projectId.Trim();
            _clientUrl = string.IsNullOrWhiteSpace(clientUrl) ? DefaultClientUrl : clientUrl.Trim();
            _feedStore = feedStore;
            _logger = logger;
        }

        public static string TopicName(string edition, string language) =>
            $"briefing_{edition.Trim().ToLowerInvariant()}_{language.Trim().ToLowerInvariant()}";

        public static string NormalizeLanguage(string language)
        {
            var norm = (language ?? "en").Trim().ToLowerInvariant();
            return ValidLanguages.Contains(norm) ? norm : "en";
        }

        public static List<string> NormalizeEditions(IEnumerable<string> editions)
        {
            return (editions ?? Enumerable.Empty<string>())
                .Where(e => !string.IsNullOrWhiteSpace(e))
                .Select(e => e.Trim().ToLowerInvariant())
                .Where(e => ValidEditions.Contains(e))
                .Distinct(StringComparer.Ordinal)
                .ToList();
        }

        public static string NormalizeTimeZone(string timeZone)
        {
            if (string.IsNullOrWhiteSpace(timeZone))
            {
                return null;
            }

            var trimmed = timeZone.Trim();
            return TimeZoneInfo.TryFindSystemTimeZoneById(trimmed, out _) ? trimmed : null;
        }

        public static int? NormalizeUtcOffsetMinutes(int? utcOffsetMinutes)
        {
            if (!utcOffsetMinutes.HasValue)
            {
                return null;
            }

            // Valid UTC offsets range from UTC-12:00 (-720) to UTC+14:00 (+840).
            if (utcOffsetMinutes.Value < -720 || utcOffsetMinutes.Value > 840)
            {
                return null;
            }

            return utcOffsetMinutes.Value;
        }

        /// <summary>
        /// Computes the subscriber's local date/time at <paramref name="utcNow"/> using their IANA
        /// timezone when available, falling back to <see cref="NotificationSubscription.UtcOffsetMinutes"/>,
        /// and finally to <see cref="DefaultFallbackTimeZone"/> (Cyprus time).
        /// </summary>
        public static DateTime ConvertToSubscriberLocalTime(NotificationSubscription subscription, DateTime utcNow)
        {
            var utc = utcNow.Kind == DateTimeKind.Utc
                ? utcNow
                : DateTime.SpecifyKind(utcNow.ToUniversalTime(), DateTimeKind.Utc);

            if (!string.IsNullOrWhiteSpace(subscription?.TimeZone) &&
                TimeZoneInfo.TryFindSystemTimeZoneById(subscription.TimeZone.Trim(), out var tz))
            {
                return TimeZoneInfo.ConvertTimeFromUtc(utc, tz);
            }

            if (subscription?.UtcOffsetMinutes.HasValue == true &&
                subscription.UtcOffsetMinutes.Value >= -720 &&
                subscription.UtcOffsetMinutes.Value <= 840)
            {
                return utc.AddMinutes(subscription.UtcOffsetMinutes.Value);
            }

            if (TimeZoneInfo.TryFindSystemTimeZoneById(DefaultFallbackTimeZone, out var cyprusTz))
            {
                return TimeZoneInfo.ConvertTimeFromUtc(utc, cyprusTz);
            }

            return utc.AddHours(2);
        }

        /// <summary>
        /// Returns the edition ("morning", "midday", or "evening") that should be delivered to
        /// <paramref name="subscription"/> at <paramref name="utcNow"/> based on the subscriber's
        /// local hour, or <c>null</c> if no enabled edition is due in this hour.
        /// </summary>
        public static string ResolveLocalEditionForHour(NotificationSubscription subscription, DateTime utcNow)
        {
            if (subscription == null || subscription.Editions == null || subscription.Editions.Count == 0)
            {
                return null;
            }

            var localTime = ConvertToSubscriberLocalTime(subscription, utcNow);
            var dueEdition = localTime.Hour switch
            {
                MorningLocalHour => "morning",
                MiddayLocalHour => "midday",
                EveningLocalHour => "evening",
                _ => null
            };

            if (dueEdition == null)
            {
                return null;
            }

            return subscription.Editions.Any(e =>
                string.Equals(e?.Trim(), dueEdition, StringComparison.OrdinalIgnoreCase))
                ? dueEdition
                : null;
        }

        private FirebaseMessaging GetMessaging()
        {
            if (_firebaseApp != null)
            {
                return FirebaseMessaging.GetMessaging(_firebaseApp);
            }

            if (_initAttempted)
            {
                return null;
            }

            lock (InitLock)
            {
                if (_firebaseApp != null)
                {
                    return FirebaseMessaging.GetMessaging(_firebaseApp);
                }

                if (_initAttempted)
                {
                    return null;
                }

                try
                {
                    _firebaseApp = FirebaseApp.DefaultInstance ?? FirebaseApp.Create(new AppOptions
                    {
                        Credential = !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("K_SERVICE"))
                            ? GoogleCredential.FromComputeCredential()
                            : GoogleCredential.GetApplicationDefault(),
                        ProjectId = _projectId
                    });
                }
                catch (Exception ex)
                {
                    _logger?.LogWarning($"Could not initialize FirebaseApp for FCM: {ex.Message}");
                    _firebaseApp = null;
                }
                finally
                {
                    _initAttempted = true;
                }

                return _firebaseApp != null ? FirebaseMessaging.GetMessaging(_firebaseApp) : null;
            }
        }

        public async Task<NotificationSubscription> UpdatePreferencesAsync(
            string token,
            string language,
            IEnumerable<string> enabledEditions,
            string timeZone = null,
            int? utcOffsetMinutes = null)
        {
            if (_feedStore == null)
            {
                throw new InvalidOperationException("Notification subscription store is not configured.");
            }

            var normToken = token.Trim();
            var normLang = NormalizeLanguage(language);
            var normEditions = NormalizeEditions(enabledEditions);

            if (normEditions.Count == 0)
            {
                await _feedStore.DeleteNotificationSubscriptionAsync(normToken);
                return null;
            }

            var subscription = new NotificationSubscription
            {
                Token = normToken,
                Language = normLang,
                Editions = normEditions,
                TimeZone = NormalizeTimeZone(timeZone),
                UtcOffsetMinutes = NormalizeUtcOffsetMinutes(utcOffsetMinutes),
                UpdatedAtUtc = DateTime.UtcNow
            };

            await _feedStore.SaveNotificationSubscriptionAsync(subscription);
            return subscription;
        }

        public async Task<ScheduledNotificationResult> SendScheduledBriefingsAsync(
            NewsOverview overview,
            DateTime? utcNow = null)
        {
            var nowUtc = utcNow.HasValue
                ? (utcNow.Value.Kind == DateTimeKind.Utc
                    ? utcNow.Value
                    : DateTime.SpecifyKind(utcNow.Value.ToUniversalTime(), DateTimeKind.Utc))
                : DateTime.UtcNow;

            var result = new ScheduledNotificationResult
            {
                UtcNow = nowUtc
            };

            if (overview == null || _feedStore == null)
            {
                return result;
            }

            var subscriptions = await _feedStore.ReadAllNotificationSubscriptionsAsync();
            result.TotalSubscribers = subscriptions.Count;
            if (subscriptions.Count == 0)
            {
                return result;
            }

            var dueGroups = new Dictionary<(string Edition, string Lang), List<string>>();
            foreach (var sub in subscriptions)
            {
                if (sub == null || string.IsNullOrWhiteSpace(sub.Token))
                {
                    continue;
                }

                var dueEdition = ResolveLocalEditionForHour(sub, nowUtc);
                if (dueEdition == null)
                {
                    continue;
                }

                var lang = NormalizeLanguage(sub.Language);
                var key = (dueEdition, lang);
                if (!dueGroups.TryGetValue(key, out var tokens))
                {
                    tokens = new List<string>();
                    dueGroups[key] = tokens;
                }
                tokens.Add(sub.Token.Trim());
                result.MatchedSubscribers++;
            }

            if (dueGroups.Count == 0)
            {
                return result;
            }

            var messaging = GetMessaging();
            if (messaging == null)
            {
                _logger?.LogWarning("FCM is not initialized; skipping scheduled notification dispatch.");
                return result;
            }

            var leadStory = overview.Stories?.FirstOrDefault();
            var staleTokens = new List<string>();

            foreach (var ((edition, lang), allTokens) in dueGroups)
            {
                var distinctTokens = allTokens.Distinct(StringComparer.Ordinal).ToList();
                var title = BuildTitle(edition, lang);
                var body = BuildBody(overview, leadStory, edition, lang);
                int groupSent = 0;

                for (int offset = 0; offset < distinctTokens.Count; offset += MaxMulticastBatchSize)
                {
                    var batch = distinctTokens.GetRange(
                        offset,
                        Math.Min(MaxMulticastBatchSize, distinctTokens.Count - offset));

                    var multicast = new MulticastMessage
                    {
                        Tokens = batch,
                        Notification = new Notification
                        {
                            Title = title,
                            Body = body
                        },
                        Data = new Dictionary<string, string>
                        {
                            ["edition"] = edition,
                            ["lang"] = lang,
                            ["route"] = "overview",
                            ["url"] = _clientUrl,
                            ["click_action"] = "FLUTTER_NOTIFICATION_CLICK"
                        },
                        Webpush = new WebpushConfig
                        {
                            Headers = new Dictionary<string, string>
                            {
                                ["Urgency"] = "high",
                                ["TTL"] = "14400"
                            },
                            FcmOptions = new WebpushFcmOptions
                            {
                                Link = _clientUrl
                            }
                        },
                        Android = new AndroidConfig
                        {
                            Priority = Priority.High,
                            Notification = new AndroidNotification
                            {
                                Title = title,
                                Body = body,
                                ChannelId = "amathus_briefings",
                                ClickAction = "FLUTTER_NOTIFICATION_CLICK"
                            }
                        },
                        Apns = new ApnsConfig
                        {
                            Aps = new Aps
                            {
                                Alert = new ApsAlert
                                {
                                    Title = title,
                                    Body = body
                                },
                                Sound = "default",
                                ThreadId = "amathus-briefing"
                            }
                        }
                    };

                    try
                    {
                        var response = await messaging.SendEachForMulticastAsync(multicast);
                        groupSent += response.SuccessCount;
                        result.SentCount += response.SuccessCount;
                        result.FailedCount += response.FailureCount;

                        if (response.FailureCount > 0 && response.Responses != null)
                        {
                            for (int i = 0; i < response.Responses.Count && i < batch.Count; i++)
                            {
                                var item = response.Responses[i];
                                if (!item.IsSuccess && item.Exception != null)
                                {
                                    var code = item.Exception.MessagingErrorCode;
                                    if (code == MessagingErrorCode.Unregistered ||
                                        code == MessagingErrorCode.InvalidArgument)
                                    {
                                        staleTokens.Add(batch[i]);
                                    }
                                    else
                                    {
                                        _logger?.LogWarning(
                                            $"FCM send failed for {edition}/{lang}: {code} - {item.Exception.Message}");
                                    }
                                }
                            }
                        }
                    }
                    catch (Exception ex)
                    {
                        result.FailedCount += batch.Count;
                        _logger?.LogWarning(
                            $"Failed to send FCM multicast batch for {edition}/{lang}: {ex.Message}");
                    }
                }

                result.SentByEditionLanguage[$"{edition}_{lang}"] = groupSent;
                _logger?.LogInformation(
                    $"Dispatched local-time {edition}/{lang} briefing to {groupSent}/{distinctTokens.Count} subscribers.");
            }

            foreach (var staleToken in staleTokens.Distinct(StringComparer.Ordinal))
            {
                try
                {
                    await _feedStore.DeleteNotificationSubscriptionAsync(staleToken);
                    result.PrunedCount++;
                }
                catch (Exception ex)
                {
                    _logger?.LogWarning($"Could not prune stale FCM token: {ex.Message}");
                }
            }

            return result;
        }

        public async Task<Dictionary<string, string>> SendEditionBriefingAsync(
            NewsOverview overview,
            string editionOverride = null)
        {
            var results = new Dictionary<string, string>();
            var messaging = GetMessaging();
            if (messaging == null || overview == null)
            {
                return results;
            }

            var edition = PodcastScriptBuilder.ResolveEdition(overview.GeneratedAt, editionOverride ?? overview.Edition);
            var leadStory = overview.Stories?.FirstOrDefault();

            foreach (var lang in ValidLanguages)
            {
                var topic = TopicName(edition, lang);
                var title = BuildTitle(edition, lang);
                var body = BuildBody(overview, leadStory, edition, lang);

                var message = new Message
                {
                    Topic = topic,
                    Notification = new Notification
                    {
                        Title = title,
                        Body = body
                    },
                    Data = new Dictionary<string, string>
                    {
                        ["edition"] = edition,
                        ["lang"] = lang,
                        ["route"] = "overview",
                        ["url"] = _clientUrl,
                        ["click_action"] = "FLUTTER_NOTIFICATION_CLICK"
                    },
                    Webpush = new WebpushConfig
                    {
                        Headers = new Dictionary<string, string>
                        {
                            ["Urgency"] = "high",
                            ["TTL"] = "14400"
                        },
                        FcmOptions = new WebpushFcmOptions
                        {
                            Link = _clientUrl
                        }
                    },
                    Android = new AndroidConfig
                    {
                        Priority = Priority.High,
                        Notification = new AndroidNotification
                        {
                            Title = title,
                            Body = body,
                            ChannelId = "amathus_briefings",
                            ClickAction = "FLUTTER_NOTIFICATION_CLICK"
                        }
                    },
                    Apns = new ApnsConfig
                    {
                        Aps = new Aps
                        {
                            Alert = new ApsAlert
                            {
                                Title = title,
                                Body = body
                            },
                            Sound = "default",
                            ThreadId = "amathus-briefing"
                        }
                    }
                };

                try
                {
                    var messageId = await messaging.SendAsync(message);
                    results[topic] = messageId;
                    _logger?.LogInformation($"Sent FCM briefing notification to topic {topic}: {messageId}");
                }
                catch (Exception ex)
                {
                    _logger?.LogWarning($"Failed to send FCM notification to topic {topic}: {ex.Message}");
                    results[topic] = $"error: {ex.Message}";
                }
            }

            return results;
        }

        private static string BuildTitle(string edition, string lang) => (edition, lang) switch
        {
            ("morning", "tr") => "Sabah 5 Dakikada Kıbrıs Haber",
            ("morning", "el") => "Πρωινή 5λεπτη Σύνοψη Κύπρου",
            ("morning", _) => "Morning 5-Min Cyprus News",

            ("midday", "tr") => "Öğle 5 Dakikada Kıbrıs Haber",
            ("midday", "el") => "Μεσημεριανή 5λεπτη Σύνοψη Κύπρου",
            ("midday", _) => "Lunch 5-Min Cyprus News",

            ("evening", "tr") => "Akşam 5 Dakikada Kıbrıs Haber",
            ("evening", "el") => "Βραδινή 5λεπτη Σύνοψη Κύπρου",
            _ => "Evening 5-Min Cyprus News"
        };

        private static string BuildBody(NewsOverview overview, OverviewStory leadStory, string edition, string lang)
        {
            var headline = lang switch
            {
                "tr" => leadStory?.TitleTr,
                "el" => leadStory?.TitleEl,
                _ => leadStory?.TitleEn
            };

            if (!string.IsNullOrWhiteSpace(headline))
            {
                var trimmed = headline.Trim();
                return trimmed.Length > 140 ? trimmed.Substring(0, 137) + "..." : trimmed;
            }

            var summary = lang switch
            {
                "tr" => overview.SummaryTr,
                "el" => overview.SummaryEl,
                _ => overview.SummaryEn
            };

            if (!string.IsNullOrWhiteSpace(summary))
            {
                var trimmed = summary.Trim();
                return trimmed.Length > 140 ? trimmed.Substring(0, 137) + "..." : trimmed;
            }

            return lang switch
            {
                "tr" => "Yeni 5 dakikalık Kıbrıs haber özetiniz hazır.",
                "el" => "Η νέα 5λεπτη σύνοψη ειδήσεων Κύπρου είναι έτοιμη.",
                _ => "Your new 5-minute Cyprus news review is ready."
            };
        }
    }
}
