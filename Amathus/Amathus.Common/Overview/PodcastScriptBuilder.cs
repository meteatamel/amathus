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
using System.Text.RegularExpressions;
using Amathus.Common.Weather;

namespace Amathus.Common.Overview
{
    public enum PodcastSegment
    {
        Common = 0,
        South = 1,
        North = 2,
        World = 3
    }

    public static class PodcastScriptBuilder
    {
        public const string WeatherStoryId = "weather";
        private static readonly HashSet<string> NorthEnglishFeedIds = new(StringComparer.OrdinalIgnoreCase)
        {
            "cyprustoday",
            "tvine"
        };

        public static string GetSourceRegionLabel(string feedId, string feedLanguage)
        {
            var normalizedLang = feedLanguage?.Trim().ToLowerInvariant();
            var normalizedId = feedId?.Trim();

            if (normalizedLang == "tr" || (!string.IsNullOrEmpty(normalizedId) && NorthEnglishFeedIds.Contains(normalizedId)))
            {
                return "North";
            }

            if (normalizedLang == "el" || normalizedLang == "en")
            {
                return "South";
            }

            return null;
        }

        public static PodcastSegment ClassifyStorySegment(OverviewStory story)
        {
            if (story == null)
            {
                return PodcastSegment.Common;
            }

            if (string.Equals(story.Topic, "world", StringComparison.OrdinalIgnoreCase))
            {
                return PodcastSegment.World;
            }

            bool hasNorth = false;
            bool hasSouth = false;

            if (story.Sources != null)
            {
                foreach (var source in story.Sources)
                {
                    if (source == null)
                    {
                        continue;
                    }

                    var region = GetSourceRegionLabel(source.FeedId, source.FeedLanguage);
                    if (region == "North")
                    {
                        hasNorth = true;
                    }
                    else if (region == "South")
                    {
                        hasSouth = true;
                    }
                }
            }

            if (hasNorth && hasSouth)
            {
                return PodcastSegment.Common;
            }

            if (hasSouth)
            {
                return PodcastSegment.South;
            }

            if (hasNorth)
            {
                return PodcastSegment.North;
            }

            return PodcastSegment.Common;
        }
        public static string ResolveEdition(DateTime? utcNow = null, string requestedEdition = null)
        {
            if (!string.IsNullOrWhiteSpace(requestedEdition))
            {
                var norm = requestedEdition.Trim().ToLowerInvariant();
                if (norm == "morning" || norm == "midday" || norm == "evening")
                {
                    return norm;
                }
            }

            var utc = utcNow ?? DateTime.UtcNow;
            var cyprusHour = GetCyprusLocalTime(utc).Hour;
            if (cyprusHour >= 5 && cyprusHour < 12)
            {
                return "morning";
            }
            if (cyprusHour >= 12 && cyprusHour < 17)
            {
                return "midday";
            }
            return "evening";
        }

        private static DateTime GetCyprusLocalTime(DateTime utc)
        {
            var normalizedUtc = utc.Kind == DateTimeKind.Utc ? utc : DateTime.SpecifyKind(utc, DateTimeKind.Utc);
            try
            {
                var tz = TimeZoneInfo.FindSystemTimeZoneById("Europe/Nicosia");
                return TimeZoneInfo.ConvertTimeFromUtc(normalizedUtc, tz);
            }
            catch
            {
                return normalizedUtc.AddHours(2);
            }
        }

