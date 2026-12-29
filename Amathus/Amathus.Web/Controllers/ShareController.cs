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
using System.Net;
using System.Text;
using System.Threading.Tasks;
using Amathus.Common.FeedStore;
using Amathus.Common.Overview;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;

namespace Amathus.Web.Controllers
{
    [Route("share")]
    [ApiController]
    public class ShareController : ControllerBase
    {
        private const string DefaultClientUrl = "https://atamel.dev/apps/cyprus-bicommunal-news/";
        private const string AppName = "Cyprus Bicommunal News";
        private const string DefaultDescription = "Cyprus Bicommunal News | Kıbrıs Haber | Ειδήσεις Κύπρου";

        private readonly IFeedStore _feedStore;
        private readonly string _clientUrl;

        public ShareController(IFeedStore feedStore, IConfiguration configuration)
        {
            _feedStore = feedStore;
            var configured = configuration?["Amathus:ClientUrl"];
            _clientUrl = string.IsNullOrWhiteSpace(configured) ? DefaultClientUrl : configured.Trim();
        }

        [HttpGet]
        [Produces("text/html")]
        public async Task<IActionResult> Get(
            [FromQuery] string story = null,
            [FromQuery] string columnist = null,
            [FromQuery] string lang = null)
        {
            var isColumnist = string.Equals(columnist, "1", StringComparison.OrdinalIgnoreCase)
                || string.Equals(columnist, "true", StringComparison.OrdinalIgnoreCase);
            var trimmedStoryId = (story ?? string.Empty).Trim();

            OverviewStory foundStory = null;
            if (!string.IsNullOrEmpty(trimmedStoryId))
            {
                foundStory = await _feedStore.ReadOverviewStoryAsync(trimmedStoryId);
                if (foundStory == null)
                {
                    var overviewIds = isColumnist
                        ? new[] { "latest_columnists", "latest" }
                        : new[] { "latest", "latest_columnists" };
                    foreach (var overviewId in overviewIds)
                    {
                        var overview = await _feedStore.ReadOverviewAsync(overviewId);
                        foundStory = overview?.Stories?.FirstOrDefault(s =>
                            string.Equals(s?.Id, trimmedStoryId, StringComparison.Ordinal));
                        if (foundStory != null)
                        {
                            break;
                        }
                    }
                }
            }

            var targetUrl = BuildTargetAppUrl(trimmedStoryId, isColumnist);
            var shareUrl = $"{Request.Scheme}://{Request.Host}{Request.Path}{Request.QueryString}";
            var title = foundStory != null ? PickTitle(foundStory, lang) : AppName;
            var description = foundStory != null ? PickDescription(foundStory, lang) : DefaultDescription;
            var imageUrl = foundStory?.ImageUrl?.AbsoluteUri ?? string.Empty;

            if (string.IsNullOrWhiteSpace(title))
            {
                title = AppName;
            }
            if (string.IsNullOrWhiteSpace(description))
            {
                description = DefaultDescription;
            }

            var html = BuildPreviewHtml(
                title: title,
                description: description,
                imageUrl: imageUrl,
                shareUrl: shareUrl,
                targetUrl: targetUrl);

            Response.Headers["Cache-Control"] = "public, max-age=300";
            return Content(html, "text/html; charset=utf-8", Encoding.UTF8);
        }

        private string BuildTargetAppUrl(string storyId, bool isColumnist)
        {
            var baseUri = _clientUrl;
            var queryParams = new List<string>();
            if (!string.IsNullOrEmpty(storyId))
            {
                queryParams.Add($"story={Uri.EscapeDataString(storyId)}");
            }
            if (isColumnist)
            {
                queryParams.Add("columnist=1");
            }
            if (queryParams.Count == 0)
            {
                return baseUri;
            }
            var separator = baseUri.Contains('?') ? "&" : "?";
            return $"{baseUri}{separator}{string.Join("&", queryParams)}";
        }

