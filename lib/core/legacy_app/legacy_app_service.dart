import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/platform_info.dart';

/// Detects the legacy Zangetsu app (package `com.spyou.watch_app`) and
/// offers a one-tap uninstall through the Android system dialog.
///
/// Hutatsu ships as `com.hutatsu.app`, a different applicationId from the
/// old Zangetsu install, so installing Hutatsu can never replace or remove
/// the old app — the only path is `Intent.ACTION_DELETE`, which always shows
/// the system confirmation. There is no silent uninstall and this never asks
/// for `DELETE_PACKAGES`.
class LegacyAppService {
  static const _channel = MethodChannel('hutatsu/legacy_app');

  /// The legacy package id. A plain constant on purpose: this is the *old*
  /// app's identity, independent of what this app calls itself.
  static const String legacyPackage = 'com.spyou.watch_app';

  /// Uninstall only exists on Android. A function rather than a plain
  /// getter so tests can reach the logic behind it — mirrors
  /// `AppIconService.isSupported`.
  static bool Function() isSupported = _isSupported;
  static bool _isSupported() => PlatformInfo.system().isAndroid;

  @visibleForTesting
  static void resetSupportedForTest() => isSupported = _isSupported;

  bool get supported => isSupported();

  /// True when the legacy app is installed. False on non-Android, when the
  /// native side can't be reached, or when the package is absent.
  Future<bool> isInstalled() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('isInstalled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Fires the system uninstall dialog for the legacy app. Returns true
  /// once the intent was fired; the user still has to confirm in the dialog.
  Future<bool> uninstall() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('uninstall') ?? false;
    } catch (_) {
      return false;
    }
  }
}
