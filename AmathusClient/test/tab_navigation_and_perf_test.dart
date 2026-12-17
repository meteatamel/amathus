import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/feeds_controller.dart';
import 'package:amathus/controllers/overview_controller.dart';
import 'package:amathus/main.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/columnists_view.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/overview_view.dart';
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
    Constants.columnistsViewModeNotifier.value = 'latest';
    ConnectivityController.instance.setOfflineForTesting(false);
    SharedPreferences.setMockInitialValues({});
    await Constants.initLanguage();
    await Constants.setLanguage('en');
    await Constants.setSourceLanguage('all');
  });

  testWidgets(
      'Switching bottom tabs preserves OverviewView and ColumnistsView states in IndexedStack',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AmathusApp());
    await tester.pump();

    final overviewStateBefore = tester.state(find.byType(OverviewView));

    // Switch to All News tab (stays inside same OverviewView instance)
    await tester.tap(find.text('All News'));
    await tester.pump();
    expect(Constants.newsViewModeNotifier.value, 'latest');
    expect(
      identical(tester.state(find.byType(OverviewView)), overviewStateBefore),
      isTrue,
    );

    // Switch to All Columns tab (lazily mounts ColumnistsView without disposing OverviewView)
    await tester.tap(find.text('All Columns'));
    await tester.pump();
    expect(find.byType(ColumnistsView), findsOneWidget);
    final columnistsStateBefore = tester.state(find.byType(ColumnistsView));

    // Switch back to Top tab (OverviewView is the exact same preserved State)
    await tester.tap(find.text('Top'));
    await tester.pump();
    expect(Constants.newsViewModeNotifier.value, 'top');
    expect(
      identical(tester.state(find.byType(OverviewView)), overviewStateBefore),
      isTrue,
    );

    // Switch back to All Columns tab (ColumnistsView is the exact same preserved State)
    await tester.tap(find.text('All Columns'));
    await tester.pump();
    expect(
      identical(
        tester.state(find.byType(ColumnistsView)),
        columnistsStateBefore,
      ),
      isTrue,
    );
  });

  test('OverviewStory.effectiveTopic caches result and refreshes after translation',
      () {
    final story = OverviewStory(
      id: 'story-topic-cache',
      titleEn: 'Local update in Nicosia',
      titleTr: 'Lefkoşa gelişmesi',
      titleEl: 'Εξέλιξη στη Λευκωσία',
      narrativeEn: 'Routine municipal announcement in Nicosia.',
      narrativeTr: 'Lefkoşa belediye duyurusu.',
      narrativeEl: 'Ανακοίνωση δήμου στη Λευκωσία.',
      publishDate: DateTime(2026, 12, 17, 10, 0),
      sources: const [],
    );

    final initialTopic = story.effectiveTopic;
    expect(initialTopic, 'society');
    expect(story.effectiveTopic, initialTopic);

    story.applyTranslation(
      'en',
      title: 'Cyprus AI startup raises venture capital in Nicosia',
      narrative: 'New artificial intelligence software launch in Cyprus.',
    );
    expect(story.effectiveTopic, 'tech');
  });

  test('FeedItem.effectiveTopic returns consistent cached value', () {
    final item = FeedItem(
      'Omonia wins football championship match',
      DateTime(2026, 12, 17, 10, 0),
      'Great match at the stadium in Nicosia.',
      null,
      null,
      'https://example.com/sports/1',
    );

    expect(item.effectiveTopic, 'sports');
    expect(item.effectiveTopic, 'sports');
  });
}
