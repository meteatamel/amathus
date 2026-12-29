import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';

const String defaultAppBaseUrl = String.fromEnvironment(
  'APP_BASE_URL',
  defaultValue: 'https://atamel.dev/apps/cyprus-bicommunal-news',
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
  final String? storyId;
  final bool isColumnist;

  const DeepLinkTarget({
    required this.itemUrl,
    this.feedId,
    this.storyId,
    this.isColumnist = false,
  });

  bool get isOverviewStory => storyId != null && storyId!.isNotEmpty;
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

/// Builds a clean URL-only share payload so copy/paste always yields a ready-to-use URL.
SharePayload buildSharePayload(FeedItem item, {Uri? baseUri}) {
  final shareUrl = buildArticleShareUrl(item, baseUri: baseUri);
  return SharePayload(
    text: shareUrl,
    subject: '',
  );
}

/// Builds a share URL for an AI overview story pointing to the server-side
/// Open Graph preview endpoint (`/share?story=...`), which serves the story's
/// hero image and AI headline to social crawlers and redirects browsers into
/// the Flutter app.
String buildOverviewShareUrl(
  OverviewStory story, {
  bool isColumnist = false,
  List<OverviewStorySource>? sources,
  Uri? baseUri,
}) {
  final base = baseUri != null
      ? resolveAppBaseUri(baseUri: baseUri)
      : Uri.parse(Constants.URL_SHARE);
  final storyId = story.id.trim();

  final queryParameters = <String, String>{
    if (storyId.isNotEmpty) 'story': storyId,
    if (isColumnist) 'columnist': '1',
  };

  if (queryParameters.isEmpty) {
    return base.toString();
  }
  return base.replace(queryParameters: queryParameters).toString();
}

/// Builds a clean URL-only share payload for an AI overview story so copy/paste
/// always yields a ready-to-use URL.
SharePayload buildOverviewSharePayload(
  OverviewStory story, {
  String? title,
  bool isColumnist = false,
  List<OverviewStorySource>? sources,
  Uri? baseUri,
}) {
  final shareUrl = buildOverviewShareUrl(
    story,
    isColumnist: isColumnist,
    sources: sources,
    baseUri: baseUri,
  );
  return SharePayload(
    text: shareUrl,
    subject: '',
  );
}

/// Parses an incoming app URI for article or overview story deep-link query parameters.
DeepLinkTarget? parseArticleDeepLink(Uri? uri) {
  if (uri == null) return null;

  var params = uri.queryParameters;
  if (!params.containsKey('item') &&
      !params.containsKey('story') &&
      uri.fragment.contains('?')) {
    final fragUri = Uri.tryParse(uri.fragment);
    if (fragUri != null) {
      params = fragUri.queryParameters;
    }
  }

  final itemUrl = (params['item'] ?? '').trim();
  final storyId = (params['story'] ?? '').trim();
  if (itemUrl.isEmpty && storyId.isEmpty) return null;

  final feedId = (params['feed'] ?? '').trim();
  final columnistParam = (params['columnist'] ?? '').trim().toLowerCase();
  final isColumnist = columnistParam == '1' || columnistParam == 'true';

  return DeepLinkTarget(
    itemUrl: itemUrl,
    feedId: feedId.isEmpty ? null : feedId,
    storyId: storyId.isEmpty ? null : storyId,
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

/// Resolves a [DeepLinkTarget] with [DeepLinkTarget.storyId] into an
/// [OverviewStory] via `/api/v1/overview/stories/{id}` (persisted for 7 days),
/// with legacy fallback matching by source article URL when `itemUrl` is present.
Future<OverviewStory?> resolveOverviewStoryDeepLink(
  DeepLinkTarget target, {
  OverviewController? overviewController,
}) async {
  if (!target.isOverviewStory) return null;

  final controller = overviewController ??
      OverviewController(columnistsOnly: target.isColumnist);

  final byId = await controller.readStoryById(target.storyId!);
  if (byId != null) return byId;

  if (target.itemUrl.isNotEmpty) {
    final overview = await controller.read() ?? await controller.readStored();
    if (overview != null) {
      for (final story in overview.stories) {
        for (final source in story.sources) {
          if (_urlsMatch(source.article.url, target.itemUrl)) {
            return story;
          }
        }
      }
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
