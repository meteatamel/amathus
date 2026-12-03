import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/notifications_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/controllers/weather_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/models/weather.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/bottom_nav_bar.dart';
import 'package:amathus/views/common/cyprus_weather_card.dart';
import 'package:amathus/views/common/drawer.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/feedback_prompt_card.dart';
import 'package:amathus/views/common/feeditems_list.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/progress_indicator.dart';
import 'package:amathus/views/common/pwa_install.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/top_stories_podcast_card.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:amathus/views/notifications_view.dart';
import 'package:amathus/views/overview_story_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

export 'package:amathus/views/overview_story_view.dart'
    show OverviewStoryView, openOverviewSource;

const int kTopStoriesPageSize = 20;
const int kMaxVisibleTopStoriesCap = 80;

int nextVisibleTopStoriesLimit({
  required int currentLimit,
  required int availableCount,
  int pageSize = kTopStoriesPageSize,
  int maxCap = kMaxVisibleTopStoriesCap,
}) {
  final effectiveCap = availableCount < maxCap ? availableCount : maxCap;
  if (effectiveCap <= 0) return currentLimit;
  if (currentLimit >= effectiveCap) return effectiveCap;
  final next = currentLimit + pageSize;
  return next > effectiveCap ? effectiveCap : next;
}

class TopTimelineEntry {
  final OverviewStory? newsStory;
  final List<OverviewStorySource>? newsSources;
  final OverviewStory? columnStory;
  final List<OverviewStorySource>? columnSources;
  final FeedItem? fallbackColumnItem;

  const TopTimelineEntry.news(OverviewStory story, List<OverviewStorySource> sources)
      : newsStory = story,
        newsSources = sources,
        columnStory = null,
        columnSources = null,
        fallbackColumnItem = null;

  const TopTimelineEntry.columnOverview(
    OverviewStory story,
    List<OverviewStorySource> sources,
  )   : newsStory = null,
        newsSources = null,
        columnStory = story,
        columnSources = sources,
        fallbackColumnItem = null;

  const TopTimelineEntry.columnFallback(FeedItem item)
      : newsStory = null,
        newsSources = null,
        columnStory = null,
        columnSources = null,
        fallbackColumnItem = item;

  bool get isColumn => columnStory != null || fallbackColumnItem != null;
}

List<T> balanceColumnsByLanguage<T>(
  List<T> items,
  String Function(T item) languageOf,
) {
  if (items.length <= 1) return List<T>.from(items);
  final buckets = <String, List<T>>{
    'tr': <T>[],
    'el': <T>[],
    'en': <T>[],
  };
  final other = <T>[];
  for (final item in items) {
    final lang = languageOf(item).trim().toLowerCase();
    final bucket = buckets[lang];
    if (bucket != null) {
      bucket.add(item);
    } else {
      other.add(item);
    }
  }

  final orderedBuckets = <List<T>>[
    buckets['tr']!,
    buckets['el']!,
    buckets['en']!,
    if (other.isNotEmpty) other,
  ];
  final indices = List<int>.filled(orderedBuckets.length, 0);
  final result = <T>[];
  var remaining = items.length;
  while (remaining > 0) {
    var progressed = false;
    for (var b = 0; b < orderedBuckets.length; b++) {
      final bucket = orderedBuckets[b];
      if (indices[b] < bucket.length) {
        result.add(bucket[indices[b]++]);
        remaining--;
        progressed = true;
      }
    }
    if (!progressed) break;
  }
  return result;
}

