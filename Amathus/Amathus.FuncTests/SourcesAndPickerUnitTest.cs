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
using System.IO;
using System.Linq;
using System.ServiceModel.Syndication;
using System.Text;
using Amathus.Common.Converter;
using Amathus.Common.Feeds;
using Amathus.Common.Picker;
using Amathus.Common.Reader;
using Amathus.Common.Sources;
using Amathus.FuncTests;
using Microsoft.VisualStudio.TestTools.UnitTesting;

namespace Amathus.FunctionalTests
{
    [TestClass]
    public class SourcesAndPickerUnitTest
    {
        private static Feed CreateFeed(string id, int weight, int itemCount)
        {
            var items = new List<FeedItem>();
            for (int i = 0; i < itemCount; i++)
            {
                items.Add(new FeedItem
                {
                    Title = $"{id} item {i}",
                    Summary = $"Summary {i}",
                    PublishDate = DateTime.UtcNow.AddMinutes(-i),
                    Url = new Uri($"https://example.com/{id}/{i}")
                });
            }
            return new Feed
            {
                Id = id,
                Title = id,
                Language = "el",
                Weight = weight,
                Items = items
            };
        }

        [TestMethod]
        public void LimitedFeedItemPicker_AllocatesProportionallyByWeight()
        {
            var feeds = new List<Feed>
            {
                CreateFeed("major", weight: 4, itemCount: 20),
                CreateFeed("mid", weight: 2, itemCount: 20),
                CreateFeed("small", weight: 1, itemCount: 20)
            };

            var picked = new LimitedFeedItemPicker(feeds).Pick(21);

            Assert.AreEqual(12, picked.First(f => f.Id == "major").Items.Count);
            Assert.AreEqual(6, picked.First(f => f.Id == "mid").Items.Count);
            Assert.AreEqual(3, picked.First(f => f.Id == "small").Items.Count);
        }

        [TestMethod]
        public void LimitedFeedItemPicker_RedistributesSurplusFromShortFeeds()
        {
            var feeds = new List<Feed>
            {
                CreateFeed("major", weight: 4, itemCount: 20),
                CreateFeed("short", weight: 2, itemCount: 2)
            };

            var picked = new LimitedFeedItemPicker(feeds).Pick(12);

            Assert.AreEqual(10, picked.First(f => f.Id == "major").Items.Count);
            Assert.AreEqual(2, picked.First(f => f.Id == "short").Items.Count);
        }

        [TestMethod]
        public void LimitedFeedItemPicker_TreatsZeroWeightAsOne()
        {
            var feeds = new List<Feed>
            {
                CreateFeed("a", weight: 0, itemCount: 10),
                CreateFeed("b", weight: 0, itemCount: 10)
            };

            var picked = new LimitedFeedItemPicker(feeds).Pick(10);

            Assert.AreEqual(5, picked.First(f => f.Id == "a").Items.Count);
            Assert.AreEqual(5, picked.First(f => f.Id == "b").Items.Count);
        }

