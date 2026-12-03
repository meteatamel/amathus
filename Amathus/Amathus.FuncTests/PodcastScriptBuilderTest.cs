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
using System.Threading.Tasks;
using Amathus.Common.Feeds;
using Amathus.Common.Overview;
using Amathus.Common.Translation;
using Microsoft.VisualStudio.TestTools.UnitTesting;

namespace Amathus.FuncTests
{
    [TestClass]
    public class PodcastScriptBuilderTest
    {
        private static OverviewStory CreateStory(
            string id,
            string topic,
            params (string FeedId, string Language)[] sources)
        {
            return new OverviewStory
            {
                Id = id,
                Topic = topic,
                TitleEn = $"English headline for {id}",
                TitleTr = $"Türkçe başlık {id}",
                TitleEl = $"Ελληνικός τίτλος {id}",
                NarrativeEn = $"First detail about {id} in Cyprus. Second context sentence for {id}.",
                NarrativeTr = $"{id} hakkında ilk gelişme detayı. {id} için ikinci değerlendirme cümlesi.",
                NarrativeEl = $"Πρώτη λεπτομέρεια για το {id}. Δεύτερη πρόταση πλαισίου για το {id}.",
                PublishDate = DateTime.UtcNow,
                Sources = sources.Select(s => new OverviewStorySource
                {
                    FeedId = s.FeedId,
                    FeedTitle = s.FeedId,
                    FeedLanguage = s.Language
                }).ToList()
            };
        }

        [TestMethod]
        public void ClassifyStorySegment_DistinguishesCommonSouthNorthAndWorld()
        {
            var commonTrEl = CreateStory("s-common-1", "politics", ("yeniduzen", "tr"), ("philenews", "el"));
            var commonNorthEnSouthEn = CreateStory("s-common-2", "economy", ("cyprustoday", "en"), ("cyprusmail", "en"));
            var southEl = CreateStory("s-south-1", "society", ("politis", "el"));
            var southEn = CreateStory("s-south-2", "economy", ("cyprusmail", "en"), ("financialmirror", "en"));
            var northTr = CreateStory("s-north-1", "politics", ("kibrisgazetesi", "tr"));
            var northEn = CreateStory("s-north-2", "culture", ("cyprustoday", "en"), ("tvine", "en"));
            var worldMixed = CreateStory("s-world-1", "world", ("yeniduzen", "tr"), ("philenews", "el"));

            Assert.AreEqual(PodcastSegment.Common, PodcastScriptBuilder.ClassifyStorySegment(commonTrEl));
            Assert.AreEqual(PodcastSegment.Common, PodcastScriptBuilder.ClassifyStorySegment(commonNorthEnSouthEn));
            Assert.AreEqual(PodcastSegment.South, PodcastScriptBuilder.ClassifyStorySegment(southEl));
            Assert.AreEqual(PodcastSegment.South, PodcastScriptBuilder.ClassifyStorySegment(southEn));
            Assert.AreEqual(PodcastSegment.North, PodcastScriptBuilder.ClassifyStorySegment(northTr));
            Assert.AreEqual(PodcastSegment.North, PodcastScriptBuilder.ClassifyStorySegment(northEn));
            Assert.AreEqual(PodcastSegment.World, PodcastScriptBuilder.ClassifyStorySegment(worldMixed));
        }

