import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:amathus/models/feed.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/offline_banner.dart';

import 'feeds_storage.dart';

class FeedsController {
  final FeedsStorage _storage = FeedsStorage();
  static List<Feed>? _storedFeeds;
  static DateTime? _fetchedAt;
  static Future<List<Feed>?>? _inFlightReadAll;
  static const Duration _memoryTtl = Duration(minutes: 5);

  static void clearCache() {
    _storedFeeds = null;
    _fetchedAt = null;
    _inFlightReadAll = null;
  }

  static void setCachedFeeds(List<Feed> feeds) {
    _storedFeeds = List<Feed>.from(feeds);
  }

  Future<List<Feed>?> readAll({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _storedFeeds != null &&
        _storedFeeds!.isNotEmpty &&
        _fetchedAt != null &&
        DateTime.now().difference(_fetchedAt!) < _memoryTtl) {
      return _storedFeeds;
    }
    if (!forceRefresh && _inFlightReadAll != null) {
      return _inFlightReadAll;
    }

    final future = _fetchAll();
    _inFlightReadAll = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightReadAll, future)) {
        _inFlightReadAll = null;
      }
    }
  }

  Future<List<Feed>?> _fetchAll() async {
    ConnectivityController.instance.syncBrowserStatus();
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final response =
          await http.get(Uri.parse('${Constants.URL_FEEDS}?_t=$ts'));
      if (response.statusCode == 200) {
        ConnectivityController.instance.reportOnline();
        final decoded =
            json.decode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        final receivedFeeds = decoded
            .map((i) => Feed.fromJson(i as Map<String, dynamic>))
            .toList();
        final orderedFeeds = await _orderAndStoreFeeds(receivedFeeds);
        _fetchedAt = DateTime.now();
        return orderedFeeds;
      }
    } catch (e) {
      ConnectivityController.instance.reportOffline();
    }

    return _storedFeeds ?? await readAllStored();
  }

  Future<List<Feed>?> readAllStored() async {
    if (_storedFeeds != null && _storedFeeds!.isNotEmpty) {
      return _storedFeeds;
    }
    _storedFeeds = await _storage.read();
    return _storedFeeds;
  }

  Future<List<Feed>?> _orderAndStoreFeeds(List<Feed> receivedFeeds) async {
    if (receivedFeeds.isEmpty) {
      return _storedFeeds;
    }

    _storedFeeds ??= await _storage.read();

    if (_storedFeeds == null || _storedFeeds!.isEmpty) {
      await _writeToStorage(receivedFeeds);
      return receivedFeeds;
    }

    final remaining = List<Feed>.from(receivedFeeds);
    final orderedFeeds = <Feed>[];

    for (final storedFeed in _storedFeeds!) {
      final index =
          remaining.indexWhere((element) => element.id == storedFeed.id);
      if (index != -1) {
        orderedFeeds.add(remaining.removeAt(index));
      }
    }

    orderedFeeds.addAll(remaining);
    await _writeToStorage(orderedFeeds);
    return orderedFeeds;
  }

  Future<void> _writeToStorage(List<Feed> feeds) async {
    await _storage.write(feeds);
    _storedFeeds = feeds;
  }
}
