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
using System.Security.Cryptography;
using System.Text;
using Google.Cloud.Firestore;

namespace Amathus.Common.Notifications
{
    [FirestoreData]
    public class NotificationSubscription
    {
        [FirestoreProperty]
        public string Token { get; set; }

        [FirestoreProperty]
        public string Language { get; set; } = "en";

        [FirestoreProperty]
        public List<string> Editions { get; set; } = new();

        /// <summary>
        /// IANA timezone ID (e.g., "Europe/London", "Europe/Nicosia", "America/New_York").
        /// </summary>
        [FirestoreProperty]
        public string TimeZone { get; set; }

        /// <summary>
        /// Fallback UTC offset in minutes (e.g., 0 for UTC, 120 for UTC+2, -300 for UTC-5)
        /// used when <see cref="TimeZone"/> is missing or unrecognized.
        /// </summary>
        [FirestoreProperty]
        public int? UtcOffsetMinutes { get; set; }

        [FirestoreProperty]
        public DateTime UpdatedAtUtc { get; set; } = DateTime.UtcNow;

        public static string ComputeDocumentId(string token)
        {
            var normalized = (token ?? string.Empty).Trim();
            var hash = SHA256.HashData(Encoding.UTF8.GetBytes(normalized));
            return Convert.ToHexString(hash).ToLowerInvariant();
        }
    }
}
