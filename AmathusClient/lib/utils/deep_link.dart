import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';

const String defaultAppBaseUrl = String.fromEnvironment(
  'APP_BASE_URL',
  defaultValue: 'https://amathus-client-1086570528700.europe-west1.run.app',
);

class SharePayload {
  final String text;
  final String subject;

  const SharePayload({
    required this.text,
    required this.subject,
  });
}

class DeepLinkTarget {
  final String itemUrl;
  final String? feedId;
  final bool isColumnist;

  const DeepLinkTarget({
    required this.itemUrl,
    this.feedId,
    this.isColumnist = false,
  });
}

/// Resolves the deployed app base URI.
/// On Web, derives it dynamically from [Uri.base] (origin + base path).
/// On non-web platforms, falls back to [defaultAppBaseUrl] (configurable via
/// `--dart-define=APP_BASE_URL=...`).
Uri resolveAppBaseUri({Uri? baseUri}) {
  final raw = baseUri ?? (kIsWeb ? Uri.base : Uri.parse(defaultAppBaseUrl));
  var path = raw.path;
  if (path.endsWith('/index.html')) {
    path = path.substring(0, path.length - 'index.html'.length);
  }
  if (path.isEmpty) {
    path = '/';
  }
  return Uri(
    scheme: raw.scheme,
    userInfo: raw.userInfo,
    host: raw.host,
    port: raw.hasPort ? raw.port : null,
    path: path,
  );
}

/// Builds a deep-link URL pointing back to this app for a specific [FeedItem].
String buildArticleShareUrl(FeedItem item, {Uri? baseUri}) {
  final base = resolveAppBaseUri(baseUri: baseUri);
  final itemUrl = (item.url ?? '').trim();
  if (itemUrl.isEmpty) {
    return base.toString();
  }

  final feedId = (item.feed?.id ?? '').trim();
  final queryParameters = <String, String>{
    if (feedId.isNotEmpty) 'feed': feedId,
    'item': itemUrl,
    if (item.isColumnist) 'columnist': '1',
  };

  return base.replace(queryParameters: queryParameters).toString();
}

/// Builds a clean share payload without duplicating [Constants.APP_NAME] or
/// the article headline across `subject` and `text`.
SharePayload buildSharePayload(FeedItem item, {Uri? baseUri}) {
  final cleanTitle = item.title.trim();
  final shareUrl = buildArticleShareUrl(item, baseUri: baseUri);
  final text = cleanTitle.isNotEmpty ? '$cleanTitle\n$shareUrl' : shareUrl;
  return SharePayload(
    text: text,
    subject: Constants.APP_NAME,
  );
}

/// Parses an incoming app URI for article deep-link query parameters.
DeepLinkTarget? parseArticleDeepLink(Uri? uri) {
  if (uri == null) return null;

  var params = uri.queryParameters;
  if (!params.containsKey('item') && uri.fragment.contains('?')) {
    final fragUri = Uri.tryParse(uri.fragment);
    if (fragUri != null) {
      params = fragUri.queryParameters;
    }
  }

  final itemUrl = (params['item'] ?? '').trim();
  if (itemUrl.isEmpty) return null;

  final feedId = (params['feed'] ?? '').trim();
  final columnistParam = (params['columnist'] ?? '').trim().toLowerCase();
  final isColumnist = columnistParam == '1' || columnistParam == 'true';

  return DeepLinkTarget(
    itemUrl: itemUrl,
    feedId: feedId.isEmpty ? null : feedId,
    isColumnist: isColumnist,
  );
}

String _normalizeArticleUrl(String url) {
  var normalized = url.trim();
  while (normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  if (normalized.startsWith('http://')) {
    normalized = 'https://${normalized.substring('http://'.length)}';
  }
  return normalized;
}

bool _urlsMatch(String? candidate, String target) {
  final c = (candidate ?? '').trim();
  if (c.isEmpty) return false;
  if (c == target) return true;
  return _normalizeArticleUrl(c) == _normalizeArticleUrl(target);
}

FeedItem? _findInFeeds(List<Feed>? feeds, String targetUrl) {
  if (feeds == null) return null;
  for (final feed in feeds) {
    final matched = _findInFeed(feed, targetUrl);
    if (matched != null) return matched;
  }
  return null;
}

FeedItem? _findInFeed(Feed? feed, String targetUrl) {
  final items = feed?.items;
  if (feed == null || items == null) return null;
  for (final item in items) {
    if (_urlsMatch(item.url, targetUrl)) {
      item.feed ??= feed;
      return item;
    }
  }
  return null;
}

/// Resolves a [DeepLinkTarget] into a [FeedItem] using cached or live feed data.
Future<FeedItem?> resolveArticleDeepLink(
  DeepLinkTarget target, {
  FeedItemsController? feedItemsController,
  OverviewController? overviewController,
}) async {
  final cached = FeedItemsController.findCachedItemByUrl(target.itemUrl);
  if (cached != null) return cached;

  final itemsController = feedItemsController ?? FeedItemsController();

  if (target.feedId != null && target.feedId!.isNotEmpty) {
    final feed = await itemsController.readById(target.feedId!);
    final matched = _findInFeed(feed, target.itemUrl);
    if (matched != null) return matched;
  }

  if (target.isColumnist) {
    final columnistFeeds = await itemsController.readColumnists();
    final matched = _findInFeeds(columnistFeeds, target.itemUrl);
    if (matched != null) return matched;
  }

  final recentFeeds = await itemsController.readRecent();
  final matchedRecent = _findInFeeds(recentFeeds, target.itemUrl);
  if (matchedRecent != null) return matchedRecent;

  final overviewCtrl = overviewController ?? OverviewController();
  final overview = await overviewCtrl.read();
  if (overview != null) {
    for (final story in overview.stories) {
      for (final source in story.sources) {
        if (_urlsMatch(source.article.url, target.itemUrl)) {
          final item = source.toFeedItem();
          item.feed ??= source.toFeed();
          return item;
        }
      }
    }
  }

  if (!target.isColumnist) {
    final columnistFeeds = await itemsController.readColumnists();
    final matched = _findInFeeds(columnistFeeds, target.itemUrl);
    if (matched != null) return matched;
  }

  return null;
}
