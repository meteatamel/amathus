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
using Amathus.Common.Overview;
using Amathus.Common.Weather;
using Microsoft.VisualStudio.TestTools.UnitTesting;

namespace Amathus.FuncTests
{
    [TestClass]
    public class WeatherAndPodcastWeatherTest
    {
        private static WeatherSnapshot CreateSampleWeather(double nicosiaMax = 27, double? dust = null, double wind = 14)
        {
            var cities = new List<CityWeather>
            {
                new CityWeather
                {
                    Id = "nicosia",
                    NameEn = "Nicosia",
                    NameTr = "Lefkoşa",
                    NameEl = "Λευκωσία",
                    Region = "inland",
                    CurrentTempC = nicosiaMax - 2,
                    FeelsLikeC = nicosiaMax - 1,
                    WeatherCode = 0,
                    IsDay = true,
                    ConditionEn = "Clear sky",
                    ConditionTr = "Açık",
                    ConditionEl = "Αίθριος",
                    WindSpeedKmh = wind,
                    HumidityPercent = 42,
                    UvIndex = 7.5,
                    TodayMaxC = nicosiaMax,
                    TodayMinC = 14,
                    TodayPrecipProb = 5,
                    TomorrowMaxC = nicosiaMax + 1,
                    TomorrowMinC = 15,
                    TomorrowConditionEn = "Mainly clear",
                    TomorrowConditionTr = "Az bulutlu",
                    TomorrowConditionEl = "Κυρίως αίθριος",
                    DustUgM3 = dust,
                    EuropeanAqi = dust.HasValue ? 90 : 22
                },
                new CityWeather
                {
                    Id = "limassol",
                    NameEn = "Limassol",
                    NameTr = "Limasol",
                    NameEl = "Λεμεσός",
                    Region = "coast",
                    CurrentTempC = 23,
                    TodayMaxC = 24,
                    TodayMinC = 16,
                    TomorrowMaxC = 25,
                    TomorrowMinC = 16,
                    WeatherCode = 1,
                    ConditionEn = "Mainly clear",
                    ConditionTr = "Az bulutlu",
                    ConditionEl = "Κυρίως αίθριος",
                    SeaTempC = 22.5
                },
                new CityWeather
                {
                    Id = "kyrenia",
                    NameEn = "Kyrenia",
                    NameTr = "Girne",
                    NameEl = "Κερύνεια",
                    Region = "coast",
                    CurrentTempC = 22,
                    TodayMaxC = 23,
                    TodayMinC = 15,
                    TomorrowMaxC = 24,
                    TomorrowMinC = 16,
                    WeatherCode = 1,
                    ConditionEn = "Mainly clear",
                    ConditionTr = "Az bulutlu",
                    ConditionEl = "Κυρίως αίθριος",
                    SeaTempC = 21.8
                },
                new CityWeather
                {
                    Id = "troodos",
                    NameEn = "Troodos",
                    NameTr = "Trodos",
                    NameEl = "Τρόοδος",
                    Region = "mountain",
                    CurrentTempC = 14,
                    TodayMaxC = 16,
                    TodayMinC = 7,
                    TomorrowMaxC = 15,
                    TomorrowMinC = 6,
                    WeatherCode = 2,
                    ConditionEn = "Partly cloudy",
                    ConditionTr = "Parçalı bulutlu",
                    ConditionEl = "Μερικώς νεφελώδης"
                }
            };

            return new WeatherSnapshot
            {
                FetchedAt = DateTime.UtcNow,
                Cities = cities,
                Advisories = OpenMeteoWeatherService.BuildAdvisories(cities)
            };
        }