List<TopTimelineEntry> buildInterleavedTopEntries({
  required List<(OverviewStory, List<OverviewStorySource>)> newsStories,
  required List<(OverviewStory, List<OverviewStorySource>)> columnStories,
  required List<FeedItem> fallbackColumns,
  int newsPerColumn = 4,
}) {
  final entries = <TopTimelineEntry>[];
  final useOverviewColumns = columnStories.isNotEmpty;
  final balancedOverviewColumns = useOverviewColumns
      ? balanceColumnsByLanguage<(OverviewStory, List<OverviewStorySource>)>(
          columnStories,
          (pair) => pair.$1.majorityLanguage(pair.$2),
        )
      : const <(OverviewStory, List<OverviewStorySource>)>[];
  final balancedFallbackColumns = !useOverviewColumns
      ? balanceColumnsByLanguage<FeedItem>(
          fallbackColumns,
          (item) => Constants.resolveFeedLanguage(
            item.feed?.id,
            item.feed?.language,
          ),
        )
      : const <FeedItem>[];
  final totalColumns = useOverviewColumns
      ? balancedOverviewColumns.length
      : balancedFallbackColumns.length;
  var colIdx = 0;

  for (var i = 0; i < newsStories.length; i++) {
    final (story, sources) = newsStories[i];
    entries.add(TopTimelineEntry.news(story, sources));
    if ((i + 1) % newsPerColumn == 0 && colIdx < totalColumns) {
      if (useOverviewColumns) {
        final (colStory, colSources) = balancedOverviewColumns[colIdx];
        entries.add(TopTimelineEntry.columnOverview(colStory, colSources));
      } else {
        entries.add(
          TopTimelineEntry.columnFallback(balancedFallbackColumns[colIdx]),
        );
      }
      colIdx++;
    }
  }
  return entries;
}

class OverviewView extends StatefulWidget {
  final Future<NewsOverview?> Function()? loadCachedCallback;
  final Future<NewsOverview?> Function({bool refresh})? loadServerCallback;
  final Future<NewsOverview?> Function()? loadCachedColumnistsCallback;
  final Future<NewsOverview?> Function({bool refresh})?
      loadServerColumnistsCallback;
  final Future<List<FeedItem>?> Function()? loadFallbackColumnistsCallback;
  final Future<WeatherSnapshot?> Function({bool refresh})? loadWeatherCallback;

  const OverviewView({
    super.key,
    this.loadCachedCallback,
    this.loadServerCallback,
    this.loadCachedColumnistsCallback,
    this.loadServerColumnistsCallback,
    this.loadFallbackColumnistsCallback,
    this.loadWeatherCallback,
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
  final WeatherController _weatherController = WeatherController();
  final ValueNotifier<List<FeedItem>> _latestItemsNotifier =
      ValueNotifier<List<FeedItem>>(const []);
  NewsOverview? _overview;
  WeatherSnapshot? _weather;
  bool _isWeatherLoading = false;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isInitialRefreshSettled = false;
  int _maxVisibleTopStories = 20;
  bool _isLoadingMoreStories = false;

  NewsOverview? _columnistsOverview;
  List<FeedItem> _fallbackColumnItems = const [];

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
    }
    Constants.overviewTranslateLanguageNotifier
        .addListener(_onTranslateLanguageChanged);
    Constants.selectedTopicNotifier.addListener(_onTranslateLanguageChanged);
    ConnectivityController.instance.addReconnectListener(_onReconnected);
    ConnectivityController.instance.syncBrowserStatus();
    _loadLatestCachedData();
    if (widget.loadServerCallback == null) {
      _loadLatestData();
    }
    _loadInitial();
    if (widget.loadServerCallback == null ||
        widget.loadWeatherCallback != null) {
      _loadWeather();
    }
    if (widget.loadServerCallback == null ||
        widget.loadCachedColumnistsCallback != null ||
        widget.loadServerColumnistsCallback != null ||
        widget.loadFallbackColumnistsCallback != null) {
      _loadInitialColumnists();
    }
  }

