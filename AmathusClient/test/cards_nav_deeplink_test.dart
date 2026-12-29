import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/feeds_controller.dart';
import 'package:amathus/controllers/feeds_storage.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/main.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/utils/deep_link.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/feeditem_list_tile.dart';
import 'package:amathus/views/common/feeditem_list_tile_wide.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/contact_view.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:amathus/views/notifications_view.dart';
import 'package:amathus/views/overview_view.dart';
import 'package:amathus/views/settings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    FeedItemsController.clearCache();
    FeedsController.clearCache();
    OverviewController.clearCache();
    Constants.setSelectedFeedId(null);
    Constants.setSelectedTopic('all');
    Constants.setOverviewTranslateLanguage(null);
    Constants.newsViewModeNotifier.value = 'top';
    Constants.columnistsViewModeNotifier.value = 'top';
    ConnectivityController.instance.setOfflineForTesting(false);
    SharedPreferences.setMockInitialValues({});
    await Constants.initLanguage();
    await Constants.setLanguage('en');
    await Constants.setSourceLanguage('all');
  });

  group('Issue #9: Back button on secondary pages', () {
    testWidgets('NotificationsView shows BackButton and pops to previous route',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationsView()),
                ),
                child: const Text('Open Notifications'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Notifications'));
      await tester.pumpAndSettle();

      expect(find.byType(NotificationsView), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(NotificationsView), findsNothing);
      expect(find.text('Open Notifications'), findsOneWidget);
    });

    testWidgets(
        'NotificationsView falls back to OverviewView when it cannot pop',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: NotificationsView()),
      );

      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(OverviewView), findsOneWidget);
    });

    testWidgets('SettingsView shows BackButton and pops to previous route',
        (WidgetTester tester) async {
      final feeds = [
        Feed(
          'cyprusmail',
          'Cyprus Mail',
          DateTime(2026, 10, 22),
          null,
          'https://cyprus-mail.com',
          const [],
          'en',
        ),
      ];
      FeedsController.setCachedFeeds(feeds);
      await FeedsStorage().write(feeds);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsView()),
                ),
                child: const Text('Open Settings'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsView), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsView), findsNothing);
      expect(find.text('Open Settings'), findsOneWidget);
    });

    testWidgets('ContactView shows BackButton and pops to previous route',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ContactView()),
                ),
                child: const Text('Open Contact'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Contact'));
      await tester.pumpAndSettle();

      expect(find.byType(ContactView), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(ContactView), findsNothing);
      expect(find.text('Open Contact'), findsOneWidget);
    });
  });

  group('Issue #10: Share deduplication and deep-linking', () {
    test('buildArticleShareUrl builds deployed-host deep link with query params',
        () {
      final feed = Feed(
        'yeniduzen',
        'Yenidüzen',
        DateTime(2026, 10, 22),
        null,
        'https://www.yeniduzen.com',
        const [],
        'tr',
      );
      final item = FeedItem(
        'Crossing point talks resume',
        DateTime(2026, 10, 22, 10, 0),
        'Summary text',
        '<p>Detail text</p>',
        null,
        'https://www.yeniduzen.com/article-42',
      )..feed = feed;

      final customBase = Uri.parse('https://news.example.org/index.html?old=1#top');
      final url = buildArticleShareUrl(item, baseUri: customBase);
      final parsed = Uri.parse(url);

      expect(parsed.scheme, 'https');
      expect(parsed.host, 'news.example.org');
      expect(parsed.path, '/');
      expect(parsed.fragment, isEmpty);
      expect(parsed.queryParameters['feed'], 'yeniduzen');
      expect(
        parsed.queryParameters['item'],
        'https://www.yeniduzen.com/article-42',
      );
      expect(parsed.queryParameters.containsKey('columnist'), isFalse);

      // Default base URL fallback on non-web
      final defaultUrl = buildArticleShareUrl(item);
      expect(defaultUrl, startsWith(defaultAppBaseUrl));
    });

    test('buildSharePayload avoids duplicating app name and headline', () {
      final feed = Feed(
        'cyprusmail',
        'Cyprus Mail',
        DateTime(2026, 10, 22),
        null,
        'https://cyprus-mail.com',
        const [],
        'en',
      );
      final item = FeedItem(
        'Nicosia cultural festival opens',
        DateTime(2026, 10, 22, 10, 0),
        'Summary',
        '<p>Detail</p>',
        null,
        'https://cyprus-mail.com/festival',
      )..feed = feed;

      final payload = buildSharePayload(
        item,
        baseUri: Uri.parse('https://amathus.example.com/'),
      );

      expect(payload.subject, isEmpty);
      expect(
        payload.text,
        'https://amathus.example.com/?feed=cyprusmail&item=https%3A%2F%2Fcyprus-mail.com%2Ffestival',
      );
    });

    test('parseArticleDeepLink parses query parameters cleanly', () {
      final target = parseArticleDeepLink(
        Uri.parse(
          'https://amathus.example.com/?feed=yeniduzen&item=https%3A%2F%2Fwww.yeniduzen.com%2Fa1&columnist=1',
        ),
      );
      expect(target, isNotNull);
      expect(target!.feedId, 'yeniduzen');
      expect(target.itemUrl, 'https://www.yeniduzen.com/a1');
      expect(target.isColumnist, isTrue);

      final withoutFeed = parseArticleDeepLink(
        Uri.parse(
          'https://amathus.example.com/?item=https%3A%2F%2Fcyprus-mail.com%2Fstory',
        ),
      );
      expect(withoutFeed, isNotNull);
      expect(withoutFeed!.feedId, isNull);
      expect(withoutFeed.itemUrl, 'https://cyprus-mail.com/story');
      expect(withoutFeed.isColumnist, isFalse);

      expect(parseArticleDeepLink(Uri.parse('https://amathus.example.com/')),
          isNull);
    });

    testWidgets(
        'AmathusApp opens FeedItemView on startup when given an article deep link',
        (WidgetTester tester) async {
      final feed = Feed(
        'cyprusmail',
        'Cyprus Mail',
        DateTime(2026, 10, 22),
        null,
        'https://cyprus-mail.com',
        const [],
        'en',
      );
      final deepLinkedItem = FeedItem(
        'Deep Linked Headline',
        DateTime(2026, 10, 22, 11, 0),
        'Deep linked summary',
        '<p>Deep linked body content</p>',
        null,
        'https://cyprus-mail.com/deep-linked',
      )..feed = feed;

      DeepLinkTarget? receivedTarget;

      await tester.pumpWidget(
        AmathusApp(
          initialUri: Uri.parse(
            'https://amathus.example.com/?feed=cyprusmail&item=https%3A%2F%2Fcyprus-mail.com%2Fdeep-linked',
          ),
          deepLinkResolver: (target) async {
            receivedTarget = target;
            return deepLinkedItem;
          },
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(receivedTarget, isNotNull);
      expect(receivedTarget!.feedId, 'cyprusmail');
      expect(receivedTarget!.itemUrl, 'https://cyprus-mail.com/deep-linked');
      expect(receivedTarget!.isOverviewStory, isFalse);
      expect(find.byType(FeedItemView), findsOneWidget);
      expect(find.text('Deep Linked Headline'), findsOneWidget);
    });

    test('buildOverviewShareUrl and buildOverviewSharePayload encode story param',
        () {
      final article = FeedItem(
        'Source headline',
        DateTime(2026, 12, 29, 10, 0),
        'Source summary',
        '<p>Source detail</p>',
        null,
        'https://cyprus-mail.com/ai-story-source',
      );
      final source = OverviewStorySource(
        feedId: 'cyprusmail',
        feedTitle: 'Cyprus Mail',
        feedLanguage: 'en',
        article: article,
      );
      final story = OverviewStory(
        id: 'story-2',
        titleEn: 'AI Summary Headline',
        titleTr: 'YZ Özet Başlığı',
        titleEl: 'Τίτλος Περίληψης',
        narrativeEn: 'Combined AI summary narrative.',
        narrativeTr: 'Birleşik YZ özeti.',
        narrativeEl: 'Συνδυασμένη περίληψη.',
        publishDate: DateTime(2026, 12, 29, 10, 0),
        sources: [source],
      );

      final payload = buildOverviewSharePayload(
        story,
        title: 'AI Summary Headline',
        baseUri: Uri.parse('https://amathus.example.com/share'),
      );
      expect(payload.subject, isEmpty);
      final parsed = Uri.parse(payload.text);
      expect(parsed.path, '/share');
      expect(parsed.queryParameters['story'], 'story-2');
      expect(parsed.queryParameters.containsKey('feed'), isFalse);
      expect(parsed.queryParameters.containsKey('item'), isFalse);
      expect(parsed.queryParameters.containsKey('columnist'), isFalse);

      final colUrl = buildOverviewShareUrl(
        story,
        isColumnist: true,
        baseUri: Uri.parse('https://amathus.example.com/share'),
      );
      final colParsed = Uri.parse(colUrl);
      expect(colParsed.queryParameters['story'], 'story-2');
      expect(colParsed.queryParameters['columnist'], '1');
      expect(colParsed.queryParameters.containsKey('feed'), isFalse);
      expect(colParsed.queryParameters.containsKey('item'), isFalse);
    });

    test('parseArticleDeepLink parses overview story links with or without item',
        () {
      final withBoth = parseArticleDeepLink(
        Uri.parse(
          'https://amathus.example.com/?story=story-1&feed=yeniduzen&item=https%3A%2F%2Fwww.yeniduzen.com%2Fa1',
        ),
      );
      expect(withBoth, isNotNull);
      expect(withBoth!.isOverviewStory, isTrue);
      expect(withBoth.storyId, 'story-1');
      expect(withBoth.feedId, 'yeniduzen');
      expect(withBoth.itemUrl, 'https://www.yeniduzen.com/a1');

      final storyOnly = parseArticleDeepLink(
        Uri.parse('https://amathus.example.com/?story=story-3&columnist=1'),
      );
      expect(storyOnly, isNotNull);
      expect(storyOnly!.isOverviewStory, isTrue);
      expect(storyOnly.storyId, 'story-3');
      expect(storyOnly.itemUrl, isEmpty);
      expect(storyOnly.isColumnist, isTrue);
    });

    testWidgets(
        'AmathusApp opens OverviewStoryView when given a story deep link',
        (WidgetTester tester) async {
      final article = FeedItem(
        'Original newspaper headline',
        DateTime(2026, 12, 29, 10, 0),
        'Original summary',
        '<p>Original body</p>',
        null,
        'https://cyprus-mail.com/story-source',
      );
      final source = OverviewStorySource(
        feedId: 'cyprusmail',
        feedTitle: 'Cyprus Mail',
        feedLanguage: 'en',
        article: article,
      );
      final story = OverviewStory(
        id: 'story-1',
        titleEn: 'AI Overview Story Headline',
        titleTr: 'YZ Hikaye Başlığı',
        titleEl: 'Τίτλος Ιστορίας',
        narrativeEn: 'Synthesized multi-source summary.',
        narrativeTr: 'Çok kaynaklı özet.',
        narrativeEl: 'Συνθετική περίληψη.',
        publishDate: DateTime(2026, 12, 29, 10, 0),
        sources: [source],
      );

      DeepLinkTarget? receivedStoryTarget;
      var articleResolverCalled = false;

      await tester.pumpWidget(
        AmathusApp(
          initialUri: Uri.parse(
            'https://amathus.example.com/?story=story-1&feed=cyprusmail&item=https%3A%2F%2Fcyprus-mail.com%2Fstory-source',
          ),
          overviewStoryResolver: (target) async {
            receivedStoryTarget = target;
            return story;
          },
          deepLinkResolver: (_) async {
            articleResolverCalled = true;
            return article;
          },
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(receivedStoryTarget, isNotNull);
      expect(receivedStoryTarget!.isOverviewStory, isTrue);
      expect(articleResolverCalled, isFalse);
      expect(find.byType(OverviewStoryView), findsOneWidget);
      expect(find.text('AI Overview Story Headline'), findsOneWidget);
      expect(find.text('Synthesized multi-source summary.'), findsOneWidget);
    });

    testWidgets(
        'AmathusApp falls back to FeedItemView when overview story rotated out',
        (WidgetTester tester) async {
      final feed = Feed(
        'cyprusmail',
        'Cyprus Mail',
        DateTime(2026, 12, 29),
        null,
        'https://cyprus-mail.com',
        const [],
        'en',
      );
      final fallbackItem = FeedItem(
        'Fallback Newspaper Headline',
        DateTime(2026, 12, 29, 10, 0),
        'Fallback summary',
        '<p>Fallback body</p>',
        null,
        'https://cyprus-mail.com/rotated-out',
      )..feed = feed;

      await tester.pumpWidget(
        AmathusApp(
          initialUri: Uri.parse(
            'https://amathus.example.com/?story=story-1&feed=cyprusmail&item=https%3A%2F%2Fcyprus-mail.com%2Frotated-out',
          ),
          overviewStoryResolver: (_) async => null,
          deepLinkResolver: (_) async => fallbackItem,
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(OverviewStoryView), findsNothing);
      expect(find.byType(FeedItemView), findsOneWidget);
      expect(find.text('Fallback Newspaper Headline'), findsOneWidget);
    });
  });

  group('Issue #16: All News card layout & logo tap alignment with Top Stories',
      () {
    testWidgets(
        'FeedItemListTileWide moves timestamp to top right, removes newspaper name text, and opens article on logo tap',
        (WidgetTester tester) async {
      final feed = Feed(
        'cyprusmail',
        'Cyprus Mail',
        DateTime.now(),
        null,
        'https://cyprus-mail.com',
        const [],
        'en',
      );
      final item = FeedItem(
        'Wide Card News Headline',
        DateTime.now().subtract(const Duration(hours: 2)),
        'Summary of the wide card article.',
        '<p>Full wide card body.</p>',
        null,
        'https://cyprus-mail.com/wide-1',
      )..feed = feed;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedItemListTileWide(item: item),
          ),
        ),
      );

      // Newspaper name text is NOT rendered next to the logo (only inside FeedImage fallback when imageUrl is null)
      expect(find.byType(FeedImage), findsOneWidget);
      final allCyprusMailTexts = find.textContaining('Cyprus Mail');
      final insideLogoTexts = find.descendant(
        of: find.byType(FeedImage),
        matching: find.textContaining('Cyprus Mail'),
      );
      expect(
        allCyprusMailTexts.evaluate().length,
        insideLogoTexts.evaluate().length,
      );

      // Relative timestamp with clock icon is at the top right (above the headline)
      final clockFinder = find.byIcon(Icons.schedule_rounded);
      expect(clockFinder, findsOneWidget);
      final clockPos = tester.getCenter(clockFinder);
      final titlePos = tester.getCenter(find.text('Wide Card News Headline'));
      expect(clockPos.dy, lessThan(titlePos.dy));

      // Tapping the newspaper logo opens FeedItemView instead of filtering
      await tester.tap(find.byType(FeedImage));
      await tester.pumpAndSettle();

      expect(Constants.selectedFeedIdNotifier.value, isNull);
      expect(find.byType(FeedItemView), findsOneWidget);
      expect(find.text('Wide Card News Headline'), findsOneWidget);
    });

    testWidgets(
        'FeedItemListTile moves timestamp to top right, removes newspaper name text, and opens article on logo tap',
        (WidgetTester tester) async {
      final feed = Feed(
        'cyprusmail',
        'Cyprus Mail',
        DateTime.now(),
        null,
        'https://cyprus-mail.com',
        const [],
        'en',
      );
      final item = FeedItem(
        'Compact Card News Headline',
        DateTime.now().subtract(const Duration(hours: 3)),
        'Summary of the compact card article.',
        '<p>Full compact card body.</p>',
        null,
        'https://cyprus-mail.com/compact-1',
      )..feed = feed;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedItemListTile(item: item),
          ),
        ),
      );

      // Newspaper name text is NOT rendered next to the logo (only inside FeedImage fallback when imageUrl is null)
      expect(find.byType(FeedImage), findsOneWidget);
      final allCyprusMailTexts = find.textContaining('Cyprus Mail');
      final insideLogoTexts = find.descendant(
        of: find.byType(FeedImage),
        matching: find.textContaining('Cyprus Mail'),
      );
      expect(
        allCyprusMailTexts.evaluate().length,
        insideLogoTexts.evaluate().length,
      );

      // Relative timestamp with clock icon is at the top right (above the headline)
      final clockFinder = find.byIcon(Icons.schedule_rounded);
      expect(clockFinder, findsOneWidget);
      final clockPos = tester.getCenter(clockFinder);
      final titlePos = tester.getCenter(find.text('Compact Card News Headline'));
      expect(clockPos.dy, lessThan(titlePos.dy));

      // Tapping the newspaper logo opens FeedItemView instead of filtering
      await tester.tap(find.byType(FeedImage));
      await tester.pumpAndSettle();

      expect(Constants.selectedFeedIdNotifier.value, isNull);
      expect(find.byType(FeedItemView), findsOneWidget);
      expect(find.text('Compact Card News Headline'), findsOneWidget);
    });

    test(
        'TranslateController truncates oversized title, summary, and detail to API limits',
        () {
      final longTitle = List.filled(120, 'Κύπρος').join(' ');
      final longSummary = List.filled(600, 'Ειδήσεις').join(' ');
      final longDetail = List.filled(3000, 'Παράγραφος').join(' ');

      expect(longTitle.length, greaterThan(TranslateController.maxTitleChars));
      expect(
        longSummary.length,
        greaterThan(TranslateController.maxSummaryChars),
      );
      expect(
        longDetail.length,
        greaterThan(TranslateController.maxDetailChars),
      );

      final payload = TranslateController.buildTranslateRequestPayload(
        title: longTitle,
        summary: longSummary,
        detail: longDetail,
        sourceLanguage: 'el',
        targetLanguage: 'en',
      );

      expect(
        payload['Title']!.length,
        lessThanOrEqualTo(TranslateController.maxTitleChars),
      );
      expect(
        payload['Summary']!.length,
        lessThanOrEqualTo(TranslateController.maxSummaryChars),
      );
      expect(
        payload['Detail']!.length,
        lessThanOrEqualTo(TranslateController.maxDetailChars),
      );
      expect(payload['Title']!.endsWith(' '), isFalse);
      expect(payload['Summary']!.endsWith(' '), isFalse);
      expect(payload['SourceLanguage'], 'el');
      expect(payload['TargetLanguage'], 'en');

      // Short text is preserved untouched
      expect(
        TranslateController.truncateForTranslation('Short text', 500),
        'Short text',
      );
    });

    testWidgets(
        'Translation flag badge renders to the left of ShareIconButton in footer row on both wide and compact news cards',
        (WidgetTester tester) async {
      final elFeed = Feed(
        'philenews',
        'Philenews',
        DateTime.now(),
        null,
        'https://www.philenews.com',
        const [],
        'el',
      );
      final wideItem = FeedItem(
        'Ελληνική είδηση',
        DateTime.now().subtract(const Duration(hours: 1)),
        'Περίληψη άρθρου',
        '<p>Κείμενο</p>',
        null,
        'https://www.philenews.com/wide-flag-test',
      )..feed = elFeed;
      TranslateController.activeLanguageNotifier(wideItem).value = 'en';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedItemListTileWide(item: wideItem),
          ),
        ),
      );

      final wideBadge = find.byType(SourceAndTranslationBadges);
      final wideShare = find.byType(ShareIconButton);
      expect(wideBadge, findsOneWidget);
      expect(wideShare, findsOneWidget);

      final wideBadgePos = tester.getCenter(wideBadge);
      final wideSharePos = tester.getCenter(wideShare);
      final wideTitlePos = tester.getCenter(find.text('Ελληνική είδηση'));
      expect(wideBadgePos.dx, lessThan(wideSharePos.dx));
      expect((wideBadgePos.dy - wideSharePos.dy).abs(), lessThan(8.0));
      expect(wideBadgePos.dy, greaterThan(wideTitlePos.dy));

      final compactItem = FeedItem(
        'Σύντομη είδηση',
        DateTime.now().subtract(const Duration(hours: 1)),
        'Περίληψη',
        '<p>Κείμενο</p>',
        null,
        'https://www.philenews.com/compact-flag-test',
      )..feed = elFeed;
      TranslateController.activeLanguageNotifier(compactItem).value = 'en';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedItemListTile(item: compactItem),
          ),
        ),
      );

      final compactBadge = find.byType(SourceAndTranslationBadges);
      final compactShare = find.byType(ShareIconButton);
      expect(compactBadge, findsOneWidget);
      expect(compactShare, findsOneWidget);

      final compactBadgePos = tester.getCenter(compactBadge);
      final compactSharePos = tester.getCenter(compactShare);
      final compactTitlePos = tester.getCenter(find.text('Σύντομη είδηση'));
      expect(compactBadgePos.dx, lessThan(compactSharePos.dx));
      expect((compactBadgePos.dy - compactSharePos.dy).abs(), lessThan(8.0));
      expect(compactBadgePos.dy, greaterThan(compactTitlePos.dy));
    });
  });
}
