import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/notifications_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/bottom_nav_bar.dart';
import 'package:amathus/views/common/drawer.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/feedback_prompt_card.dart';
import 'package:amathus/views/common/feeditem_list_tile_wide.dart';
import 'package:amathus/views/common/feeditems_list.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/progress_indicator.dart';
import 'package:amathus/views/common/pwa_install.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/top_stories_podcast_card.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/notifications_view.dart';
import 'package:amathus/views/overview_story_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

export 'package:amathus/views/overview_story_view.dart'
    show OverviewStoryView, openOverviewSource;

class OverviewView extends StatefulWidget {
  final Future<NewsOverview?> Function()? loadCachedCallback;
  final Future<NewsOverview?> Function({bool refresh})? loadServerCallback;
  final Future<NewsOverview?> Function()? loadCachedColumnistsCallback;
  final Future<NewsOverview?> Function({bool refresh})?
      loadServerColumnistsCallback;

  const OverviewView({
    super.key,
    this.loadCachedCallback,
    this.loadServerCallback,
    this.loadCachedColumnistsCallback,
    this.loadServerColumnistsCallback,
  });

  @override
  State<OverviewView> createState() => _OverviewViewState();
}

class _OverviewViewState extends State<OverviewView> {
  final OverviewController _controller = OverviewController();
  final OverviewController _columnistsOverviewController =
      OverviewController(columnistsOnly: true);
  final FeedItemsController _feedItemsController = FeedItemsController();
  final BulkTranslateController _bulkTranslateController =
      BulkTranslateController();
  final ValueNotifier<List<FeedItem>> _latestItemsNotifier =
      ValueNotifier<List<FeedItem>>(const []);
  NewsOverview? _overview;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isInitialRefreshSettled = false;
  int _maxVisibleTopStories = 20;
  bool _isLoadingMoreStories = false;

  NewsOverview? _columnistsOverview;
  bool _isLoadingColumnists = true;
  bool _isRefreshingColumnists = false;
  bool _columnistsLoadStarted = false;
  int _maxVisibleTopColumns = 20;
  bool _isLoadingMoreColumns = false;

  @override
  void initState() {
    super.initState();
    if (widget.loadCachedCallback == null &&
        _controller.memoryCached != null &&
        _controller.memoryCached!.stories.isNotEmpty) {
      _overview = _controller.memoryCached;
      _isLoading = false;
    }
    if (widget.loadCachedColumnistsCallback == null &&
        _columnistsOverviewController.memoryCached != null &&
        _columnistsOverviewController.memoryCached!.stories.isNotEmpty) {
      _columnistsOverview = _columnistsOverviewController.memoryCached;
      _isLoadingColumnists = false;
    }
    Constants.overviewTranslateLanguageNotifier
        .addListener(_onTranslateLanguageChanged);
    Constants.selectedTopicNotifier.addListener(_onTranslateLanguageChanged);
    Constants.topTabModeNotifier.addListener(_onTopTabModeChanged);
    ConnectivityController.instance.addReconnectListener(_onReconnected);
    ConnectivityController.instance.syncBrowserStatus();
    _loadLatestCachedData();
    if (widget.loadServerCallback == null) {
      _loadLatestData();
    }
    _loadInitial();
    if (Constants.topTabModeNotifier.value == 'columns') {
      _ensureColumnistsOverviewLoaded();
    }
  }

  @override
  void dispose() {
    Constants.overviewTranslateLanguageNotifier
        .removeListener(_onTranslateLanguageChanged);
    Constants.selectedTopicNotifier.removeListener(_onTranslateLanguageChanged);
    Constants.topTabModeNotifier.removeListener(_onTopTabModeChanged);
    ConnectivityController.instance.removeReconnectListener(_onReconnected);
    _latestItemsNotifier.dispose();
    super.dispose();
  }

  void _onTopTabModeChanged() {
    if (Constants.topTabModeNotifier.value == 'columns') {
      _ensureColumnistsOverviewLoaded();
    }
  }

  void _ensureColumnistsOverviewLoaded() {
    if (_columnistsLoadStarted) return;
    _columnistsLoadStarted = true;
    _loadInitialColumnistsOverview();
  }

  Future<void> _loadInitialColumnistsOverview() async {
    final cachedLoader = widget.loadCachedColumnistsCallback ??
        _columnistsOverviewController.readStored;
    final cached = await cachedLoader();
    if (cached != null && cached.stories.isNotEmpty && mounted) {
      setState(() {
        _columnistsOverview = cached;
        _isLoadingColumnists = false;
      });
      _translateVisibleColumnistsIfNeeded();
    }
    await _refreshColumnistsFromServer(forceRefresh: false);
  }

