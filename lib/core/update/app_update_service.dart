import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

/// Google Play in-app updates (Android only).
///
/// Strategy:
/// * High-priority releases (Play Console `inAppUpdatePriority` >= 4) or a
///   version that is [immediateStalenessDays] old use the blocking
///   "immediate" flow.
/// * Everything else uses the "flexible" flow: the update downloads in the
///   background and [onFlexibleUpdateDownloaded] lets the UI offer a restart.
/// * An immediate update interrupted mid-way is resumed on the next check, as
///   Play requires.
class AppUpdateService {
  static final AppUpdateService _instance = AppUpdateService._internal();
  factory AppUpdateService() => _instance;
  AppUpdateService._internal();

  static const int highPriorityThreshold = 4;
  static const int immediateStalenessDays = 14;

  /// Called once a flexible update has finished downloading and is ready to
  /// install via [completeFlexibleUpdate].
  VoidCallback? onFlexibleUpdateDownloaded;

  StreamSubscription<InstallStatus>? _installSubscription;
  bool _checking = false;
  bool _flexibleUpdateStarted = false;

  /// The user dismissed an update prompt: don't ask again until the next
  /// cold start.
  bool _userDeclined = false;

  bool get _supported => !kIsWeb && Platform.isAndroid && !kDebugMode;

  /// Checks Play for an update and starts the appropriate flow. Safe to call
  /// on every launch and resume; never throws.
  Future<void> checkForUpdate() async {
    if (!_supported || _checking) return;
    _checking = true;
    try {
      final info = await InAppUpdate.checkForUpdate();

      // A flexible update downloaded earlier (maybe in a previous session)
      // is waiting to be installed.
      if (info.installStatus == InstallStatus.downloaded) {
        onFlexibleUpdateDownloaded?.call();
        return;
      }

      // An immediate update was interrupted (e.g. app was backgrounded);
      // Play requires resuming it.
      if (info.updateAvailability ==
          UpdateAvailability.developerTriggeredUpdateInProgress) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }

      if (info.updateAvailability != UpdateAvailability.updateAvailable ||
          _userDeclined) {
        return;
      }

      final urgent =
          info.updatePriority >= highPriorityThreshold ||
          (info.clientVersionStalenessDays ?? 0) >= immediateStalenessDays;

      if (urgent && info.immediateUpdateAllowed) {
        final result = await InAppUpdate.performImmediateUpdate();
        // Cancelling resumes the app; don't re-open the update screen on
        // every resume.
        if (result == AppUpdateResult.userDeniedUpdate) _userDeclined = true;
      } else if (info.flexibleUpdateAllowed && !_flexibleUpdateStarted) {
        await _startFlexibleUpdate();
      }
    } catch (e) {
      // Not installed from Play, no Play Store, offline, etc.
      debugPrint('AppUpdateService: update check failed: $e');
    } finally {
      _checking = false;
    }
  }

  Future<void> _startFlexibleUpdate() async {
    _installSubscription ??= InAppUpdate.installUpdateListener.listen(
      (status) {
        if (status == InstallStatus.downloaded) {
          onFlexibleUpdateDownloaded?.call();
        } else if (status == InstallStatus.failed ||
            status == InstallStatus.canceled) {
          _flexibleUpdateStarted = false;
        }
      },
      onError: (Object e) =>
          debugPrint('AppUpdateService: install listener error: $e'),
    );

    final result = await InAppUpdate.startFlexibleUpdate();
    switch (result) {
      case AppUpdateResult.success:
        _flexibleUpdateStarted = true;
      case AppUpdateResult.userDeniedUpdate:
        _userDeclined = true;
      case AppUpdateResult.inAppUpdateFailed:
        break;
    }
  }

  /// Installs a downloaded flexible update; the app restarts.
  Future<void> completeFlexibleUpdate() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (e) {
      debugPrint('AppUpdateService: completing update failed: $e');
    }
  }
}