        [TestMethod]
        public void SelectPodcastStories_OrdersStrictlyAsCommonThenSouthThenNorthThenWorld()
        {
            var stories = new List<OverviewStory>
            {
                CreateStory("world-1", "world", ("philenews", "el")),
                CreateStory("north-1", "politics", ("yeniduzen", "tr")),
                CreateStory("south-1", "economy", ("politis", "el")),
                CreateStory("common-1", "politics", ("yeniduzen", "tr"), ("philenews", "el")),
                CreateStory("north-2", "society", ("kibrisgazetesi", "tr")),
                CreateStory("south-2", "tech", ("cyprusmail", "en")),
                CreateStory("common-2", "society", ("havadis", "tr"), ("sigmalive", "el")),
                CreateStory("world-2", "world", ("cyprusmail", "en")),
                CreateStory("north-3", "culture", ("bugunkibris", "tr")),
                CreateStory("south-3", "culture", ("alphanews", "el")),
                CreateStory("world-3", "world", ("yeniduzen", "tr"))
            };

            var selected = PodcastScriptBuilder.SelectPodcastStories(stories);

            Assert.AreEqual(8, selected.Count);
            CollectionAssert.AreEqual(
                new[] { "common-1", "common-2", "south-1", "south-2", "north-1", "north-2", "world-1", "world-2" },
                selected.Select(s => s.Id).ToList());
        }

        [TestMethod]
        public void SelectPodcastStories_SkipsEmptySegmentsGracefully()
        {
            // No Common and no North stories — only South and World
            var stories = new List<OverviewStory>
            {
                CreateStory("world-1", "world", ("philenews", "el")),
                CreateStory("south-1", "politics", ("politis", "el")),
                CreateStory("south-2", "economy", ("cyprusmail", "en")),
                CreateStory("world-2", "world", ("sigmalive", "el")),
                CreateStory("south-3", "society", ("alphanews", "el"))
            };

            var selected = PodcastScriptBuilder.SelectPodcastStories(stories);

            Assert.AreEqual(5, selected.Count);
            CollectionAssert.AreEqual(
                new[] { "south-1", "south-2", "south-3", "world-1", "world-2" },
                selected.Select(s => s.Id).ToList());
        }

        [TestMethod]
        public void BuildTurns_FollowsRegionalOrderWithTransitionsAndNoRepetitiveFillers()
        {
            var overview = new NewsOverview
            {
                Id = "latest",
                GeneratedAt = new DateTime(2026, 4, 15, 7, 0, 0, DateTimeKind.Utc),
                Stories = new List<OverviewStory>
                {
                    CreateStory("world-1", "world", ("philenews", "el")),
                    CreateStory("north-1", "politics", ("yeniduzen", "tr")),
                    CreateStory("south-1", "economy", ("politis", "el")),
                    CreateStory("common-1", "politics", ("yeniduzen", "tr"), ("philenews", "el")),
                    CreateStory("south-2", "society", ("cyprusmail", "en")),
                    CreateStory("north-2", "economy", ("kibrisgazetesi", "tr")),
                    CreateStory("world-2", "world", ("cyprusmail", "en"))
                }
            };

            var forbiddenFillerRegex = new Regex(
                @"(?<![\p{L}])(kesinlikle|absolutely|definitely|indeed|σίγουρα|απολύτως)(?![\p{L}])",
                RegexOptions.IgnoreCase);

            foreach (var edition in new[] { "morning", "midday", "evening" })
            {
                var turns = PodcastScriptBuilder.BuildTurns(overview, edition);

                // 2 opening + 2*7 story turns + 2 closing = 18 turns
                Assert.AreEqual(18, turns.Count);

                var storyIdsInOrder = turns
                    .Where(t => !string.IsNullOrEmpty(t.StoryId))
                    .Select(t => t.StoryId)
                    .Distinct()
                    .ToList();

                CollectionAssert.AreEqual(
                    new[] { "common-1", "south-1", "south-2", "north-1", "north-2", "world-1", "world-2" },
                    storyIdsInOrder);

                // Verify segment transition cues exist on first turn of each segment
                var commonLead = turns.First(t => t.StoryId == "common-1");
                var southLead = turns.First(t => t.StoryId == "south-1");
                var northLead = turns.First(t => t.StoryId == "north-1");
                var worldLead = turns.First(t => t.StoryId == "world-1");

                StringAssert.Contains(commonLead.TextEn.ToLowerInvariant(), "both the north and the south");
                StringAssert.Contains(southLead.TextEn.ToLowerInvariant(), "south of cyprus");
                StringAssert.Contains(northLead.TextEn.ToLowerInvariant(), "north of cyprus");
                StringAssert.Contains(worldLead.TextEn.ToLowerInvariant(), "world news");

                // Verify zero repetitive filler words in fallback templates across EN, TR, EL
                foreach (var turn in turns)
                {
                    Assert.IsFalse(forbiddenFillerRegex.IsMatch(turn.TextEn), $"Unexpected filler in EN turn {turn.Index}: {turn.TextEn}");
                    Assert.IsFalse(forbiddenFillerRegex.IsMatch(turn.TextTr), $"Unexpected filler in TR turn {turn.Index}: {turn.TextTr}");
                    Assert.IsFalse(forbiddenFillerRegex.IsMatch(turn.TextEl), $"Unexpected filler in EL turn {turn.Index}: {turn.TextEl}");
                }

                Assert.IsFalse(PodcastScriptBuilder.HasMixedOrUntranslatedTurns(turns));
            }
        }

