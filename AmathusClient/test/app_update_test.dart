import 'package:amathus/controllers/app_update_controller.dart';
import 'package:amathus/controllers/feeds_controller.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/settings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUpdateClient implements AppUpdatePlatformClient {
  AppUpdateInfo? nextInfo;
  Object? checkError;
  AppUpdateResult flexibleResult = AppUpdateResult.success;
  Object? completeError;

  int checkCalls = 0;
  int startFlexibleCalls = 0;
  int completeCalls = 0;

  @override
  Future<AppUpdateInfo> checkForUpdate() async {
    checkCalls++;
    if (checkError != null) throw checkError!;
    return nextInfo ??
        _makeInfo(
          availability: UpdateAvailability.updateNotAvailable,
          flexibleAllowed: false,
        );
  }

  @override
  Future<AppUpdateResult> startFlexibleUpdate() async {
    startFlexibleCalls++;
    return flexibleResult;
  }

  @override
  Future<void> completeFlexibleUpdate() async {
    completeCalls++;
    if (completeError != null) throw completeError!;
  }
}

AppUpdateInfo _makeInfo({
  UpdateAvailability availability = UpdateAvailability.updateAvailable,
  bool flexibleAllowed = true,
  InstallStatus installStatus = InstallStatus.unknown,
}) {
  return AppUpdateInfo(
    updateAvailability: availability,
    immediateUpdateAllowed: false,
    immediateAllowedPreconditions: const [],
    flexibleUpdateAllowed: flexibleAllowed,
    flexibleAllowedPreconditions: const [],
    availableVersionCode: 2,
    installStatus: installStatus,
    packageName: 'dev.atamel.cyprusbicommunalnews',
    clientVersionStalenessDays: 1,
    updatePriority: 0,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Constants.languageNotifier.value = 'en';
    AppUpdateController.instance.resetForTesting();
  });

  tearDown(() {
    AppUpdateController.instance.resetForTesting();
  });

  testWidgets(
      'flexible update downloads, shows Restart SnackBar, and completes on tap',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..nextInfo = _makeInfo(
        availability: UpdateAvailability.updateAvailable,
        flexibleAllowed: true,
      )
      ..flexibleResult = AppUpdateResult.success;

    final controller = AppUpdateController.forTesting(client: fake);
    controller.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    await controller.checkOnLaunch();
    await tester.pumpAndSettle();

    expect(fake.checkCalls, 1);
    expect(fake.startFlexibleCalls, 1);
    expect(controller.statusNotifier.value, AppUpdateStatus.downloaded);
    expect(find.text(Constants.APP_UPDATE_SNACKBAR_READY), findsOneWidget);
    expect(find.text(Constants.APP_UPDATE_RESTART_ACTION), findsOneWidget);

    await tester.tap(find.text(Constants.APP_UPDATE_RESTART_ACTION));
    await tester.pumpAndSettle();

    expect(fake.completeCalls, 1);
  });

  testWidgets(
      'user denying flexible update resets to idle without error SnackBar',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..nextInfo = _makeInfo()
      ..flexibleResult = AppUpdateResult.userDeniedUpdate;

    final controller = AppUpdateController.forTesting(client: fake);
    controller.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    await controller.checkForUpdate(userInitiated: true);
    await tester.pumpAndSettle();

    expect(controller.statusNotifier.value, AppUpdateStatus.idle);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets(
      'no update available is silent on launch and shows feedback on manual check',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..nextInfo = _makeInfo(
        availability: UpdateAvailability.updateNotAvailable,
        flexibleAllowed: false,
      );

    final controller = AppUpdateController.forTesting(client: fake);
    controller.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    await controller.checkOnLaunch();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await controller.checkForUpdate(userInitiated: true);
    await tester.pumpAndSettle();
    expect(find.text(Constants.APP_UPDATE_UP_TO_DATE), findsOneWidget);
  });

  testWidgets(
      'PlatformException is silent on launch and shows feedback on manual check',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..checkError = PlatformException(code: 'TASK_FAILURE');

    final controller = AppUpdateController.forTesting(client: fake);
    controller.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    await controller.checkOnLaunch();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await controller.checkForUpdate(userInitiated: true);
    await tester.pumpAndSettle();
    expect(find.text(Constants.APP_UPDATE_CHECK_FAILED), findsOneWidget);
  });

  testWidgets(
      'resume check prompts Restart when downloaded and does not re-prompt otherwise',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..nextInfo = _makeInfo(
        availability: UpdateAvailability.updateAvailable,
        flexibleAllowed: true,
        installStatus: InstallStatus.unknown,
      );

    final controller = AppUpdateController.forTesting(client: fake);
    controller.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    // Not downloaded yet -> should not start flexible update on resume.
    await controller.checkForDownloadedUpdateOnResume();
    await tester.pumpAndSettle();
    expect(fake.startFlexibleCalls, 0);
    expect(find.byType(SnackBar), findsNothing);

    // Now downloaded in background -> should show Restart SnackBar.
    fake.nextInfo = _makeInfo(
      availability: UpdateAvailability.developerTriggeredUpdateInProgress,
      flexibleAllowed: true,
      installStatus: InstallStatus.downloaded,
    );
    await controller.checkForDownloadedUpdateOnResume();
    await tester.pumpAndSettle();
    expect(controller.statusNotifier.value, AppUpdateStatus.downloaded);
    expect(find.text(Constants.APP_UPDATE_RESTART_ACTION), findsOneWidget);
  });

  testWidgets('SettingsView renders App Updates card on Android and hides it on unsupported platforms',
      (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final fake = _FakeUpdateClient()
      ..nextInfo = _makeInfo(
        availability: UpdateAvailability.updateAvailable,
        flexibleAllowed: true,
      )
      ..flexibleResult = AppUpdateResult.success;

    final sampleFeed = Feed(
      'testfeed',
      'Test Paper',
      DateTime.utc(2026, 1, 1),
      null,
      'https://example.com',
      const [],
      'en',
    );
    FeedsController.setCachedFeeds([sampleFeed]);
    SharedPreferences.setMockInitialValues({
      Constants.FEEDS_FILE:
          '[{"Id":"testfeed","Title":"Test Paper","Language":"en","LastUpdatedTime":"2026-01-01T00:00:00.000Z","ImageUrl":null,"Url":"https://example.com","Items":[]}]',
    });

    AppUpdateController.instance.configureForTesting(
      client: fake,
      isSupportedOverride: true,
    );
    AppUpdateController.instance.attachScaffoldMessenger(messengerKey);

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: SettingsView(key: UniqueKey()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(Constants.APP_UPDATE_SECTION_TITLE), findsOneWidget);
    expect(find.text(Constants.APP_UPDATE_CHECK_BUTTON), findsOneWidget);

    await tester.tap(find.text(Constants.APP_UPDATE_CHECK_BUTTON));
    await tester.pumpAndSettle();

    expect(fake.checkCalls, 1);
    expect(fake.startFlexibleCalls, 1);
    expect(find.text(Constants.APP_UPDATE_READY_TITLE), findsOneWidget);
    expect(find.text(Constants.APP_UPDATE_RESTART_ACTION), findsAtLeastNWidgets(1));

    // Unsupported platform hides the card.
    AppUpdateController.instance.configureForTesting(
      client: fake,
      isSupportedOverride: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: SettingsView(key: UniqueKey()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(Constants.APP_UPDATE_SECTION_TITLE), findsNothing);
  });
}
