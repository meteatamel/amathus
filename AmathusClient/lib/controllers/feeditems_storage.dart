import 'dart:convert';

import 'package:amathus/models/feed.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int _feedsIsolateThreshold = 16 * 1024;

List<Feed> parseFeedListJsonString(String raw) {
  final decoded = json.decode(raw) as List<dynamic>;
  final feeds =
      decoded.map((i) => Feed.fromJson(i as Map<String, dynamic>)).toList();
  for (final feed in feeds) {
    final items = feed.items;
    if (items != null) {
      for (final item in items) {
        // Pre-compute and cache effectiveTopic off the UI isolate.
        item.effectiveTopic;
      }
    }
  }
  return feeds;
}

Feed parseFeedJsonString(String raw) {
  final decoded = json.decode(raw) as Map<String, dynamic>;
  final feed = Feed.fromJson(decoded);
  final items = feed.items;
  if (items != null) {
    for (final item in items) {
      item.effectiveTopic;
    }
  }
  return feed;
}

class FeedItemsStorage {
  String _byIdKey(String feedId) =>
      '${Constants.FEED_ITEMS_BY_ID_PREFIX}${feedId.trim().toLowerCase()}';

  Future<List<Feed>?> readRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedsJson = prefs.getString(Constants.FEED_ITEMS_RECENT_KEY);
      if (feedsJson == null || feedsJson.isEmpty) {
        return null;
      }
      if (!kIsWeb && feedsJson.length >= _feedsIsolateThreshold) {
        return await compute(parseFeedListJsonString, feedsJson);
      }
      return parseFeedListJsonString(feedsJson);
    } catch (e) {
      return null;
    }
  }

  Future<bool> writeRecent(List<Feed> feeds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedsJson = json.encode(feeds.map((f) => f.toJson()).toList());
      return await prefs.setString(Constants.FEED_ITEMS_RECENT_KEY, feedsJson);
    } catch (e) {
      return false;
    }
  }

  Future<bool> writeRecentRaw(String rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(Constants.FEED_ITEMS_RECENT_KEY, rawJson);
    } catch (e) {
      return false;
    }
  }

  Future<List<Feed>?> readColumnists() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedsJson = prefs.getString(Constants.FEED_ITEMS_COLUMNISTS_KEY);
      if (feedsJson == null || feedsJson.isEmpty) {
        return null;
      }
      if (!kIsWeb && feedsJson.length >= _feedsIsolateThreshold) {
        return await compute(parseFeedListJsonString, feedsJson);
      }
      return parseFeedListJsonString(feedsJson);
    } catch (e) {
      return null;
    }
  }

  Future<bool> writeColumnists(List<Feed> feeds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedsJson = json.encode(feeds.map((f) => f.toJson()).toList());
      return await prefs.setString(
        Constants.FEED_ITEMS_COLUMNISTS_KEY,
        feedsJson,
      );
    } catch (e) {
      return false;
    }
  }

  Future<bool> writeColumnistsRaw(String rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(
        Constants.FEED_ITEMS_COLUMNISTS_KEY,
        rawJson,
      );
    } catch (e) {
      return false;
    }
  }

  Future<Feed?> readById(String feedId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedJson = prefs.getString(_byIdKey(feedId));
      if (feedJson == null || feedJson.isEmpty) {
        return null;
      }
      if (!kIsWeb && feedJson.length >= _feedsIsolateThreshold) {
        return await compute(parseFeedJsonString, feedJson);
      }
      return parseFeedJsonString(feedJson);
    } catch (e) {
      return null;
    }
  }

  Future<bool> writeById(Feed feed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final feedJson = json.encode(feed.toJson());
      return await prefs.setString(_byIdKey(feed.id), feedJson);
    } catch (e) {
      return false;
    }
  }

  Future<bool> writeByIdRaw(String feedId, String rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(_byIdKey(feedId), rawJson);
    } catch (e) {
      return false;
    }
  }
}
