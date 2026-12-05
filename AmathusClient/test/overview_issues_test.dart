import 'dart:async';

import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/feeds_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/columnists_view.dart';
import 'package:amathus/views/common/feedback_prompt_card.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/top_stories_podcast_card.dart';
import 'package:amathus/views/contact_view.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:amathus/views/overview_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewsOverview _buildSampleOverview({int storyCount = 2, DateTime? generatedAt}) {
  final ts = generatedAt ?? DateTime(2026, 10, 22, 12, 0);
  final stories = <OverviewStory>[];
  for (var i = 0; i < storyCount; i++) {
    stories.add(
      OverviewStory(
        id: 'story-$i',
        titleEn: 'Story Title $i',
        titleTr: 'Haber Başlığı $i',
        titleEl: 'Τίτλος Είδησης $i',
        narrativeEn: 'Narrative $i in English.',
        narrativeTr: 'Türkçe özet $i.',
        narrativeEl: 'Ελληνική σύνοψη $i.',
        publishDate: ts.subtract(Duration(minutes: i * 10)),
        topic: i == 0 ? 'sports' : 'politics',
        sources: [
          OverviewStorySource(
            feedId: 'yeniduzen',
            feedTitle: 'Yenidüzen',
            feedLanguage: 'tr',
            article: FeedItem(
              'Article $i',
              ts.subtract(Duration(minutes: i * 10)),
              'Summary $i',
              '<p>Detail $i</p>',
              null,
              'https://www.yeniduzen.com/article-$i',
              topic: i == 0 ? 'sports' : 'politics',
            ),
          ),
        ],
      ),
    );
  }
  return NewsOverview(
    id: 'latest',
    generatedAt: ts,
    totalFeedsAnalyzed: 30,
    totalArticlesAnalyzed: 100,
    summaryEn: 'Summary EN',
    summaryTr: 'Özet TR',
    summaryEl: 'Σύνοψη EL',
    stories: stories,
  );
}