        private static string PickTitle(OverviewStory story, string lang)
        {
            return (lang ?? "en").Trim().ToLowerInvariant() switch
            {
                "tr" => FirstNonEmpty(story.TitleTr, story.TitleEn, story.TitleEl),
                "el" => FirstNonEmpty(story.TitleEl, story.TitleEn, story.TitleTr),
                _ => FirstNonEmpty(story.TitleEn, story.TitleTr, story.TitleEl),
            };
        }

        private static string PickDescription(OverviewStory story, string lang)
        {
            var text = (lang ?? "en").Trim().ToLowerInvariant() switch
            {
                "tr" => FirstNonEmpty(story.NarrativeTr, story.NarrativeEn, story.NarrativeEl),
                "el" => FirstNonEmpty(story.NarrativeEl, story.NarrativeEn, story.NarrativeTr),
                _ => FirstNonEmpty(story.NarrativeEn, story.NarrativeTr, story.NarrativeEl),
            };
            if (text.Length > 240)
            {
                return text.Substring(0, 237).TrimEnd() + "...";
            }
            return text;
        }

        private static string FirstNonEmpty(params string[] values)
        {
            foreach (var v in values)
            {
                if (!string.IsNullOrWhiteSpace(v))
                {
                    return v.Trim();
                }
            }
            return string.Empty;
        }

        private static string BuildPreviewHtml(
            string title,
            string description,
            string imageUrl,
            string shareUrl,
            string targetUrl)
        {
            var eTitle = WebUtility.HtmlEncode(title);
            var eDesc = WebUtility.HtmlEncode(description);
            var eShareUrl = WebUtility.HtmlEncode(shareUrl);
            var eTargetUrl = WebUtility.HtmlEncode(targetUrl);
            var eImage = WebUtility.HtmlEncode(imageUrl);
            var hasImage = !string.IsNullOrWhiteSpace(imageUrl);
            var cardType = hasImage ? "summary_large_image" : "summary";
            var jsTarget = targetUrl.Replace("\\", "\\\\").Replace("\"", "\\\"");

            var sb = new StringBuilder();
            sb.AppendLine("<!DOCTYPE html>");
            sb.AppendLine("<html lang=\"en\">");
            sb.AppendLine("<head>");
            sb.AppendLine("  <meta charset=\"utf-8\">");
            sb.AppendLine($"  <title>{eTitle}</title>");
            sb.AppendLine($"  <meta name=\"description\" content=\"{eDesc}\">");
            sb.AppendLine("  <meta property=\"og:type\" content=\"article\">");
            sb.AppendLine($"  <meta property=\"og:site_name\" content=\"{WebUtility.HtmlEncode(AppName)}\">");
            sb.AppendLine($"  <meta property=\"og:title\" content=\"{eTitle}\">");
            sb.AppendLine($"  <meta property=\"og:description\" content=\"{eDesc}\">");
            sb.AppendLine($"  <meta property=\"og:url\" content=\"{eShareUrl}\">");
            if (hasImage)
            {
                sb.AppendLine($"  <meta property=\"og:image\" content=\"{eImage}\">");
            }
            sb.AppendLine($"  <meta name=\"twitter:card\" content=\"{cardType}\">");
            sb.AppendLine($"  <meta name=\"twitter:title\" content=\"{eTitle}\">");
            sb.AppendLine($"  <meta name=\"twitter:description\" content=\"{eDesc}\">");
            if (hasImage)
            {
                sb.AppendLine($"  <meta name=\"twitter:image\" content=\"{eImage}\">");
            }
            sb.AppendLine($"  <meta http-equiv=\"refresh\" content=\"0;url={eTargetUrl}\">");
            sb.AppendLine($"  <script>window.location.replace(\"{jsTarget}\");</script>");
            sb.AppendLine("</head>");
            sb.AppendLine("<body>");
            sb.AppendLine($"  <p>Opening <a href=\"{eTargetUrl}\">{eTitle}</a>...</p>");
            sb.AppendLine("</body>");
            sb.AppendLine("</html>");
            return sb.ToString();
        }
    }
}
