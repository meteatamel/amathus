import 'dart:async';
import 'dart:convert';
import 'package:amathus/controllers/overview_storage.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/offline_banner.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const int _overviewBytesIsolateThreshold = 16 * 1024;

(NewsOverview, String) _decodeOverviewResponseBytes(Uint8List bytes) {
  final raw = utf8.decode(bytes);
  final overview = parseOverviewJsonString(raw);
  return (overview, raw);
}

class OverviewController {
  final bool columnistsOnly;
  late final OverviewStorage _storage;
  static NewsOverview? _cachedOverview;
  static NewsOverview? _cachedColumnistsOverview;
  static DateTime? _overviewFetchedAt;
  static DateTime? _columnistsFetchedAt;
  static Future<NewsOverview?>? _inFlightOverview;
  static Future<NewsOverview?>? _inFlightColumnists;
  static const Duration _memoryTtl = Duration(seconds: 60);

  OverviewController({this.columnistsOnly = false}) {
    _storage = OverviewStorage(
      storageKey: columnistsOnly
          ? Constants.COLUMNISTS_OVERVIEW_STORAGE_KEY
          : Constants.OVERVIEW_STORAGE_KEY,
    );
  }

  static void clearCache() {
    _cachedOverview = null;
    _cachedColumnistsOverview = null;
    _overviewFetchedAt = null;
    _columnistsFetchedAt = null;
    _inFlightOverview = null;
    _inFlightColumnists = null;
  }

  NewsOverview? get memoryCached =>
      columnistsOnly ? _cachedColumnistsOverview : _cachedOverview;

  Future<NewsOverview?> readStored() async {
    final memCached =
        columnistsOnly ? _cachedColumnistsOverview : _cachedOverview;
    if (memCached != null && memCached.stories.isNotEmpty) {
      return memCached;
    }
    final stored = await _storage.read();
    if (stored != null && stored.stories.isNotEmpty) {
      if (columnistsOnly) {
        _cachedColumnistsOverview = stored;
      } else {
        _cachedOverview = stored;
      }
      return stored;
    }
    return memCached;
  }

  Future<NewsOverview?> read({
    bool refresh = false,
    bool bypassCache = false,
  }) async {
    final memCached =
        columnistsOnly ? _cachedColumnistsOverview : _cachedOverview;
    final fetchedAt =
        columnistsOnly ? _columnistsFetchedAt : _overviewFetchedAt;
    if (!refresh &&
        !bypassCache &&
        memCached != null &&
        memCached.stories.isNotEmpty &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _memoryTtl) {
      return memCached;
    }

    final existingInFlight =
        columnistsOnly ? _inFlightColumnists : _inFlightOverview;
    if (!refresh && !bypassCache && existingInFlight != null) {
      return existingInFlight;
    }

    final future = _fetchFromServer(refresh: refresh);
    if (columnistsOnly) {
      _inFlightColumnists = future;
    } else {
      _inFlightOverview = future;
    }
    try {
      return await future;
    } finally {
      if (columnistsOnly) {
        if (identical(_inFlightColumnists, future)) {
          _inFlightColumnists = null;
        }
      } else {
        if (identical(_inFlightOverview, future)) {
          _inFlightOverview = null;
        }
      }
    }
  }

  Future<NewsOverview?> _fetchFromServer({required bool refresh}) async {
    ConnectivityController.instance.syncBrowserStatus();
    try {
      final queryParams = <String>[
        if (columnistsOnly) 'columnists=true',
        if (refresh) 'refresh=true',
        '_t=${DateTime.now().millisecondsSinceEpoch}',
      ];
      final url = '${Constants.URL_OVERVIEW}?${queryParams.join('&')}';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 40));
      if (response.statusCode == 200) {
        ConnectivityController.instance.reportOnline();
        final bytes = response.bodyBytes;
        final (overview, rawJson) = (!kIsWeb &&
                bytes.length >= _overviewBytesIsolateThreshold)
            ? await compute(_decodeOverviewResponseBytes, bytes)
            : _decodeOverviewResponseBytes(bytes);
        if (overview.stories.isNotEmpty) {
          final now = DateTime.now();
          if (columnistsOnly) {
            _cachedColumnistsOverview = overview;
            _columnistsFetchedAt = now;
          } else {
            _cachedOverview = overview;
            _overviewFetchedAt = now;
          }
          // Persist raw server JSON without re-encoding on the UI thread.
          unawaited(_storage.writeRaw(rawJson));
          return overview;
        }
      } else {
        ConnectivityController.instance.syncBrowserStatus();
      }
    } catch (_) {
      ConnectivityController.instance.reportOffline();
    }

    return await readStored();
  }

  /// Fetches a single overview story by its stable ID, checking in-memory
  /// caches first and falling back to `/api/v1/overview/stories/{id}` (which
  /// serves persisted stories for 7 days after they rotate out of `latest`).
  Future<OverviewStory?> readStoryById(String storyId) async {
    final trimmedId = storyId.trim();
    if (trimmedId.isEmpty) return null;

    for (final cached in [
      if (columnistsOnly) _cachedColumnistsOverview else _cachedOverview,
      if (columnistsOnly) _cachedOverview else _cachedColumnistsOverview,
    ]) {
      if (cached == null) continue;
      for (final story in cached.stories) {
        if (story.id.trim() == trimmedId) {
          return story;
        }
      }
    }

    try {
      final url =
          '${Constants.URL_OVERVIEW}/stories/${Uri.encodeComponent(trimmedId)}';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final json =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return OverviewStory.fromJson(json);
      }
    } catch (_) {
      // Best effort; caller may fall back to cached/stored overview.
    }

    return null;
  }
}