        [TestMethod]
        public void HasExcessiveRepetitiveFillers_DetectsOveruseAcrossLanguages()
        {
            var spammyTr = new List<PodcastDialogueTurn>
            {
                new PodcastDialogueTurn { TextTr = "Kesinlikle çok önemli bir haber.", TextEn = "An important update today.", TextEl = "Σημαντική είδηση σήμερα." },
                new PodcastDialogueTurn { TextTr = "Kesinlikle katılıyorum.", TextEn = "I agree with that point.", TextEl = "Συμφωνώ με αυτό." },
                new PodcastDialogueTurn { TextTr = "Kesinlikle takip edeceğiz.", TextEn = "We will follow this closely.", TextEl = "Θα το παρακολουθήσουμε στενά." }
            };

            var spammyEn = new List<PodcastDialogueTurn>
            {
                new PodcastDialogueTurn { TextTr = "Önemli bir konu.", TextEn = "Absolutely, this matters.", TextEl = "Σημαντικό θέμα." },
                new PodcastDialogueTurn { TextTr = "Devam edelim.", TextEn = "Absolutely, let's look closer.", TextEl = "Ας δούμε περισσότερα." },
                new PodcastDialogueTurn { TextTr = "Takipteyiz.", TextEn = "Absolutely worth watching.", TextEl = "Αξίζει προσοχής." }
            };

            var spammyEl = new List<PodcastDialogueTurn>
            {
                new PodcastDialogueTurn { TextTr = "Önemli bir konu.", TextEn = "This matters a lot.", TextEl = "Σίγουρα είναι σημαντικό." },
                new PodcastDialogueTurn { TextTr = "Devam edelim.", TextEn = "Let's look closer.", TextEl = "Σίγουρα θα υπάρξουν εξελίξεις." },
                new PodcastDialogueTurn { TextTr = "Takipteyiz.", TextEn = "Worth watching.", TextEl = "Σίγουρα αξίζει προσοχής." }
            };

            var natural = new List<PodcastDialogueTurn>
            {
                new PodcastDialogueTurn { TextTr = "Kesinlikle dikkat çekici bir gelişme.", TextEn = "Definitely a notable shift.", TextEl = "Σίγουρα μια αξιοσημείωτη εξέλιξη." },
                new PodcastDialogueTurn { TextTr = "İşin arka planı da önemli.", TextEn = "The background context matters too.", TextEl = "Το παρασκήνιο έχει επίσης σημασία." },
                new PodcastDialogueTurn { TextTr = "Önümüzdeki günlerde netleşecek.", TextEn = "We will see how it unfolds.", TextEl = "Θα δούμε πώς θα εξελιχθεί." }
            };

            Assert.IsTrue(PodcastScriptBuilder.HasExcessiveRepetitiveFillers(spammyTr));
            Assert.IsTrue(PodcastScriptBuilder.HasExcessiveRepetitiveFillers(spammyEn));
            Assert.IsTrue(PodcastScriptBuilder.HasExcessiveRepetitiveFillers(spammyEl));
            Assert.IsFalse(PodcastScriptBuilder.HasExcessiveRepetitiveFillers(natural));
        }

