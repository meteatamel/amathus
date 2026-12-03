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
using System.Globalization;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Logging;
using Newtonsoft.Json.Linq;

namespace Amathus.Common.Weather
{
    public class OpenMeteoWeatherService : IWeatherService
    {
        public sealed record CyprusCitySpec(
            string Id,
            string NameEn,
            string NameTr,
            string NameEl,
            string Region,
            double Latitude,
            double Longitude,
            bool IsCoastal);

        public static readonly IReadOnlyList<CyprusCitySpec> CyprusCities = new List<CyprusCitySpec>
        {
            new("nicosia", "Nicosia", "Lefkoşa", "Λευκωσία", "inland", 35.1856, 33.3823, false),
            new("limassol", "Limassol", "Limasol", "Λεμεσός", "coast", 34.6786, 33.0413, true),
            new("larnaca", "Larnaca", "Larnaka", "Λάρνακα", "coast", 34.9003, 33.6232, true),
            new("paphos", "Paphos", "Baf", "Πάφος", "coast", 34.7754, 32.4245, true),
            new("kyrenia", "Kyrenia", "Girne", "Κερύνεια", "coast", 35.3364, 33.3192, true),
            new("famagusta", "Famagusta", "Gazimağusa", "Αμμόχωστος", "coast", 35.1249, 33.9413, true),
            new("troodos", "Troodos", "Trodos", "Τρόοδος", "mountain", 34.9220, 32.8801, false)
        };

        private static readonly HttpClient DefaultHttp = new HttpClient
        {
            Timeout = TimeSpan.FromSeconds(15)
        };

        private readonly HttpClient _http;
        private readonly ILogger<OpenMeteoWeatherService> _logger;
        private readonly TimeSpan _cacheTtl;
        private readonly SemaphoreSlim _fetchLock = new(1, 1);

        private WeatherSnapshot _cachedSnapshot;
        private DateTime _cachedAtUtc = DateTime.MinValue;

        public OpenMeteoWeatherService(
            ILogger<OpenMeteoWeatherService> logger = null,
            HttpClient httpClient = null,
            TimeSpan? cacheTtl = null)
        {
            _logger = logger;
            _http = httpClient ?? DefaultHttp;
            _cacheTtl = cacheTtl ?? TimeSpan.FromMinutes(30);
        }

        public async Task<WeatherSnapshot> GetCyprusWeatherAsync(
            bool forceRefresh = false,
            CancellationToken cancellationToken = default)
        {
            if (!forceRefresh && _cachedSnapshot != null && (DateTime.UtcNow - _cachedAtUtc) < _cacheTtl)
            {
                return _cachedSnapshot.Copy();
            }

            await _fetchLock.WaitAsync(cancellationToken);
            try
            {
                if (!forceRefresh && _cachedSnapshot != null && (DateTime.UtcNow - _cachedAtUtc) < _cacheTtl)
                {
                    return _cachedSnapshot.Copy();
                }

                var snapshot = await FetchFreshSnapshotAsync(cancellationToken);
                if (snapshot != null && snapshot.Cities.Count > 0)
                {
                    _cachedSnapshot = snapshot;
                    _cachedAtUtc = DateTime.UtcNow;
                    return snapshot.Copy();
                }
            }
            catch (Exception ex)
            {
                _logger?.LogWarning(ex, "Failed to fetch fresh Cyprus weather from Open-Meteo.");
            }
            finally
            {
                _fetchLock.Release();
            }

            return _cachedSnapshot?.Copy();
        }

