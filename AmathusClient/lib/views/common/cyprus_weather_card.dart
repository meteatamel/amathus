import 'dart:ui';

import 'package:amathus/models/weather.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/material.dart';

class _WeatherChipScrollBehavior extends MaterialScrollBehavior {
  const _WeatherChipScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

IconData weatherCodeToIcon(int code, {bool isDay = true}) {
  if (code == 0) {
    return isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
  }
  if (code == 1 || code == 2) {
    return isDay ? Icons.wb_cloudy_rounded : Icons.nights_stay_rounded;
  }
  if (code == 3) return Icons.cloud_rounded;
  if (code == 45 || code == 48) return Icons.foggy;
  if (code >= 51 && code <= 67) return Icons.grain_rounded;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return Icons.ac_unit_rounded;
  }
  if (code >= 80 && code <= 82) return Icons.umbrella_rounded;
  if (code >= 95) return Icons.thunderstorm_rounded;
  return Icons.wb_cloudy_rounded;
}

Color weatherCodeToColor(int code, {bool isDay = true}) {
  if (code == 0 || code == 1) {
    return isDay ? const Color(0xFFF59E0B) : const Color(0xFF6366F1);
  }
  if (code == 2 || code == 3 || code == 45 || code == 48) {
    return const Color(0xFF64748B);
  }
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return const Color(0xFF0EA5E9);
  }
  if (code >= 95) {
    return const Color(0xFF7C3AED);
  }
  return const Color(0xFF2563EB);
}

String _formatTemp(double tempC) => '${tempC.round()}°';

String _localizedWeekday(String isoDate, int index, String lang) {
  if (index == 0) return Constants.WEATHER_TODAY;
  if (index == 1) return Constants.WEATHER_TOMORROW;
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return isoDate;
  const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const tr = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  const el = ['Δευ', 'Τρί', 'Τετ', 'Πέμ', 'Παρ', 'Σάβ', 'Κυρ'];
  final idx = (parsed.weekday - 1).clamp(0, 6);
  switch (lang) {
    case 'tr':
      return tr[idx];
    case 'el':
      return el[idx];
    default:
      return en[idx];
  }
}

class _CitySelectorStrip extends StatelessWidget {
  final List<CityWeather> cities;
  final String selectedCityId;
  final String lang;
  final ValueChanged<String> onSelect;
  final EdgeInsetsGeometry padding;