        private static readonly Regex GreekScriptRegex = new(@"[\u0370-\u03FF\u1F00-\u1FFF]", RegexOptions.Compiled);
        private static readonly Regex TurkishSpecificRegex = new(@"[ğĞşŞıİ]", RegexOptions.Compiled);
        private static readonly Regex EnglishCommonWordsRegex = new(@"\b(the|and|to|of|in|is|are|was|were|for|with|on|that|this|we|our|from|as|at|by|about|into|over|after)\b", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex LatinLongPhraseRegex = new(@"(?:[A-Za-zÀ-ÖØ-öø-ÿğĞşŞıİçÇöÖüÜ]{3,}\s+){5,}[A-Za-zÀ-ÖØ-öø-ÿğĞşŞıİçÇöÖüÜ]{3,}", RegexOptions.Compiled);
        private static readonly Regex LegacyPhraseRegex = new(@"(Grab a coffee and settle in|Yeah,\s*totally|across the island right now)", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex TurkishFillerRegex = new(@"(?<![\p{L}])kesinlikle(?![\p{L}])", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex EnglishFillerRegex = new(@"(?<![\p{L}])(absolutely|definitely|indeed)(?![\p{L}])", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex GreekFillerRegex = new(@"(?<![\p{L}])(σίγουρα|απολύτως)(?![\p{L}])", RegexOptions.IgnoreCase | RegexOptions.Compiled);

        public static bool HasExcessiveRepetitiveFillers(List<PodcastDialogueTurn> turns, int maxRepeatsPerWord = 2)
        {
            if (turns == null || turns.Count == 0)
            {
                return false;
            }

            int trKesinlikle = 0;
            var enCounts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            var elCounts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);

            foreach (var turn in turns)
            {
                if (turn == null)
                {
                    continue;
                }

                if (!string.IsNullOrWhiteSpace(turn.TextTr))
                {
                    trKesinlikle += TurkishFillerRegex.Matches(turn.TextTr).Count;
                    if (trKesinlikle > maxRepeatsPerWord)
                    {
                        return true;
                    }
                }

                if (!string.IsNullOrWhiteSpace(turn.TextEn))
                {
                    foreach (Match m in EnglishFillerRegex.Matches(turn.TextEn))
                    {
                        var key = m.Value.ToLowerInvariant();
                        enCounts[key] = enCounts.TryGetValue(key, out var c) ? c + 1 : 1;
                        if (enCounts[key] > maxRepeatsPerWord)
                        {
                            return true;
                        }
                    }
                }

                if (!string.IsNullOrWhiteSpace(turn.TextEl))
                {
                    foreach (Match m in GreekFillerRegex.Matches(turn.TextEl))
                    {
                        var key = m.Value.ToLowerInvariant();
                        elCounts[key] = elCounts.TryGetValue(key, out var c) ? c + 1 : 1;
                        if (elCounts[key] > maxRepeatsPerWord)
                        {
                            return true;
                        }
                    }
                }
            }

            return false;
        }

        public static bool HasMixedOrUntranslatedTurns(List<PodcastDialogueTurn> turns)
        {
            if (turns == null || turns.Count < 6)
            {
                return true;
            }

            foreach (var turn in turns)
            {
                if (turn == null)
                {
                    return true;
                }

                var tr = turn.TextTr ?? string.Empty;
                var en = turn.TextEn ?? string.Empty;
                var el = turn.TextEl ?? string.Empty;

                if (string.IsNullOrWhiteSpace(tr) || string.IsNullOrWhiteSpace(en) || string.IsNullOrWhiteSpace(el))
                {
                    return true;
                }

                // Turkish or English turns should never contain Greek script
                if (GreekScriptRegex.IsMatch(tr) || GreekScriptRegex.IsMatch(en))
                {
                    return true;
                }

                // English turns should only be rejected for Turkish characters if they lack English structure
                // (proper nouns like "Erhan Arıklı" or "Lefkoşa" in English sentences are fine)
                if (TurkishSpecificRegex.IsMatch(en) && !EnglishCommonWordsRegex.IsMatch(en))
                {
                    return true;
                }

                // Greek turns must contain Greek script and not contain long untranslated Latin sentences
                if (!GreekScriptRegex.IsMatch(el) || LatinLongPhraseRegex.IsMatch(el))
                {
                    return true;
                }
            }

            // Also rebuild if the script still uses legacy repetitive template phrases or overuses filler words
            if (turns.Any(t => t != null && LegacyPhraseRegex.IsMatch(t.TextEn ?? string.Empty)))
            {
                return true;
            }

            if (HasExcessiveRepetitiveFillers(turns))
            {
                return true;
            }

            return false;
        }

        public static List<OverviewStory> SelectPodcastStories(List<OverviewStory> stories, bool columnistsOnly = false)
        {
            if (stories == null || stories.Count == 0)
            {
                return new List<OverviewStory>();
            }

            var indexedStories = stories
                .Where(s => s != null)
                .Select((story, index) => (Story: story, OriginalIndex: index, Segment: ClassifyStorySegment(story)))
                .ToList();

            if (indexedStories.Count == 0)
            {
                return new List<OverviewStory>();
            }

            if (columnistsOnly)
            {
                return indexedStories
                    .Take(8)
                    .OrderBy(x => (int)x.Segment)
                    .ThenBy(x => x.OriginalIndex)
                    .Select(x => x.Story)
                    .ToList();
            }

            var commonStories = indexedStories.Where(x => x.Segment == PodcastSegment.Common).ToList();
            var southStories = indexedStories.Where(x => x.Segment == PodcastSegment.South).ToList();
            var northStories = indexedStories.Where(x => x.Segment == PodcastSegment.North).ToList();
            var worldStories = indexedStories.Where(x => x.Segment == PodcastSegment.World).ToList();

            int maxTotal = Math.Min(8, indexedStories.Count);
            int worldReserve = Math.Min(2, worldStories.Count);
            int cyprusBudget = Math.Max(0, maxTotal - worldReserve);

            var selected = new List<(OverviewStory Story, int OriginalIndex, PodcastSegment Segment)>();
            var selectedIndices = new HashSet<int>();

            void TryAdd((OverviewStory Story, int OriginalIndex, PodcastSegment Segment) entry)
            {
                if (selectedIndices.Add(entry.OriginalIndex))
                {
                    selected.Add(entry);
                }
            }

            // First pass: balanced representation across Common, South, and North (up to 2 per segment)
            foreach (var bucket in new[] { commonStories, southStories, northStories })
            {
                foreach (var entry in bucket.Take(2))
                {
                    if (selected.Count >= cyprusBudget)
                    {
                        break;
                    }
                    TryAdd(entry);
                }
            }

            // Second pass: fill any remaining Cyprus slots in original priority order
            if (selected.Count < cyprusBudget)
            {
                foreach (var entry in indexedStories.Where(x => x.Segment != PodcastSegment.World))
                {
                    if (selected.Count >= cyprusBudget)
                    {
                        break;
                    }
                    TryAdd(entry);
                }
            }

            // Fill remaining slots (at least up to 2 when available, or more if fewer Cyprus stories exist) with World stories
            foreach (var entry in worldStories)
            {
                if (selected.Count >= maxTotal)
                {
                    break;
                }
                TryAdd(entry);
            }

            // Enforce strict 4-segment order: Common -> South -> North -> World (skipping empty segments gracefully)
            return selected
                .OrderBy(x => (int)x.Segment)
                .ThenBy(x => x.OriginalIndex)
                .Select(x => x.Story)
                .ToList();
        }

        private static readonly Regex WeatherTurnTextRegex = new(
            @"(cyprus weather|weather update|weather check|kıbrıs hava durumu|καιρό της κύπρου|καιρό στην κύπρο)",
            RegexOptions.IgnoreCase | RegexOptions.Compiled);

        public static bool IsWeatherTurn(PodcastDialogueTurn turn)
        {
            if (turn == null)
            {
                return false;
            }
            if (string.Equals(turn.StoryId, WeatherStoryId, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
            return (!string.IsNullOrWhiteSpace(turn.TextEn) && WeatherTurnTextRegex.IsMatch(turn.TextEn)) ||
                   (!string.IsNullOrWhiteSpace(turn.TextTr) && WeatherTurnTextRegex.IsMatch(turn.TextTr)) ||
                   (!string.IsNullOrWhiteSpace(turn.TextEl) && WeatherTurnTextRegex.IsMatch(turn.TextEl));
        }

        public static int CountEnglishWords(List<PodcastDialogueTurn> turns)
        {
            if (turns == null || turns.Count == 0)
            {
                return 0;
            }

            int total = 0;
            foreach (var turn in turns)
            {
                if (string.IsNullOrWhiteSpace(turn?.TextEn))
                {
                    continue;
                }
                total += turn.TextEn.Split((char[])null, StringSplitOptions.RemoveEmptyEntries).Length;
            }
            return total;
        }

        public static bool IsTooShortForTargetDuration(List<PodcastDialogueTurn> turns, int selectedStoryCount)
        {
            if (turns == null || turns.Count == 0 || selectedStoryCount < 6)
            {
                return false;
            }

            int nonWeatherTurns = turns.Count(t => t != null && !IsWeatherTurn(t));
            int minExpectedNonWeatherTurns = (selectedStoryCount * 2) + 4;
            if (nonWeatherTurns < minExpectedNonWeatherTurns)
            {
                return true;
            }

            // ~680+ spoken English words plus intro/outro music & story chimes yields >= 5 minutes
            return CountEnglishWords(turns) < 680;
        }

        public static bool EnsurePodcastPopulated(NewsOverview overview, string requestedEdition = null, bool forceRebuild = false)
        {
            if (overview == null || overview.Stories == null || overview.Stories.Count == 0)
            {
                return false;
            }

            bool isColumnists = string.Equals(overview.Id, "latest_columnists", StringComparison.OrdinalIgnoreCase);
            var topStories = SelectPodcastStories(overview.Stories, isColumnists);
            var worldIds = topStories
                .Where(s => string.Equals(s?.Topic, "world", StringComparison.OrdinalIgnoreCase))
                .Select(s => s.Id)
                .ToHashSet(StringComparer.OrdinalIgnoreCase);

            var previousEdition = overview.Edition?.Trim().ToLowerInvariant();
            var targetEdition = ResolveEdition(DateTime.UtcNow, requestedEdition);
            bool editionChanged = !string.IsNullOrWhiteSpace(previousEdition) &&
                                  !string.Equals(previousEdition, targetEdition, StringComparison.OrdinalIgnoreCase);
            overview.Edition = targetEdition;
            bool hasWeatherData = !isColumnists && overview.Weather?.Cities != null && overview.Weather.Cities.Count > 0;

            if (forceRebuild ||
                editionChanged ||
                overview.PodcastTurns == null ||
                overview.PodcastTurns.Count < 6 ||
                (overview.PodcastTurns.Count > 2 && string.IsNullOrWhiteSpace(overview.PodcastTurns[2]?.StoryId)) ||
                (!isColumnists && IsTooShortForTargetDuration(overview.PodcastTurns, topStories.Count)) ||
                HasMixedOrUntranslatedTurns(overview.PodcastTurns))
            {
                overview.PodcastTurns = BuildTurns(overview, targetEdition);
                return true;
            }

            bool modified = false;

            // Detect and deduplicate weather turns (by StoryId OR weather content) so weather is mentioned only once
            var weatherIndices = new List<int>();
            for (int i = 0; i < overview.PodcastTurns.Count; i++)
            {
                if (IsWeatherTurn(overview.PodcastTurns[i]))
                {
                    weatherIndices.Add(i);
                }
            }

            if (weatherIndices.Count > 1 || (isColumnists && weatherIndices.Count > 0))
            {
                overview.PodcastTurns.RemoveAll(IsWeatherTurn);
                weatherIndices.Clear();
                modified = true;
            }
            else if (weatherIndices.Count == 1)
            {
                var wt = overview.PodcastTurns[weatherIndices[0]];
                if (!string.Equals(wt.StoryId, WeatherStoryId, StringComparison.OrdinalIgnoreCase))
                {
                    wt.StoryId = WeatherStoryId;
                    modified = true;
                }
            }

            bool hasWeatherTurns = weatherIndices.Count == 1;

            int storyCursor = 0;
            for (int i = 0; i < overview.PodcastTurns.Count; i++)
            {
                var turn = overview.PodcastTurns[i];
                if (turn == null) continue;
                if (string.Equals(turn.StoryId, WeatherStoryId, StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }
                if (i < 2 || i >= overview.PodcastTurns.Count - 2)
                {
                    turn.StoryId = null;
                }
                else
                {
                    int storyIdx = storyCursor / 2;
                    storyCursor++;
                    if (storyIdx >= 0 && storyIdx < topStories.Count)
                    {
                        turn.StoryId = topStories[storyIdx].Id;
                    }
                }
            }

            // Splice single weather turn right before the final 2 closing turns when weather data is available
            if (hasWeatherData && !hasWeatherTurns && overview.PodcastTurns.Count >= 4)
            {
                var weatherTurns = BuildWeatherTurns(overview.Weather, targetEdition);
                if (weatherTurns.Count > 0)
                {
                    int insertAt = overview.PodcastTurns.Count - 2;
                    overview.PodcastTurns.InsertRange(insertAt, weatherTurns);
                    modified = true;
                }
            }

            if (modified)
            {
                for (int i = 0; i < overview.PodcastTurns.Count; i++)
                {
                    if (overview.PodcastTurns[i] != null)
                    {
                        overview.PodcastTurns[i].Index = i;
                    }
                }
            }

            return modified;
        }

        public static List<PodcastDialogueTurn> BuildTurns(NewsOverview overview, string edition = null)
        {
            var resolvedEdition = ResolveEdition(overview?.GeneratedAt, edition);
            bool isColumnists = string.Equals(overview?.Id, "latest_columnists", StringComparison.OrdinalIgnoreCase);
            var stories = SelectPodcastStories(overview?.Stories ?? new List<OverviewStory>(), isColumnists);

            var turns = new List<PodcastDialogueTurn>();
            if (stories.Count == 0)
            {
                return turns;
            }

            int turnIndex = 0;
            int variant = Math.Abs((overview?.GeneratedAt.DayOfYear ?? 0) + stories.Count) % 3;

            // Turn 0: Host A Opening Greeting & Conversational Theme Intro
            turns.Add(new PodcastDialogueTurn
            {
                Index = turnIndex++,
                Speaker = "A",
                StoryId = null,
                SpeakerNameEl = string.Empty,
                SpeakerNameTr = string.Empty,
                SpeakerNameEn = string.Empty,
                TextEl = BuildOpeningHostAEl(resolvedEdition, overview, stories, variant),
                TextTr = BuildOpeningHostATr(resolvedEdition, overview, stories, variant),
                TextEn = BuildOpeningHostAEn(resolvedEdition, overview, stories, variant)
            });

            // Turn 1: Host B Conversational Follow-up & Transition to First Story
            turns.Add(new PodcastDialogueTurn
            {
                Index = turnIndex++,
                Speaker = "B",
                StoryId = null,
                SpeakerNameEl = string.Empty,
                SpeakerNameTr = string.Empty,
                SpeakerNameEn = string.Empty,
                TextEl = BuildOpeningHostBEl(stories, variant),
                TextTr = BuildOpeningHostBTr(stories, variant),
                TextEn = BuildOpeningHostBEn(stories, variant)
            });

            // Story-by-story two-host conversation in strict regional order:
            // (1) Common (north & south) -> (2) South -> (3) North -> (4) World
            PodcastSegment? previousSegment = null;
            for (int i = 0; i < stories.Count; i++)
            {
                var story = stories[i];
                var segment = ClassifyStorySegment(story);
                bool isFirstInSegment = previousSegment != segment;
                previousSegment = segment;

                bool hostALeads = (i % 2 == 0);
                var leadSpeaker = hostALeads ? "A" : "B";
                var followSpeaker = hostALeads ? "B" : "A";

                turns.Add(new PodcastDialogueTurn
                {
                    Index = turnIndex++,
                    Speaker = leadSpeaker,
                    StoryId = story.Id,
                    SpeakerNameEl = string.Empty,
                    SpeakerNameTr = string.Empty,
                    SpeakerNameEn = string.Empty,
                    TextEl = BuildStoryLeadEl(story, i, segment, isFirstInSegment),
                    TextTr = BuildStoryLeadTr(story, i, segment, isFirstInSegment),
                    TextEn = BuildStoryLeadEn(story, i, segment, isFirstInSegment)
                });

                turns.Add(new PodcastDialogueTurn
                {
                    Index = turnIndex++,
                    Speaker = followSpeaker,
                    StoryId = story.Id,
                    SpeakerNameEl = string.Empty,
                    SpeakerNameTr = string.Empty,
                    SpeakerNameEn = string.Empty,
                    TextEl = BuildStoryFollowUpEl(story, i),
                    TextTr = BuildStoryFollowUpTr(story, i),
                    TextEn = BuildStoryFollowUpEn(story, i)
                });
            }

            // Optional Cyprus Weather segment right before closing sign-off
            if (!isColumnists && overview?.Weather?.Cities != null && overview.Weather.Cities.Count > 0)
            {
                var weatherTurns = BuildWeatherTurns(overview.Weather, resolvedEdition);
                foreach (var wt in weatherTurns)
                {
                    wt.Index = turnIndex++;
                    turns.Add(wt);
                }
            }

            // Closing Turn 1: Host A Wrap-up
            turns.Add(new PodcastDialogueTurn
            {
                Index = turnIndex++,
                Speaker = "A",
                StoryId = null,
                SpeakerNameEl = string.Empty,
                SpeakerNameTr = string.Empty,
                SpeakerNameEn = string.Empty,
                TextEl = BuildClosingHostAEl(),
                TextTr = BuildClosingHostATr(),
                TextEn = BuildClosingHostAEn()
            });

            // Closing Turn 2: Host B Sign-off
            turns.Add(new PodcastDialogueTurn
            {
                Index = turnIndex++,
                Speaker = "B",
                StoryId = null,
                SpeakerNameEl = string.Empty,
                SpeakerNameTr = string.Empty,
                SpeakerNameEn = string.Empty,
                TextEl = BuildClosingHostBEl(resolvedEdition),
                TextTr = BuildClosingHostBTr(resolvedEdition),
                TextEn = BuildClosingHostBEn(resolvedEdition)
            });

            return turns;
        }

        public static List<PodcastDialogueTurn> BuildWeatherTurns(WeatherSnapshot weather, string edition = null)
        {
            var result = new List<PodcastDialogueTurn>();
            if (weather?.Cities == null || weather.Cities.Count == 0)
            {
                return result;
            }

            var resolvedEdition = ResolveEdition(weather.FetchedAt, edition);
            var nicosia = weather.Cities.FirstOrDefault(c => string.Equals(c.Id, "nicosia", StringComparison.OrdinalIgnoreCase))
                          ?? weather.Cities.First();

            var northPool = weather.Cities
                .Where(c => string.Equals(c.Id, "kyrenia", StringComparison.OrdinalIgnoreCase) ||
                            string.Equals(c.Id, "famagusta", StringComparison.OrdinalIgnoreCase))
                .ToList();
            var southPool = weather.Cities
                .Where(c => string.Equals(c.Id, "limassol", StringComparison.OrdinalIgnoreCase) ||
                            string.Equals(c.Id, "larnaca", StringComparison.OrdinalIgnoreCase) ||
                            string.Equals(c.Id, "paphos", StringComparison.OrdinalIgnoreCase))
                .ToList();

            int editionOffset = resolvedEdition switch
            {
                "morning" => 1,
                "midday" => 2,
                _ => 3
            };
            int seed = Math.Abs((weather.FetchedAt.DayOfYear * 7) + (editionOffset * 13));
            var northCity = northPool.Count > 0 ? northPool[seed % northPool.Count] : null;
            var southCity = southPool.Count > 0 ? southPool[(seed / 2) % southPool.Count] : null;

            int nicosiaTemp = resolvedEdition == "evening"
                ? (int)Math.Round(nicosia.TomorrowMaxC ?? nicosia.TodayMaxC)
                : (int)Math.Round(nicosia.TodayMaxC);
            int nicosiaLow = (int)Math.Round(nicosia.TodayMinC);

            var rawCondEn = (resolvedEdition == "evening" ? (nicosia.TomorrowConditionEn ?? nicosia.ConditionEn) : nicosia.ConditionEn ?? "mild weather").ToLowerInvariant();
            var condEn = rawCondEn == "overcast" ? "overcast skies" : rawCondEn;
            var condTr = (resolvedEdition == "evening" ? (nicosia.TomorrowConditionTr ?? nicosia.ConditionTr) : nicosia.ConditionTr ?? "ılıman").ToLowerInvariant();
            var condEl = (resolvedEdition == "evening" ? (nicosia.TomorrowConditionEl ?? nicosia.ConditionEl) : nicosia.ConditionEl ?? "ήπιος").ToLowerInvariant();

            string northPartEn = string.Empty, northPartTr = string.Empty, northPartEl = string.Empty;
            string southPartEn = string.Empty, southPartTr = string.Empty, southPartEl = string.Empty;

            if (southCity != null)
            {
                int sTemp = resolvedEdition == "evening"
                    ? (int)Math.Round(southCity.TomorrowMaxC ?? southCity.TodayMaxC)
                    : (int)Math.Round(southCity.TodayMaxC);
                southPartEn = $", {sTemp} in {southCity.NameEn}";
                southPartTr = $", {TurkishLocative(southCity.NameTr)} {sTemp}";
                southPartEl = $", {sTemp} {GreekLocative(southCity.Id, southCity.NameEl)}";
            }

            if (northCity != null)
            {
                int nTemp = resolvedEdition == "evening"
                    ? (int)Math.Round(northCity.TomorrowMaxC ?? northCity.TodayMaxC)
                    : (int)Math.Round(northCity.TodayMaxC);
                northPartEn = $", and {nTemp} in {northCity.NameEn}";
                northPartTr = $" ve {TurkishLocative(northCity.NameTr)} {nTemp}";
                northPartEl = $" και {nTemp} {GreekLocative(northCity.Id, northCity.NameEl)}";
            }

            var topAdvisory = weather.Advisories?.FirstOrDefault();
            var advisoryEn = topAdvisory != null ? $" {EnsureEndPunctuation(topAdvisory.TitleEn)}" : string.Empty;
            var advisoryTr = topAdvisory != null ? $" {EnsureEndPunctuation(topAdvisory.TitleTr)}" : string.Empty;
            var advisoryEl = topAdvisory != null ? $" {EnsureEndPunctuation(topAdvisory.TitleEl)}" : string.Empty;

            string textEn, textTr, textEl;
            if (resolvedEdition == "evening")
            {
                textEn = $"Before we wrap up, a quick Cyprus weather update: tonight dips to {nicosiaLow} degrees inland, and tomorrow brings {condEn} with highs around {nicosiaTemp} in Nicosia{southPartEn}{northPartEn}.{advisoryEn}";
                textTr = $"Kapanıştan önce Kıbrıs hava durumuna kısaca bakalım: bu gece iç kesimler {nicosiaLow} dereceye inerken yarın ada genelinde {condTr} bir hava bekleniyor; sıcaklık Lefkoşa'da {nicosiaTemp}{southPartTr}{northPartTr} derece civarında olacak.{advisoryTr}";
                textEl = $"Πριν κλείσουμε, μια γρήγορη ματιά στον καιρό της Κύπρου: απόψε η θερμοκρασία πέφτει στους {nicosiaLow} βαθμούς στο εσωτερικό, ενώ αύριο ο καιρός θα είναι {condEl} με μέγιστη γύρω στους {nicosiaTemp} στη Λευκωσία{southPartEl}{northPartEl}.{advisoryEl}";
            }
            else if (resolvedEdition == "midday")
            {
                textEn = $"Before we wrap up, a quick Cyprus weather check: it is {condEn} across the island this afternoon, with highs near {nicosiaTemp} degrees in Nicosia{southPartEn}{northPartEn}.{advisoryEn}";
                textTr = $"Kapanıştan önce Kıbrıs hava durumuna kısaca bakalım: bu öğleden sonra ada genelinde {condTr} bir hava hakim; sıcaklık Lefkoşa'da {nicosiaTemp}{southPartTr}{northPartTr} derece civarında.{advisoryTr}";
                textEl = $"Πριν κλείσουμε, μια γρήγορη ματιά στον καιρό της Κύπρου: αυτό το μεσημέρι ο καιρός είναι {condEl} στο νησί, με τη θερμοκρασία γύρω στους {nicosiaTemp} βαθμούς στη Λευκωσία{southPartEl}{northPartEl}.{advisoryEl}";
            }
            else
            {
                textEn = $"Before we wrap up, a quick look at the Cyprus weather: expect {condEn} across the island today, with highs around {nicosiaTemp} degrees in Nicosia{southPartEn}{northPartEn}.{advisoryEn}";
                textTr = $"Kapanıştan önce Kıbrıs hava durumuna kısaca bakalım: bugün ada genelinde {condTr} bir hava bekleniyor; sıcaklık Lefkoşa'da {nicosiaTemp}{southPartTr}{northPartTr} derece civarında olacak.{advisoryTr}";
                textEl = $"Πριν κλείσουμε, μια γρήγορη ματιά στον καιρό της Κύπρου: σήμερα ο καιρός θα είναι {condEl} στο νησί, με τη θερμοκρασία γύρω στους {nicosiaTemp} βαθμούς στη Λευκωσία{southPartEl}{northPartEl}.{advisoryEl}";
            }

            result.Add(new PodcastDialogueTurn
            {
                Speaker = "B",
                StoryId = WeatherStoryId,
                SpeakerNameEl = string.Empty,
                SpeakerNameTr = string.Empty,
                SpeakerNameEn = string.Empty,
                TextEn = textEn.Trim(),
                TextTr = textTr.Trim(),
                TextEl = textEl.Trim()
            });

            return result;
        }

        private static string TurkishLocative(string cityName)
        {
            return cityName switch
            {
                "Limasol" => "Limasol'da",
                "Larnaka" => "Larnaka'da",
                "Baf" => "Baf'ta",
                "Girne" => "Girne'de",
                "Gazimağusa" => "Gazimağusa'da",
                "Trodos" => "Trodos'ta",
                _ => $"{cityName}'da"
            };
        }

        private static string GreekLocative(string cityId, string fallbackName)
        {
            return (cityId ?? string.Empty).ToLowerInvariant() switch
            {
                "limassol" => "στη Λεμεσό",
                "larnaca" => "στη Λάρνακα",
                "paphos" => "στην Πάφο",
                "kyrenia" => "στην Κερύνεια",
                "famagusta" => "στην Αμμόχωστο",
                "troodos" => "στο Τρόοδος",
                _ => $"σε {fallbackName}"
            };
        }

        private static string BuildOpeningHostAEl(string edition, NewsOverview overview, List<OverviewStory> stories, int variant)
        {
            var title = edition switch
            {
                "morning" => "Δικοινοτικές Ειδήσεις Κύπρου - Πρωί",
                "midday" => "Δικοινοτικές Ειδήσεις Κύπρου - Μεσημέρι",
                _ => "Δικοινοτικές Ειδήσεις Κύπρου - Βράδυ"
            };

            var greeting = edition switch
            {
                "morning" => variant switch
                {
                    0 => $"Καλημέρα σας και καλωσορίσατε στις {title}! Καθώς ξεκινά η μέρα μας, ελάτε να δούμε μαζί τις βασικές εξελίξεις που διαμορφώνουν τη σημερινή επικαιρότητα.",
                    1 => $"Γεια σας φίλοι μας και καλωσορίσατε στις {title}! Πάρτε τον πρωινό σας καφέ κι ελάτε να συζητήσουμε όσα ξεχωρίζουν σήμερα στην επικαιρότητα.",
                    _ => $"Καλημέρα σε όλους, είστε συντονισμένοι στις {title}! Ελάτε να κάνουμε μια πρώτη βόλτα στα θέματα που συζητιούνται περισσότερο σήμερα."
                },
                "midday" => variant switch
                {
                    0 => $"Γεια σας και καλωσορίσατε στις {title}! Ώρα για ένα μικρό μεσημεριανό διάλειμμα για να δούμε πώς εξελίσσονται τα σημαντικότερα θέματα της ημέρας.",
                    1 => $"Καλό μεσημέρι φίλοι μας και καλωσορίσατε στις {title}! Η επικαιρότητα τρέχει από το πρωί, οπότε ελάτε να δούμε τι βρίσκεται στο προσκήνιο αυτή την ώρα.",
                    _ => $"Χαίρετε και καλωσορίσατε στις {title}! Στη μέση της ημέρας, ας ρίξουμε μια ματιά στις βασικές εξελίξεις που απασχολούν την ειδησεογραφία."
                },
                _ => variant switch
                {
                    0 => $"Καλησπέρα σας και καλωσορίσατε στις {title}! Καθώς κλείνει η μέρα, ελάτε να δούμε μαζί τις πιο σημαντικές εξελίξεις που ξεχώρισαν σήμερα.",
                    1 => $"Γεια σας φίλοι μας και καλωσορίσατε στις {title}! Στο τέλος μιας γεμάτης ημέρας, ας συζητήσουμε τα θέματα που άφησαν το αποτύπωμά τους.",
                    _ => $"Καλησπέρα σε όλους και καλωσορίσατε στις {title}! Ελάτε να κάνουμε έναν χαλαρό απολογισμό με τις κυριότερες ιστορίες της σημερινής ημέρας."
                }
            };

            var summary = CleanForSpeech(overview?.SummaryEl);
            if (!string.IsNullOrWhiteSpace(summary) && GreekScriptRegex.IsMatch(summary))
            {
                return $"{greeting} {EnsureEndPunctuation(summary)}";
            }

            var clauses = stories.Take(2)
                .Select(s => ToConversationalClause(s.TitleEl ?? s.TitleEn))
                .Where(c => !string.IsNullOrWhiteSpace(c))
                .ToList();
            if (clauses.Count == 2)
            {
                return $"{greeting} Σήμερα η συζήτηση περιστρέφεται γύρω από {clauses[0]}, αλλά και {clauses[1]}.";
            }
            if (clauses.Count == 1)
            {
                return $"{greeting} Σήμερα η συζήτηση επικεντρώνεται σε {clauses[0]}.";
            }
            return greeting;
        }

        private static string BuildOpeningHostATr(string edition, NewsOverview overview, List<OverviewStory> stories, int variant)
        {
            var title = edition switch
            {
                "morning" => "Kıbrıs İki Toplumlu Haberler - Sabah",
                "midday" => "Kıbrıs İki Toplumlu Haberler - Öğle",
                _ => "Kıbrıs İki Toplumlu Haberler - Akşam"
            };

            var greeting = edition switch
            {
                "morning" => variant switch
                {
                    0 => $"Günaydın, {title} bültenimize hoş geldiniz! Güne başlarken bugünün gündemini şekillendiren gelişmeleri gelin birlikte konuşalım.",
                    1 => $"Herkese merhaba ve günaydın! {title} bültenindeyiz. Sabah kahveniz hazırsa bugünün öne çıkan konularına birlikte göz atalım.",
                    _ => $"Selamlar, {title} yayınına hoş geldiniz! Yeni günde nelerin konuşulduğunu ve hangi gelişmelerin öne çıktığını birlikte değerlendirelim."
                },
                "midday" => variant switch
                {
                    0 => $"Herkese merhaba, {title} bültenimize hoş geldiniz! Gün ortasında kısa bir mola verip şu ana kadar öne çıkan gelişmeleri birlikte ele alalım.",
                    1 => $"İyi günler! {title} yayınındayız. Sabahtan bu yana oldukça hareketli bir gündem var; gelin detaylara birlikte bakalım.",
                    _ => $"Selamlar ve iyi öğleden sonralar! {title} bülteninde günün bu saatine kadar yaşanan önemli gelişmeleri konuşacağız."
                },
                _ => variant switch
                {
                    0 => $"İyi akşamlar, {title} bültenimize hoş geldiniz! Günü tamamlarken bugün en çok konuşulan gelişmeleri gelin birlikte değerlendirelim.",
                    1 => $"Herkese merhaba ve iyi akşamlar! {title} yayınındayız. Yoğun geçen günün ardından öne çıkan haberlerin detaylarına birlikte bakalım.",
                    _ => $"Selamlar, {title} bültenine hoş geldiniz! Günün yorgunluğunu atarken bugüne damga vuran konuları sohbet havasında ele alalım."
                }
            };

            var summary = CleanForSpeech(overview?.SummaryTr);
            if (!string.IsNullOrWhiteSpace(summary) && !GreekScriptRegex.IsMatch(summary))
            {
                return $"{greeting} {EnsureEndPunctuation(summary)}";
            }

            var clauses = stories.Take(2)
                .Select(s => ToConversationalClause(s.TitleTr ?? s.TitleEn))
                .Where(c => !string.IsNullOrWhiteSpace(c))
                .ToList();
            if (clauses.Count == 2)
            {
                return $"{greeting} Bugün özellikle {clauses[0]} konusu ve bunun yanı sıra {clauses[1]} gündemin ilk sıralarında yer alıyor.";
            }
            if (clauses.Count == 1)
            {
                return $"{greeting} Bugün özellikle {clauses[0]} konusu gündemin ilk sırasında yer alıyor.";
            }
            return greeting;
        }

        private static string BuildOpeningHostAEn(string edition, NewsOverview overview, List<OverviewStory> stories, int variant)
        {
            var title = edition switch
            {
                "morning" => "Cyprus Bicommunal News - Morning",
                "midday" => "Cyprus Bicommunal News - Mid-Day",
                _ => "Cyprus Bicommunal News - Evening"
            };

            var greeting = edition switch
            {
                "morning" => variant switch
                {
                    0 => $"Good morning and welcome to {title}! As you're getting your day started, let's walk through the key stories shaping today's agenda.",
                    1 => $"Hey everyone, welcome back to {title}! If you have your morning coffee handy, settle in as we talk through what's making news early today.",
                    _ => $"Hello and welcome to {title}! Great to have you with us this morning as we get you caught up on today's biggest developments."
                },
                "midday" => variant switch
                {
                    0 => $"Hello and welcome to {title}! Hope your day is going well — if you're taking a midday break, let's catch up on how today's big stories are unfolding.",
                    1 => $"Hey everyone, welcome back to {title}! Plenty has been developing since this morning, so let's take a few minutes to talk through what's in focus right now.",
                    _ => $"Welcome to {title}! As we hit the middle of the day, let's get you up to speed on the major conversations and developments so far."
                },
                _ => variant switch
                {
                    0 => $"Good evening and welcome to {title}! As you wind down for the day, let's look back at the major stories and developments that shaped today's news.",
                    1 => $"Hey everyone, welcome back to {title}! Thanks for spending part of your evening with us as we unpack the biggest topics from today.",
                    _ => $"Hello and welcome to {title}! As the day wraps up, let's talk through the key developments and stories everyone has been following today."
                }
            };

            var summary = CleanForSpeech(overview?.SummaryEn);
            if (!string.IsNullOrWhiteSpace(summary) && EnglishCommonWordsRegex.IsMatch(summary))
            {
                return $"{greeting} {EnsureEndPunctuation(summary)}";
            }

            var clauses = stories.Take(2)
                .Select(s => ToConversationalClauseEn(s.TitleEn ?? s.TitleTr))
                .Where(c => !string.IsNullOrWhiteSpace(c))
                .ToList();
            if (clauses.Count == 2)
            {
                return $"{greeting} Today we're following {clauses[0]}, along with {clauses[1]}.";
            }
            if (clauses.Count == 1)
            {
                return $"{greeting} Leading our conversation today is {clauses[0]}.";
            }
            return greeting;
        }

        private static string BuildOpeningHostBEl(List<OverviewStory> stories, int variant)
        {
            var extraClauses = stories.Skip(2).Take(2)
                .Select(s => ToConversationalClause(s.TitleEl ?? s.TitleEn))
                .Where(h => !string.IsNullOrWhiteSpace(h))
                .ToList();

            if (extraClauses.Count == 2)
            {
                return $"Πραγματικά έχουμε πολλά να συζητήσουμε σήμερα. Παράλληλα θα δούμε τι συμβαίνει με {extraClauses[0]}, καθώς και {extraClauses[1]}. Πάμε λοιπόν να τα πάρουμε από την αρχή.";
            }
            if (extraClauses.Count == 1)
            {
                return $"Πραγματικά έχουμε πολλά να πούμε σήμερα, ενώ θα σταθούμε επίσης σε {extraClauses[0]}. Πάμε λοιπόν να ξεκινήσουμε με το πρώτο μας θέμα.";
            }
            return "Πάμε λοιπόν να δούμε αναλυτικά όλες τις εξελίξεις, ξεκινώντας από το πρώτο μας θέμα.";
        }

        private static string BuildOpeningHostBTr(List<OverviewStory> stories, int variant)
        {
            var extraClauses = stories.Skip(2).Take(2)
                .Select(s => ToConversationalClause(s.TitleTr ?? s.TitleEn))
                .Where(h => !string.IsNullOrWhiteSpace(h))
                .ToList();

            var leadIn = variant switch
            {
                0 => "Bugün konuşacak çok şey var.",
                1 => "Oldukça hareketli bir gündem bizi bekliyor.",
                _ => "Bugün ele alacağımız önemli başlıklar var."
            };

            if (extraClauses.Count == 2)
            {
                return $"{leadIn} Ayrıca {extraClauses[0]} ile ilgili gelişmeleri ve {extraClauses[1]} konusunu da ele alacağız. Hadi ilk konuyla sohbete başlayalım.";
            }
            if (extraClauses.Count == 1)
            {
                return $"{leadIn} Bu arada {extraClauses[0]} konusuna da değineceğiz. Hadi ilk gelişmeyle başlayalım.";
            }
            return $"{leadIn} Hadi gelin öne çıkan gelişmeleri tek tek konuşmaya başlayalım.";
        }

        private static string BuildOpeningHostBEn(List<OverviewStory> stories, int variant)
        {
            var extraClauses = stories.Skip(2).Take(2)
                .Select(s => ToConversationalClauseEn(s.TitleEn ?? s.TitleTr))
                .Where(h => !string.IsNullOrWhiteSpace(h))
                .ToList();

            var leadIn = variant switch
            {
                0 => "There is plenty to unpack today.",
                1 => "It's a busy news cycle today.",
                _ => "Lots of important developments to get through."
            };

            if (extraClauses.Count == 2)
            {
                return $"{leadIn} We'll also be looking into {extraClauses[0]}, as well as {extraClauses[1]}. Let's dive right in and take them one by one.";
            }
            if (extraClauses.Count == 1)
            {
                return $"{leadIn} We'll also touch on {extraClauses[0]}. Let's dive right in and unpack the details.";
            }
            return $"{leadIn} Let's dive right in and unpack each story one by one.";
        }

        private static string BuildStoryLeadEl(OverviewStory story, int index, PodcastSegment segment, bool isFirstInSegment)
        {
            string intro;
            if (isFirstInSegment)
            {
                intro = segment switch
                {
                    PodcastSegment.Common => "Ας ξεκινήσουμε με τις ειδήσεις που απασχολούν σήμερα τόσο τον βορρά όσο και τον νότο της Κύπρου.",
                    PodcastSegment.South => index == 0
                        ? "Ας ξεκινήσουμε σήμερα με τις βασικές εξελίξεις από τον νότο της Κύπρου."
                        : "Περνώντας τώρα στις ειδήσεις από τον νότο, υπάρχει μια σημαντική εξέλιξη που ξεχωρίζει.",
                    PodcastSegment.North => index == 0
                        ? "Ας ξεκινήσουμε σήμερα με τις κύριες εξελίξεις από τον βορρά."
                        : "Στρέφοντας τώρα την προσοχή μας στις εξελίξεις στον βορρά, ας δούμε τι συζητιέται εκεί.",
                    _ => index == 0
                        ? "Ας ξεκινήσουμε με τις σημαντικότερες διεθνείς εξελίξεις από τον κόσμο σήμερα."
                        : "Περνώντας τώρα από την Κύπρο στη διεθνή επικαιρότητα, ας δούμε μια εξέλιξη που ξεχωρίζει στον κόσμο."
                };
            }
            else
            {
                var continuations = new[]
                {
                    "Παραμένοντας στο ίδιο πλαίσιο, υπάρχει ακόμη μία εξέλιξη που συζητιέται έντονα.",
                    "Συνεχίζοντας, ξεχωρίζει ένα ακόμη ζήτημα με ιδιαίτερο ενδιαφέρον.",
                    "Ένα άλλο θέμα που απασχολεί τις σημερινές συζητήσεις αξίζει επίσης την προσοχή μας.",
                    "Ας δούμε τώρα μια ακόμη ιστορία που ξεχωρίζει σε αυτή την ενότητα."
                };
                intro = continuations[index % continuations.Length];
            }

            var title = EnsureEndPunctuation(CleanForSpeech(story.TitleEl ?? story.TitleEn));
            var (firstPart, _) = SplitNarrative(story.NarrativeEl ?? story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(firstPart))
            {
                return $"{intro} {firstPart}";
            }
            return $"{intro} {EnsureEndPunctuation(ToConversationalClause(title))}";
        }

        private static string BuildStoryLeadTr(OverviewStory story, int index, PodcastSegment segment, bool isFirstInSegment)
        {
            string intro;
            if (isFirstInSegment)
            {
                intro = segment switch
                {
                    PodcastSegment.Common => "Öncelikle bugün Kıbrıs'ın hem kuzeyinde hem güneyinde ortak gündem olan haberlerle başlayalım.",
                    PodcastSegment.South => index == 0
                        ? "Bugün ilk olarak Kıbrıs'ın güneyinden öne çıkan gelişmelerle başlayalım."
                        : "Şimdi Kıbrıs'ın güneyindeki gelişmelere geçelim; orada öne çıkan önemli bir başlık var.",
                    PodcastSegment.North => index == 0
                        ? "Bugün ilk olarak Kıbrıs'ın kuzeyinden öne çıkan gelişmelerle başlayalım."
                        : "Şimdi de yönümüzü Kıbrıs'ın kuzeyine çevirelim; orada gündemin öne çıkan gelişmesine bakalım.",
                    _ => index == 0
                        ? "Bugün dünyada öne çıkan önemli uluslararası gelişmelerle başlayalım."
                        : "Şimdi de Kıbrıs gündeminin ardından dünya haberlerine geçelim; uluslararası alanda öne çıkan bir gelişme var."
                };
            }
            else
            {
                var continuations = new[]
                {
                    "Aynı çerçevede bugün dikkat çeken bir diğer gelişmeye daha bakalım.",
                    "Bunun yanı sıra öne çıkan bir başka önemli başlık daha var.",
                    "Sıradaki gelişme de bugün yakından takip edilen konular arasında.",
                    "Bu bölümde değinmek istediğimiz bir diğer konu ise şöyle."
                };
                intro = continuations[index % continuations.Length];
            }

            var title = EnsureEndPunctuation(CleanForSpeech(story.TitleTr ?? story.TitleEn));
            var (firstPart, _) = SplitNarrative(story.NarrativeTr ?? story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(firstPart))
            {
                return $"{intro} {firstPart}";
            }
            return $"{intro} {EnsureEndPunctuation(ToConversationalClause(title))}";
        }

        private static string BuildStoryLeadEn(OverviewStory story, int index, PodcastSegment segment, bool isFirstInSegment)
        {
            string intro;
            if (isFirstInSegment)
            {
                intro = segment switch
                {
                    PodcastSegment.Common => "Let's start with the news making headlines in both the north and the south of Cyprus today.",
                    PodcastSegment.South => index == 0
                        ? "Let's begin today with the key developments coming from the south of Cyprus."
                        : "Turning now to news from the south of Cyprus, there's an important development drawing attention.",
                    PodcastSegment.North => index == 0
                        ? "Let's start today with the main developments from the north of Cyprus."
                        : "Shifting our focus now to the north of Cyprus, let's look at what's making news there.",
                    _ => index == 0
                        ? "Let's begin with the major international news making headlines around the world today."
                        : "Turning now from Cyprus to world news, let's look at a major international development today."
                };
            }
            else
            {
                var continuations = new[]
                {
                    "Staying with that, another story is drawing quite a bit of discussion.",
                    "Also in this part of the roundup, there's another notable development.",
                    "Next up, let's look at another story that has been building up.",
                    "Rounding out this section, there is one more development worth noting."
                };
                intro = continuations[index % continuations.Length];
            }

            var title = EnsureEndPunctuation(CleanForSpeech(story.TitleEn ?? story.TitleTr));
            var (firstPart, _) = SplitNarrative(story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(firstPart))
            {
                return $"{intro} {firstPart}";
            }
            return $"{intro} {EnsureEndPunctuation(ToConversationalClauseEn(title))}";
        }

        private static string BuildStoryFollowUpEl(OverviewStory story, int index)
        {
            var reactions = new[]
            {
                "Κι αν δούμε πιο προσεκτικά το παρασκήνιο, καταλαβαίνουμε γιατί προκαλεί τόσες αντιδράσεις.",
                "Και αξίζει να δούμε πώς αποτυπώνεται αυτό στα σημερινά ρεπορτάζ.",
                "Εδώ ακριβώς είναι που οι λεπτομέρειες κάνουν όλη τη διαφορά.",
                "Πρόκειται άλλωστε για ένα ζήτημα με άμεσο αντίκτυπο στην καθημερινότητα.",
                "Και βλέποντας τις αντιδράσεις, φαίνεται ξεκάθαρα πόσο κρίσιμο είναι το θέμα.",
                "Αυτό που έχει ιδιαίτερη σημασία εδώ είναι η συνέχεια της υπόθεσης.",
                "Τα επιπλέον στοιχεία βοηθούν πολύ στο να δούμε τη συνολική εικόνα.",
                "Είναι μια εξέλιξη που δείχνει ξεκάθαρα πώς διαμορφώνεται το κλίμα."
            };
            var reaction = reactions[index % reactions.Length];

            var title = CleanForSpeech(story.TitleEl ?? story.TitleEn);
            var (_, secondPart) = SplitNarrative(story.NarrativeEl ?? story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(secondPart))
            {
                return $"{reaction} {secondPart}".Trim();
            }
            return $"{reaction} {BuildSourcesCommentaryEl(story, index)}".Trim();
        }

        private static string BuildStoryFollowUpTr(OverviewStory story, int index)
        {
            var reactions = new[]
            {
                "İşin arka planına baktığımızda neden bu kadar yankı uyandırdığını görmek zor değil.",
                "Üstelik basındaki yansımalarına baktığımızda tablo daha da netleşiyor.",
                "Buradaki detaylar sürecin nereye evrileceğini anlamak açısından çok önemli.",
                "Doğrusu bu gelişme pek çok kesimi yakından ilgilendiriyor.",
                "Gelen tepkilere bakılırsa bu tartışma daha epey sürecek gibi görünüyor.",
                "Burada asıl dikkat çeken nokta ise bundan sonra atılacak adımlar.",
                "Paylaşılan ek ayrıntılar konunun çerçevesini çok daha iyi ortaya koyuyor.",
                "Bu durum gündemdeki dengelerin nasıl şekillendiğini de gösteriyor."
            };
            var reaction = reactions[index % reactions.Length];

            var title = CleanForSpeech(story.TitleTr ?? story.TitleEn);
            var (_, secondPart) = SplitNarrative(story.NarrativeTr ?? story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(secondPart))
            {
                return $"{reaction} {secondPart}".Trim();
            }
            return $"{reaction} {BuildSourcesCommentaryTr(story, index)}".Trim();
        }

        private static string BuildStoryFollowUpEn(OverviewStory story, int index)
        {
            var reactions = new[]
            {
                "And when you look closer at the details, you can see why this is drawing so much reaction.",
                "Right, and the broader context in today's reporting really explains what is at stake.",
                "That context really matters, especially when you look at how the situation is unfolding.",
                "There's even more to unpack when you look at the reactions coming in.",
                "And looking at the fallout from this, the implications go even further.",
                "What makes this particularly notable is where things could head next.",
                "The follow-up details here really help put the whole issue into perspective.",
                "It really highlights how closely this issue is being followed right now."
            };
            var reaction = reactions[index % reactions.Length];

            var title = CleanForSpeech(story.TitleEn ?? story.TitleTr);
            var (_, secondPart) = SplitNarrative(story.NarrativeEn, title);

            if (!string.IsNullOrWhiteSpace(secondPart))
            {
                return $"{reaction} {secondPart}".Trim();
            }
            return $"{reaction} {BuildSourcesCommentaryEn(story, index)}".Trim();
        }

        private static string BuildSourcesCommentaryEl(OverviewStory story, int index = 0)
        {
            var fallbacks = new[]
            {
                "Το θέμα παρακολουθείται στενά από τον Τύπο και αναμένονται νεότερα σύντομα.",
                "Οι επόμενες κινήσεις γύρω από αυτή την υπόθεση θα έχουν ιδιαίτερο ενδιαφέρον.",
                "Πρόκειται για μια εξέλιξη που απασχολεί έντονα τη δημόσια συζήτηση σήμερα.",
                "Θα δούμε πώς θα εξελιχθούν τα πράγματα τις αμέσως επόμενες μέρες."
            };
            return fallbacks[index % fallbacks.Length];
        }

        private static string BuildSourcesCommentaryTr(OverviewStory story, int index = 0)
        {
            var fallbacks = new[]
            {
                "Basında geniş yer bulan bu konuyla ilgili yeni gelişmeler bekleniyor.",
                "Bu başlıkta atılacak bir sonraki adımlar merakla takip ediliyor.",
                "Kamuoyunda geniş yankı bulan bu gelişmenin etkileri sürecek gibi görünüyor.",
                "Önümüzdeki günlerde sürecin nasıl şekilleneceğini birlikte göreceğiz."
            };
            return fallbacks[index % fallbacks.Length];
        }

        private static string BuildSourcesCommentaryEn(OverviewStory story, int index = 0)
        {
            var fallbacks = new[]
            {
                "It's a developing situation with plenty of attention on what happens next.",
                "The next steps here will be key to watch as more details emerge.",
                "It has sparked plenty of debate in today's coverage.",
                "We will see how this plays out over the next few days."
            };
            return fallbacks[index % fallbacks.Length];
        }

        private static string BuildClosingHostAEl()
        {
            return "Και κάπου εδώ ολοκληρώσαμε τη σημερινή μας ανασκόπηση! Αν θέλετε να διαβάσετε περισσότερα, απλώς πατήστε σε οποιαδήποτε κάρτα είδησης παρακάτω για να δείτε ολόκληρα τα άρθρα.";
        }

        private static string BuildClosingHostATr()
        {
            return "Böylece bugünkü öne çıkan haber turumuzun sonuna geldik! Merak ettiğiniz haberlerin tamamını okumak için aşağıdaki kartlara dokunmanız yeterli.";
        }

        private static string BuildClosingHostAEn()
        {
            return "And that brings us to the end of today's roundup! If any story caught your ear, just tap on its card right below to read the full coverage.";
        }

        private static string BuildClosingHostBEl(string edition)
        {
            return edition switch
            {
                "morning" => "Σας ευχαριστούμε πολύ για την παρέα! Τα λέμε ξανά στη Μεσημεριανή μας έκδοση — να έχετε ένα υπέροχο πρωινό!",
                "midday" => "Σας ευχαριστούμε πολύ για την παρέα! Ανανεώνουμε το ραντεβού μας για τη Βραδινή μας έκδοση — καλό απόγευμα σε όλους!",
                _ => "Σας ευχαριστούμε πολύ για την παρέα! Τα λέμε πάλι αύριο στην Πρωινή μας έκδοση — καλό σας βράδυ!"
            };
        }

        private static string BuildClosingHostBTr(string edition)
        {
            return edition switch
            {
                "morning" => "Bize katıldığınız için çok teşekkürler! Öğle bültenimizde yeniden buluşmak üzere, herkese harika bir sabah diliyoruz!",
                "midday" => "Bize katıldığınız için çok teşekkürler! Akşam bültenimizde yeniden görüşmek üzere, keyifli bir gün geçirmeniz dileğiyle!",
                _ => "Bize katıldığınız için çok teşekkürler! Yarın Sabah bültenimizde yeniden buluşmak üzere, herkese iyi akşamlar!"
            };
        }

        private static string BuildClosingHostBEn(string edition)
        {
            return edition switch
            {
                "morning" => "Thanks so much for hanging out with us — have an awesome morning, and catch you again for our Mid-Day edition!",
                "midday" => "Thanks so much for tuning in — enjoy the rest of your afternoon, and we'll catch you back here for the Evening edition!",
                _ => "Thanks so much for listening — have a relaxing evening, and we'll catch you again tomorrow for our Morning edition!"
            };
        }

        private static (string FirstPart, string SecondPart) SplitNarrative(string rawNarrative, string headline)
        {
            if (string.IsNullOrWhiteSpace(rawNarrative))
            {
                return (string.Empty, string.Empty);
            }

            var cleaned = CleanForSpeech(rawNarrative);

            var sentences = Regex.Split(cleaned, @"(?<=[\.\!\?])\s+")
                .Select(s => StripSourceReportPrefix(s.Trim()))
                .Where(s => !string.IsNullOrWhiteSpace(s))
                .Where(s => !IsBoilerplateCoverageSentence(s))
                .Where(s => !IsDuplicateOfHeadline(s, headline))
                .ToList();

            if (sentences.Count == 0)
            {
                return (string.Empty, string.Empty);
            }

            if (sentences.Count == 1)
            {
                return (EnsureEndPunctuation(sentences[0]), string.Empty);
            }

            var first = EnsureEndPunctuation(sentences[0]);
            var second = EnsureEndPunctuation(string.Join(" ", sentences.Skip(1).Take(2)));
            return (first, second);
        }

        private static bool IsBoilerplateCoverageSentence(string sentence)
        {
            var lower = sentence.ToLowerInvariant();
            return lower.StartsWith("covered by ") ||
                   lower.StartsWith("reported by ") ||
                   lower.Contains("tarafından kapsanmaktadır") ||
                   lower.Contains("tarafından bildirildi") ||
                   lower.StartsWith("καλύπτεται από");
        }

        private static bool IsDuplicateOfHeadline(string sentence, string headline)
        {
            if (string.IsNullOrWhiteSpace(headline))
            {
                return false;
            }
            var normSentence = Regex.Replace(sentence.ToLowerInvariant(), @"[^\p{L}\p{N}]+", "");
            var normHeadline = Regex.Replace(headline.ToLowerInvariant(), @"[^\p{L}\p{N}]+", "");
            if (string.IsNullOrEmpty(normSentence) || string.IsNullOrEmpty(normHeadline))
            {
                return false;
            }
            return normSentence == normHeadline || normHeadline.Contains(normSentence);
        }

        private static string CleanForSpeech(string text)
        {
            if (string.IsNullOrWhiteSpace(text))
            {
                return string.Empty;
            }
            var cleaned = Regex.Replace(text, @"<.*?>", " ");
            cleaned = System.Net.WebUtility.HtmlDecode(cleaned);
            // Strip parenthetical media tags like (VIDEO), (ΦΩΤΟ), (VİDEO), (ΒΙΝΤΕΟ)
            cleaned = Regex.Replace(cleaned, @"\((?:VIDEO|ΒΙΝΤΕΟ|ΦΩΤΟ|ΦΩΤΟΣ|VİDEO|FOTO|PHOTO|PHOTOS|PICTURES)[^\)]*\)", "", RegexOptions.IgnoreCase);
            cleaned = Regex.Replace(cleaned, @"\s+", " ").Trim();
            return StripSourceReportPrefix(cleaned);
        }

        private static string StripSourceReportPrefix(string text)
        {
            if (string.IsNullOrWhiteSpace(text))
            {
                return string.Empty;
            }
            return Regex.Replace(
                text.Trim(),
                @"^[^:\.]{2,35}\s+(reports|αναφέρει|bildiriyor|haberi)\s*:\s*",
                "",
                RegexOptions.IgnoreCase).Trim();
        }

        private static string ToConversationalClause(string rawTitle)
        {
            var cleaned = CleanForSpeech(rawTitle);
            if (string.IsNullOrWhiteSpace(cleaned))
            {
                return string.Empty;
            }
            cleaned = cleaned.Trim().TrimEnd('.', '!', '?', ';', ':');
            cleaned = Regex.Replace(cleaned, @"\s*:\s*", " — ");
            return cleaned;
        }

        private static readonly HashSet<string> PreserveCapitalizedWordsEn = new(StringComparer.OrdinalIgnoreCase)
        {
            "Cyprus", "Cypriot", "Cypriots", "Nicosia", "Lefkosa", "Lefkoşa", "Limassol", "Larnaca", "Paphos",
            "Famagusta", "Kyrenia", "Morphou", "Guzelyurt", "Güzelyurt", "Iskele", "İskele", "Karpas",
            "Greek", "Turkish", "Turkey", "Greece", "Athens", "Ankara", "London", "Brussels", "Geneva",
            "New", "York", "European", "Union", "United", "Nations", "Britain", "British", "Israel", "Lebanon",
            "Christodoulides", "Tatar", "Erhurman", "Erhürman", "Arikli", "Arıklı", "Ustel", "Üstel",
            "Ozgurguc", "Atun", "avrupa", "Politis", "Phileleftheros", "Kibris", "Kıbrıs", "Cronos", "Aphrodite",
            "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
        };

        private static string ToConversationalClauseEn(string rawTitle)
        {
            var cleaned = CleanForSpeech(rawTitle);
            if (string.IsNullOrWhiteSpace(cleaned))
            {
                return string.Empty;
            }
            cleaned = cleaned.Trim().TrimEnd('.', '!', '?', ';', ':');
            cleaned = Regex.Replace(cleaned, @"\s*:\s*", " and ");

            var words = cleaned.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            for (int i = 0; i < words.Length; i++)
            {
                var w = words[i];
                var stripped = Regex.Replace(w, @"[^\p{L}]", "");
                if (string.IsNullOrEmpty(stripped))
                {
                    continue;
                }
                // Keep all-caps acronyms (UBP, YDP, EU, UN, etc.) and known proper nouns capitalized
                if (stripped.Length >= 2 && stripped.All(char.IsUpper))
                {
                    continue;
                }
                if (PreserveCapitalizedWordsEn.Contains(stripped))
                {
                    continue;
                }
                words[i] = w.ToLowerInvariant();
            }

            return string.Join(" ", words);
        }

        private static string EnsureEndPunctuation(string text)
        {
            if (string.IsNullOrWhiteSpace(text))
            {
                return string.Empty;
            }
            var t = text.Trim();
            if (t.EndsWith(".") || t.EndsWith("!") || t.EndsWith("?") || t.EndsWith(";"))
            {
                return t;
            }
            return t + ".";
        }
    }
}