        private static NewsOverview CreateSampleOverview(WeatherSnapshot weather = null, string id = "latest")
        {
            return new NewsOverview
            {
                Id = id,
                GeneratedAt = DateTime.UtcNow,
                Edition = "morning",
                SummaryEn = "Key developments in Cyprus today.",
                SummaryTr = "Bugün Kıbrıs'ta öne çıkan gelişmeler.",
                SummaryEl = "Οι σημαντικότερες εξελίξεις στην Κύπρο σήμερα.",
                Weather = weather,
                Stories = new List<OverviewStory>
                {
                    new OverviewStory
                    {
                        Id = "story-1",
                        Topic = "politics",
                        TitleEn = "Crossings discussion continues",
                        TitleTr = "Geçiş kapıları görüşmeleri sürüyor",
                        TitleEl = "Συνεχίζονται οι συζητήσεις για τα οδοφράγματα",
                        NarrativeEn = "Officials met in Nicosia to review crossing arrangements. Both sides noted steady progress.",
                        NarrativeTr = "Yetkililer geçiş düzenlemelerini görüşmek üzere Lefkoşa'da bir araya geldi. İki taraf da ilerleme kaydedildiğini belirtti.",
                        NarrativeEl = "Αξιωματούχοι συναντήθηκαν στη Λευκωσία για τα οδοφράγματα. Και οι δύο πλευρές σημείωσαν πρόοδο.",
                        Sources = new List<OverviewStorySource>
                        {
                            new OverviewStorySource { FeedId = "yeniduzen", FeedLanguage = "tr" },
                            new OverviewStorySource { FeedId = "philenews", FeedLanguage = "el" }
                        }
                    },
                    new OverviewStory
                    {
                        Id = "story-2",
                        Topic = "world",
                        TitleEn = "European energy ministers meet",
                        TitleTr = "Avrupa enerji bakanları toplandı",
                        TitleEl = "Συνάντηση Ευρωπαίων υπουργών Ενέργειας",
                        NarrativeEn = "Ministers discussed regional electricity links. New timelines were outlined for next year.",
                        NarrativeTr = "Bakanlar bölgesel elektrik bağlantılarını ele aldı. Gelecek yıl için yeni takvim paylaşıldı.",
                        NarrativeEl = "Οι υπουργοί συζήτησαν τις περιφερειακές ηλεκτρικές διασυνδέσεις. Παρουσιάστηκαν νέα χρονοδιαγράμματα.",
                        Sources = new List<OverviewStorySource>
                        {
                            new OverviewStorySource { FeedId = "cyprusmail", FeedLanguage = "en" }
                        }
                    }
                }
            };
        }

        [TestMethod]
        public void BuildAdvisories_FlagsHeatDustAndWind()
        {
            var weather = CreateSampleWeather(nicosiaMax: 40, dust: 85, wind: 52);
            Assert.IsTrue(weather.Advisories.Any(a => a.Type == "heat" && a.Severity == "high"));
            Assert.IsTrue(weather.Advisories.Any(a => a.Type == "dust"));
            Assert.IsTrue(weather.Advisories.Any(a => a.Type == "wind"));
        }