        [TestMethod]
        public void BuildPodcastPromptGuidelines_EnforcesRegionalOrderAndFillerAvoidance()
        {
            var guidelines = OverviewAnalyzer.BuildPodcastPromptGuidelines("morning");

            // Verify 4-segment order appears in exact sequence
            int idxCommon = guidelines.IndexOf("(1) Common news", StringComparison.OrdinalIgnoreCase);
            int idxSouth = guidelines.IndexOf("(2) News from the south", StringComparison.OrdinalIgnoreCase);
            int idxNorth = guidelines.IndexOf("(3) News from the north", StringComparison.OrdinalIgnoreCase);
            int idxWorld = guidelines.IndexOf("(4) World news", StringComparison.OrdinalIgnoreCase);

            Assert.IsTrue(idxCommon >= 0, "Prompt must specify segment (1) Common news");
            Assert.IsTrue(idxSouth > idxCommon, "Prompt must place segment (2) South after (1) Common");
            Assert.IsTrue(idxNorth > idxSouth, "Prompt must place segment (3) North after (2) South");
            Assert.IsTrue(idxWorld > idxNorth, "Prompt must place segment (4) World after (3) North");
            StringAssert.Contains(guidelines.ToLowerInvariant(), "skipping any segment gracefully");

            // Verify explicit filler-word avoidance in TR, EN, and EL
            StringAssert.Contains(guidelines.ToLowerInvariant(), "kesinlikle");
            StringAssert.Contains(guidelines.ToLowerInvariant(), "absolutely");
            StringAssert.Contains(guidelines.ToLowerInvariant(), "definitely");
            StringAssert.Contains(guidelines.ToLowerInvariant(), "indeed");
            StringAssert.Contains(guidelines, "σίγουρα");
            StringAssert.Contains(guidelines, "απολύτως");
        }

        private static Feed CreateColumnistFeed(string id, string language, int itemCount)
        {
            var now = DateTime.UtcNow;
            var items = new List<FeedItem>();
            for (int i = 0; i < itemCount; i++)
            {
                items.Add(new FeedItem
                {
                    Title = $"Cyprus opinion column {id}-{i}",
                    Summary = $"Detailed Cyprus commentary for {id} item {i}.",
                    PublishDate = now.AddHours(-i - 1),
                    IsColumnist = true,
                    Author = $"Author {id}-{i}"
                });
            }

            return new Feed
            {
                Id = id,
                Title = id,
                Language = language,
                Items = items
            };
        }

