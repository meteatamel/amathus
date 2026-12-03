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
using Google.Cloud.Firestore;

namespace Amathus.Common.Weather
{
    [FirestoreData]
    public class WeatherSnapshot
    {
        [FirestoreProperty]
        public DateTime FetchedAt { get; set; }

        [FirestoreProperty]
        public List<CityWeather> Cities { get; set; } = new List<CityWeather>();

        [FirestoreProperty]
        public List<WeatherAdvisory> Advisories { get; set; } = new List<WeatherAdvisory>();

        public WeatherSnapshot Copy()
        {
            var copy = (WeatherSnapshot)MemberwiseClone();
            copy.Cities = Cities?.Select(c => c.Copy()).ToList() ?? new List<CityWeather>();
            copy.Advisories = Advisories?.Select(a => a.Copy()).ToList() ?? new List<WeatherAdvisory>();
            return copy;
        }
    }

    [FirestoreData]
    public class CityWeather
    {
        [FirestoreProperty]
        public string Id { get; set; }

        [FirestoreProperty]
        public string NameEn { get; set; }

        [FirestoreProperty]
        public string NameTr { get; set; }

        [FirestoreProperty]
        public string NameEl { get; set; }

        /// <summary>
        /// "inland", "coast", or "mountain"
        /// </summary>
        [FirestoreProperty]
        public string Region { get; set; }

        [FirestoreProperty]
        public double Latitude { get; set; }

        [FirestoreProperty]
        public double Longitude { get; set; }

        [FirestoreProperty]
        public double CurrentTempC { get; set; }

        [FirestoreProperty]
        public double FeelsLikeC { get; set; }

        [FirestoreProperty]
        public int WeatherCode { get; set; }

        [FirestoreProperty]
        public bool IsDay { get; set; } = true;

        [FirestoreProperty]
        public string ConditionEn { get; set; }

        [FirestoreProperty]
        public string ConditionTr { get; set; }

        [FirestoreProperty]
        public string ConditionEl { get; set; }

        [FirestoreProperty]
        public double WindSpeedKmh { get; set; }

        [FirestoreProperty]
        public int HumidityPercent { get; set; }

        [FirestoreProperty]
        public double UvIndex { get; set; }

        [FirestoreProperty]
        public double TodayMaxC { get; set; }

        [FirestoreProperty]
        public double TodayMinC { get; set; }

        [FirestoreProperty]
        public int TodayPrecipProb { get; set; }

        [FirestoreProperty]
        public double? TomorrowMaxC { get; set; }

        [FirestoreProperty]
        public double? TomorrowMinC { get; set; }

        [FirestoreProperty]
        public int? TomorrowWeatherCode { get; set; }

        [FirestoreProperty]
        public string TomorrowConditionEn { get; set; }

        [FirestoreProperty]
        public string TomorrowConditionTr { get; set; }

        [FirestoreProperty]
        public string TomorrowConditionEl { get; set; }

        [FirestoreProperty]
        public double? DustUgM3 { get; set; }

        [FirestoreProperty]
        public int? EuropeanAqi { get; set; }

        [FirestoreProperty]
        public double? SeaTempC { get; set; }

        [FirestoreProperty]
        public List<DailyForecastDay> Daily { get; set; } = new List<DailyForecastDay>();

        public CityWeather Copy()
        {
            var copy = (CityWeather)MemberwiseClone();
            copy.Daily = Daily?.Select(d => d.Copy()).ToList() ?? new List<DailyForecastDay>();
            return copy;
        }
    }

    [FirestoreData]
    public class DailyForecastDay
    {
        [FirestoreProperty]
        public string Date { get; set; }

        [FirestoreProperty]
        public int WeatherCode { get; set; }

        [FirestoreProperty]
        public string ConditionEn { get; set; }

        [FirestoreProperty]
        public string ConditionTr { get; set; }

        [FirestoreProperty]
        public string ConditionEl { get; set; }

        [FirestoreProperty]
        public double MaxTempC { get; set; }

        [FirestoreProperty]
        public double MinTempC { get; set; }

        [FirestoreProperty]
        public int PrecipProbPercent { get; set; }

        [FirestoreProperty]
        public double UvIndexMax { get; set; }

        public DailyForecastDay Copy() => (DailyForecastDay)MemberwiseClone();
    }

    [FirestoreData]
    public class WeatherAdvisory
    {
        /// <summary>
        /// "heat", "dust", "storm", "wind", "uv", "snow"
        /// </summary>
        [FirestoreProperty]
        public string Type { get; set; }

        /// <summary>
        /// "info", "moderate", "high"
        /// </summary>
        [FirestoreProperty]
        public string Severity { get; set; }

        [FirestoreProperty]
        public string TitleEn { get; set; }

        [FirestoreProperty]
        public string TitleTr { get; set; }

        [FirestoreProperty]
        public string TitleEl { get; set; }

        public WeatherAdvisory Copy() => (WeatherAdvisory)MemberwiseClone();
    }
}
