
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
using System;
using System.Globalization;
using System.IO;
using System.Xml;

namespace Amathus.Common.Reader
{
    /// <summary>
    /// XmlTextReader implementation that is more tolerant for different date formats.
    /// </summary>
    public class DateTolerantXmlTextReader : XmlTextReader
    {
        // Custom format for Hakikat source
        const string CustomUtcDateTimeFormat = "Tddd, dd MMM yyyy HH:mm:ss zzzz"; // TFri, 09 Oct 2020 15:39:58 +0300

        private static readonly (string Greek, string English)[] GreekMonths =
        {
            ("Ιαν", "Jan"), ("Φεβ", "Feb"), ("Μαρ", "Mar"), ("Μάρ", "Mar"),
            ("Απρ", "Apr"), ("Μαϊ", "May"), ("Μάι", "May"), ("Μαι", "May"),
            ("Ιουν", "Jun"), ("Ιούν", "Jun"), ("Ιουλ", "Jul"), ("Ιούλ", "Jul"),
            ("Αυγ", "Aug"), ("Αύγ", "Aug"), ("Σεπ", "Sep"), ("Οκτ", "Oct"),
            ("Νοε", "Nov"), ("Νοέ", "Nov"), ("Δεκ", "Dec")
        };

        private static readonly TimeZoneInfo CyprusTimeZone = ResolveCyprusTimeZone();

        private bool _readingDate;

        private static TimeZoneInfo ResolveCyprusTimeZone()
        {
            foreach (var id in new[] { "Europe/Nicosia", "GTB Standard Time" })
            {
                try
                {
                    return TimeZoneInfo.FindSystemTimeZoneById(id);
                }
                catch (TimeZoneNotFoundException) { }
                catch (InvalidTimeZoneException) { }
            }

            return TimeZoneInfo.CreateCustomTimeZone("Cyprus", TimeSpan.FromHours(2), "Cyprus", "Cyprus");
        }

        public DateTolerantXmlTextReader(Stream input) : base(input)
        {
            // No-op.
        }

        public DateTolerantXmlTextReader(string inputUri) : base(inputUri)
        {
            // No-op.
        }

        public override void ReadStartElement()
        {
            _readingDate = string.Equals(base.NamespaceURI, string.Empty, StringComparison.InvariantCultureIgnoreCase) &&
                (string.Equals(base.LocalName, "lastBuildDate", StringComparison.InvariantCultureIgnoreCase)
                || string.Equals(base.LocalName, "pubDate", StringComparison.InvariantCultureIgnoreCase));
            base.ReadStartElement();
        }

        public override void ReadEndElement()
        {
            if (_readingDate)
            {
                _readingDate = false;
            }
            base.ReadEndElement();
        }

        public override string ReadString()
        {
            if (!_readingDate)
            {
                return base.ReadString();
            }

            var dateString = NormalizeDateString(base.ReadString(), out var isGreekDate);

            DateTime utcDt;
            if (isGreekDate && TryParseGreekCyprusLocalDate(dateString, out utcDt))
            {
                return utcDt.ToString("R", CultureInfo.InvariantCulture);
            }

            if (!DateTime.TryParse(dateString, CultureInfo.InvariantCulture, DateTimeStyles.AllowWhiteSpaces, out DateTime dt) &&
                !DateTime.TryParse(dateString, out dt) &&
                !DateTime.TryParseExact(dateString, CustomUtcDateTimeFormat, CultureInfo.InvariantCulture, DateTimeStyles.None, out dt))
            {
                dt = DateTime.UtcNow;
            }

            return dt.ToUniversalTime().ToString("R", CultureInfo.InvariantCulture);
        }

        private static bool TryParseGreekCyprusLocalDate(string normalizedDate, out DateTime utcDt)
        {
            utcDt = default;
            if (string.IsNullOrWhiteSpace(normalizedDate))
            {
                return false;
            }

            var trimmed = normalizedDate.Trim();
            // Greek feeds like ToThemaOnline emit Cyprus local wall-clock time either without an offset
            // or tagged with a bogus +0000 / GMT / UTC suffix. Strip zero-offset suffixes and interpret
            // in Europe/Nicosia; if a non-zero offset (e.g. +0200/+0300) is present, let standard parsing handle it.
            var hasExplicitNonZeroOffset =
                System.Text.RegularExpressions.Regex.IsMatch(trimmed, @"[+-](?!00:?00)\d{2}:?\d{2}$");
            if (hasExplicitNonZeroOffset)
            {
                return false;
            }

            var withoutZeroOffset = System.Text.RegularExpressions.Regex.Replace(
                trimmed,
                @"\s*(?:[+-]00:?00|GMT|UTC|Z)\s*$",
                string.Empty,
                System.Text.RegularExpressions.RegexOptions.IgnoreCase).Trim();

            if (DateTime.TryParse(withoutZeroOffset, CultureInfo.InvariantCulture, DateTimeStyles.AllowWhiteSpaces, out var localWallClock))
            {
                var unspecified = DateTime.SpecifyKind(localWallClock, DateTimeKind.Unspecified);
                utcDt = TimeZoneInfo.ConvertTimeToUtc(unspecified, CyprusTimeZone);
                return true;
            }

            return false;
        }

        private static string NormalizeDateString(string dateString, out bool isGreekDate)
        {
            isGreekDate = false;
            if (string.IsNullOrWhiteSpace(dateString))
            {
                return dateString;
            }

            foreach (var (greek, english) in GreekMonths)
            {
                if (dateString.IndexOf(greek, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    isGreekDate = true;
                    dateString = dateString.Replace(greek, english, StringComparison.OrdinalIgnoreCase);
                }
            }

            return dateString;
        }
    }
}