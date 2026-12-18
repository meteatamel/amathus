import 'package:amathus/utils/constants.dart' as Constants;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  downloaded,
  unavailable,
}

class AppVersionInfo {
  final String version;
  final String buildNumber;

  const AppVersionInfo({
    required this.version,
    required this.buildNumber,
  });

  String get formatted =>
      buildNumber.isNotEmpty ? '$version ($buildNumber)' : version;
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

typedef AppVersionLoader = Future<AppVersionInfo> Function();

Future<AppVersionInfo> _defaultVersionLoader() async {
  final info = await PackageInfo.fromPlatform();
  return AppVersionInfo(
    version: info.version,
    buildNumber: info.buildNumber,
  );
}

class AppUpdateController {
  static const String _playStorePackageId = 'dev.atamel.cyprusbicommunalnews';

  AppUpdateController._({
    AppUpdatePlatformClient? client,
    bool? isSupportedOverride,
    AppVersionLoader? versionLoader,
  })  : _client = client ?? const _PlayInAppUpdateClient(),
        _isSupportedOverride = isSupportedOverride,
        _versionLoader = versionLoader ?? _defaultVersionLoader;

  static final AppUpdateController instance = AppUpdateController._();

  @visibleForTesting
  factory AppUpdateController.forTesting({
    required AppUpdatePlatformClient client,
    bool isSupported = true,
    AppVersionLoader? versionLoader,
  }) {
    return AppUpdateController._(
      client: client,
      isSupportedOverride: isSupported,
      versionLoader: versionLoader ??
          () async => const AppVersionInfo(version: '0.3.1', buildNumber: '5'),
    );
  }

  AppUpdatePlatformClient _client;
  bool? _isSupportedOverride;
  AppVersionLoader _versionLoader;

  final ValueNotifier<AppUpdateStatus> statusNotifier =
      ValueNotifier<AppUpdateStatus>(AppUpdateStatus.idle);
  final ValueNotifier<AppVersionInfo?> currentVersionNotifier =
      ValueNotifier<AppVersionInfo?>(null);
  final ValueNotifier<int?> availableVersionCodeNotifier =
      ValueNotifier<int?>(null);