  const _CitySelectorStrip({
    required this.cities,
    required this.selectedCityId,
    required this.lang,
    required this.onSelect,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
  });

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const _WeatherChipScrollBehavior(),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: padding,
        child: Row(
          children: [
            for (var i = 0; i < cities.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _buildChip(cities[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChip(CityWeather city) {
    final isSelected = city.id == selectedCityId;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => onSelect(city.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0F2942)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0F2942)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              weatherCodeToIcon(city.weatherCode, isDay: city.isDay),
              size: 14,
              color: isSelected
                  ? const Color(0xFFFBBF24)
                  : weatherCodeToColor(city.weatherCode, isDay: city.isDay),
            ),
            const SizedBox(width: 5),
            Text(
              city.localizedName(lang),
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              _formatTemp(city.currentTempC),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isSelected
                    ? const Color(0xFFFBBF24)
                    : const Color(0xFF0F2942),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CyprusWeatherCard extends StatelessWidget {
  final WeatherSnapshot? weather;
  final bool isLoading;
  final VoidCallback? onRefresh;

  const CyprusWeatherCard({
    super.key,
    required this.weather,
    this.isLoading = false,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (weather == null || weather!.cities.isEmpty) {
      if (!isLoading) return const SizedBox.shrink();
      return _buildLoadingSkeleton();
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        Constants.languageNotifier,
        Constants.selectedWeatherCityNotifier,
      ]),
      builder: (context, _) {
        final lang = Constants.currentLanguage;
        final snapshot = weather!;
        final selectedCity =
            snapshot.cityById(Constants.selectedWeatherCityNotifier.value) ??
                snapshot.cities.first;
        final iconColor = weatherCodeToColor(
          selectedCity.weatherCode,
          isDay: selectedCity.isDay,
        );

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F2942).withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                onTap: () => showCyprusWeatherSheet(context, snapshot),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          weatherCodeToIcon(
                            selectedCity.weatherCode,
                            isDay: selectedCity.isDay,
                          ),
                          color: iconColor,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    selectedCity.localizedName(lang),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F2942),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _formatTemp(selectedCity.currentTempC),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0F2942),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_formatTemp(selectedCity.todayMaxC)} / ${_formatTemp(selectedCity.todayMinC)}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 10,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  selectedCity.localizedCondition(lang),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                if (selectedCity.seaTempC != null)
                                  Text(
                                    '${Constants.WEATHER_SEA_TEMP} ${_formatTemp(selectedCity.seaTempC!)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0284C7),
                                    ),
                                  ),
                                if (selectedCity.uvIndex >= 6)
                                  Text(
                                    '${Constants.WEATHER_UV} ${selectedCity.uvIndex.round()}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFD97706),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Constants.WEATHER_MORE_DETAILS,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F2942),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: Color(0xFF0F2942),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (snapshot.advisories.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: _AdvisoryBadge(
                    advisory: snapshot.advisories.first,
                    lang: lang,
                  ),
                ),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              _CitySelectorStrip(
                cities: snapshot.cities,
                selectedCityId: selectedCity.id,
                lang: lang,
                onSelect: Constants.setSelectedWeatherCity,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoadingSkeleton() {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 140,
                  height: 12,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 90,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdvisoryBadge extends StatelessWidget {
  final WeatherAdvisory advisory;
  final String lang;

  const _AdvisoryBadge({
    required this.advisory,
    required this.lang,
  });

  @override
  Widget build(BuildContext context) {
    final isHigh = advisory.severity == 'high';
    final bg = isHigh ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);
    final border = isHigh ? const Color(0xFFFECACA) : const Color(0xFFFDE68A);
    final fg = isHigh ? const Color(0xFFB91C1C) : const Color(0xFFB45309);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(
            advisory.type == 'snow'
                ? Icons.ac_unit_rounded
                : Icons.warning_amber_rounded,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              advisory.localizedTitle(lang),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showCyprusWeatherSheet(
  BuildContext context,
  WeatherSnapshot snapshot,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _CyprusWeatherSheet(snapshot: snapshot),
  );
}

class _CyprusWeatherSheet extends StatefulWidget {
  final WeatherSnapshot snapshot;

  const _CyprusWeatherSheet({required this.snapshot});

  @override
  State<_CyprusWeatherSheet> createState() => _CyprusWeatherSheetState();
}

class _CyprusWeatherSheetState extends State<_CyprusWeatherSheet> {
  late String _selectedCityId;

  @override
  void initState() {
    super.initState();
    _selectedCityId = Constants.selectedWeatherCityNotifier.value;
  }

  void _selectCity(String cityId) {
    setState(() => _selectedCityId = cityId);
    Constants.setSelectedWeatherCity(cityId);
  }

  @override
  Widget build(BuildContext context) {
    final lang = Constants.currentLanguage;
    final city = widget.snapshot.cityById(_selectedCityId) ??
        widget.snapshot.cities.first;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wb_sunny_rounded,
                        color: Color(0xFFF59E0B),
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          Constants.CYPRUS_WEATHER,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2942),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                        color: const Color(0xFF64748B),
                      ),
                    ],
                  ),
                ),
                _CitySelectorStrip(
                  cities: widget.snapshot.cities,
                  selectedCityId: city.id,
                  lang: lang,
                  onSelect: _selectCity,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      if (widget.snapshot.advisories.isNotEmpty) ...[
                        for (final adv in widget.snapshot.advisories) ...[
                          _AdvisoryBadge(advisory: adv, lang: lang),
                          const SizedBox(height: 8),
                        ],
                      ],
                      _buildHeroCard(city, lang),
                      const SizedBox(height: 16),
                      if (city.daily.isNotEmpty) ...[
                        Text(
                          Constants.WEATHER_FORECAST_5DAY,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2942),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildForecastCard(city.daily, lang),
                        const SizedBox(height: 14),
                      ],
                      Center(
                        child: Text(
                          Constants.WEATHER_SOURCE_ATTRIBUTION,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(CityWeather city, String lang) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F2942), Color(0xFF1E3A5F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          city.localizedName(lang),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            Constants.weatherRegionLabel(city.region),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      city.localizedCondition(lang),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Icon(
                    weatherCodeToIcon(city.weatherCode, isDay: city.isDay),
                    size: 36,
                    color: const Color(0xFFFBBF24),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _formatTemp(city.currentTempC),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${Constants.WEATHER_FEELS_LIKE} ${_formatTemp(city.feelsLikeC)}  •  H ${_formatTemp(city.todayMaxC)} / L ${_formatTemp(city.todayMinC)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroMetricPill(
                icon: Icons.air_rounded,
                label: Constants.WEATHER_WIND,
                value: '${city.windSpeedKmh.round()} km/h',
              ),
              _HeroMetricPill(
                icon: Icons.water_drop_outlined,
                label: Constants.WEATHER_HUMIDITY,
                value: '${city.humidityPercent}%',
              ),
              _HeroMetricPill(
                icon: Icons.wb_sunny_outlined,
                label: Constants.WEATHER_UV,
                value: city.uvIndex.toStringAsFixed(0),
              ),
              if (city.todayPrecipProb > 0)
                _HeroMetricPill(
                  icon: Icons.umbrella_outlined,
                  label: Constants.WEATHER_RAIN_CHANCE,
                  value: '${city.todayPrecipProb}%',
                ),
              if (city.seaTempC != null)
                _HeroMetricPill(
                  icon: Icons.waves_rounded,
                  label: Constants.WEATHER_SEA_TEMP,
                  value: _formatTemp(city.seaTempC!),
                ),
              if (city.europeanAqi != null)
                _HeroMetricPill(
                  icon: Icons.eco_outlined,
                  label: Constants.WEATHER_AIR_QUALITY,
                  value: Constants.weatherAqiLabel(city.europeanAqi!),
                ),
              if (city.dustUgM3 != null && city.dustUgM3! >= 20)
                _HeroMetricPill(
                  icon: Icons.blur_on_rounded,
                  label: Constants.WEATHER_DUST,
                  value: '${city.dustUgM3!.round()} µg/m³',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildForecastCard(List<DailyForecastDay> days, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFF1F5F9)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      _localizedWeekday(days[i].date, i, lang),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F2942),
                      ),
                    ),
                  ),
                  Icon(
                    weatherCodeToIcon(days[i].weatherCode),
                    size: 20,
                    color: weatherCodeToColor(days[i].weatherCode),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      days[i].localizedCondition(lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (days[i].precipProbPercent >= 15) ...[
                    const Icon(
                      Icons.water_drop_rounded,
                      size: 13,
                      color: Color(0xFF0284C7),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${days[i].precipProbPercent}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    '${_formatTemp(days[i].maxTempC)} / ${_formatTemp(days[i].minTempC)}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F2942),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroMetricPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _HeroMetricPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFFBBF24)),
          const SizedBox(width: 5),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.78),
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
