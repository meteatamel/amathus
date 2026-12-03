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

namespace Amathus.Common.Sources
{
    public class Source
    {
        public const string AlphaNews = "alphanews";
        public const string Ant1Live = "ant1live";
        public const string Bagimsiz = "bagimsiz";
        public const string BugunKibris = "bugunkibris";
        public const string CyprusMail = "cyprusmail";
        public const string CyprusTimes = "cyprustimes";
        public const string CyprusToday = "cyprustoday";
        public const string Dialogos = "dialogos";
        public const string Diyalog = "diyalog";
        public const string FamagustaNews = "famagustanews";
        public const string FinancialMirror = "financialmirror";
        public const string GazeddaKibris = "gazeddakibris";
        public const string Giynik = "giynik";
        public const string GundemKibris = "gundemkibris";
        public const string GunesKibris = "guneskibris";
        public const string HalkinSesi = "halkinsesi";
        public const string Havadis = "havadis";
        public const string InCyprus = "incyprus";
        public const string KibrisGazetesi = "kibrisgazetesi";
        public const string KibrisGencTv = "kibrisgenctv";
        public const string KibrisManset = "kibrismanset";
        public const string KibrisTime = "kibristime";
        public const string Lemesos = "lemesos";
        public const string LimassolToday = "limassoltoday";
        public const string Nomisma = "nomisma";
        public const string OmegaLive = "omegalive";
        public const string PafosPress = "pafospress";
        public const string Philenews = "philenews";
        public const string Politis = "politis";
        public const string PolitisEn = "politisen";
        public const string Sigmalive = "sigmalive";
        public const string ToThemaOnline = "tothemaonline";
        public const string TVine = "tvine";
        public const string Vatan = "vatan";
        public const string YeniCag = "yenicag";
        public const string YeniDuzen = "yeniduzen";

        public string Id { get; set; }

        public string Title { get; set; }

        public string Language { get; set; }

        public int Weight { get; set; } = 1;

        public Uri LogoUrl { get; set; }

        public Uri Url { get; set; }

        public Uri ColumnistUrl { get; set; }

        public Uri ColumnistAuthorsUrl { get; set; }

        public Uri TechUrl { get; set; }

        public Uri SecondaryTechUrl { get; set; }
    }
}