  GlobalKey<ScaffoldMessengerState>? _messengerKey;
  bool _launchCheckStarted = false;
  bool _flexibleUpdateAllowed = false;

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
    AppVersionLoader? versionLoader,
  }) {
    _client = client ?? const _PlayInAppUpdateClient();
    _isSupportedOverride = isSupportedOverride;
    _versionLoader = versionLoader ??
        () async => const AppVersionInfo(version: '0.3.1', buildNumber: '5');
    statusNotifier.value = AppUpdateStatus.idle;
    currentVersionNotifier.value = null;
    availableVersionCodeNotifier.value = null;
    _launchCheckStarted = false;
    _flexibleUpdateAllowed = false;
  }

  @visibleForTesting
  void resetForTesting() {
    _client = const _PlayInAppUpdateClient();
    _isSupportedOverride = null;
    _versionLoader = _defaultVersionLoader;
    statusNotifier.value = AppUpdateStatus.idle;
    currentVersionNotifier.value = null;
    availableVersionCodeNotifier.value = null;
    _launchCheckStarted = false;
    _flexibleUpdateAllowed = false;
  }

  /// Loads and caches the installed app version and build number.
  Future<AppVersionInfo?> loadCurrentVersion() async {
    if (currentVersionNotifier.value != null) {
      return currentVersionNotifier.value;
    }
    try {
      final info = await _versionLoader();
      currentVersionNotifier.value = info;
      return info;
    } catch (e) {
      debugPrint('Could not read package version info: $e');
      return null;
    }
  }

  /// Silently checks Google Play for update availability without starting a
  /// download, populating [statusNotifier] and [availableVersionCodeNotifier].
  Future<void> refreshAvailability() async {
    await loadCurrentVersion();
    if (!isSupportedPlatform) return;

    final current = statusNotifier.value;
    if (current == AppUpdateStatus.checking ||
        current == AppUpdateStatus.downloading ||
        current == AppUpdateStatus.downloaded) {
      return;
    }

    statusNotifier.value = AppUpdateStatus.checking;

    try {
      final info = await _client.checkForUpdate();
      _applyCheckInfo(info);
    } catch (e) {
      debugPrint('In-app update availability check failed: $e');
      availableVersionCodeNotifier.value = null;
      _flexibleUpdateAllowed = false;
      statusNotifier.value = AppUpdateStatus.unavailable;
    }
  }

  void _applyCheckInfo(AppUpdateInfo info) {
    _flexibleUpdateAllowed = info.flexibleUpdateAllowed;
    if (info.installStatus == InstallStatus.downloaded) {
      availableVersionCodeNotifier.value = info.availableVersionCode;
      statusNotifier.value = AppUpdateStatus.downloaded;
      return;
    }
    if (info.updateAvailability == UpdateAvailability.updateAvailable) {
      availableVersionCodeNotifier.value = info.availableVersionCode;
      statusNotifier.value = AppUpdateStatus.updateAvailable;
      return;
    }
    if (info.updateAvailability == UpdateAvailability.updateNotAvailable) {
      availableVersionCodeNotifier.value = null;
      statusNotifier.value = AppUpdateStatus.upToDate;
      return;
    }
    availableVersionCodeNotifier.value = null;
    statusNotifier.value = AppUpdateStatus.unavailable;
  }

  /// Runs a one-time automatic flexible update check when the app launches.
  Future<void> checkOnLaunch() async {
    await loadCurrentVersion();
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
        availableVersionCodeNotifier.value = info.availableVersionCode;
        statusNotifier.value = AppUpdateStatus.downloaded;
        _showUpdateReadySnackBar();
      }
    } catch (e) {
      debugPrint('In-app update resume check skipped: $e');
    }
  }

  /// Starts upgrading when an update is available (called by the Settings
  /// Upgrade button). Falls back to opening the Play Store listing if flexible
  /// in-app update is not allowed for the available release.
  Future<void> startUpdate() async {
    if (!isSupportedPlatform) return;

    final current = statusNotifier.value;
    if (current == AppUpdateStatus.downloaded) {
      await completeUpdate();
      return;
    }
    if (current == AppUpdateStatus.checking ||
        current == AppUpdateStatus.downloading) {
      return;
    }

    if (current == AppUpdateStatus.updateAvailable && !_flexibleUpdateAllowed) {
      await _openPlayStoreListing();
      return;
    }

    await checkForUpdate(userInitiated: true);
  }

  /// Checks Google Play for an available update and starts a flexible update
  /// if one is allowed.
  Future<void> checkForUpdate({bool userInitiated = false}) async {
    await loadCurrentVersion();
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
      _flexibleUpdateAllowed = info.flexibleUpdateAllowed;

      if (info.installStatus == InstallStatus.downloaded) {
        availableVersionCodeNotifier.value = info.availableVersionCode;
        statusNotifier.value = AppUpdateStatus.downloaded;
        _showUpdateReadySnackBar();
        return;
      }

      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        availableVersionCodeNotifier.value = info.availableVersionCode;
        if (info.flexibleUpdateAllowed) {
          statusNotifier.value = AppUpdateStatus.downloading;
          final result = await _client.startFlexibleUpdate();

          if (result == AppUpdateResult.success) {
            statusNotifier.value = AppUpdateStatus.downloaded;
            _showUpdateReadySnackBar();
          } else {
            statusNotifier.value = AppUpdateStatus.updateAvailable;
            if (userInitiated && result == AppUpdateResult.inAppUpdateFailed) {
              _showInfoSnackBar(Constants.APP_UPDATE_CHECK_FAILED);
            }
          }
          return;
        }
        statusNotifier.value = AppUpdateStatus.updateAvailable;
        if (userInitiated) {
          await _openPlayStoreListing();
        }
        return;
      }

      availableVersionCodeNotifier.value = null;
      statusNotifier.value =
          info.updateAvailability == UpdateAvailability.updateNotAvailable
              ? AppUpdateStatus.upToDate
              : AppUpdateStatus.unavailable;
      if (userInitiated) {
        _showInfoSnackBar(Constants.APP_UPDATE_UP_TO_DATE);
      }
    } catch (e) {
      debugPrint('In-app update check failed: $e');
      availableVersionCodeNotifier.value = null;
      statusNotifier.value = AppUpdateStatus.unavailable;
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

  Future<void> _openPlayStoreListing() async {
    final uri = Uri.parse(
      'https://play.google.com/store/apps/details?id=$_playStorePackageId',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Failed to open Play Store listing: $e');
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
