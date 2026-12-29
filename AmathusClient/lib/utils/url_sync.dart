import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/deep_link.dart';
import 'package:flutter/widgets.dart';

import 'url_sync_stub.dart'
    if (dart.library.html) 'url_sync_web.dart';

/// Maintains a lightweight stack of route URLs on Web so navigating into
/// `OverviewStoryView` / `FeedItemView` updates the browser address bar and
/// pressing Back restores the previous URL.
class BrowserUrlSync {
  static final List<String> _stack = <String>[];
  static String? _baseUrl;

  static String _resolveBaseUrl() {
    final base = resolveAppBaseUri();
    return base.replace(queryParameters: const <String, String>{}).toString();
  }

  static String urlForOverviewStory(
    OverviewStory story, {
    bool isColumnist = false,
  }) {
    final base = resolveAppBaseUri();
    final storyId = story.id.trim();
    final params = <String, String>{
      if (storyId.isNotEmpty) 'story': storyId,
      if (isColumnist) 'columnist': '1',
    };
    if (params.isEmpty) {
      return _resolveBaseUrl();
    }
    return base.replace(queryParameters: params).toString();
  }

  static String urlForFeedItem(FeedItem item) {
    return buildArticleShareUrl(item);
  }

  static void push(String url) {
    if (url.isEmpty) return;
    _baseUrl ??= _resolveBaseUrl();
    _stack.add(url);
    UrlSyncBridge.replaceUrl(url);
  }

  static void pop(String url) {
    if (_stack.isEmpty) return;
    final idx = _stack.lastIndexOf(url);
    if (idx >= 0) {
      _stack.removeAt(idx);
    } else {
      _stack.removeLast();
    }
    final next = _stack.isNotEmpty ? _stack.last : (_baseUrl ?? _resolveBaseUrl());
    UrlSyncBridge.replaceUrl(next);
  }
}

/// Pushes [url] to the browser address bar while mounted and restores the
/// previous URL when popped.
class BrowserUrlScope extends StatefulWidget {
  final String url;
  final Widget child;

  const BrowserUrlScope({
    super.key,
    required this.url,
    required this.child,
  });

  @override
  State<BrowserUrlScope> createState() => _BrowserUrlScopeState();
}

class _BrowserUrlScopeState extends State<BrowserUrlScope> {
  late String _pushedUrl;

  @override
  void initState() {
    super.initState();
    _pushedUrl = widget.url;
    BrowserUrlSync.push(_pushedUrl);
  }

  @override
  void didUpdateWidget(covariant BrowserUrlScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      BrowserUrlSync.pop(_pushedUrl);
      _pushedUrl = widget.url;
      BrowserUrlSync.push(_pushedUrl);
    }
  }

  @override
  void dispose() {
    BrowserUrlSync.pop(_pushedUrl);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
