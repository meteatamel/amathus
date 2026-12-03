import 'dart:convert';
import 'package:amathus/models/weather.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class WeatherController {
  static WeatherSnapshot? _cachedWeather;
  static DateTime? _cachedAt;
  static const Duration _memoryTtl = Duration(minutes: 15);

  WeatherSnapshot? get memoryCached => _cachedWeather;

  static void clearCache() {
    _cachedWeather = null;
    _cachedAt = null;
  }

  Future<WeatherSnapshot?> readStored() async {
    if (_cachedWeather != null && _cachedWeather!.cities.isNotEmpty) {
      return _cachedWeather;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(Constants.WEATHER_STORAGE_KEY);
      if (raw == null || raw.isEmpty) return null;
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final parsed = WeatherSnapshot.fromJson(decoded);
      if (parsed.cities.isNotEmpty) {
        _cachedWeather = parsed;
        return parsed;
      }
    } catch (_) {
      // Ignore storage read errors
    }
    return null;
  }

  Future<WeatherSnapshot?> read({bool refresh = false}) async {
    if (!refresh &&
        _cachedWeather != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < _memoryTtl) {
      return _cachedWeather;
    }

    try {
      final queryParams = <String>[
        if (refresh) 'refresh=true',
        '_t=${DateTime.now().millisecondsSinceEpoch}',
      ];
      final url = '${Constants.URL_WEATHER}?${queryParams.join('&')}';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final decoded =
            json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final snapshot = WeatherSnapshot.fromJson(decoded);
        if (snapshot.cities.isNotEmpty) {
          _cachedWeather = snapshot;
          _cachedAt = DateTime.now();
          await _writeStored(snapshot);
          return snapshot;
        }
      }
    } catch (_) {
      // Fall back to stored weather when offline or temporarily unreachable
    }

    return await readStored();
  }

  Future<void> _writeStored(WeatherSnapshot snapshot) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        Constants.WEATHER_STORAGE_KEY,
        json.encode(snapshot.toJson()),
      );
    } catch (_) {
      // Ignore storage write errors
    }
  }
}
