import 'dart:convert';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int _overviewIsolateThreshold = 16 * 1024;

NewsOverview parseOverviewJsonString(String raw) {
  final decoded = json.decode(raw) as Map<String, dynamic>;
  final overview = NewsOverview.fromJson(decoded);
  for (final story in overview.stories) {
    // Pre-compute and cache effectiveTopic off the UI isolate.
    story.effectiveTopic;
  }
  return overview;
}

class OverviewStorage {
  final String storageKey;

  const OverviewStorage({this.storageKey = Constants.OVERVIEW_STORAGE_KEY});

  Future<NewsOverview?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      if (!kIsWeb && raw.length >= _overviewIsolateThreshold) {
        return await compute(parseOverviewJsonString, raw);
      }
      return parseOverviewJsonString(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(NewsOverview overview) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(overview.toJson());
      await prefs.setString(storageKey, encoded);
    } catch (_) {
      // Ignore storage write errors
    }
  }

  Future<void> writeRaw(String rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, rawJson);
    } catch (_) {
      // Ignore storage write errors
    }
  }
}
