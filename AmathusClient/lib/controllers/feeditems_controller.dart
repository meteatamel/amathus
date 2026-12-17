import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:amathus/models/feed.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/offline_banner.dart';

import 'feeditems_storage.dart';

const int _feedItemsBytesIsolateThreshold = 16 * 1024;

(List<Feed>, String) _decodeFeedListResponseBytes(Uint8List bytes) {
  final raw = utf8.decode(bytes);
  final feeds = parseFeedListJsonString(raw);
  return (feeds, raw);
}

(Feed, String) _decodeSingleFeedResponseBytes(Uint8List bytes) {
  final raw = utf8.decode(bytes);
  final feed = parseFeedJsonString(raw);
  return (feed, raw);
}

class FeedItemsController {
  final FeedItemsStorage _storage = FeedItemsStorage();

  static List<Feed>? _cachedRecentFeeds;
  static List<Feed>? _cachedColumnistFeeds;
  static DateTime? _recentFetchedAt;
  static DateTime? _columnistsFetchedAt;
  static Future<List<Feed>?>? _inFlightRecent;
  static Future<List<Feed>?>? _inFlightColumnists;
  static final Map<String, Feed> _cachedFeedsById = {};
  static const Duration _memoryTtl = Duration(seconds: 60);

  static void clearCache() {
    _cachedRecentFeeds = null;
    _cachedColumnistFeeds = null;
    _recentFetchedAt = null;
    _columnistsFetchedAt = null;
    _inFlightRecent = null;
    _inFlightColumnists = null;
    _cachedFeedsById.clear();
  }

  static FeedItem? findCachedItemByUrl(String? url) {
    final target = (url ?? '').trim();
    if (target.isEmpty) return null;

    for (final list in <List<Feed>?>[
      _cachedRecentFeeds,
      _cachedColumnistFeeds,
      _cachedFeedsById.values.toList(),
    ]) {
      if (list == null) continue;
      for (final feed in list) {
        final items = feed.items;
        if (items == null) continue;
        for (final item in items) {
          if ((item.url ?? '').trim() == target) {
            item.feed ??= feed;
            return item;
          }
        }
      }
    }
    return null;
  }

  String _normId(String feedId) => feedId.trim().toLowerCase();

  Future<Feed?> readByIdStored(String feedId) async {
    final key = _normId(feedId);
    final inMemory = _cachedFeedsById[key];
    if (inMemory != null) {
      return inMemory;
    }

    final stored = await _storage.readById(key);
    if (stored != null) {
      _cachedFeedsById[key] = stored;
      return stored;
    }

    final recentFeeds = await readRecentStored();
    if (recentFeeds != null) {
      for (final feed in recentFeeds) {
        if (_normId(feed.id) == key) {
          _cachedFeedsById[key] = feed;
          return feed;
        }
      }
    }

    return null;
  }

  Future<Feed?> readById(String feedId) async {
    ConnectivityController.instance.syncBrowserStatus();
    final key = _normId(feedId);
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(
        Uri.parse("${Constants.URL_FEED_ITEMS}/$feedId?_t=$ts"),
      );
      if (response.statusCode == 200) {
        ConnectivityController.instance.reportOnline();
        final bytes = response.bodyBytes;
        final (feed, rawJson) =
            (!kIsWeb && bytes.length >= _feedItemsBytesIsolateThreshold)
                ? await compute(_decodeSingleFeedResponseBytes, bytes)
                : _decodeSingleFeedResponseBytes(bytes);
        _cachedFeedsById[key] = feed;
        unawaited(_storage.writeByIdRaw(feed.id, rawJson));
        return feed;
      }
    } catch (e) {
      ConnectivityController.instance.reportOffline();
    }