        [TestMethod]
        public void BuildPromptForFeeds_ColumnistsOnly_BalancesCandidatesAndIncludesLanguageBalancePrompt()
        {
            var feeds = new List<Feed>
            {
                // 6 Turkish feeds x 10 items = 60 TR
                CreateColumnistFeed("tr-1", "tr", 10),
                CreateColumnistFeed("tr-2", "tr", 10),
                CreateColumnistFeed("tr-3", "tr", 10),
                CreateColumnistFeed("tr-4", "tr", 10),
                CreateColumnistFeed("tr-5", "tr", 10),
                CreateColumnistFeed("tr-6", "tr", 10),
                // 2 Greek feeds x 12 items = 24 EL
                CreateColumnistFeed("el-1", "el", 12),
                CreateColumnistFeed("el-2", "el", 12),
                // 2 English feeds x 12 items = 24 EN
                CreateColumnistFeed("en-1", "en", 12),
                CreateColumnistFeed("en-2", "en", 12)
            };

            var analyzer = new OverviewAnalyzer();
            var prompt = analyzer.BuildPromptForFeeds(feeds, columnistsOnly: true);

            // Verify explicit columnist language-balance instructions in Gemini prompt
            StringAssert.Contains(prompt, "LANGUAGE BALANCE FOR COLUMNISTS");
            StringAssert.Contains(prompt, "Turkish (tr), Greek (el), and English (en)");
            StringAssert.Contains(prompt, "4 to 5 columns from each language");

            // Parse the ARTICLES section and count candidates by language
            var articleLines = prompt
                .Split('\n')
                .Where(l => Regex.IsMatch(l, @"^\[\d+\]\s+\("))
                .ToList();

            Assert.AreEqual(60, articleLines.Count, "Columnist candidate pool should be capped at 60 balanced items");

            int trCount = articleLines.Count(l => l.Contains(" | tr | "));
            int elCount = articleLines.Count(l => l.Contains(" | el | "));
            int enCount = articleLines.Count(l => l.Contains(" | en | "));

            Assert.AreEqual(20, trCount, "Turkish candidates should get an equal 20-slot share");
            Assert.AreEqual(20, elCount, "Greek candidates should get an equal 20-slot share");
            Assert.AreEqual(20, enCount, "English candidates should get an equal 20-slot share");
        }

        [TestMethod]
        public void BuildPromptForFeeds_ColumnistsOnly_RedistributesSurplusWhenOneLanguageHasFewerItems()
        {
            var feeds = new List<Feed>
            {
                // 4 Turkish feeds x 12 items = 48 TR
                CreateColumnistFeed("tr-1", "tr", 12),
                CreateColumnistFeed("tr-2", "tr", 12),
                CreateColumnistFeed("tr-3", "tr", 12),
                CreateColumnistFeed("tr-4", "tr", 12),
                // 2 Greek feeds x 15 items = 30 EL
                CreateColumnistFeed("el-1", "el", 15),
                CreateColumnistFeed("el-2", "el", 15),
                // 1 English feed x 5 items = 5 EN (shortage)
                CreateColumnistFeed("en-1", "en", 5)
            };

            var analyzer = new OverviewAnalyzer();
            var prompt = analyzer.BuildPromptForFeeds(feeds, columnistsOnly: true);

            var articleLines = prompt
                .Split('\n')
                .Where(l => Regex.IsMatch(l, @"^\[\d+\]\s+\("))
                .ToList();

            Assert.AreEqual(60, articleLines.Count);

            int trCount = articleLines.Count(l => l.Contains(" | tr | "));
            int elCount = articleLines.Count(l => l.Contains(" | el | "));
            int enCount = articleLines.Count(l => l.Contains(" | en | "));

            Assert.AreEqual(5, enCount, "All 5 available English columns should be included");
            Assert.AreEqual(28, trCount, "Remaining 55 slots should split evenly between TR and EL");
            Assert.AreEqual(27, elCount, "Remaining 55 slots should split evenly between TR and EL");
        }

        [TestMethod]
        public void BalanceByLanguage_InterleavesRoundRobinAcrossTrElEn()
        {
            var items = new List<(string Id, string Lang)>
            {
                ("tr1", "tr"), ("tr2", "tr"), ("tr3", "tr"), ("tr4", "tr"),
                ("el1", "el"), ("el2", "el"),
                ("en1", "en"), ("en2", "en")
            };

            var balanced = OverviewAnalyzer.BalanceByLanguage(items, x => x.Lang, maxTotal: 6);

            CollectionAssert.AreEqual(
                new[] { "tr1", "el1", "en1", "tr2", "el2", "en2" },
                balanced.Select(x => x.Id).ToList());
        }

