import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/bottom_nav_bar.dart';
import 'package:amathus/views/common/drawer.dart';
import 'package:amathus/views/common/feeditems_list.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/pwa_install.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:flutter/material.dart';

class ColumnistsView extends StatefulWidget {
  final Future<List<FeedItem>?> Function()? loadCachedCallback;
  final Future<List<FeedItem>?> Function()? loadServerCallback;

  const ColumnistsView({
    super.key,
    this.loadCachedCallback,
    this.loadServerCallback,
  });

  @override
  State<ColumnistsView> createState() => _ColumnistsViewState();
}

class _ColumnistsViewState extends State<ColumnistsView> {
  final FeedItemsController _controller = FeedItemsController();
  final BulkTranslateController _bulkTranslateController =
      BulkTranslateController();
  final ValueNotifier<List<FeedItem>> _itemsNotifier =
      ValueNotifier<List<FeedItem>>(const []);
  final ValueNotifier<Set<String>?> _columnistFeedIdsNotifier =
      ValueNotifier<Set<String>?>(null);

  @override
  void initState() {
    super.initState();
    ConnectivityController.instance.addReconnectListener(_onReconnected);
    ConnectivityController.instance.syncBrowserStatus();
  }

  @override
  void dispose() {
    ConnectivityController.instance.removeReconnectListener(_onReconnected);
    _itemsNotifier.dispose();
    _columnistFeedIdsNotifier.dispose();
    super.dispose();
  }

  void _onReconnected() {
    loadData(forceRefresh: true);
  }

  bool _matchesVisibleFilter(FeedItem item) {
    return item.feed == null ||
        Constants.matchesSourceLanguage(
          item.feed?.id,
          item.feed?.language,
        );
  }

  Map<String, int>? _computeSourceCounts() {
    final list = _itemsNotifier.value;
    if (list.isEmpty) return null;
    final seenByLang = <String, Set<String>>{
      'el': <String>{},
      'tr': <String>{},
      'en': <String>{},
    };
    final seenAll = <String>{};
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
    if (seenAll.isEmpty) return null;
    return <String, int>{
      'all': seenAll.length,
      'el': seenByLang['el']!.length,
      'tr': seenByLang['tr']!.length,
      'en': seenByLang['en']!.length,
    };
  }

  Map<String, int>? _computeNewspaperCounts() {
    final list = _itemsNotifier.value;
    if (list.isEmpty) return null;
    final counts = <String, int>{'all': 0};
    var total = 0;
    for (final item in list) {
      final feedId = item.feed?.id.trim().toLowerCase();
      if (feedId == null || feedId.isEmpty) continue;
      if (!Constants.matchesSourceLanguageOnly(feedId, item.feed?.language)) {
        continue;
      }
      counts[feedId] = (counts[feedId] ?? 0) + 1;
      total++;
    }
    if (total == 0) return null;
    counts['all'] = total;
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: Constants.languageNotifier,
      builder: (context, _, __) {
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
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 12),
                child: Center(
                  child: BulkTranslateIconButton(
                    controller: _bulkTranslateController,
                    itemFilter: _matchesVisibleFilter,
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
              ListenableBuilder(
                listenable: Listenable.merge([
                  Constants.sourceLanguageNotifier,
                  Constants.selectedFeedIdNotifier,
                  Constants.hiddenFeedsNotifier,
                  _itemsNotifier,
                ]),
                builder: (context, _) => UnifiedColumnsFilterBar(
                  showNewspaperSelector: true,
                  allowedNewspaperIdsListenable: _columnistFeedIdsNotifier,
                  countsBySource: _computeSourceCounts(),
                  countsByNewspaper: _computeNewspaperCounts(),
                ),
              ),
              Expanded(
                child: FeedItemsList(
                  loadDataStorageCallback: loadCachedData,
                  loadDataCallback: loadData,
                  refreshDataCallback: () => loadData(forceRefresh: true),
                  wideTile: true,
                  bulkController: _bulkTranslateController,
                  bannerText: Constants.COLUMNISTS_BANNER,
                  bannerIcon: Icons.edit_note_rounded,
                  columnistsOnly: true,
                ),
              ),
            ],
          ),
          bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: 2),
        );
      },
    );
  }

  Future<List<FeedItem>?> loadCachedData() async {
    if (widget.loadCachedCallback != null) {
      final items = await widget.loadCachedCallback!();
      if (items != null) {
        _syncNotifierFromItems(items);
      }
      return items;
    }
    final feeds = await _controller.readColumnistsStored();
    return _extractSortedItems(feeds);
  }

  Future<List<FeedItem>?> loadData({bool forceRefresh = false}) async {
    if (widget.loadServerCallback != null) {
      final items = await widget.loadServerCallback!();
      if (items != null) {
        _syncNotifierFromItems(items);
      }
      return items;
    }
    final feeds = await _controller.readColumnists(forceRefresh: forceRefresh);
    return _extractSortedItems(feeds);
  }

  void _syncNotifierFromItems(List<FeedItem> items) {
    final feedIds = <String>{};
    for (final item in items) {
      final id = item.feed?.id.trim().toLowerCase();
      if (id != null && id.isNotEmpty) {
        feedIds.add(id);
      }
    }
    _itemsNotifier.value = items;
    if (feedIds.isNotEmpty) {
      _columnistFeedIdsNotifier.value = feedIds;
    }
  }

  List<FeedItem>? _extractSortedItems(List<dynamic>? feeds) {
    if (feeds == null) {
      return null;
    }

    final feedItems = <FeedItem>[];
    final feedIds = <String>{};
    for (final feed in feeds) {
      if (feed.items != null && feed.items!.isNotEmpty) {
        for (final item in feed.items!) {
          if (item.isColumnist) {
            feedItems.add(item);
            feedIds.add(feed.id.toString().trim().toLowerCase());
          }
        }
      }
    }
    feedItems.sort((a, b) => b.publishDate.compareTo(a.publishDate));
    _itemsNotifier.value = feedItems;
    if (feedIds.isNotEmpty) {
      _columnistFeedIdsNotifier.value = feedIds;
    }
    return feedItems;
  }
}