    return await readByIdStored(feedId);
  }

  Future<List<Feed>?> readRecentStored() async {
    if (_cachedRecentFeeds != null && _cachedRecentFeeds!.isNotEmpty) {
      return _cachedRecentFeeds;
    }

    final stored = await _storage.readRecent();
    if (stored != null && stored.isNotEmpty) {
      _cachedRecentFeeds = stored;
      for (final feed in stored) {
        _cachedFeedsById.putIfAbsent(_normId(feed.id), () => feed);
      }
      return stored;
    }

    return _cachedRecentFeeds;
  }

  Future<List<Feed>?> readRecent({
    int limit = 200,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedRecentFeeds != null &&
        _cachedRecentFeeds!.isNotEmpty &&
        _recentFetchedAt != null &&
        DateTime.now().difference(_recentFetchedAt!) < _memoryTtl) {
      return _cachedRecentFeeds;
    }
    if (!forceRefresh && _inFlightRecent != null) {
      return _inFlightRecent;
    }

    final future = _fetchRecent(limit: limit);
    _inFlightRecent = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRecent, future)) {
        _inFlightRecent = null;
      }
    }
  }

  Future<List<Feed>?> _fetchRecent({required int limit}) async {
    ConnectivityController.instance.syncBrowserStatus();
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(
        Uri.parse(
          "${Constants.URL_FEED_ITEMS}?columnists=false&limit=$limit&_t=$ts",
        ),
      );
      if (response.statusCode == 200) {
        ConnectivityController.instance.reportOnline();
        final bytes = response.bodyBytes;
        final (feeds, rawJson) =
            (!kIsWeb && bytes.length >= _feedItemsBytesIsolateThreshold)
                ? await compute(_decodeFeedListResponseBytes, bytes)
                : _decodeFeedListResponseBytes(bytes);
        if (feeds.isNotEmpty) {
          _cachedRecentFeeds = feeds;
          _recentFetchedAt = DateTime.now();
          for (final feed in feeds) {
            _cachedFeedsById.putIfAbsent(_normId(feed.id), () => feed);
          }
          unawaited(_storage.writeRecentRaw(rawJson));
          return feeds;
        }
      }
    } catch (e) {
      ConnectivityController.instance.reportOffline();
    }

    return await readRecentStored();
  }

  Future<List<Feed>?> readColumnistsStored() async {
    if (_cachedColumnistFeeds != null && _cachedColumnistFeeds!.isNotEmpty) {
      return _cachedColumnistFeeds;
    }

    final stored = await _storage.readColumnists();
    if (stored != null && stored.isNotEmpty) {
      _cachedColumnistFeeds = stored;
      return stored;
    }

    return _cachedColumnistFeeds;
  }

  Future<List<Feed>?> readColumnists({
    int limit = 200,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedColumnistFeeds != null &&
        _cachedColumnistFeeds!.isNotEmpty &&
        _columnistsFetchedAt != null &&
        DateTime.now().difference(_columnistsFetchedAt!) < _memoryTtl) {
      return _cachedColumnistFeeds;
    }
    if (!forceRefresh && _inFlightColumnists != null) {
      return _inFlightColumnists;
    }

    final future = _fetchColumnists(limit: limit);
    _inFlightColumnists = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightColumnists, future)) {
        _inFlightColumnists = null;
      }
    }
  }

  Future<List<Feed>?> _fetchColumnists({required int limit}) async {
    ConnectivityController.instance.syncBrowserStatus();
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(
        Uri.parse(
          "${Constants.URL_FEED_ITEMS}?columnists=true&limit=$limit&_t=$ts",
        ),
      );
      if (response.statusCode == 200) {
        ConnectivityController.instance.reportOnline();
        final bytes = response.bodyBytes;
        final (feeds, rawJson) =
            (!kIsWeb && bytes.length >= _feedItemsBytesIsolateThreshold)
                ? await compute(_decodeFeedListResponseBytes, bytes)
                : _decodeFeedListResponseBytes(bytes);
        if (feeds.isNotEmpty) {
          _cachedColumnistFeeds = feeds;
          _columnistsFetchedAt = DateTime.now();
          unawaited(_storage.writeColumnistsRaw(rawJson));
          return feeds;
        }
      }
    } catch (e) {
      ConnectivityController.instance.reportOffline();
    }

    return await readColumnistsStored();
  }
}