        private async Task<WeatherSnapshot> FetchFreshSnapshotAsync(CancellationToken cancellationToken)
        {
            var lats = string.Join(",", CyprusCities.Select(c => c.Latitude.ToString("0.####", CultureInfo.InvariantCulture)));
            var lons = string.Join(",", CyprusCities.Select(c => c.Longitude.ToString("0.####", CultureInfo.InvariantCulture)));

            var forecastUrl =
                $"https://api.open-meteo.com/v1/forecast?latitude={lats}&longitude={lons}" +
                "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m" +
                "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max" +
                "&timezone=Europe%2FNicosia&forecast_days=5";

            var aqUrl =
                $"https://air-quality-api.open-meteo.com/v1/air-quality?latitude={lats}&longitude={lons}" +
                "&current=dust,european_aqi&timezone=Europe%2FNicosia";

            var coastalCities = CyprusCities.Where(c => c.IsCoastal).ToList();
            var coastalLats = string.Join(",", coastalCities.Select(c => c.Latitude.ToString("0.####", CultureInfo.InvariantCulture)));
            var coastalLons = string.Join(",", coastalCities.Select(c => c.Longitude.ToString("0.####", CultureInfo.InvariantCulture)));
            var marineUrl =
                $"https://marine-api.open-meteo.com/v1/marine?latitude={coastalLats}&longitude={coastalLons}" +
                "&current=sea_surface_temperature&timezone=Europe%2FNicosia";

            var forecastTask = FetchJsonArrayAsync(forecastUrl, required: true, cancellationToken);
            var aqTask = FetchJsonArrayAsync(aqUrl, required: false, cancellationToken);
            var marineTask = FetchJsonArrayAsync(marineUrl, required: false, cancellationToken);

            await Task.WhenAll(forecastTask, aqTask, marineTask);

            var forecastItems = forecastTask.Result;
            if (forecastItems == null || forecastItems.Count == 0)
            {
                return null;
            }

            var aqItems = aqTask.Result;
            var marineItems = marineTask.Result;

            var marineByCityId = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
            if (marineItems != null)
            {
                for (int i = 0; i < Math.Min(coastalCities.Count, marineItems.Count); i++)
                {
                    var seaTemp = ReadNullableDouble(marineItems[i]?["current"]?["sea_surface_temperature"]);
                    if (seaTemp.HasValue)
                    {
                        marineByCityId[coastalCities[i].Id] = Math.Round(seaTemp.Value, 1);
                    }
                }
            }

            var snapshot = new WeatherSnapshot
            {
                FetchedAt = DateTime.UtcNow,
                Cities = new List<CityWeather>(),
                Advisories = new List<WeatherAdvisory>()
            };

            for (int i = 0; i < Math.Min(CyprusCities.Count, forecastItems.Count); i++)
            {
                var spec = CyprusCities[i];
                var item = forecastItems[i];
                var current = item?["current"];
                var daily = item?["daily"];

                int weatherCode = ReadInt(current?["weather_code"]);
                var (condEn, condTr, condEl) = DescribeWmoCode(weatherCode);

                var dailyDays = ParseDailyForecast(daily);
                var today = dailyDays.Count > 0 ? dailyDays[0] : null;
                var tomorrow = dailyDays.Count > 1 ? dailyDays[1] : null;

                double? dust = null;
                int? aqi = null;
                if (aqItems != null && i < aqItems.Count)
                {
                    var aqCurrent = aqItems[i]?["current"];
                    dust = ReadNullableDouble(aqCurrent?["dust"]);
                    var aqiVal = ReadNullableDouble(aqCurrent?["european_aqi"]);
                    if (aqiVal.HasValue)
                    {
                        aqi = (int)Math.Round(aqiVal.Value);
                    }
                }

                var city = new CityWeather
                {
                    Id = spec.Id,
                    NameEn = spec.NameEn,
                    NameTr = spec.NameTr,
                    NameEl = spec.NameEl,
                    Region = spec.Region,
                    Latitude = spec.Latitude,
                    Longitude = spec.Longitude,
                    CurrentTempC = Math.Round(ReadDouble(current?["temperature_2m"]), 1),
                    FeelsLikeC = Math.Round(ReadDouble(current?["apparent_temperature"]), 1),
                    WeatherCode = weatherCode,
                    IsDay = ReadInt(current?["is_day"], 1) == 1,
                    ConditionEn = condEn,
                    ConditionTr = condTr,
                    ConditionEl = condEl,
                    WindSpeedKmh = Math.Round(ReadDouble(current?["wind_speed_10m"]), 1),
                    HumidityPercent = ReadInt(current?["relative_humidity_2m"]),
                    UvIndex = today != null ? Math.Round(today.UvIndexMax, 1) : 0,
                    TodayMaxC = today?.MaxTempC ?? Math.Round(ReadDouble(current?["temperature_2m"]), 1),
                    TodayMinC = today?.MinTempC ?? Math.Round(ReadDouble(current?["temperature_2m"]), 1),
                    TodayPrecipProb = today?.PrecipProbPercent ?? 0,
                    TomorrowMaxC = tomorrow?.MaxTempC,
                    TomorrowMinC = tomorrow?.MinTempC,
                    TomorrowWeatherCode = tomorrow?.WeatherCode,
                    TomorrowConditionEn = tomorrow?.ConditionEn,
                    TomorrowConditionTr = tomorrow?.ConditionTr,
                    TomorrowConditionEl = tomorrow?.ConditionEl,
                    DustUgM3 = dust.HasValue ? Math.Round(dust.Value, 1) : null,
                    EuropeanAqi = aqi,
                    SeaTempC = marineByCityId.TryGetValue(spec.Id, out var sea) ? sea : null,
                    Daily = dailyDays
                };

                snapshot.Cities.Add(city);
            }

            snapshot.Advisories = BuildAdvisories(snapshot.Cities);
            return snapshot;
        }