        [TestMethod]
        public async Task AnalyzeWithFallbackAsync_ProducesUpTo80NewsStoriesAnd30ColumnistStories()
        {
            var now = DateTime.UtcNow;
            var newsFeeds = new List<Feed>();
            int seq = 0;
            var langs = new[] { "tr", "el", "en" };

            // 18 feeds x 8 unique Cyprus news articles = 144 distinct articles (plus world) -> should produce 80 stories
            for (int f = 0; f < 18; f++)
            {
                var lang = langs[f % langs.Length];
                var items = new List<FeedItem>();
                for (int i = 0; i < 8; i++)
                {
                    seq++;
                    var uniqueTokenA = $"topic{seq}alpha";
                    var uniqueTokenB = $"event{seq}beta";
                    items.Add(new FeedItem
                    {
                        Title = $"Cyprus {uniqueTokenA} {uniqueTokenB}",
                        Summary = $"Detailed Cyprus coverage for {uniqueTokenA} and {uniqueTokenB}.",
                        PublishDate = now.AddMinutes(-seq),
                        IsColumnist = false
                    });
                }
                newsFeeds.Add(new Feed
                {
                    Id = $"news-feed-{f}",
                    Title = $"News Feed {f}",
                    Language = lang,
                    Items = items
                });
            }

            // 6 columnist feeds x 8 unique columns = 48 distinct columns -> should produce 30 columnist stories
            var columnistFeeds = new List<Feed>();
            for (int f = 0; f < 6; f++)
            {
                var lang = langs[f % langs.Length];
                var items = new List<FeedItem>();
                for (int i = 0; i < 8; i++)
                {
                    seq++;
                    var uniqueTokenA = $"column{seq}gamma";
                    var uniqueTokenB = $"essay{seq}delta";
                    items.Add(new FeedItem
                    {
                        Title = $"Cyprus {uniqueTokenA} {uniqueTokenB}",
                        Summary = $"Commentary on {uniqueTokenA} and {uniqueTokenB} in Cyprus.",
                        PublishDate = now.AddMinutes(-seq),
                        IsColumnist = true,
                        Author = $"Columnist {seq}"
                    });
                }
                columnistFeeds.Add(new Feed
                {
                    Id = $"col-feed-{f}",
                    Title = $"Columnist Feed {f}",
                    Language = lang,
                    Items = items
                });
            }

            GeminiTranslationService.ClearMemoryCacheForTests();
            GeminiTranslationService.TestBatchTranslator = (title, summary, detail, src, tgt) =>
            {
                string prefix = tgt == "el" ? "Κύπρος " : string.Empty;
                return Task.FromResult(new GeminiBatchTranslationOutput
                {
                    DetectedSourceLanguage = src ?? "en",
                    Title = title != null ? $"{prefix}{title}" : null,
                    Summary = summary != null ? $"{prefix}{summary}" : null,
                    Detail = detail != null ? $"{prefix}{detail}" : null
                });
            };

            try
            {
                var analyzer = new OverviewAnalyzer();

                var newsOverview = await analyzer.AnalyzeWithFallbackAsync(newsFeeds, columnistsOnly: false);
                Assert.AreEqual(OverviewAnalyzer.MaxNewsStories, newsOverview.Stories.Count, "News overview should produce up to 80 stories when enough articles exist");

                var newsPrompt = analyzer.BuildPromptForFeeds(newsFeeds, columnistsOnly: false);
                var newsPromptLines = newsPrompt.Split('\n').Count(l => Regex.IsMatch(l, @"^\[\d+\]\s+\("));
                Assert.IsTrue(newsPromptLines <= 140, $"Gemini news prompt should stay bounded at <= 140 candidates (got {newsPromptLines})");

                var columnistOverview = await analyzer.AnalyzeWithFallbackAsync(columnistFeeds, columnistsOnly: true);
                Assert.AreEqual(OverviewAnalyzer.MaxColumnistStories, columnistOverview.Stories.Count, "Columnists overview should produce up to 30 stories when enough columns exist");
            }
            finally
            {
                GeminiTranslationService.TestBatchTranslator = null;
                GeminiTranslationService.ClearMemoryCacheForTests();
            }
        }
    }
}