        [DataTestMethod]
        [DataRow("morning")]
        [DataRow("midday")]
        [DataRow("evening")]
        public void BuildTurns_WithWeather_InsertsOneConciseWeatherTurnWithNicosiaOneNorthAndOneSouth(string edition)
        {
            var overview = CreateSampleOverview(CreateSampleWeather());

            var turns = PodcastScriptBuilder.BuildTurns(overview, edition);

            // 2 opening + 2*2 stories + 1 weather + 2 closing = 9
            Assert.AreEqual(9, turns.Count);
            Assert.AreEqual(PodcastScriptBuilder.WeatherStoryId, turns[6].StoryId);
            Assert.AreEqual("B", turns[6].Speaker);
            Assert.IsNull(turns[7].StoryId);
            Assert.IsNull(turns[8].StoryId);

            // Mentions Nicosia + 1 North city (Kyrenia) + 1 South city (Limassol) in all 3 languages
            Assert.IsTrue(turns[6].TextEn.Contains("Nicosia", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextEn.Contains("Kyrenia", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextEn.Contains("Limassol", StringComparison.OrdinalIgnoreCase));

            Assert.IsTrue(turns[6].TextTr.Contains("Lefkoşa", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextTr.Contains("Girne", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextTr.Contains("Limasol", StringComparison.OrdinalIgnoreCase));

            Assert.IsTrue(turns[6].TextEl.Contains("Λευκωσία", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextEl.Contains("Κερύνεια", StringComparison.OrdinalIgnoreCase));
            Assert.IsTrue(turns[6].TextEl.Contains("Λεμεσό", StringComparison.OrdinalIgnoreCase));

            Assert.IsFalse(PodcastScriptBuilder.HasMixedOrUntranslatedTurns(turns));
            Assert.IsFalse(PodcastScriptBuilder.HasExcessiveRepetitiveFillers(turns));
        }

        [TestMethod]
        public void EnsurePodcastPopulated_SplicesWeatherIntoExistingScriptWithoutWeather()
        {
            var overview = CreateSampleOverview(weather: null);
            PodcastScriptBuilder.EnsurePodcastPopulated(overview, "morning", forceRebuild: true);
            Assert.AreEqual(8, overview.PodcastTurns.Count);
            Assert.IsFalse(overview.PodcastTurns.Any(t => t.StoryId == PodcastScriptBuilder.WeatherStoryId));

            // Now attach weather and re-run EnsurePodcastPopulated without forceRebuild
            overview.Weather = CreateSampleWeather();
            bool modified = PodcastScriptBuilder.EnsurePodcastPopulated(overview, "morning", forceRebuild: false);

            Assert.IsTrue(modified);
            Assert.AreEqual(9, overview.PodcastTurns.Count);
            Assert.AreEqual(PodcastScriptBuilder.WeatherStoryId, overview.PodcastTurns[6].StoryId);
            Assert.IsNull(overview.PodcastTurns[7].StoryId);
            Assert.IsNull(overview.PodcastTurns[8].StoryId);
            for (int i = 0; i < overview.PodcastTurns.Count; i++)
            {
                Assert.AreEqual(i, overview.PodcastTurns[i].Index);
            }
        }

        [TestMethod]
        public void BuildTurns_ColumnistsOverview_DoesNotIncludeWeatherTurns()
        {
            var overview = CreateSampleOverview(CreateSampleWeather(), id: "latest_columnists");
            var turns = PodcastScriptBuilder.BuildTurns(overview, "morning");

            Assert.IsFalse(turns.Any(t => t.StoryId == PodcastScriptBuilder.WeatherStoryId));
        }

        [TestMethod]
        public void EnsurePodcastPopulated_DeduplicatesDuplicateWeatherTurnsIncludingMislabeledOnes()
        {
            var overview = CreateSampleOverview(CreateSampleWeather());
            PodcastScriptBuilder.EnsurePodcastPopulated(overview, "evening", forceRebuild: true);
            Assert.AreEqual(9, overview.PodcastTurns.Count);

            // Simulate a stale duplicate weather turn whose StoryId was overwritten to a story ID
            var duplicate = overview.PodcastTurns[6].Copy();
            duplicate.StoryId = "story-8";
            overview.PodcastTurns.Insert(6, duplicate);
            Assert.AreEqual(10, overview.PodcastTurns.Count);

            bool modified = PodcastScriptBuilder.EnsurePodcastPopulated(overview, "evening", forceRebuild: false);
            Assert.IsTrue(modified);

            var weatherTurns = overview.PodcastTurns.Where(PodcastScriptBuilder.IsWeatherTurn).ToList();
            Assert.AreEqual(1, weatherTurns.Count);
            Assert.AreEqual(PodcastScriptBuilder.WeatherStoryId, weatherTurns[0].StoryId);
            Assert.AreEqual(overview.PodcastTurns.Count - 3, overview.PodcastTurns.IndexOf(weatherTurns[0]));
        }

        [TestMethod]
        public void EnsurePodcastPopulated_RebuildsShortPodcastWhenEightStoriesAvailable()
        {
            var overview = CreateSampleOverview(CreateSampleWeather());
            for (int i = 3; i <= 8; i++)
            {
                overview.Stories.Add(new OverviewStory
                {
                    Id = $"story-{i}",
                    Topic = i >= 7 ? "world" : "politics",
                    TitleEn = $"Important development number {i} across Cyprus communities",
                    TitleTr = $"Kıbrıs genelinde önemli gelişme numara {i}",
                    TitleEl = $"Σημαντική εξέλιξη αριθμός {i} στην Κύπρο",
                    NarrativeEn = $"Officials and community leaders discussed item {i} in detail today across several meetings. Observers noted the practical implications for residents in both northern and southern districts over the coming months.",
                    NarrativeTr = $"Yetkililer ve toplum temsilcileri bugün {i} numaralı başlığı ayrıntılı şekilde değerlendirdi. Gözlemciler önümüzdeki aylarda hem kuzey hem güneydeki sakinler için pratik etkilerine dikkat çekti.",
                    NarrativeEl = $"Αξιωματούχοι και εκπρόσωποι συζήτησαν σήμερα αναλυτικά το θέμα {i} σε διαδοχικές συναντήσεις. Αναλυτές επισήμαναν τις πρακτικές επιπτώσεις για τους κατοίκους το επόμενο διάστημα.",
                    Sources = new List<OverviewStorySource>
                    {
                        new OverviewStorySource { FeedId = i % 2 == 0 ? "yeniduzen" : "philenews", FeedLanguage = i % 2 == 0 ? "tr" : "el" }
                    }
                });
            }

            // Simulate a short 12-turn (~3 min) Gemini script
            overview.PodcastTurns = PodcastScriptBuilder.BuildTurns(CreateSampleOverview(CreateSampleWeather()), "evening");
            Assert.IsTrue(overview.PodcastTurns.Count < 15);

            bool rebuilt = PodcastScriptBuilder.EnsurePodcastPopulated(overview, "evening", forceRebuild: false);
            Assert.IsTrue(rebuilt);

            // 2 opening + 8*2 stories + 1 weather + 2 closing = 21 turns
            Assert.AreEqual(21, overview.PodcastTurns.Count);
            Assert.AreEqual(1, overview.PodcastTurns.Count(PodcastScriptBuilder.IsWeatherTurn));
            Assert.AreEqual(PodcastScriptBuilder.WeatherStoryId, overview.PodcastTurns[18].StoryId);
        }
    }
}
