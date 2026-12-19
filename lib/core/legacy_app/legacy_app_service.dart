import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';


/// Legacy-app detection, honestly DISABLED (owner order 2026-12-19):
/// the old app identity is no longer referenced anywhere, so there is
/// nothing to detect or uninstall from here. The service stays as a
/// fail-closed stub so Settings simply never shows the removal card;
/// removing the old app is a manual uninstall in Android settings.
class LegacyAppService {
  static const _channel = MethodChannel('hutatsu/legacy_app');

  /// Empty on purpose: no legacy package identity is referenced.
  static const String legacyPackage = ''; // disabled: no legacy identity referenced

  /// Uninstall only exists on Android. A function rather than a plain
  /// getter so tests can reach the logic behind it — mirrors
  /// `AppIconService.isSupported`.
  static bool Function() isSupported = _isSupported;
  static bool _isSupported() => false; // honestly disabled, see class doc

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
