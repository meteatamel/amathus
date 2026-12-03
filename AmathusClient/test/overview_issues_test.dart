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
    Constants.topTabModeNotifier.value = 'stories';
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

    // Cached overview is visible, but podcast card is still loading latest
    expect(find.byType(TopStoriesPodcastCard), findsOneWidget);
    expect(find.text('Loading latest podcast...'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);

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

    // Playback is now enabled
    expect(find.text('Loading latest podcast...'), findsNothing);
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

  testWidgets(
      'Issue #14: Tab 0 toggles between Top Stories and Top Columns, and ColumnistsView shows All Columns directly with source filter',
      (WidgetTester tester) async {
    final storiesOverview = _buildSampleOverview(storyCount: 2);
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

    // Defaults to Top Stories inside Tab 0
    expect(find.byType(TopModeSegmentedControl), findsOneWidget);
    expect(find.text('Story Title 0'), findsOneWidget);
    expect(find.text('All Topics'), findsOneWidget);
    expect(find.text('All Sources'), findsNothing);

    // Toggle to Top Columns
    await tester.tap(find.text('Top Columns'));
    await tester.pump();
    await tester.pump();

    expect(find.text('All Topics'), findsNothing);
    expect(find.text('Featured Opinion Column Title'), findsOneWidget);

    // ColumnistsView (Tab 2) renders All Columns directly without a Top Columns toggle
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
      'Direct All Columns Article',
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
        home: ColumnistsView(
          loadCachedCallback: () async => [colItem],
          loadServerCallback: () async => [colItem],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('All Sources'), findsOneWidget);
    expect(find.text('Top Columns'), findsNothing);
    expect(find.text('Direct All Columns Article'), findsOneWidget);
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
}