  Future<void> _loadWeather({bool refresh = false}) async {
    if (widget.loadWeatherCallback == null &&
        _weatherController.memoryCached != null &&
        !refresh) {
      if (mounted) {
        setState(() {
          _weather = _weatherController.memoryCached;
          _isWeatherLoading = false;
        });
      }
    } else if (mounted && _weather == null) {
      setState(() {
        _isWeatherLoading = true;
      });
    }

    if (widget.loadWeatherCallback == null && _weather == null) {
      try {
        final stored = await _weatherController.readStored();
        if (stored != null && stored.cities.isNotEmpty && mounted) {
          setState(() {
            _weather = stored;
            _isWeatherLoading = false;
          });
        }
      } catch (_) {}
    }

    try {
      final loader = widget.loadWeatherCallback ?? _weatherController.read;
      final fresh = await loader(refresh: refresh);
      if (mounted) {
        setState(() {
          if (fresh != null && fresh.cities.isNotEmpty) {
            _weather = fresh;
          }
          _isWeatherLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isWeatherLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    Constants.overviewTranslateLanguageNotifier
        .removeListener(_onTranslateLanguageChanged);
    Constants.selectedTopicNotifier.removeListener(_onTranslateLanguageChanged);
    ConnectivityController.instance.removeReconnectListener(_onReconnected);
    _latestItemsNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadInitialColumnists() async {
    if (widget.loadCachedColumnistsCallback != null ||
        widget.loadServerColumnistsCallback != null ||
        widget.loadServerCallback == null) {
      final cachedLoader = widget.loadCachedColumnistsCallback ??
          _columnistsOverviewController.readStored;
      try {
        final cached = await cachedLoader();
        if (cached != null && cached.stories.isNotEmpty && mounted) {
          setState(() {
            _columnistsOverview = cached;
          });
          _translateVisibleColumnistsIfNeeded();
        }
      } catch (_) {}
      await _refreshColumnistsFromServer(forceRefresh: false);
    }
    if ((_columnistsOverview == null ||
            _columnistsOverview!.stories.isEmpty) &&
        mounted) {
      await _loadFallbackColumnists();
    }
  }

  Future<void> _refreshColumnistsFromServer({bool forceRefresh = false}) async {
    NewsOverview? fresh;
    try {
      final serverLoader = widget.loadServerColumnistsCallback ??
          _columnistsOverviewController.read;
      fresh = await serverLoader(refresh: forceRefresh);
    } catch (_) {
      fresh = null;
    }
    if (!mounted) return;

    if (fresh != null && fresh.stories.isNotEmpty) {
      setState(() {
        _columnistsOverview = fresh;
      });
      _translateVisibleColumnistsIfNeeded();
    }
  }

  Future<void> _loadFallbackColumnists() async {
    List<FeedItem>? items;
    try {
      if (widget.loadFallbackColumnistsCallback != null) {
        items = await widget.loadFallbackColumnistsCallback!();
      } else if (widget.loadServerCallback == null) {
        final storedFeeds = await _feedItemsController.readColumnistsStored();
        items = _extractSortedColumnistItems(storedFeeds);
        if (items != null && items.isNotEmpty && mounted) {
          setState(() {
            _fallbackColumnItems = items!;
          });
        }
        final freshFeeds = await _feedItemsController.readColumnists();
        final freshItems = _extractSortedColumnistItems(freshFeeds);
        if (freshItems != null && freshItems.isNotEmpty) {
          items = freshItems;
        }
      }
    } catch (_) {
      items = null;
    }
    if (!mounted || items == null || items.isEmpty) return;
    setState(() {
      _fallbackColumnItems = items!;
    });
  }

  List<FeedItem>? _extractSortedColumnistItems(List<dynamic>? feeds) {
    if (feeds == null) return null;
    final items = <FeedItem>[];
    for (final feed in feeds) {
      if (feed.items != null) {
        for (final item in feed.items!) {
          if (item.isColumnist) {
            items.add(item);
          }
        }
      }
    }
    items.sort((a, b) => b.publishDate.compareTo(a.publishDate));
    return items;
  }

  void _translateVisibleColumnistsIfNeeded() {
    if (ConnectivityController.instance.isOffline) return;
    final ov = _columnistsOverview;
    final targetLang = Constants.overviewTranslateLanguageNotifier.value;
    if (ov == null || ov.stories.isEmpty || targetLang == null) return;
    final targetColumns = (_maxVisibleTopStories ~/ 4) + 4;
    final visibleSlice = ov.stories.take(targetColumns).toList();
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

  void _onReconnected() {
    _refreshFromServer(forceRefresh: false);
    _refreshColumnistsFromServer(forceRefresh: false);
    _loadLatestData();
  }

  void _onTranslateLanguageChanged() {
    _translateVisibleStoriesIfNeeded();
    _translateVisibleColumnistsIfNeeded();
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
        .where((s) => Constants.isFeedVisible(s.feedId))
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
    if (_maxVisibleTopStories >= kMaxVisibleTopStoriesCap ||
        _isLoadingMoreStories) {
      return;
    }
    final ov = _overview;
    if (ov == null) return;

    final targetLimit = (_maxVisibleTopStories + kTopStoriesPageSize)
        .clamp(kTopStoriesPageSize, kMaxVisibleTopStoriesCap);

    setState(() {
      _isLoadingMoreStories = true;
    });

    try {
      final minSpinnerDelay =
          Future<void>.delayed(const Duration(milliseconds: 650));
      var latestItems = _latestItemsNotifier.value;
      if (ov.stories.length < targetLimit && latestItems.isEmpty) {
        latestItems = await _loadLatestCachedData() ?? const [];
      }
      if (ov.stories.length < targetLimit && latestItems.isEmpty) {
        latestItems = await _loadLatestData() ?? const [];
      }
      await minSpinnerDelay;

      if (ov.stories.length < targetLimit && latestItems.isNotEmpty) {
        final existingUrls = <String>{};
        for (final s in ov.stories) {
          for (final src in s.sources) {
            final u = (src.article.url ?? '').trim();
            if (u.isNotEmpty) existingUrls.add(u);
          }
        }

        final extraStories = <OverviewStory>[];
        for (final item in latestItems) {
          if (ov.stories.length + extraStories.length >= targetLimit) break;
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
          _maxVisibleTopStories = nextVisibleTopStoriesLimit(
            currentLimit: _maxVisibleTopStories,
            availableCount: ov.stories.length,
          );
          _isLoadingMoreStories = false;
        });
        _translateVisibleStoriesIfNeeded();
        _translateVisibleColumnistsIfNeeded();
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
        Constants.languageNotifier,
      ]),
      builder: (context, _) {
        final mode = Constants.newsViewModeNotifier.value;
        final isTopMode = mode != 'latest';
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
                  showSourceFilter: !isTopMode,
                  showNewspaperSelector: !isTopMode,
                  countsBySource: _computeSourceCounts(isTopMode),
                  countsByNewspaper:
                      !isTopMode ? _computeNewspaperCounts() : null,
                  countsByTopic: _computeTopicCounts(isTopMode),
                ),
              ),
              if (isTopMode && (_isRefreshing || _isLoadingMoreStories))
                const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: isTopMode
                    ? _buildBody(context)
                    : FeedItemsList(
                        loadDataStorageCallback: _loadLatestCachedData,
                        loadDataCallback: _loadLatestData,
                        wideTile: true,
                        bulkController: _bulkTranslateController,
                        bannerText: Constants.RECENT_NEWS_BANNER,
                        customFilter: (item) => Constants.matchesSelectedTopic(
                          item.effectiveTopic,
                        ),
                        extraListenable: Constants.selectedTopicNotifier,
                      ),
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

        final visibleColumnStories =
            <(OverviewStory, List<OverviewStorySource>)>[];
        final colOverview = _columnistsOverview;
        if (colOverview != null && colOverview.stories.isNotEmpty) {
          for (final col in colOverview.stories) {
            final sources = _visibleSourcesFor(col);
            if (sources.isNotEmpty &&
                Constants.matchesSelectedTopic(col.effectiveTopic)) {
              visibleColumnStories.add((col, sources));
            }
          }
        }

        final visibleFallbackColumns = <FeedItem>[];
        if (visibleColumnStories.isEmpty && _fallbackColumnItems.isNotEmpty) {
          for (final item in _fallbackColumnItems) {
            final matchesSource = item.feed == null ||
                Constants.isFeedVisible(item.feed?.id);
            if (matchesSource &&
                Constants.matchesSelectedTopic(item.effectiveTopic)) {
              visibleFallbackColumns.add(item);
            }
          }
        }

        final timelineEntries = buildInterleavedTopEntries(
          newsStories: visibleStories,
          columnStories: visibleColumnStories,
          fallbackColumns: visibleFallbackColumns,
          newsPerColumn: 4,
        );

        final effectiveWeather = _weather ?? overview.weather;
        final showWeatherCard =
            (effectiveWeather != null && effectiveWeather.cities.isNotEmpty) ||
                _isWeatherLoading;
        final headerCount = showWeatherCard ? 3 : 2;
        final showFeedbackCard =
            !Constants.feedbackPromptDismissedNotifier.value;
        final feedbackListIndex = headerCount +
            (timelineEntries.length >= 10 ? 10 : timelineEntries.length);

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            final canLoadMore =
                _maxVisibleTopStories < kMaxVisibleTopStoriesCap &&
                    (overview.stories.length > _maxVisibleTopStories ||
                        _latestItemsNotifier.value.length >
                            overview.stories.length);
            if (canLoadMore &&
                !_isLoadingMoreStories &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 250) {
              _loadMoreTopStories();
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                _refreshFromServer(forceRefresh: false),
                _refreshColumnistsFromServer(forceRefresh: false),
                if (widget.loadServerCallback == null ||
                    widget.loadWeatherCallback != null)
                  _loadWeather(refresh: true),
              ]);
            },
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  itemCount: timelineEntries.length +
                      headerCount +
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
                        weather: effectiveWeather,
                      );
                    }
                    if (showWeatherCard && index == 2) {
                      return CyprusWeatherCard(
                        weather: effectiveWeather,
                        isLoading: _isWeatherLoading,
                        onRefresh: () => _loadWeather(refresh: true),
                      );
                    }
                    if (showFeedbackCard && index == feedbackListIndex) {
                      return const FeedbackPromptCard();
                    }
                    final entryIdx =
                        (showFeedbackCard && index > feedbackListIndex)
                            ? index - (headerCount + 1)
                            : index - headerCount;
                    if (entryIdx >= timelineEntries.length) {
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
                    final entry = timelineEntries[entryIdx];
                    final Widget card;
                    final String animKey;
                    if (entry.columnStory != null) {
                      card = InterleavedColumnCard.overview(
                        story: entry.columnStory!,
                        sources: entry.columnSources!,
                        activeTranslateLanguage: activeTranslateLang,
                      );
                      animKey = 'anim-col-${entry.columnStory!.id}';
                    } else if (entry.fallbackColumnItem != null) {
                      card = InterleavedColumnCard.fallback(
                        item: entry.fallbackColumnItem!,
                        activeTranslateLanguage: activeTranslateLang,
                      );
                      animKey =
                          'anim-fbcol-${entry.fallbackColumnItem!.url ?? entry.fallbackColumnItem!.title}';
                    } else {
                      card = OverviewStoryCard(
                        story: entry.newsStory!,
                        sources: entry.newsSources!,
                        activeTranslateLanguage: activeTranslateLang,
                      );
                      animKey = 'anim-${entry.newsStory!.id}';
                    }
                    if (entryIdx >= 20) {
                      return TweenAnimationBuilder<double>(
                        key: ValueKey(animKey),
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

class InterleavedColumnCard extends StatelessWidget {
  final OverviewStory? story;
  final List<OverviewStorySource>? sources;
  final FeedItem? fallbackItem;
  final String? activeTranslateLanguage;

  const InterleavedColumnCard.overview({
    super.key,
    required OverviewStory this.story,
    required List<OverviewStorySource> this.sources,
    required this.activeTranslateLanguage,
  }) : fallbackItem = null;

  const InterleavedColumnCard.fallback({
    super.key,
    required FeedItem item,
    required this.activeTranslateLanguage,
  })  : fallbackItem = item,
        story = null,
        sources = null;

  Widget _buildColumnBadge(String author) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFFCD34D),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.edit_note_rounded,
            size: 14,
            color: Color(0xFF92400E),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              author.isNotEmpty
                  ? '${Constants.COLUMN_BADGE_LABEL} · $author'
                  : Constants.COLUMN_BADGE_LABEL,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = story;
    if (s != null) {
      final srcList = sources ?? s.sources;
      final sourceLang = s.majorityLanguage(srcList);
      final effectiveLang = activeTranslateLanguage ?? sourceLang;
      final title = s.titleFor(effectiveLang);
      final narrative = s.narrativeFor(effectiveLang);
      final resolvedImage = Constants.resolveImageUrl(s.imageUrl);
      final author = srcList.isNotEmpty
          ? (srcList.first.article.author ?? '').trim()
          : '';
      final time = timeago.format(
        s.publishDate,
        locale: Constants.currentLanguage,
      );
      final shareItem = FeedItem(
        title,
        s.publishDate,
        narrative,
        narrative,
        s.imageUrl,
        srcList.isNotEmpty ? srcList.first.article.url : null,
        author: author.isNotEmpty ? author : null,
        isColumnist: true,
      );
      if (srcList.isNotEmpty) {
        shareItem.feed = srcList.first.toFeed();
      }

      return _buildCardShell(
        context: context,
        author: author,
        time: time,
        title: title,
        narrative: narrative,
        resolvedImage: resolvedImage,
        shareItem: shareItem,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OverviewStoryView(story: s),
            ),
          );
        },
        footerLeading: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final src in srcList)
              _NewspaperStoryChip(
                source: src,
                overrideTopic: s.effectiveTopic,
              ),
          ],
        ),
      );
    }

    final item = fallbackItem!;
    if (activeTranslateLanguage != null) {
      TranslateController.ensureItemTranslated(item, activeTranslateLanguage);
    }
    return ValueListenableBuilder<String?>(
      valueListenable: TranslateController.activeLanguageNotifier(item),
      builder: (context, activeLang, _) {
        final translated = activeLang != null
            ? TranslateController.getCached(item, activeLang)
            : null;
        final title = (translated != null && translated.title.trim().isNotEmpty)
            ? translated.title
            : item.title;
        final narrative =
            (translated != null && translated.summary.trim().isNotEmpty)
                ? translated.summary
                : (item.summary ?? '').trim();
        final resolvedImage = Constants.resolveImageUrl(item.imageUrl);
        final author = (item.author ?? '').trim();
        final time = timeago.format(
          item.publishDate,
          locale: Constants.currentLanguage,
        );

        return _buildCardShell(
          context: context,
          author: author,
          time: time,
          title: title,
          narrative: narrative,
          resolvedImage: resolvedImage,
          shareItem: item,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => FeedItemView(item: item),
              ),
            );
          },
          footerLeading: item.feed != null
              ? FeedImage(
                  item: item.feed,
                  width: 68,
                  height: 28,
                  compact: true,
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }

  Widget _buildCardShell({
    required BuildContext context,
    required String author,
    required String time,
    required String title,
    required String narrative,
    required String resolvedImage,
    required FeedItem shareItem,
    required VoidCallback onTap,
    required Widget footerLeading,
  }) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFFDE68A), width: 1),
      ),
      color: const Color(0xFFFFFDF5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _buildColumnBadge(author),
                    ),
                  ),
                  const SizedBox(width: 8),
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
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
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
                  Expanded(child: footerLeading),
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