        private async Task<JArray> FetchJsonArrayAsync(string url, bool required, CancellationToken cancellationToken)
        {
            try
            {
                using var response = await _http.GetAsync(url, cancellationToken);
                if (!response.IsSuccessStatusCode)
                {
                    if (required)
                    {
                        _logger?.LogWarning("Open-Meteo returned HTTP {StatusCode} for {Url}", (int)response.StatusCode, url);
                    }
                    return null;
                }

                var json = await response.Content.ReadAsStringAsync(cancellationToken);
                var token = JToken.Parse(json);
                if (token is JArray arr)
                {
                    return arr;
                }
                if (token is JObject obj)
                {
                    return new JArray { obj };
                }
                return null;
            }
            catch (Exception ex)
            {
                if (required)
                {
                    throw;
                }
                _logger?.LogDebug(ex, "Optional Open-Meteo request failed for {Url}", url);
                return null;
            }
        }

        private static List<DailyForecastDay> ParseDailyForecast(JToken daily)
        {
            var result = new List<DailyForecastDay>();
            if (daily == null)
            {
                return result;
            }

            var times = daily["time"] as JArray;
            if (times == null || times.Count == 0)
            {
                return result;
            }

            var codes = daily["weather_code"] as JArray;
            var maxes = daily["temperature_2m_max"] as JArray;
            var mins = daily["temperature_2m_min"] as JArray;
            var precips = daily["precipitation_probability_max"] as JArray;
            var uvs = daily["uv_index_max"] as JArray;

            for (int i = 0; i < times.Count; i++)
            {
                int code = codes != null && i < codes.Count ? ReadInt(codes[i]) : 0;
                var (en, tr, el) = DescribeWmoCode(code);
                result.Add(new DailyForecastDay
                {
                    Date = times[i]?.ToString() ?? string.Empty,
                    WeatherCode = code,
                    ConditionEn = en,
                    ConditionTr = tr,
                    ConditionEl = el,
                    MaxTempC = maxes != null && i < maxes.Count ? Math.Round(ReadDouble(maxes[i]), 1) : 0,
                    MinTempC = mins != null && i < mins.Count ? Math.Round(ReadDouble(mins[i]), 1) : 0,
                    PrecipProbPercent = precips != null && i < precips.Count ? ReadInt(precips[i]) : 0,
                    UvIndexMax = uvs != null && i < uvs.Count ? Math.Round(ReadDouble(uvs[i]), 1) : 0
                });
            }

            return result;
        }

        public static List<WeatherAdvisory> BuildAdvisories(List<CityWeather> cities)
        {
            var advisories = new List<WeatherAdvisory>();
            if (cities == null || cities.Count == 0)
            {
                return advisories;
            }

            var maxTemp = cities.Max(c => c.TodayMaxC);
            if (maxTemp >= 37)
            {
                var rounded = (int)Math.Round(maxTemp);
                advisories.Add(new WeatherAdvisory
                {
                    Type = "heat",
                    Severity = maxTemp >= 40 ? "high" : "moderate",
                    TitleEn = $"Heat advisory: highs up to {rounded}°C inland",
                    TitleTr = $"Sıcaklık uyarısı: iç kesimlerde {rounded}°C'ye kadar",
                    TitleEl = $"Προειδοποίηση ζέστης: έως {rounded}°C στο εσωτερικό"
                });
            }

            var maxDust = cities.Where(c => c.DustUgM3.HasValue).Select(c => c.DustUgM3.Value).DefaultIfEmpty(0).Max();
            var maxAqi = cities.Where(c => c.EuropeanAqi.HasValue).Select(c => c.EuropeanAqi.Value).DefaultIfEmpty(0).Max();
            if (maxDust >= 50 || maxAqi >= 80)
            {
                advisories.Add(new WeatherAdvisory
                {
                    Type = "dust",
                    Severity = (maxDust >= 100 || maxAqi >= 100) ? "high" : "moderate",
                    TitleEn = "Elevated dust in the atmosphere across Cyprus",
                    TitleTr = "Kıbrıs genelinde atmosferde toz taşınımı etkili",
                    TitleEl = "Αυξημένη σκόνη στην ατμόσφαιρα στην Κύπρο"
                });
            }

            if (cities.Any(c => c.WeatherCode >= 95))
            {
                advisories.Add(new WeatherAdvisory
                {
                    Type = "storm",
                    Severity = "high",
                    TitleEn = "Thunderstorms possible in parts of the island",
                    TitleTr = "Ada genelinde yer yer gök gürültülü sağanak bekleniyor",
                    TitleEl = "Πιθανές καταιγίδες σε περιοχές του νησιού"
                });
            }

            var maxWind = cities.Max(c => c.WindSpeedKmh);
            if (maxWind >= 45)
            {
                advisories.Add(new WeatherAdvisory
                {
                    Type = "wind",
                    Severity = maxWind >= 60 ? "high" : "moderate",
                    TitleEn = $"Strong winds up to {(int)Math.Round(maxWind)} km/h",
                    TitleTr = $"Saatte {(int)Math.Round(maxWind)} km'ye varan kuvvetli rüzgar",
                    TitleEl = $"Ισχυροί άνεμοι έως {(int)Math.Round(maxWind)} χλμ/ώρα"
                });
            }

            var troodos = cities.FirstOrDefault(c => string.Equals(c.Id, "troodos", StringComparison.OrdinalIgnoreCase));
            if (troodos != null && ((troodos.WeatherCode >= 71 && troodos.WeatherCode <= 77) || troodos.WeatherCode == 85 || troodos.WeatherCode == 86))
            {
                advisories.Add(new WeatherAdvisory
                {
                    Type = "snow",
                    Severity = "info",
                    TitleEn = "Snowfall reported in the Troodos mountains",
                    TitleTr = "Trodos dağlarında kar yağışı görülüyor",
                    TitleEl = "Χιονόπτωση στα ορεινά του Τροόδους"
                });
            }

            var maxUv = cities.Max(c => c.UvIndex);
            if (maxUv >= 8 && advisories.Count < 2)
            {
                advisories.Add(new WeatherAdvisory
                {
                    Type = "uv",
                    Severity = maxUv >= 10 ? "high" : "moderate",
                    TitleEn = $"Very high UV index ({maxUv:0.0})",
                    TitleTr = $"Çok yüksek UV indeksi ({maxUv:0.0})",
                    TitleEl = $"Πολύ υψηλός δείκτης UV ({maxUv:0.0})"
                });
            }

            return advisories;
        }

