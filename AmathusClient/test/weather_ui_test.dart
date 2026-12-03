import 'package:amathus/models/weather.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/cyprus_weather_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

WeatherSnapshot _sampleWeather() {
  return WeatherSnapshot.fromJson({
    'FetchedAt': '2026-12-03T10:00:00Z',
    'Cities': [
      {
        'Id': 'nicosia',
        'NameEn': 'Nicosia',
        'NameTr': 'Lefkoşa',
        'NameEl': 'Λευκωσία',
        'Region': 'inland',
        'Latitude': 35.1856,
        'Longitude': 33.3823,
        'CurrentTempC': 25.0,
        'FeelsLikeC': 24.5,
        'WeatherCode': 0,
        'IsDay': true,
        'ConditionEn': 'Clear sky',
        'ConditionTr': 'Açık',
        'ConditionEl': 'Αίθριος',
        'WindSpeedKmh': 12.0,
        'HumidityPercent': 45,
        'UvIndex': 7.0,
        'TodayMaxC': 27.0,
        'TodayMinC': 14.0,
        'TodayPrecipProb': 5,
        'EuropeanAqi': 20,
        'Daily': [
          {
            'Date': '2026-12-03',
            'WeatherCode': 0,
            'ConditionEn': 'Clear sky',
            'ConditionTr': 'Açık',
            'ConditionEl': 'Αίθριος',
            'MaxTempC': 27.0,
            'MinTempC': 14.0,
            'PrecipProbPercent': 5,
            'UvIndexMax': 7.0,
          },
          {
            'Date': '2026-12-04',
            'WeatherCode': 2,
            'ConditionEn': 'Partly cloudy',
            'ConditionTr': 'Parçalı bulutlu',
            'ConditionEl': 'Μερικώς νεφελώδης',
            'MaxTempC': 25.0,
            'MinTempC': 13.0,
            'PrecipProbPercent': 20,
            'UvIndexMax': 6.0,
          },
        ],
      },
      {
        'Id': 'kyrenia',
        'NameEn': 'Kyrenia',
        'NameTr': 'Girne',
        'NameEl': 'Κερύνεια',
        'Region': 'coast',
        'Latitude': 35.3364,
        'Longitude': 33.3192,
        'CurrentTempC': 22.0,
        'FeelsLikeC': 22.0,
        'WeatherCode': 1,
        'IsDay': true,
        'ConditionEn': 'Mainly clear',
        'ConditionTr': 'Az bulutlu',
        'ConditionEl': 'Κυρίως αίθριος',
        'WindSpeedKmh': 15.0,
        'HumidityPercent': 58,
        'UvIndex': 6.5,
        'TodayMaxC': 23.0,
        'TodayMinC': 15.0,
        'TodayPrecipProb': 10,
        'SeaTempC': 21.5,
        'EuropeanAqi': 18,
        'Daily': [],
      },
    ],
    'Advisories': [
      {
        'Type': 'dust',
        'Severity': 'moderate',
        'TitleEn': 'Elevated dust in the atmosphere across Cyprus',
        'TitleTr': 'Kıbrıs genelinde atmosferde toz taşınımı etkili',
        'TitleEl': 'Αυξημένη σκόνη στην ατμόσφαιρα στην Κύπρο',
      },
    ],
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Constants.languageNotifier.value = 'en';
    Constants.selectedWeatherCityNotifier.value = 'nicosia';
  });

  testWidgets(
      'CyprusWeatherCard renders cities, switches language/city, and opens details sheet',
      (WidgetTester tester) async {
    final weather = _sampleWeather();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CyprusWeatherCard(weather: weather),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nicosia'), findsWidgets);
    expect(find.text('25°'), findsWidgets);
    expect(find.text('Clear sky'), findsOneWidget);
    expect(
      find.text('Elevated dust in the atmosphere across Cyprus'),
      findsOneWidget,
    );

    // Switch city via bottom pill
    await tester.tap(find.text('Kyrenia'));
    await tester.pumpAndSettle();
    expect(Constants.selectedWeatherCityNotifier.value, 'kyrenia');
    expect(find.text('Mainly clear'), findsOneWidget);
    expect(find.text('Sea 22°'), findsOneWidget);

    // Switch to Turkish
    Constants.languageNotifier.value = 'tr';
    await tester.pumpAndSettle();
    expect(find.text('Girne'), findsWidgets);
    expect(find.text('Lefkoşa'), findsWidgets);

    // Switch to Greek
    Constants.languageNotifier.value = 'el';
    await tester.pumpAndSettle();
    expect(find.text('Κερύνεια'), findsWidgets);
    expect(find.text('Λευκωσία'), findsWidgets);

    // Tap to open weather bottom sheet
    await tester.tap(find.text(Constants.WEATHER_MORE_DETAILS));
    await tester.pumpAndSettle();
    expect(find.text(Constants.CYPRUS_WEATHER), findsOneWidget);
    expect(find.text(Constants.WEATHER_ISLAND_COMPARISON), findsNothing);
  });
}