        [TestMethod]
        public void ParseWordPressJsonFeed_ExtractsAuthorAndFeaturedMedia()
        {
            const string json = @"[
              {
                ""date_gmt"": ""2026-12-03T11:00:00"",
                ""link"": ""https://www.philenews.com/apopsis/arthra-apo-f/article/1/test/"",
                ""title"": { ""rendered"": ""Test Opinion Title"" },
                ""excerpt"": { ""rendered"": ""<p>Opinion summary</p>"" },
                ""content"": { ""rendered"": ""<p>Full opinion body</p>"" },
                ""_embedded"": {
                  ""author"": [ { ""name"": ""Άριστος Μιχαηλίδης"" } ],
                  ""wp:featuredmedia"": [ { ""source_url"": ""https://www.philenews.com/wp-content/uploads/2026/12/img.jpg"" } ]
                }
              }
            ]";

            var feed = FeedReader.ParseWordPressJsonFeed(json, new Uri("https://www.philenews.com/wp-json/wp/v2/posts"));
            var item = feed.Items.Single();
            item.Categories.Add(new SyndicationCategory("amathus:columnist"));

            var converted = new HtmlImageFooterRemoverFeedItemConverter().Convert(item);

            Assert.IsTrue(converted.IsColumnist);
            Assert.AreEqual("Άριστος Μιχαηλίδης", converted.Author);
            Assert.AreEqual("https://www.philenews.com/wp-content/uploads/2026/12/img.jpg", converted.ImageUrl?.AbsoluteUri);
            Assert.AreEqual("Test Opinion Title", converted.Title);
            Assert.AreEqual(new DateTime(2026, 12, 3, 11, 0, 0, DateTimeKind.Utc), converted.PublishDate);
        }

        [TestMethod]
        public void DefaultFeedItemConverter_DetectsGreekColumnistCategoriesAndFiltersNewsroom()
        {
            var item = new SyndicationItem
            {
                Title = new TextSyndicationContent("Άρθρο γνώμης"),
                Summary = new TextSyndicationContent("Σύνοψη"),
                PublishDate = DateTimeOffset.UtcNow
            };
            item.Links.Add(SyndicationLink.CreateAlternateLink(new Uri("https://example.com/opinion/1")));
            item.Categories.Add(new SyndicationCategory("Απόψεις"));
            item.Authors.Add(new SyndicationPerson { Name = "Newsroom" });

            var converted = new DefaultFeedItemConverter().Convert(item);

            Assert.IsTrue(converted.IsColumnist);
            Assert.IsNull(converted.Author);
        }

        [TestMethod]
        public void DateTolerantXmlTextReader_ParsesGreekDatesAsCyprusTime()
        {
            const string rss = @"<?xml version=""1.0"" encoding=""utf-8""?>
                <rss version=""2.0""><channel><title>Test</title>
                <item><title>BogusZeroOffset</title><link>https://example.com/1</link>
                <pubDate>03 Δεκ 2026 14:14:00 +0000</pubDate></item>
                <item><title>NoOffset</title><link>https://example.com/2</link>
                <pubDate>03 Δεκ 2026 14:14:00</pubDate></item>
                <item><title>ExplicitOffset</title><link>https://example.com/3</link>
                <pubDate>03 Δεκ 2026 14:14:00 +0200</pubDate></item>
                <item><title>EnglishUtc</title><link>https://example.com/4</link>
                <pubDate>Thu, 03 Dec 2026 14:14:00 +0000</pubDate></item>
                </channel></rss>";

            using var ms = new MemoryStream(Encoding.UTF8.GetBytes(rss));
            using var reader = new DateTolerantXmlTextReader(ms);
            var feed = SyndicationFeed.Load(reader);
            var items = feed.Items.ToList();

            // December in Europe/Nicosia is EET (UTC+2), so 14:14 Cyprus local time == 12:14 UTC
            var expectedCyprusUtc = new DateTime(2026, 12, 3, 12, 14, 0, DateTimeKind.Utc);
            Assert.AreEqual(expectedCyprusUtc, items[0].PublishDate.UtcDateTime);
            Assert.AreEqual(expectedCyprusUtc, items[1].PublishDate.UtcDateTime);
            Assert.AreEqual(expectedCyprusUtc, items[2].PublishDate.UtcDateTime);

            // Standard English UTC date remains unchanged
            Assert.AreEqual(new DateTime(2026, 12, 3, 14, 14, 0, DateTimeKind.Utc), items[3].PublishDate.UtcDateTime);
        }

        [TestMethod]
        public void SourcesConfig_IsValidAndConsistent()
        {
            var sources = TestHelper.GetSources();
            Assert.IsTrue(sources.Count >= 30);

            var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var s in sources)
            {
                Assert.IsTrue(ids.Add(s.Id), $"Duplicate source ID: {s.Id}");
                Assert.IsFalse(string.IsNullOrWhiteSpace(s.Title), $"Missing title for {s.Id}");
                Assert.IsFalse(string.IsNullOrWhiteSpace(s.Language), $"Missing language for {s.Id}");
                Assert.IsTrue(s.Weight >= 1, $"Invalid weight for {s.Id}");
                Assert.IsNotNull(s.Url, $"Missing Url for {s.Id}");
                Assert.IsNotNull(s.LogoUrl, $"Missing LogoUrl for {s.Id}");
            }

            var gunes = sources.Single(s => s.Id == Source.GunesKibris);
            Assert.IsTrue(gunes.LogoUrl.AbsoluteUri.EndsWith("/55.png", StringComparison.OrdinalIgnoreCase));

            var greekColCount = sources.Count(s => s.Language == "el" && s.ColumnistUrl != null);
            Assert.IsTrue(greekColCount >= 5, $"Expected at least 5 Greek columnist sources, got {greekColCount}");
        }
    }
}
