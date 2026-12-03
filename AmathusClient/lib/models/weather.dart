class WeatherSnapshot {
  final DateTime fetchedAt;
  final List<CityWeather> cities;
  final List<WeatherAdvisory> advisories;

  const WeatherSnapshot({
    required this.fetchedAt,
    required this.cities,
    required this.advisories,
  });

  CityWeather? cityById(String? id) {
    if (cities.isEmpty) return null;
    if (id != null && id.isNotEmpty) {
      final norm = id.trim().toLowerCase();
      for (final city in cities) {
        if (city.id.toLowerCase() == norm) {
          return city;
        }
      }
    }
    return cities.first;
  }

  factory WeatherSnapshot.fromJson(Map<String, dynamic> json) {
    final rawFetchedAt = (json['FetchedAt'] ?? json['fetchedAt'])?.toString();
    final rawCities = (json['Cities'] ?? json['cities']) as List<dynamic>? ??
        const <dynamic>[];
    final rawAdvisories =
        (json['Advisories'] ?? json['advisories']) as List<dynamic>? ??
            const <dynamic>[];

    return WeatherSnapshot(
      fetchedAt: DateTime.tryParse(rawFetchedAt ?? '') ?? DateTime.now().toUtc(),
      cities: rawCities
          .whereType<Map<String, dynamic>>()
          .map(CityWeather.fromJson)
          .toList(),
      advisories: rawAdvisories
          .whereType<Map<String, dynamic>>()
          .map(WeatherAdvisory.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'FetchedAt': fetchedAt.toUtc().toIso8601String(),
        'Cities': cities.map((c) => c.toJson()).toList(),
        'Advisories': advisories.map((a) => a.toJson()).toList(),
      };
}

class CityWeather {
  final String id;
  final String nameEn;
  final String nameTr;
  final String nameEl;
  final String region;
  final double latitude;
  final double longitude;
  final double currentTempC;
  final double feelsLikeC;
  final int weatherCode;
  final bool isDay;
  final String conditionEn;
  final String conditionTr;
  final String conditionEl;
  final double windSpeedKmh;
  final int humidityPercent;
  final double uvIndex;
  final double todayMaxC;
  final double todayMinC;
  final int todayPrecipProb;
  final double? tomorrowMaxC;
  final double? tomorrowMinC;
  final int? tomorrowWeatherCode;
  final String? tomorrowConditionEn;
  final String? tomorrowConditionTr;
  final String? tomorrowConditionEl;
  final double? dustUgM3;
  final int? europeanAqi;
  final double? seaTempC;
  final List<DailyForecastDay> daily;

  const CityWeather({
    required this.id,
    required this.nameEn,
    required this.nameTr,
    required this.nameEl,
    required this.region,
    required this.latitude,
    required this.longitude,
    required this.currentTempC,
    required this.feelsLikeC,
    required this.weatherCode,
    required this.isDay,
    required this.conditionEn,
    required this.conditionTr,
    required this.conditionEl,
    required this.windSpeedKmh,
    required this.humidityPercent,
    required this.uvIndex,
    required this.todayMaxC,
    required this.todayMinC,
    required this.todayPrecipProb,
    this.tomorrowMaxC,
    this.tomorrowMinC,
    this.tomorrowWeatherCode,
    this.tomorrowConditionEn,
    this.tomorrowConditionTr,
    this.tomorrowConditionEl,
    this.dustUgM3,
    this.europeanAqi,
    this.seaTempC,
    this.daily = const <DailyForecastDay>[],
  });

  String localizedName(String lang) {
    switch (lang) {
      case 'tr':
        return nameTr.isNotEmpty ? nameTr : nameEn;
      case 'el':
        return nameEl.isNotEmpty ? nameEl : nameEn;
      default:
        return nameEn;
    }
  }

  String localizedCondition(String lang) {
    switch (lang) {
      case 'tr':
        return conditionTr.isNotEmpty ? conditionTr : conditionEn;
      case 'el':
        return conditionEl.isNotEmpty ? conditionEl : conditionEn;
      default:
        return conditionEn;
    }
  }

  factory CityWeather.fromJson(Map<String, dynamic> json) {
    final rawDaily = (json['Daily'] ?? json['daily']) as List<dynamic>? ??
        const <dynamic>[];
    return CityWeather(
      id: (json['Id'] ?? json['id'] ?? '').toString(),
      nameEn: (json['NameEn'] ?? json['nameEn'] ?? '').toString(),
      nameTr: (json['NameTr'] ?? json['nameTr'] ?? '').toString(),
      nameEl: (json['NameEl'] ?? json['nameEl'] ?? '').toString(),
      region: (json['Region'] ?? json['region'] ?? 'inland').toString(),
      latitude: _toDouble(json['Latitude'] ?? json['latitude']),
      longitude: _toDouble(json['Longitude'] ?? json['longitude']),
      currentTempC: _toDouble(json['CurrentTempC'] ?? json['currentTempC']),
      feelsLikeC: _toDouble(json['FeelsLikeC'] ?? json['feelsLikeC']),
      weatherCode: _toInt(json['WeatherCode'] ?? json['weatherCode']),
      isDay: (json['IsDay'] ?? json['isDay']) as bool? ?? true,
      conditionEn: (json['ConditionEn'] ?? json['conditionEn'] ?? '').toString(),
      conditionTr: (json['ConditionTr'] ?? json['conditionTr'] ?? '').toString(),
      conditionEl: (json['ConditionEl'] ?? json['conditionEl'] ?? '').toString(),
      windSpeedKmh: _toDouble(json['WindSpeedKmh'] ?? json['windSpeedKmh']),
      humidityPercent: _toInt(json['HumidityPercent'] ?? json['humidityPercent']),
      uvIndex: _toDouble(json['UvIndex'] ?? json['uvIndex']),
      todayMaxC: _toDouble(json['TodayMaxC'] ?? json['todayMaxC']),
      todayMinC: _toDouble(json['TodayMinC'] ?? json['todayMinC']),
      todayPrecipProb: _toInt(json['TodayPrecipProb'] ?? json['todayPrecipProb']),
      tomorrowMaxC: _toNullableDouble(json['TomorrowMaxC'] ?? json['tomorrowMaxC']),
      tomorrowMinC: _toNullableDouble(json['TomorrowMinC'] ?? json['tomorrowMinC']),
      tomorrowWeatherCode:
          _toNullableInt(json['TomorrowWeatherCode'] ?? json['tomorrowWeatherCode']),
      tomorrowConditionEn:
          (json['TomorrowConditionEn'] ?? json['tomorrowConditionEn'])?.toString(),
      tomorrowConditionTr:
          (json['TomorrowConditionTr'] ?? json['tomorrowConditionTr'])?.toString(),
      tomorrowConditionEl:
          (json['TomorrowConditionEl'] ?? json['tomorrowConditionEl'])?.toString(),
      dustUgM3: _toNullableDouble(json['DustUgM3'] ?? json['dustUgM3']),
      europeanAqi: _toNullableInt(json['EuropeanAqi'] ?? json['europeanAqi']),
      seaTempC: _toNullableDouble(json['SeaTempC'] ?? json['seaTempC']),
      daily: rawDaily
          .whereType<Map<String, dynamic>>()
          .map(DailyForecastDay.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'Id': id,
        'NameEn': nameEn,
        'NameTr': nameTr,
        'NameEl': nameEl,
        'Region': region,
        'Latitude': latitude,
        'Longitude': longitude,
        'CurrentTempC': currentTempC,
        'FeelsLikeC': feelsLikeC,
        'WeatherCode': weatherCode,
        'IsDay': isDay,
        'ConditionEn': conditionEn,
        'ConditionTr': conditionTr,
        'ConditionEl': conditionEl,
        'WindSpeedKmh': windSpeedKmh,
        'HumidityPercent': humidityPercent,
        'UvIndex': uvIndex,
        'TodayMaxC': todayMaxC,
        'TodayMinC': todayMinC,
        'TodayPrecipProb': todayPrecipProb,
        if (tomorrowMaxC != null) 'TomorrowMaxC': tomorrowMaxC,
        if (tomorrowMinC != null) 'TomorrowMinC': tomorrowMinC,
        if (tomorrowWeatherCode != null)
          'TomorrowWeatherCode': tomorrowWeatherCode,
        if (tomorrowConditionEn != null)
          'TomorrowConditionEn': tomorrowConditionEn,
        if (tomorrowConditionTr != null)
          'TomorrowConditionTr': tomorrowConditionTr,
        if (tomorrowConditionEl != null)
          'TomorrowConditionEl': tomorrowConditionEl,
        if (dustUgM3 != null) 'DustUgM3': dustUgM3,
        if (europeanAqi != null) 'EuropeanAqi': europeanAqi,
        if (seaTempC != null) 'SeaTempC': seaTempC,
        'Daily': daily.map((d) => d.toJson()).toList(),
      };
}

class DailyForecastDay {
  final String date;
  final int weatherCode;
  final String conditionEn;
  final String conditionTr;
  final String conditionEl;
  final double maxTempC;
  final double minTempC;
  final int precipProbPercent;
  final double uvIndexMax;

  const DailyForecastDay({
    required this.date,
    required this.weatherCode,
    required this.conditionEn,
    required this.conditionTr,
    required this.conditionEl,
    required this.maxTempC,
    required this.minTempC,
    required this.precipProbPercent,
    required this.uvIndexMax,
  });

  String localizedCondition(String lang) {
    switch (lang) {
      case 'tr':
        return conditionTr.isNotEmpty ? conditionTr : conditionEn;
      case 'el':
        return conditionEl.isNotEmpty ? conditionEl : conditionEn;
      default:
        return conditionEn;
    }
  }

  factory DailyForecastDay.fromJson(Map<String, dynamic> json) {
    return DailyForecastDay(
      date: (json['Date'] ?? json['date'] ?? '').toString(),
      weatherCode: _toInt(json['WeatherCode'] ?? json['weatherCode']),
      conditionEn: (json['ConditionEn'] ?? json['conditionEn'] ?? '').toString(),
      conditionTr: (json['ConditionTr'] ?? json['conditionTr'] ?? '').toString(),
      conditionEl: (json['ConditionEl'] ?? json['conditionEl'] ?? '').toString(),
      maxTempC: _toDouble(json['MaxTempC'] ?? json['maxTempC']),
      minTempC: _toDouble(json['MinTempC'] ?? json['minTempC']),
      precipProbPercent:
          _toInt(json['PrecipProbPercent'] ?? json['precipProbPercent']),
      uvIndexMax: _toDouble(json['UvIndexMax'] ?? json['uvIndexMax']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'Date': date,
        'WeatherCode': weatherCode,
        'ConditionEn': conditionEn,
        'ConditionTr': conditionTr,
        'ConditionEl': conditionEl,
        'MaxTempC': maxTempC,
        'MinTempC': minTempC,
        'PrecipProbPercent': precipProbPercent,
        'UvIndexMax': uvIndexMax,
      };
}

class WeatherAdvisory {
  final String type;
  final String severity;
  final String titleEn;
  final String titleTr;
  final String titleEl;

  const WeatherAdvisory({
    required this.type,
    required this.severity,
    required this.titleEn,
    required this.titleTr,
    required this.titleEl,
  });

  String localizedTitle(String lang) {
    switch (lang) {
      case 'tr':
        return titleTr.isNotEmpty ? titleTr : titleEn;
      case 'el':
        return titleEl.isNotEmpty ? titleEl : titleEn;
      default:
        return titleEn;
    }
  }

  factory WeatherAdvisory.fromJson(Map<String, dynamic> json) {
    return WeatherAdvisory(
      type: (json['Type'] ?? json['type'] ?? 'info').toString(),
      severity: (json['Severity'] ?? json['severity'] ?? 'info').toString(),
      titleEn: (json['TitleEn'] ?? json['titleEn'] ?? '').toString(),
      titleTr: (json['TitleTr'] ?? json['titleTr'] ?? '').toString(),
      titleEl: (json['TitleEl'] ?? json['titleEl'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'Type': type,
        'Severity': severity,
        'TitleEn': titleEn,
        'TitleTr': titleTr,
        'TitleEl': titleEl,
      };
}

double _toDouble(dynamic value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

double? _toNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _toNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}