  Future<void> _refreshColumnistsFromServer({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        if (_columnistsOverview != null) {
          _isRefreshingColumnists = true;
        } else {
          _isLoadingColumnists = true;
        }
      });
    }

    NewsOverview? fresh;
    try {
      final serverLoader = widget.loadServerColumnistsCallback ??
          _columnistsOverviewController.read;
      fresh = await serverLoader(refresh: forceRefresh);
    } catch (_) {
      fresh = null;
    }
    if (!mounted) return;

    setState(() {
      if (fresh != null && fresh.stories.isNotEmpty) {
        _columnistsOverview = fresh;
      }
      _isLoadingColumnists = false;
      _isRefreshingColumnists = false;
    });
    _translateVisibleColumnistsIfNeeded();
  }

  void _translateVisibleColumnistsIfNeeded() {
    if (ConnectivityController.instance.isOffline) return;
    final ov = _columnistsOverview;
    final targetLang = Constants.overviewTranslateLanguageNotifier.value;
    if (ov == null || ov.stories.isEmpty || targetLang == null) return;
    final visibleSlice = ov.stories.take(_maxVisibleTopColumns).toList();
    TranslateController.ensureOverviewStoriesTranslated(
      visibleSlice,
      targetLang,
      onUpdated: () {
        if (mounted) {
          setState(() {});
        }
      },
    );
  }

  Future<void> _loadMoreTopColumns() async {
    if (_maxVisibleTopColumns >= 40 || _isLoadingMoreColumns) return;
    final ov = _columnistsOverview;
    if (ov == null) return;

    setState(() {
      _isLoadingMoreColumns = true;
    });

    try {
      final minSpinnerDelay =
          Future<void>.delayed(const Duration(milliseconds: 650));
      final feeds = await _feedItemsController.readColumnistsStored() ??
          await _feedItemsController.readColumnists();
      final allColumns = <FeedItem>[];
      if (feeds != null) {
        for (final feed in feeds) {
          if (feed.items != null) {
            for (final item in feed.items!) {
              if (item.isColumnist) {
                allColumns.add(item);
              }
            }
          }
        }
        allColumns.sort((a, b) => b.publishDate.compareTo(a.publishDate));
      }
      await minSpinnerDelay;

      if (ov.stories.length < 40 && allColumns.isNotEmpty) {
        final existingUrls = <String>{};
        for (final s in ov.stories) {
          for (final src in s.sources) {
            final u = (src.article.url ?? '').trim();
            if (u.isNotEmpty) existingUrls.add(u);
          }
        }

        final extraStories = <OverviewStory>[];
        for (final item in allColumns) {
          if (ov.stories.length + extraStories.length >= 40) break;
          final url = (item.url ?? '').trim();
          if (url.isNotEmpty && existingUrls.contains(url)) continue;
          final feed = item.feed;
          if (feed == null) continue;
          if (url.isNotEmpty) existingUrls.add(url);

          final narrative = (item.summary ?? '').trim().isNotEmpty
              ? item.summary!.trim()
              : (item.detail ?? '').trim();
          final source = OverviewStorySource(
            feedId: feed.id,
            feedTitle: feed.title,
            feedLanguage:
                Constants.resolveFeedLanguage(feed.id, feed.language),
            feedImageUrl: feed.imageUrl,
            feedUrl: feed.url,
            article: item,
          );
          extraStories.add(
            OverviewStory(
              id: 'extra-col-${ov.stories.length + extraStories.length + 1}',
              titleEn: item.title,
              titleTr: item.title,
              titleEl: item.title,
              narrativeEn: narrative,
              narrativeTr: narrative,
              narrativeEl: narrative,
              imageUrl: item.imageUrl,
              publishDate: item.publishDate,
              topic: item.effectiveTopic,
              sources: [source],
            ),
          );
        }

        if (extraStories.isNotEmpty) {
          ov.stories.addAll(extraStories);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _maxVisibleTopColumns = 40;
          _isLoadingMoreColumns = false;
        });
        _translateVisibleColumnistsIfNeeded();
      }
    }
  }

  FeedItem _buildTopColumnFeedItem(
    OverviewStory story,
    OverviewStorySource source,
    String? activeTranslateLang,
  ) {
    final cached = FeedItemsController.findCachedItemByUrl(source.article.url);
    final sourceLang = Constants.resolveFeedLanguage(
      source.feedId,
      source.feedLanguage,
    );
    final rawSummary = (source.article.summary ?? '').trim();
    final effectiveSummary = rawSummary.isNotEmpty
        ? rawSummary
        : ((cached?.summary ?? '').trim().isNotEmpty
            ? cached!.summary!
            : story.narrativeFor(sourceLang));
    final rawDetail = (source.article.detail ?? '').trim();
    final effectiveDetail =
        rawDetail.isNotEmpty ? rawDetail : (cached?.detail ?? effectiveSummary);
    final rawAuthor = (source.article.author ?? '').trim();
    final effectiveAuthor =
        rawAuthor.isNotEmpty ? rawAuthor : cached?.author;

    final item = FeedItem(
      source.article.title,
      source.article.publishDate,
      effectiveSummary,
      effectiveDetail,
      source.article.imageUrl ?? story.imageUrl ?? cached?.imageUrl,
      source.article.url,
      author: effectiveAuthor,
      isColumnist: true,
    )..feed = source.toFeed();

    TranslateController.seedOverviewTranslations(
      item,
      titleEl: story.titleEl,
      summaryEl: story.narrativeEl,
      titleTr: story.titleTr,
      summaryTr: story.narrativeTr,
      titleEn: story.titleEn,
      summaryEn: story.narrativeEn,
      activeTargetLang: activeTranslateLang,
    );
    return item;
  }

  void _onReconnected() {
    _refreshFromServer(forceRefresh: false);
    if (_columnistsLoadStarted) {
      _refreshColumnistsFromServer(forceRefresh: false);
    }
    _loadLatestData();
  }

  void _onTranslateLanguageChanged() {
    _translateVisibleStoriesIfNeeded();
    if (_columnistsLoadStarted) {
      _translateVisibleColumnistsIfNeeded();
    }
  }

  void _ensureWorldStoriesIncluded() {
    final ov = _overview;
    if (ov == null || ov.stories.length <= 4) return;

    final existingWorldCount =
        ov.stories.where((s) => s.effectiveTopic == 'world').length;
    final latestItems = _latestItemsNotifier.value;
    if (existingWorldCount < 5 && latestItems.isNotEmpty) {
      final existingUrls = <String>{};
      for (final s in ov.stories) {
        for (final src in s.sources) {
          final u = (src.article.url ?? '').trim();
          if (u.isNotEmpty) existingUrls.add(u);
        }
      }

      final worldCandidates = latestItems.where((item) {
        final url = (item.url ?? '').trim();
        if (url.isNotEmpty && existingUrls.contains(url)) return false;
        if (item.feed == null) return false;
        if (item.effectiveTopic != 'world') return false;
        final combined = '${item.title} ${item.summary ?? ''}';
        return !Constants.isCyprusFocusedText(combined);
      }).toList();

      worldCandidates.sort((a, b) {
        final aHasImg = (a.imageUrl ?? '').trim().isNotEmpty ? 1 : 0;
        final bHasImg = (b.imageUrl ?? '').trim().isNotEmpty ? 1 : 0;
        if (aHasImg != bHasImg) return bHasImg.compareTo(aHasImg);
        return b.publishDate.compareTo(a.publishDate);
      });

      final needed = 5 - existingWorldCount;
      final addedFeeds = <String>{};
      var added = 0;

      for (var pass = 0; pass < 2 && added < needed; pass++) {
        for (final item in worldCandidates) {
          if (added >= needed) break;
          final url = (item.url ?? '').trim();
          if (url.isNotEmpty && existingUrls.contains(url)) continue;
          final feed = item.feed!;
          if (pass == 0 && addedFeeds.contains(feed.id)) continue;

          if (url.isNotEmpty) existingUrls.add(url);
          addedFeeds.add(feed.id);

          final narrative = (item.summary ?? '').trim().isNotEmpty
              ? item.summary!.trim()
              : (item.detail ?? item.title).trim();
          final source = OverviewStorySource(
            feedId: feed.id,
            feedTitle: feed.title,
            feedLanguage:
                Constants.resolveFeedLanguage(feed.id, feed.language),
            feedImageUrl: feed.imageUrl,
            feedUrl: feed.url,
            article: item,
          );
          ov.stories.add(
            OverviewStory(
              id: 'world-extra-${ov.stories.length + 1}',
              titleEn: item.title,
              titleTr: item.title,
              titleEl: item.title,
              narrativeEn: narrative,
              narrativeTr: narrative,
              narrativeEl: narrative,
              imageUrl: item.imageUrl,
              publishDate: item.publishDate,
              topic: 'world',
              sources: [source],
            ),
          );
          added++;
        }
      }
    }

    if (latestItems.isNotEmpty) {
      final existingUrls = <String>{};
      for (final s in ov.stories) {
        for (final src in s.sources) {
          final u = (src.article.url ?? '').trim();
          if (u.isNotEmpty) existingUrls.add(u);
        }
      }

      for (final targetTopic in const ['economy', 'tech', 'sports', 'culture']) {
        final existingTopicCount =
            ov.stories.where((s) => s.effectiveTopic == targetTopic).length;
        if (existingTopicCount >= 2) continue;

        final candidates = latestItems.where((item) {
          final url = (item.url ?? '').trim();
          if (url.isNotEmpty && existingUrls.contains(url)) return false;
          if (item.feed == null) return false;
          return item.effectiveTopic == targetTopic;
        }).toList();

        candidates.sort((a, b) {
          final aCyprus = Constants.isCyprusFocusedText(
                  '${a.title} ${a.summary ?? ''}')
              ? 1
              : 0;
          final bCyprus = Constants.isCyprusFocusedText(
                  '${b.title} ${b.summary ?? ''}')
              ? 1
              : 0;
          if (aCyprus != bCyprus) return bCyprus.compareTo(aCyprus);
          final aHasImg = (a.imageUrl ?? '').trim().isNotEmpty ? 1 : 0;
          final bHasImg = (b.imageUrl ?? '').trim().isNotEmpty ? 1 : 0;
          if (aHasImg != bHasImg) return bHasImg.compareTo(aHasImg);
          return b.publishDate.compareTo(a.publishDate);
        });

        final neededCount = 2 - existingTopicCount;
        final addedFeeds = <String>{};
        var addedCount = 0;

        for (var pass = 0; pass < 2 && addedCount < neededCount; pass++) {
          for (final item in candidates) {
            if (addedCount >= neededCount) break;
            final url = (item.url ?? '').trim();
            if (url.isNotEmpty && existingUrls.contains(url)) continue;
            final feed = item.feed!;
            if (pass == 0 && addedFeeds.contains(feed.id)) continue;

            if (url.isNotEmpty) existingUrls.add(url);
            addedFeeds.add(feed.id);

            final narrative = (item.summary ?? '').trim().isNotEmpty
                ? item.summary!.trim()
                : (item.detail ?? item.title).trim();
            final source = OverviewStorySource(
              feedId: feed.id,
              feedTitle: feed.title,
              feedLanguage:
                  Constants.resolveFeedLanguage(feed.id, feed.language),
              feedImageUrl: feed.imageUrl,
              feedUrl: feed.url,
              article: item,
            );
            ov.stories.add(
              OverviewStory(
                id: '$targetTopic-extra-${ov.stories.length + 1}',
                titleEn: item.title,
                titleTr: item.title,
                titleEl: item.title,
                narrativeEn: narrative,
                narrativeTr: narrative,
                narrativeEl: narrative,
                imageUrl: item.imageUrl,
                publishDate: item.publishDate,
                topic: targetTopic,
                sources: [source],
              ),
            );
            addedCount++;
          }
        }
      }
    }

    ov.orderCyprusFirstThenWorld(topCyprusCount: 15, topWorldCount: 5);
  }

  void _translateVisibleStoriesIfNeeded() {
    if (ConnectivityController.instance.isOffline) return;
    final ov = _overview;
    if (ov == null || ov.stories.isEmpty) return;
    final targetLang = Constants.overviewTranslateLanguageNotifier.value;
    final activeTopic = Constants.selectedTopicNotifier.value;
    final visibleSlice = activeTopic == 'all'
        ? ov.stories.take(_maxVisibleTopStories).toList()
        : ov.stories
            .where((s) => s.effectiveTopic == activeTopic)
            .toList();
    if (targetLang != null) {
      TranslateController.ensureOverviewStoriesTranslated(
        visibleSlice,
        targetLang,
        onUpdated: () {
          if (mounted) {
            setState(() {});
          }
        },
      ).then((_) {
        PodcastPlaybackController.instance.onStoriesUpdated();
      });
    }

    // Also ensure the 8 podcast stories (6 Cyprus + 2 World) are translated for
    // the current UI language so the podcast script can speak them immediately.
    final podcastLang = Constants.currentLanguage;
    final podcastSlice = ov.podcastStories;
    if (podcastSlice.any((s) => s.needsTranslationFor(podcastLang))) {
      TranslateController.ensureOverviewStoriesTranslated(
        podcastSlice,
        podcastLang,
        onUpdated: () {
          if (mounted) {
            setState(() {});
          }
        },
      ).then((_) {
        PodcastPlaybackController.instance.onStoriesUpdated();
      });
    }
  }

  Future<void> _loadInitial() async {
    final cachedLoader = widget.loadCachedCallback ?? _controller.readStored;
    final cached = await cachedLoader();
    if (cached != null && cached.stories.isNotEmpty && mounted) {
      setState(() {
        _overview = cached;
        _ensureWorldStoriesIncluded();
        _isLoading = false;
      });
      _translateVisibleStoriesIfNeeded();
    }
    await _refreshFromServer(forceRefresh: false);
  }

  Future<void> _refreshFromServer({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        if (_overview != null) {
          _isRefreshing = true;
        } else {
          _isLoading = true;
        }
      });
    }

    NewsOverview? fresh;
    try {
      final serverLoader = widget.loadServerCallback ?? _controller.read;
      fresh = await serverLoader(refresh: forceRefresh);
    } catch (_) {
      fresh = null;
    }
    if (!mounted) return;

    setState(() {
      if (fresh != null && fresh.stories.isNotEmpty) {
        _overview = fresh;
        _ensureWorldStoriesIncluded();
      }
      _isLoading = false;
      _isRefreshing = false;
      _isInitialRefreshSettled = true;
    });
    _translateVisibleStoriesIfNeeded();
  }

  List<OverviewStorySource> _visibleSourcesFor(OverviewStory story) {
    return story.sources
        .where(
          (s) => Constants.matchesSourceLanguageOnly(s.feedId, s.feedLanguage),
        )
        .toList();
  }

  bool _matchesVisibleLatestFilter(FeedItem item) {
    final matchesSource = item.feed == null ||
        Constants.matchesSourceLanguage(
          item.feed?.id,
          item.feed?.language,
        );
    if (!matchesSource) return false;
    return Constants.matchesSelectedTopic(item.effectiveTopic);
  }

  Map<String, int>? _computeSourceCounts(bool isTopMode) {
    final seenByLang = <String, Set<String>>{
      'el': <String>{},
      'tr': <String>{},
      'en': <String>{},
    };
    final seenAll = <String>{};
    if (isTopMode) {
      final ov = _overview;
      if (ov == null || ov.stories.isEmpty) return null;
      for (final story in ov.stories.take(_maxVisibleTopStories)) {
        if (!Constants.matchesSelectedTopic(story.effectiveTopic)) continue;
        for (final s in story.sources) {
          final feedId = s.feedId.trim().toLowerCase();
          if (feedId.isEmpty || !Constants.isFeedVisible(feedId)) continue;
          final lang = Constants.resolveFeedLanguage(feedId, s.feedLanguage);
          seenByLang[lang]?.add(feedId);
          seenAll.add(feedId);
        }
      }
    } else {
      final list = _latestItemsNotifier.value;
      if (list.isEmpty) return null;
      for (final item in list) {
        final feedId = item.feed?.id.trim().toLowerCase();
        if (feedId == null ||
            feedId.isEmpty ||
            !Constants.isFeedVisible(feedId)) {
          continue;
        }
        final lang = Constants.resolveFeedLanguage(feedId, item.feed?.language);
        seenByLang[lang]?.add(feedId);
        seenAll.add(feedId);
      }
    }
    if (seenAll.isEmpty) return null;
    return <String, int>{
      'all': seenAll.length,
      'el': seenByLang['el']!.length,
      'tr': seenByLang['tr']!.length,
      'en': seenByLang['en']!.length,
    };
  }

  Map<String, int>? _computeTopicCounts(bool isTopMode) {
    final counts = <String, int>{
      for (final code in Constants.TOPIC_CODES) code: 0,
    };
    if (isTopMode) {
      final ov = _overview;
      if (ov == null || ov.stories.isEmpty) return null;
      var total = 0;
      for (final story in ov.stories) {
        if (_visibleSourcesFor(story).isEmpty) continue;
        final t = story.effectiveTopic;
        counts[t] = (counts[t] ?? 0) + 1;
        total++;
      }
      if (total == 0) return null;
      counts['all'] = total;
      return counts;
    } else {
      final list = _latestItemsNotifier.value;
      if (list.isEmpty) return null;
      var total = 0;
      for (final item in list) {
        final matchesSource = item.feed == null ||
            Constants.matchesSourceLanguage(
              item.feed?.id,
              item.feed?.language,
            );
        if (!matchesSource) continue;
        final t = item.effectiveTopic;
        counts[t] = (counts[t] ?? 0) + 1;
        total++;
      }
      if (total == 0) return null;
      counts['all'] = total;
      return counts;
    }
  }

  Map<String, int>? _computeNewspaperCounts() {
    final list = _latestItemsNotifier.value;
    if (list.isEmpty) return null;
    final counts = <String, int>{'all': 0};
    var total = 0;
    for (final item in list) {
      final feedId = item.feed?.id.trim().toLowerCase();
      if (feedId == null || feedId.isEmpty) continue;
      if (!Constants.matchesSourceLanguageOnly(feedId, item.feed?.language)) {
        continue;
      }
      if (!Constants.matchesSelectedTopic(item.effectiveTopic)) continue;
      counts[feedId] = (counts[feedId] ?? 0) + 1;
      total++;
    }
    if (total == 0) return null;
    counts['all'] = total;
    return counts;
  }

  Future<void> _loadMoreTopStories() async {
    if (_maxVisibleTopStories >= 40 || _isLoadingMoreStories) return;
    final ov = _overview;
    if (ov == null) return;

    setState(() {
      _isLoadingMoreStories = true;
    });

    try {
      final minSpinnerDelay =
          Future<void>.delayed(const Duration(milliseconds: 650));
      var latestItems = _latestItemsNotifier.value;
      if (latestItems.isEmpty) {
        latestItems = await _loadLatestCachedData() ?? const [];
      }
      if (latestItems.isEmpty) {
        latestItems = await _loadLatestData() ?? const [];
      }
      await minSpinnerDelay;

      if (ov.stories.length < 40 && latestItems.isNotEmpty) {
        final existingUrls = <String>{};
        for (final s in ov.stories) {
          for (final src in s.sources) {
            final u = (src.article.url ?? '').trim();
            if (u.isNotEmpty) existingUrls.add(u);
          }
        }

        final extraStories = <OverviewStory>[];
        for (final item in latestItems) {
          if (ov.stories.length + extraStories.length >= 40) break;
          final url = (item.url ?? '').trim();
          if (url.isNotEmpty && existingUrls.contains(url)) continue;
          final feed = item.feed;
          if (feed == null) continue;
          if (url.isNotEmpty) existingUrls.add(url);

          final narrative = (item.summary ?? '').trim().isNotEmpty
              ? item.summary!.trim()
              : (item.detail ?? '').trim();
          final source = OverviewStorySource(
            feedId: feed.id,
            feedTitle: feed.title,
            feedLanguage:
                Constants.resolveFeedLanguage(feed.id, feed.language),
            feedImageUrl: feed.imageUrl,
            feedUrl: feed.url,
            article: item,
          );
          extraStories.add(
            OverviewStory(
              id: 'extra-${ov.stories.length + extraStories.length + 1}',
              titleEn: item.title,
              titleTr: item.title,
              titleEl: item.title,
              narrativeEn: narrative,
              narrativeTr: narrative,
              narrativeEl: narrative,
              imageUrl: item.imageUrl,
              publishDate: item.publishDate,
              topic: item.effectiveTopic,
              sources: [source],
            ),
          );
        }

        if (extraStories.isNotEmpty) {
          ov.stories.addAll(extraStories);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _maxVisibleTopStories = 40;
          _isLoadingMoreStories = false;
        });
        _translateVisibleStoriesIfNeeded();
      }
    }
  }

  Future<List<FeedItem>?> _loadLatestCachedData() async {
    final feeds = await _feedItemsController.readRecentStored();
    final items = _extractSortedLatestItems(feeds);
    if (items != null && items.isNotEmpty) {
      _latestItemsNotifier.value = items;
      if (_overview != null && mounted) {
        setState(() {
          _ensureWorldStoriesIncluded();
        });
        _translateVisibleStoriesIfNeeded();
      }
    }
    return items;
  }

  Future<List<FeedItem>?> _loadLatestData() async {
    final feeds = await _feedItemsController.readRecent();
    final items = _extractSortedLatestItems(feeds);
    if (items != null) {
      _latestItemsNotifier.value = items;
      if (_overview != null && mounted) {
        setState(() {
          _ensureWorldStoriesIncluded();
        });
        _translateVisibleStoriesIfNeeded();
      }
    }
    return items;
  }

  List<FeedItem>? _extractSortedLatestItems(List<dynamic>? feeds) {
    if (feeds == null) {
      return null;
    }

    final feedItems = <FeedItem>[];
    for (final feed in feeds) {
      if (feed.items != null) {
        for (final item in feed.items!) {
          if (!item.isColumnist) {
            feedItems.add(item);
          }
        }
      }
    }
    feedItems.sort((a, b) => b.publishDate.compareTo(a.publishDate));
    return feedItems;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Constants.newsViewModeNotifier,
        Constants.topTabModeNotifier,
        Constants.languageNotifier,
      ]),
      builder: (context, _) {
        final mode = Constants.newsViewModeNotifier.value;
        final isTopMode = mode != 'latest';
        final isTopColumns =
            isTopMode && Constants.topTabModeNotifier.value == 'columns';
        final isTopStories = isTopMode && !isTopColumns;
        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            titleSpacing: 4,
            title: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Transform.scale(
                        scale: 1.14,
                        child: Image.asset(
                          'assets/launcher/icon.png',
                          width: 38,
                          height: 38,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Constants.APP_NAME,
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              ValueListenableBuilder<bool>(
                valueListenable:
                    NotificationsController.instance.enabledNotifier,
                builder: (context, enabled, _) {
                  return IconButton(
                    tooltip: Constants.NOTIFICATIONS_TITLE,
                    icon: Icon(
                      enabled
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_none_rounded,
                      size: 22,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsView(),
                        ),
                      );
                    },
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.only(left: 2, right: 12),
                child: Center(
                  child: isTopMode
                      ? const OverviewLanguageSelector(lightOnDark: true)
                      : BulkTranslateIconButton(
                          controller: _bulkTranslateController,
                          itemFilter: _matchesVisibleLatestFilter,
                          lightOnDark: true,
                        ),
                ),
              ),
            ],
          ),
          drawer: const AppDrawer(),
          body: Column(
            children: [
              const OfflineBanner(),
              const PwaInstallBanner(),
              const NotificationsOptInBanner(),
              ListenableBuilder(
                listenable: Listenable.merge([
                  Constants.sourceLanguageNotifier,
                  Constants.selectedFeedIdNotifier,
                  Constants.hiddenFeedsNotifier,
                  Constants.selectedTopicNotifier,
                  _latestItemsNotifier,
                ]),
                builder: (context, _) => UnifiedNewsFilterBar(
                  leadingWidget: isTopMode
                      ? TopModeSegmentedControl(
                          modeNotifier: Constants.topTabModeNotifier,
                        )
                      : null,
                  showSourceFilter: !isTopMode,
                  showNewspaperSelector: !isTopMode,
                  showTopicChips: !isTopColumns,
                  countsBySource: _computeSourceCounts(isTopMode),
                  countsByNewspaper:
                      !isTopMode ? _computeNewspaperCounts() : null,
                  countsByTopic:
                      isTopColumns ? null : _computeTopicCounts(isTopMode),
                ),
              ),
              if (isTopStories && (_isRefreshing || _isLoadingMoreStories))
                const LinearProgressIndicator(minHeight: 2),
              if (isTopColumns &&
                  (_isRefreshingColumnists || _isLoadingMoreColumns))
                const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: isTopStories
                    ? _buildBody(context)
                    : (isTopColumns
                        ? _buildTopColumnsBody(context)
                        : FeedItemsList(
                            loadDataStorageCallback: _loadLatestCachedData,
                            loadDataCallback: _loadLatestData,
                            wideTile: true,
                            bulkController: _bulkTranslateController,
                            bannerText: Constants.RECENT_NEWS_BANNER,
                            customFilter: (item) =>
                                Constants.matchesSelectedTopic(
                              item.effectiveTopic,
                            ),
                            extraListenable: Constants.selectedTopicNotifier,
                          )),
              ),
            ],
          ),
          bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: 0),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading && _overview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CenteredProgressIndicator(),
              const SizedBox(height: 14),
              Text(
                Constants.OVERVIEW_LOADING,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.blueGrey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final overview = _overview;
    if (overview == null || overview.stories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                Constants.OVERVIEW_EMPTY,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _refreshFromServer(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        Constants.languageNotifier,
        Constants.showOriginalNotifier,
        Constants.overviewTranslateLanguageNotifier,
        Constants.sourceLanguageNotifier,
        Constants.hiddenFeedsNotifier,
        Constants.selectedTopicNotifier,
        Constants.feedbackPromptDismissedNotifier,
      ]),
      builder: (context, _) {
        final activeTranslateLang =
            Constants.overviewTranslateLanguageNotifier.value;
        final bannerLang = Constants.currentLanguage;
        final visibleStories = <(OverviewStory, List<OverviewStorySource>)>[];

        final candidateStories =
            Constants.selectedTopicNotifier.value == 'all'
                ? overview.stories.take(_maxVisibleTopStories)
                : overview.stories;
        for (final story in candidateStories) {
          final sources = _visibleSourcesFor(story);
          if (sources.isNotEmpty &&
              Constants.matchesSelectedTopic(story.effectiveTopic)) {
            visibleStories.add((story, sources));
          }
        }

        if (visibleStories.isEmpty) {
          return Center(
            child: Text(
              Constants.NO_NEWS_FOUND,
              style: TextStyle(fontSize: 15, color: Colors.blueGrey.shade600),
            ),
          );
        }

        final showFeedbackCard =
            !Constants.feedbackPromptDismissedNotifier.value;
        final feedbackListIndex =
            2 + (visibleStories.length >= 10 ? 10 : visibleStories.length);

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (_maxVisibleTopStories < 40 &&
                !_isLoadingMoreStories &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 250) {
              _loadMoreTopStories();
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => _refreshFromServer(forceRefresh: false),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  itemCount: visibleStories.length +
                      2 +
                      (showFeedbackCard ? 1 : 0) +
                      (_isLoadingMoreStories ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return PageIntroBanner(
                        text: Constants.TOP_STORIES_BANNER,
                        icon: Icons.auto_awesome_rounded,
                      );
                    }
                    if (index == 1) {
                      return TopStoriesPodcastCard(
                        overview: overview,
                        defaultLanguage: bannerLang,
                        isLoadingLatest: !_isInitialRefreshSettled,
                      );
                    }
                    if (showFeedbackCard && index == feedbackListIndex) {
                      return const FeedbackPromptCard();
                    }
                    final storyIdx =
                        (showFeedbackCard && index > feedbackListIndex)
                            ? index - 3
                            : index - 2;
                    if (storyIdx >= visibleStories.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color(0xFF0F2942),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              Constants.LOADING_MORE,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final (story, sources) = visibleStories[storyIdx];
                    final card = OverviewStoryCard(
                      story: story,
                      sources: sources,
                      activeTranslateLanguage: activeTranslateLang,
                    );
                    if (storyIdx >= 20) {
                      return TweenAnimationBuilder<double>(
                        key: ValueKey('anim-${story.id}'),
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) => Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 18 * (1.0 - value)),
                            child: child,
                          ),
                        ),
                        child: card,
                      );
                    }
                    return card;
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopColumnsBody(BuildContext context) {
    if (_isLoadingColumnists && _columnistsOverview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CenteredProgressIndicator(),
              const SizedBox(height: 14),
              Text(
                Constants.OVERVIEW_LOADING,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.blueGrey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final overview = _columnistsOverview;
    if (overview == null || overview.stories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                Constants.OVERVIEW_EMPTY,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () =>
                    _refreshColumnistsFromServer(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        Constants.languageNotifier,
        Constants.showOriginalNotifier,
        Constants.overviewTranslateLanguageNotifier,
        Constants.sourceLanguageNotifier,
        Constants.hiddenFeedsNotifier,
      ]),
      builder: (context, _) {
        final activeTranslateLang =
            Constants.overviewTranslateLanguageNotifier.value;
        final visibleStories = <(OverviewStory, List<OverviewStorySource>)>[];

        for (final story in overview.stories.take(_maxVisibleTopColumns)) {
          final sources = _visibleSourcesFor(story);
          if (sources.isNotEmpty) {
            visibleStories.add((story, sources));
          }
        }

        if (visibleStories.isEmpty) {
          return Center(
            child: Text(
              Constants.NO_NEWS_FOUND,
              style: TextStyle(fontSize: 15, color: Colors.blueGrey.shade600),
            ),
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (_maxVisibleTopColumns < 40 &&
                !_isLoadingMoreColumns &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 250) {
              _loadMoreTopColumns();
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => _refreshColumnistsFromServer(forceRefresh: false),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  itemCount: visibleStories.length +
                      1 +
                      (_isLoadingMoreColumns ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return PageIntroBanner(
                        text: Constants.TOP_COLUMNS_BANNER,
                        icon: Icons.auto_awesome_rounded,
                      );
                    }
                    final storyIdx = index - 1;
                    if (storyIdx >= visibleStories.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color(0xFF0F2942),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              Constants.LOADING_MORE,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final (story, sources) = visibleStories[storyIdx];
                    final item = _buildTopColumnFeedItem(
                      story,
                      sources.first,
                      activeTranslateLang,
                    );
                    final tile = FeedItemListTileWide(item: item);
                    if (storyIdx >= 20) {
                      return TweenAnimationBuilder<double>(
                        key: ValueKey('anim-col-${story.id}'),
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) => Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 18 * (1.0 - value)),
                            child: child,
                          ),
                        ),
                        child: tile,
                      );
                    }
                    return tile;
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class OverviewLanguageSelector extends StatelessWidget {
  final bool lightOnDark;

  const OverviewLanguageSelector({super.key, this.lightOnDark = false});

  @override
  Widget build(BuildContext context) {
    return AppLanguageButton(lightOnDark: lightOnDark);
  }
}

class OverviewStoryCard extends StatelessWidget {
  final OverviewStory story;
  final List<OverviewStorySource> sources;
  final String? activeTranslateLanguage;

  const OverviewStoryCard({
    super.key,
    required this.story,
    required this.sources,
    required this.activeTranslateLanguage,
  });

  @override
  Widget build(BuildContext context) {
    final sourceLang = story.majorityLanguage(sources);
    final effectiveLang = activeTranslateLanguage ?? sourceLang;
    final title = story.titleFor(effectiveLang);
    final narrative = story.narrativeFor(effectiveLang);
    final resolvedImage = Constants.resolveImageUrl(story.imageUrl);
    final time = timeago.format(
      story.publishDate,
      locale: Constants.currentLanguage,
    );
    final shareItem = FeedItem(
      title,
      story.publishDate,
      narrative,
      narrative,
      story.imageUrl,
      sources.isNotEmpty ? sources.first.article.url : null,
    );

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
      ),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OverviewStoryView(story: story),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  TopicBadgePill(
                    topicCode: story.effectiveTopic,
                  ),
                  const Spacer(),
                  Icon(
                    Icons.schedule_rounded,
                    size: 13,
                    color: Colors.blueGrey.shade500,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.blueGrey.shade600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                            height: 1.35,
                          ),
                        ),
                        if (narrative.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            narrative,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.blueGrey.shade700,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (resolvedImage.isNotEmpty) ...[
                    const SizedBox(width: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 124,
                        height: 92,
                        child: kIsWeb
                            ? Image.network(
                                resolvedImage,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const SizedBox.shrink(),
                              )
                            : CachedNetworkImage(
                                imageUrl: resolvedImage,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) =>
                                    const SizedBox.shrink(),
                              ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final source in sources)
                          _NewspaperStoryChip(
                            source: source,
                            overrideTopic: story.effectiveTopic,
                          ),
                      ],
                    ),
                  ),
                  ShareIconButton(item: shareItem, compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewspaperStoryChip extends StatelessWidget {
  final OverviewStorySource source;
  final String? overrideTopic;

  const _NewspaperStoryChip({
    required this.source,
    this.overrideTopic,
  });

  @override
  Widget build(BuildContext context) {
    final feed = source.toFeed();

    return Tooltip(
      message: source.feedTitle,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => openOverviewSource(
            context,
            source,
            overrideTopic: overrideTopic,
          ),
          child: FeedImage(
            item: feed,
            width: 68,
            height: 28,
            compact: true,
          ),
        ),
      ),
    );
  }
}