void main() {
  setUp(() async {
    FeedItemsController.clearCache();
    FeedsController.clearCache();
    OverviewController.clearCache();
    SharedPreferences.setMockInitialValues({});
    await Constants.initLanguage();
    await Constants.setLanguage('en');
    await Constants.setSourceLanguage('all');
    Constants.setSelectedFeedId(null);
    Constants.setSelectedTopic('all');
    Constants.newsViewModeNotifier.value = 'top';
    Constants.columnistsViewModeNotifier.value = 'latest';
    Constants.feedbackPromptDismissedNotifier.value = false;
    ConnectivityController.instance.setOfflineForTesting(false);
  });

  testWidgets(
      'Issue #7: TopStoriesPodcastCard stays disabled while fresh overview is loading and enables once settled (including offline/null fallback)',
      (WidgetTester tester) async {
    final cachedOverview = _buildSampleOverview(storyCount: 2);
    final serverCompleter = Completer<NewsOverview?>();

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => cachedOverview,
          loadServerCallback: ({bool refresh = false}) =>
              serverCompleter.future,
        ),
      ),
    );
    await tester.pump();

    // Cached overview is visible; podcast card only shows loading inside the play button
    expect(find.byType(TopStoriesPodcastCard), findsOneWidget);
    expect(find.text('Loading latest podcast...'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.descendant(
          of: find.byType(TopStoriesPodcastCard),
          matching: find.byType(FilledButton),
        ),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );

    final playButtonBefore = tester.widget<FilledButton>(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(FilledButton),
      ),
    );
    expect(playButtonBefore.onPressed, isNull);

    final sliderBefore = tester.widget<Slider>(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(Slider),
      ),
    );
    expect(sliderBefore.onChanged, isNull);

    // Complete server fetch with null (e.g., offline fallback to cached data)
    serverCompleter.complete(null);
    await tester.pump();

    // Playback is now enabled and spinner is gone
    expect(find.text('Loading latest podcast...'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

    final playButtonAfter = tester.widget<FilledButton>(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(FilledButton),
      ),
    );
    expect(playButtonAfter.onPressed, isNotNull);

    final sliderAfter = tester.widget<Slider>(
      find.descendant(
        of: find.byType(TopStoriesPodcastCard),
        matching: find.byType(Slider),
      ),
    );
    expect(sliderAfter.onChanged, isNotNull);
  });

  testWidgets(
      'Issue #17: TopicBadgePill is non-clickable on news cards and article detail, letting card tap pass through',
      (WidgetTester tester) async {
    final overview = _buildSampleOverview(storyCount: 2);

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => overview,
          loadServerCallback: ({bool refresh = false}) async => overview,
        ),
      ),
    );
    await tester.pump();

    expect(Constants.selectedTopicNotifier.value, 'all');

    // Tapping the TopicBadgePill inside OverviewStoryCard should NOT select the topic,
    // and instead should pass through to the card tap and open OverviewStoryView.
    final cardBadge = find.descendant(
      of: find.byType(OverviewStoryCard).first,
      matching: find.byType(TopicBadgePill),
    );
    expect(cardBadge, findsOneWidget);

    await tester.ensureVisible(cardBadge);
    await tester.pumpAndSettle();
    await tester.tap(cardBadge);
    await tester.pumpAndSettle();

    expect(Constants.selectedTopicNotifier.value, 'all');
    expect(find.byType(OverviewStoryView), findsOneWidget);

    // Tapping the TopicBadgePill inside OverviewStoryView should also NOT select the topic.
    final detailBadge = find.descendant(
      of: find.byType(OverviewStoryView),
      matching: find.byType(TopicBadgePill),
    );
    expect(detailBadge, findsOneWidget);
    await tester.tap(detailBadge);
    await tester.pump();
    expect(Constants.selectedTopicNotifier.value, 'all');
  });

  test('Issue #11: computeSourceLanguageCountsFromFeeds counts unique visible sources per language',
      () async {
    final now = DateTime.now();
    final feeds = [
      Feed('philenews', 'Philenews', now, null, null, const [], 'el'),
      Feed('politis', 'Politis', now, null, null, const [], 'el'),
      Feed('yeniduzen', 'Yenidüzen', now, null, null, const [], 'tr'),
      Feed('yeniduzen', 'Yenidüzen Duplicate', now, null, null, const [], 'tr'),
      Feed('cyprusmail', 'Cyprus Mail', now, null, null, const [], 'en'),
    ];

    final counts = computeSourceLanguageCountsFromFeeds(feeds);
    expect(counts, isNotNull);
    expect(counts!['all'], 4);
    expect(counts['el'], 2);
    expect(counts['tr'], 1);
    expect(counts['en'], 1);

    // Hiding a feed excludes it from source counts
    await Constants.setFeedVisible('politis', false);
    final countsAfterHide = computeSourceLanguageCountsFromFeeds(feeds);
    expect(countsAfterHide!['all'], 3);
    expect(countsAfterHide['el'], 1);
    await Constants.setFeedVisible('politis', true);
  });

  testWidgets(
      'Issue #18: FeedbackPromptCard renders localized, navigates to ContactView on tap, and is dismissible per session',
      (WidgetTester tester) async {
    final overview = _buildSampleOverview(storyCount: 2);

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => overview,
          loadServerCallback: ({bool refresh = false}) async => overview,
        ),
      ),
    );
    await tester.pump();

    // Scroll to the feedback card at the bottom of the 2 stories
    await tester.scrollUntilVisible(
      find.byType(FeedbackPromptCard),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Do you have comments or suggestions?'), findsOneWidget);

    // Verify Turkish & Greek localization
    await Constants.setLanguage('tr');
    await tester.pump();
    expect(find.text('Yorum veya öneriniz mi var?'), findsOneWidget);

    await Constants.setLanguage('el');
    await tester.pump();
    expect(find.text('Έχετε σχόλια ή προτάσεις;'), findsOneWidget);

    await Constants.setLanguage('en');
    await tester.pump();

    // Tapping the card navigates to ContactView
    await tester.tap(find.text('Do you have comments or suggestions?'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactView), findsOneWidget);

    // Navigate back and dismiss for this session
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackPromptCard), findsOneWidget);

    final closeBtn = find.descendant(
      of: find.byType(FeedbackPromptCard),
      matching: find.byIcon(Icons.close_rounded),
    );
    await tester.tap(closeBtn);
    await tester.pumpAndSettle();

    expect(Constants.feedbackPromptDismissedNotifier.value, isTrue);
    expect(find.byType(FeedbackPromptCard), findsNothing);
  });

  test(
      'Unified Top timeline: buildInterleavedTopEntries interleaves 1 column after every 4 news stories and falls back to FeedItems',
      () {
    final newsOv = _buildSampleOverview(storyCount: 9);
    final newsPairs = newsOv.stories.map((s) => (s, s.sources)).toList();
    final colOv = _buildSampleOverview(storyCount: 2);
    final colPairs = colOv.stories.map((s) => (s, s.sources)).toList();

    final entries = buildInterleavedTopEntries(
      newsStories: newsPairs,
      columnStories: colPairs,
      fallbackColumns: const [],
      newsPerColumn: 4,
    );
    // 9 news + 2 columns (inserted after news #4 and news #8) = 11 entries
    expect(entries.length, 11);
    expect(entries[0].isColumn, isFalse);
    expect(entries[3].isColumn, isFalse);
    expect(entries[4].isColumn, isTrue);
    expect(entries[4].columnStory, isNotNull);
    expect(entries[8].isColumn, isFalse);
    expect(entries[9].isColumn, isTrue);
    expect(entries[10].isColumn, isFalse);

    // Fallback when overview columns are empty
    final fbItem = FeedItem(
      'Fallback Column',
      DateTime(2026, 10, 22),
      'Summary',
      null,
      null,
      'https://example.com/col-fb',
      isColumnist: true,
    );
    final fbEntries = buildInterleavedTopEntries(
      newsStories: newsPairs.take(5).toList(),
      columnStories: const [],
      fallbackColumns: [fbItem],
      newsPerColumn: 4,
    );
    expect(fbEntries.length, 6);
    expect(fbEntries[4].isColumn, isTrue);
    expect(fbEntries[4].fallbackColumnItem, same(fbItem));
  });

  test(
      'Unified Top timeline: buildInterleavedTopEntries round-robin balances TR/EL/EN columns for both overview and fallback columns',
      () {
    final ts = DateTime(2026, 12, 3, 12, 0);
    final newsOv = _buildSampleOverview(storyCount: 24);
    final newsPairs = newsOv.stories.map((s) => (s, s.sources)).toList();

    (OverviewStory, List<OverviewStorySource>) makeCol(
      String id,
      String feedId,
      String lang,
    ) {
      final src = OverviewStorySource(
        feedId: feedId,
        feedTitle: feedId,
        feedLanguage: lang,
        article: FeedItem(
          'Col $id',
          ts,
          'Summary $id',
          null,
          null,
          'https://example.com/$id',
          isColumnist: true,
        ),
      );
      final story = OverviewStory(
        id: id,
        titleEn: 'Col $id',
        titleTr: 'Col $id',
        titleEl: 'Col $id',
        narrativeEn: 'Narrative $id',
        narrativeTr: 'Narrative $id',
        narrativeEl: 'Narrative $id',
        publishDate: ts,
        sources: [src],
      );
      return (story, [src]);
    }

    // Uneven input: 6 TR, 2 EL, 2 EN
    final unevenCols = [
      for (var i = 1; i <= 6; i++) makeCol('tr-$i', 'yeniduzen', 'tr'),
      for (var i = 1; i <= 2; i++) makeCol('el-$i', 'philenews', 'el'),
      for (var i = 1; i <= 2; i++) makeCol('en-$i', 'cyprusmail', 'en'),
    ];

    final entries = buildInterleavedTopEntries(
      newsStories: newsPairs,
      columnStories: unevenCols,
      fallbackColumns: const [],
      newsPerColumn: 4,
    );
    final interleavedColIds = entries
        .where((e) => e.isColumn)
        .map((e) => e.columnStory!.id)
        .toList();

    // 24 news / 4 = 6 interleaved columns -> exact 2 TR, 2 EL, 2 EN rotation
    expect(
      interleavedColIds,
      ['tr-1', 'el-1', 'en-1', 'tr-2', 'el-2', 'en-2'],
    );

    // Same round-robin balancing for fallback FeedItems
    FeedItem makeFb(String id, String feedId, String lang) {
      final feed = Feed(feedId, feedId, ts, null, null, const [], lang);
      return FeedItem(
        id,
        ts,
        'Summary',
        null,
        null,
        'https://example.com/$id',
        isColumnist: true,
      )..feed = feed;
    }

    final unevenFb = [
      for (var i = 1; i <= 6; i++) makeFb('fb-tr-$i', 'yeniduzen', 'tr'),
      for (var i = 1; i <= 2; i++) makeFb('fb-el-$i', 'philenews', 'el'),
      for (var i = 1; i <= 2; i++) makeFb('fb-en-$i', 'cyprusmail', 'en'),
    ];
    final fbEntries = buildInterleavedTopEntries(
      newsStories: newsPairs,
      columnStories: const [],
      fallbackColumns: unevenFb,
      newsPerColumn: 4,
    );
    final interleavedFbTitles = fbEntries
        .where((e) => e.isColumn)
        .map((e) => e.fallbackColumnItem!.title)
        .toList();
    expect(
      interleavedFbTitles,
      ['fb-tr-1', 'fb-el-1', 'fb-en-1', 'fb-tr-2', 'fb-el-2', 'fb-en-2'],
    );
  });

  test(
      'Top timeline pagination steps 20 -> 40 -> 60 -> 80 (capped at min(80, available)) and produces 100 interleaved entries at 80 news + 20 columns',
      () {
    var limit = kTopStoriesPageSize;
    expect(limit, 20);
    limit = nextVisibleTopStoriesLimit(currentLimit: limit, availableCount: 85);
    expect(limit, 40);
    limit = nextVisibleTopStoriesLimit(currentLimit: limit, availableCount: 85);
    expect(limit, 60);
    limit = nextVisibleTopStoriesLimit(currentLimit: limit, availableCount: 85);
    expect(limit, 80);
    limit = nextVisibleTopStoriesLimit(currentLimit: limit, availableCount: 85);
    expect(limit, 80);

    // Caps at availableCount when < 80
    expect(
      nextVisibleTopStoriesLimit(currentLimit: 40, availableCount: 53),
      53,
    );

    // Full 80 news + 20 columns = 100 timeline entries
    final newsOv = _buildSampleOverview(storyCount: 80);
    final colOv = _buildSampleOverview(storyCount: 20);
    final entries = buildInterleavedTopEntries(
      newsStories: newsOv.stories.map((s) => (s, s.sources)).toList(),
      columnStories: colOv.stories.map((s) => (s, s.sources)).toList(),
      fallbackColumns: const [],
      newsPerColumn: 4,
    );
    expect(entries.length, 100);
    expect(entries.where((e) => !e.isColumn).length, 80);
    expect(entries.where((e) => e.isColumn).length, 20);
  });

  testWidgets(
      'Issue #14: Unified Top timeline interleaves Top Columns every 4 news stories without a toggle pill, supports fallback columns, and ColumnistsView shows All Columns directly',
      (WidgetTester tester) async {
    final storiesOverview = _buildSampleOverview(storyCount: 5);
    final columnistsOverview = NewsOverview(
      id: 'latest_columnists',
      generatedAt: DateTime(2026, 10, 22, 12, 0),
      totalFeedsAnalyzed: 10,
      totalArticlesAnalyzed: 25,
      summaryEn: 'Top columns summary',
      summaryTr: 'Öne çıkan köşe yazıları',
      summaryEl: 'Κυριότερα άρθρα γνώμης',
      stories: [
        OverviewStory(
          id: 'col-1',
          titleEn: 'Featured Opinion Column Title',
          titleTr: 'Öne Çıkan Köşe Yazısı Başlığı',
          titleEl: 'Κυριότερο Άρθρο Γνώμης',
          narrativeEn: 'An insightful opinion column.',
          narrativeTr: 'Derinlikli bir köşe yazısı.',
          narrativeEl: 'Ένα ενδιαφέρον άρθρο γνώμης.',
          publishDate: DateTime(2026, 10, 22, 11, 0),
          topic: 'politics',
          sources: [
            OverviewStorySource(
              feedId: 'philenews',
              feedTitle: 'Philenews',
              feedLanguage: 'el',
              article: FeedItem(
                'Κυριότερο Άρθρο Γνώμης',
                DateTime(2026, 10, 22, 11, 0),
                'Περίληψη άρθρου',
                '<p>Λεπτομέρειες</p>',
                null,
                'https://philenews.com/column-1',
                author: 'Nikos',
                isColumnist: true,
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => storiesOverview,
          loadServerCallback: ({bool refresh = false}) async => storiesOverview,
          loadCachedColumnistsCallback: () async => columnistsOverview,
          loadServerColumnistsCallback: ({bool refresh = false}) async =>
              columnistsOverview,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // No toggle pill, topic chips only, no All Sources pill
    expect(find.text('Top Columns'), findsNothing);
    expect(find.text('All Topics'), findsOneWidget);
    expect(find.text('All Sources'), findsNothing);

    // Scroll to the interleaved column card (after 4th news story)
    await tester.scrollUntilVisible(
      find.byType(InterleavedColumnCard),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Featured Opinion Column Title'), findsOneWidget);
    expect(find.text('Column · Nikos'), findsOneWidget);

    // Tapping an OverviewStory column opens OverviewStoryView
    await tester.tap(find.text('Featured Opinion Column Title'));
    await tester.pumpAndSettle();
    expect(find.byType(OverviewStoryView), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Fallback path: when columnists overview is empty, fallback FeedItem column renders & opens FeedItemView
    final feed = Feed(
      'cyprusmail',
      'Cyprus Mail',
      DateTime(2026, 10, 22, 10, 0),
      null,
      'https://cyprus-mail.com',
      const [],
      'en',
    );
    final colItem = FeedItem(
      'Direct Fallback Column Article',
      DateTime(2026, 10, 22, 10, 0),
      'Column summary',
      '<p>Column detail</p>',
      null,
      'https://cyprus-mail.com/col-1',
      author: 'Elena',
      isColumnist: true,
    )..feed = feed;

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          key: const ValueKey('fallback-overview'),
          loadCachedCallback: () async => storiesOverview,
          loadServerCallback: ({bool refresh = false}) async => storiesOverview,
          loadCachedColumnistsCallback: () async => null,
          loadServerColumnistsCallback: ({bool refresh = false}) async => null,
          loadFallbackColumnistsCallback: () async => [colItem],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Direct Fallback Column Article'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Column · Elena'), findsOneWidget);
    await tester.tap(find.text('Direct Fallback Column Article'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedItemView), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // ColumnistsView (Tab 2) renders All Columns directly without a Top Columns toggle
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('columnists-app'),
        home: ColumnistsView(
          loadCachedCallback: () async => [colItem],
          loadServerCallback: () async => [colItem],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('All Sources'), findsOneWidget);
    expect(find.text('Top Columns'), findsNothing);
    expect(find.text('Direct Fallback Column Article'), findsOneWidget);
  });

  testWidgets(
      'Top Story card opens OverviewStoryView with AI summary and sources, and tapping a source opens FeedItemView with matching topic',
      (WidgetTester tester) async {
    final ts = DateTime(2026, 12, 3, 12, 0);
    final story0 = OverviewStory(
      id: 'story-1',
      titleEn:
          'Major Corruption Probe into Vasilikos LNG Terminal Leads to Arrest and Seizures',
      titleTr: 'Vasiliko LNG Terminali Yolsuzluk Soruşturması',
      titleEl: 'Έρευνα διαφθοράς για το τερματικό στο Βασιλικό',
      narrativeEn: 'EPPO intensified its investigation into the LNG terminal.',
      narrativeTr: 'EPPO LNG terminali soruşturmasını genişletti.',
      narrativeEl: 'Η EPPO ενέτεινε την έρευνα για το τερματικό LNG.',
      publishDate: ts,
      topic: 'politics',
      sources: [
        OverviewStorySource(
          feedId: 'incyprus',
          feedTitle: 'In-Cyprus',
          feedLanguage: 'en',
          article: FeedItem(
            'Suspect held, 18 guns found in Vasilikos gas terminal probe',
            ts,
            'Police arrested a suspect and found firearms.',
            '<p>Police arrested a suspect and found firearms.</p>',
            null,
            'https://en.philenews.com/local/vasilikos-probe/',
            topic: null, // would otherwise reclassify to 'society'
          ),
        ),
      ],
    );
    final overview = NewsOverview(
      id: 'latest',
      generatedAt: ts,
      totalFeedsAnalyzed: 36,
      totalArticlesAnalyzed: 100,
      summaryEn: 'Summary',
      summaryTr: 'Özet',
      summaryEl: 'Σύνοψη',
      stories: [story0],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => overview,
          loadServerCallback: ({bool refresh = false}) async => overview,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.text(
        'Major Corruption Probe into Vasilikos LNG Terminal Leads to Arrest and Seizures',
      ),
    );
    await tester.pumpAndSettle();

    // Opens OverviewStoryView showing AI title, full AI summary, Politics topic, and source tile
    expect(find.byType(OverviewStoryView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OverviewStoryView),
        matching: find.text(
          'Major Corruption Probe into Vasilikos LNG Terminal Leads to Arrest and Seizures',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(OverviewStoryView),
        matching:
            find.text('EPPO intensified its investigation into the LNG terminal.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(OverviewStoryView),
        matching: find.text('Politics'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Suspect held, 18 guns found in Vasilikos gas terminal probe'),
      findsOneWidget,
    );

    // Language switch updates AI title & summary live
    await Constants.setLanguage('tr');
    await tester.pump();
    expect(
      find.text('Vasiliko LNG Terminali Yolsuzluk Soruşturması'),
      findsOneWidget,
    );
    await Constants.setLanguage('en');
    await tester.pump();

    // Tapping the reporting source opens FeedItemView with exact source article and preserved Politics topic
    await tester.tap(
      find.text('Suspect held, 18 guns found in Vasilikos gas terminal probe'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FeedItemView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FeedItemView),
        matching: find.text(
          'Suspect held, 18 guns found in Vasilikos gas terminal probe',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(FeedItemView),
        matching: find.text('Politics'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(FeedItemView),
        matching: find.text('Society'),
      ),
      findsNothing,
    );
  });

  testWidgets(
      'Top tab ignores sourceLanguageNotifier and selectedFeedIdNotifier set in All News / All Columns, still showing TR/EL/EN news and columns',
      (WidgetTester tester) async {
    // Simulate user filtering to Greek + Philenews in All News / All Columns
    await Constants.setSourceLanguage('el');
    Constants.setSelectedFeedId('philenews');

    final ts = DateTime(2026, 12, 3, 12, 0);
    OverviewStory makeNews(String id, String title, String feedId, String lang) {
      return OverviewStory(
        id: id,
        titleEn: title,
        titleTr: title,
        titleEl: title,
        narrativeEn: 'Narrative $id',
        narrativeTr: 'Narrative $id',
        narrativeEl: 'Narrative $id',
        publishDate: ts,
        topic: 'politics',
        sources: [
          OverviewStorySource(
            feedId: feedId,
            feedTitle: feedId,
            feedLanguage: lang,
            article: FeedItem(
              title,
              ts,
              'Summary',
              null,
              null,
              'https://example.com/$id',
            ),
          ),
        ],
      );
    }

    final newsOverview = NewsOverview(
      id: 'latest',
      generatedAt: ts,
      totalFeedsAnalyzed: 36,
      totalArticlesAnalyzed: 100,
      summaryEn: 'Summary',
      summaryTr: 'Özet',
      summaryEl: 'Σύνοψη',
      stories: [
        makeNews('tr-1', 'Turkish News Story 1', 'yeniduzen', 'tr'),
        makeNews('el-1', 'Greek News Story 1', 'philenews', 'el'),
        makeNews('en-1', 'English News Story 1', 'cyprusmail', 'en'),
        makeNews('tr-2', 'Turkish News Story 2', 'kibrisgazetesi', 'tr'),
      ],
    );

    final colOverview = NewsOverview(
      id: 'latest_columnists',
      generatedAt: ts,
      totalFeedsAnalyzed: 10,
      totalArticlesAnalyzed: 20,
      summaryEn: 'Columns',
      summaryTr: 'Köşe Yazıları',
      summaryEl: 'Άρθρα',
      stories: [
        makeNews('col-tr-1', 'Turkish Interleaved Column', 'yeniduzen', 'tr'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OverviewView(
          loadCachedCallback: () async => newsOverview,
          loadServerCallback: ({bool refresh = false}) async => newsOverview,
          loadCachedColumnistsCallback: () async => colOverview,
          loadServerColumnistsCallback: ({bool refresh = false}) async =>
              colOverview,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Turkish, Greek, and English news stories all remain visible in Top
    expect(find.text('Turkish News Story 1'), findsOneWidget);
    expect(find.text('Greek News Story 1'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('English News Story 1'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('English News Story 1'), findsOneWidget);

    // Scroll to verify Turkish interleaved column is also visible in Top
    await tester.scrollUntilVisible(
      find.text('Turkish Interleaved Column'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Turkish Interleaved Column'), findsOneWidget);
  });
}