        public static (string En, string Tr, string El) DescribeWmoCode(int code)
        {
            return code switch
            {
                0 => ("Clear sky", "Açık", "Αίθριος"),
                1 => ("Mainly clear", "Az bulutlu", "Κυρίως αίθριος"),
                2 => ("Partly cloudy", "Parçalı bulutlu", "Μερικώς νεφελώδης"),
                3 => ("Overcast", "Çok bulutlu", "Νεφελώδης"),
                45 or 48 => ("Foggy", "Sisli", "Ομίχλη"),
                51 or 53 or 55 => ("Light drizzle", "Hafif çiseleme", "Ψιλόβροχο"),
                56 or 57 => ("Freezing drizzle", "Dondurucu çiseleme", "Παγωμένο ψιλόβροχο"),
                61 => ("Light rain", "Hafif yağmur", "Ελαφρά βροχή"),
                63 => ("Moderate rain", "Yağmurlu", "Βροχή"),
                65 => ("Heavy rain", "Kuvvetli yağmur", "Ισχυρή βροχή"),
                66 or 67 => ("Freezing rain", "Dondurucu yağmur", "Παγωμένη βροχή"),
                71 or 73 or 75 or 77 => ("Snow", "Kar yağışlı", "Χιόνι"),
                80 or 81 => ("Rain showers", "Sağanak yağış", "Μπόρες"),
                82 => ("Heavy showers", "Kuvvetli sağanak", "Ισχυρές μπόρες"),
                85 or 86 => ("Snow showers", "Kar sağanağı", "Χιονομπόρες"),
                95 => ("Thunderstorm", "Gök gürültülü sağanak", "Καταιγίδα"),
                96 or 99 => ("Thunderstorm with hail", "Dolu ile fırtına", "Καταιγίδα με χαλάζι"),
                _ => ("Partly cloudy", "Parçalı bulutlu", "Μερικώς νεφελώδης")
            };
        }

        private static double ReadDouble(JToken token, double fallback = 0)
        {
            if (token == null || token.Type == JTokenType.Null)
            {
                return fallback;
            }
            return double.TryParse(token.ToString(), NumberStyles.Any, CultureInfo.InvariantCulture, out var v) ? v : fallback;
        }

        private static double? ReadNullableDouble(JToken token)
        {
            if (token == null || token.Type == JTokenType.Null)
            {
                return null;
            }
            return double.TryParse(token.ToString(), NumberStyles.Any, CultureInfo.InvariantCulture, out var v) ? v : null;
        }

        private static int ReadInt(JToken token, int fallback = 0)
        {
            if (token == null || token.Type == JTokenType.Null)
            {
                return fallback;
            }
            if (int.TryParse(token.ToString(), NumberStyles.Any, CultureInfo.InvariantCulture, out var i))
            {
                return i;
            }
            if (double.TryParse(token.ToString(), NumberStyles.Any, CultureInfo.InvariantCulture, out var d))
            {
                return (int)Math.Round(d);
            }
            return fallback;
        }
    }
}
