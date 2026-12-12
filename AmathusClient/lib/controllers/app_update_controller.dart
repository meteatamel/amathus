import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

enum AppUpdateStatus {
  idle,
  checking,
  downloading,
  downloaded,
}

abstract class AppUpdatePlatformClient {
  Future<AppUpdateInfo> checkForUpdate();
  Future<AppUpdateResult> startFlexibleUpdate();
  Future<void> completeFlexibleUpdate();
}

class _PlayInAppUpdateClient implements AppUpdatePlatformClient {
  const _PlayInAppUpdateClient();

  @override
  Future<AppUpdateInfo> checkForUpdate() => InAppUpdate.checkForUpdate();

  @override
  Future<AppUpdateResult> startFlexibleUpdate() =>
      InAppUpdate.startFlexibleUpdate();

  @override
  Future<void> completeFlexibleUpdate() => InAppUpdate.completeFlexibleUpdate();
}

class AppUpdateController {
  AppUpdateController._({
    AppUpdatePlatformClient? client,
    bool? isSupportedOverride,
  })  : _client = client ?? const _PlayInAppUpdateClient(),
        _isSupportedOverride = isSupportedOverride;

  static final AppUpdateController instance = AppUpdateController._();

  @visibleForTesting
  factory AppUpdateController.forTesting({
    required AppUpdatePlatformClient client,
    bool isSupported = true,
  }) {
    return AppUpdateController._(
      client: client,
      isSupportedOverride: isSupported,
    );
  }

  AppUpdatePlatformClient _client;
  bool? _isSupportedOverride;

  final ValueNotifier<AppUpdateStatus> statusNotifier =
      ValueNotifier<AppUpdateStatus>(AppUpdateStatus.idle);

  GlobalKey<ScaffoldMessengerState>? _messengerKey;
  bool _launchCheckStarted = false;

  bool get isSupportedPlatform =>
      _isSupportedOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  void attachScaffoldMessenger(GlobalKey<ScaffoldMessengerState> key) {
    _messengerKey = key;
  }

  @visibleForTesting
  void configureForTesting({
    AppUpdatePlatformClient? client,
    bool? isSupportedOverride,
  }) {
    _client = client ?? const _PlayInAppUpdateClient();
    _isSupportedOverride = isSupportedOverride;
    statusNotifier.value = AppUpdateStatus.idle;
    _launchCheckStarted = false;
  }

  @visibleForTesting
  void resetForTesting() {
    _client = const _PlayInAppUpdateClient();
    _isSupportedOverride = null;
    statusNotifier.value = AppUpdateStatus.idle;
    _launchCheckStarted = false;
  }

  /// Runs a one-time automatic flexible update check when the app launches.
  Future<void> checkOnLaunch() async {
    if (!isSupportedPlatform || _launchCheckStarted) return;
    _launchCheckStarted = true;
    await checkForUpdate(userInitiated: false);
  }

  /// Checks whether a flexible update finished downloading while the app was
  /// backgrounded, without re-prompting users who declined an update.
  Future<void> checkForDownloadedUpdateOnResume() async {
    if (!isSupportedPlatform) return;
    if (statusNotifier.value == AppUpdateStatus.checking) return;

    if (statusNotifier.value == AppUpdateStatus.downloaded) {
      _showUpdateReadySnackBar();
      return;
    }

    try {
      final info = await _client.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) {
        statusNotifier.value = AppUpdateStatus.downloaded;
        _showUpdateReadySnackBar();
      }
    } catch (e) {
      debugPrint('In-app update resume check skipped: $e');
    }
  }

  /// Checks Google Play for an available update and starts a flexible update
  /// if one is allowed.
  Future<void> checkForUpdate({bool userInitiated = false}) async {
    if (!isSupportedPlatform) return;

    final current = statusNotifier.value;
    if (current == AppUpdateStatus.downloaded) {
      _showUpdateReadySnackBar();
      return;
    }
    if (current == AppUpdateStatus.checking ||
        current == AppUpdateStatus.downloading) {
      return;
    }

    statusNotifier.value = AppUpdateStatus.checking;

    try {
      final info = await _client.checkForUpdate();

      if (info.installStatus == InstallStatus.downloaded) {
        statusNotifier.value = AppUpdateStatus.downloaded;
        _showUpdateReadySnackBar();
        return;
      }

      if (info.updateAvailability == UpdateAvailability.updateAvailable &&
          info.flexibleUpdateAllowed) {
        statusNotifier.value = AppUpdateStatus.downloading;
        final result = await _client.startFlexibleUpdate();

        if (result == AppUpdateResult.success) {
          statusNotifier.value = AppUpdateStatus.downloaded;
          _showUpdateReadySnackBar();
        } else {
          statusNotifier.value = AppUpdateStatus.idle;
          if (userInitiated && result == AppUpdateResult.inAppUpdateFailed) {
            _showInfoSnackBar(Constants.APP_UPDATE_CHECK_FAILED);
          }
        }
        return;
      }

      statusNotifier.value = AppUpdateStatus.idle;
      if (userInitiated) {
        _showInfoSnackBar(Constants.APP_UPDATE_UP_TO_DATE);
      }
    } catch (e) {
      debugPrint('In-app update check failed: $e');
      statusNotifier.value = AppUpdateStatus.idle;
      if (userInitiated) {
        _showInfoSnackBar(Constants.APP_UPDATE_CHECK_FAILED);
      }
    }
  }

  /// Completes a downloaded flexible update, restarting the app to install it.
  Future<void> completeUpdate() async {
    if (!isSupportedPlatform) return;
    try {
      await _client.completeFlexibleUpdate();
    } catch (e) {
      debugPrint('Failed to complete flexible update: $e');
      _showInfoSnackBar(Constants.APP_UPDATE_CHECK_FAILED);
    }
  }

  void _showUpdateReadySnackBar() {
    final messenger = _messengerKey?.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(Constants.APP_UPDATE_SNACKBAR_READY),
        duration: const Duration(days: 1),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: Constants.APP_UPDATE_RESTART_ACTION,
          onPressed: () {
            completeUpdate();
          },
        ),
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    final messenger = _messengerKey?.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
