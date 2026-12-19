import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../privacy/incognito_mode.dart';

/// Haptic feedback opt-out, held in memory like the animation prefs so
/// every tap site can read it for free; Hive is only touched at init
/// and when the user flips the Appearance toggle. On by default —
/// only an explicit stored `false` turns it off, so a hostile or
/// newer-build value can never silently change the behaviour.
abstract final class HapticsPrefs {
  static const String boxName = 'ui_prefs';
  static const String _key = 'haptics';

  static bool enabled = true;

  static Future<Box> _open() async => Hive.isBoxOpen(boxName)
      ? Hive.box(boxName)
      : await openBoxSafely(boxName);

  static Future<void> init() async {
    final box = await _open();
    enabled = sanitize(box.get(_key));
  }

  /// Only an explicit `false` opts out; anything else (absent, a
  /// number, a string from another build) keeps the default on.
  @visibleForTesting
  static bool sanitize(Object? raw) => raw != false;

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    await (await _open()).put(_key, value);
  }
}

/// The single door for haptic feedback. Every tap site goes through
/// here so the gate is honoured everywhere, not per-widget.
///
/// Fail-closed: no haptic fires while the identity/profile is not
/// loaded yet, on a Kids profile, in incognito, or after the user
/// opts out in Appearance. Before [registerGate] runs (early boot,
/// tests) the gate is closed.
abstract final class AppHaptics {
  static bool Function()? _identityLoaded;
  static bool Function()? _isKids;

  /// Wired once by the injector, which owns the profile store.
  static void registerGate({
    required bool Function() identityLoaded,
    required bool Function() isKids,
  }) {
    _identityLoaded = identityLoaded;
    _isKids = isKids;
  }

  @visibleForTesting
  static bool gateAllows({
    required bool enabled,
    required bool identityLoaded,
    required bool isKids,
    required bool incognito,
  }) => enabled && identityLoaded && !isKids && !incognito;

  static bool get _allowed {
    try {
      return gateAllows(
        enabled: HapticsPrefs.enabled,
        identityLoaded: _identityLoaded?.call() ?? false,
        isKids: _isKids?.call() ?? true,
        incognito: IncognitoMode.on,
      );
    } catch (_) {
      // A gate source that throws (store not registered yet) must
      // close the gate, never crash a tap handler.
      return false;
    }
  }

  /// Test seam: when set, receives the haptic kind instead of the
  /// platform channel, so tests can prove a closed gate fires zero
  /// haptics. Null in production.
  @visibleForTesting
  static void Function(String kind)? debugSink;

  @visibleForTesting
  static void resetForTest() {
    _identityLoaded = null;
    _isKids = null;
    debugSink = null;
    HapticsPrefs.enabled = true;
  }

  static Future<void> _fire(
    String kind,
    Future<void> Function() platform,
  ) async {
    if (!_allowed) return;
    final sink = debugSink;
    if (sink != null) {
      sink(kind);
      return;
    }
    await platform();
  }

  static Future<void> selectionClick() =>
      _fire('selectionClick', HapticFeedback.selectionClick);

  static Future<void> lightImpact() =>
      _fire('lightImpact', HapticFeedback.lightImpact);

  static Future<void> mediumImpact() =>
      _fire('mediumImpact', HapticFeedback.mediumImpact);
}
