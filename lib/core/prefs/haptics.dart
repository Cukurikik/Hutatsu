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

  /// Box ui_prefs yang terbuka sebagai dynamic/Object?/Object dari
  /// jalur lain tetap terbaca (whitelist saja); tipe asing/tertutup
  /// fail-closed (null di pemanggil) tanpa menyentuh box asing.
  /// `Hive.box` polos throw pada tipe asing.
  static Object? Function(String key)? _getOrNull() {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  /// Pasangan tulis [_getOrNull]: whitelist dynamic/Object?/Object
  /// saja; tipe asing/tertutup fail-closed (false, zero write).
  static bool _putOrFalse(String key, bool value) {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String, bool) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    enabled = sanitize(_getOrNull()?.call(_key));
  }

  /// Only an explicit `false` opts out; anything else (absent, a
  /// number, a string from another build) keeps the default on.
  @visibleForTesting
  static bool sanitize(Object? raw) => raw != false;

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    // A foreign-typed ui_prefs fails closed: zero write, the
    // in-memory choice holds for this session only.
    _putOrFalse(_key, value);
  }
}


/// User intensity (B12, wave10 box1): full reproduces legacy kinds,
/// light downgrades one step, off silences. Stored in playback_prefs
/// `hapticIntensity`; unknown/corrupt reads full (legacy behaviour).
enum HapticIntensity {
  off,
  light,
  full;

  String get id => name;

  String get label => switch (this) {
        HapticIntensity.off => 'Off',
        HapticIntensity.light => 'Light',
        HapticIntensity.full => 'Full',
      };

  static HapticIntensity parse(Object? value) => values.firstWhere(
        (i) => i.name == value,
        orElse: () => HapticIntensity.full,
      );

  HapticIntensity get next => values[(index + 1) % values.length];
}

enum HapticKind { selection, light, medium }

/// The single door for haptic feedback. Every tap site goes through
/// here so the gate is honoured everywhere, not per-widget.
///
/// Fail-closed: no haptic fires while the identity/profile is not
/// loaded yet, on a Kids profile, in incognito, or after the user
/// opts out in Appearance. Before [registerGate] runs (early boot,
/// tests) the gate is closed.
class AppHaptics {
  AppHaptics({
    HapticIntensity Function()? intensity,
    void Function(HapticKind kind)? sink,
    DateTime Function()? clock,
  })  : _intensity = intensity ?? _storedIntensity,
        _sink = sink,
        _clock = clock ?? DateTime.now;

  static final AppHaptics instance = AppHaptics();

  static const Duration throttle = Duration(milliseconds: 50);

  final HapticIntensity Function() _intensity;
  final void Function(HapticKind kind)? _sink;
  final DateTime Function() _clock;
  final Map<HapticKind, DateTime> _lastFired = {};

  static HapticIntensity _storedIntensity() {
    try {
      if (!Hive.isBoxOpen('playback_prefs')) return HapticIntensity.full;
      return HapticIntensity.parse(
        Hive.box<dynamic>('playback_prefs').get('hapticIntensity'),
      );
    } catch (_) {
      return HapticIntensity.full;
    }
  }

  /// Intensity + throttle layer (box1) in front of the fail-closed
  /// gate (yuzu): a downgraded/off kind never reaches the platform,
  /// and rapid repeats of one kind collapse into one tick.
  void fire(HapticKind kind) {
    final effective = switch ((_intensity(), kind)) {
      (HapticIntensity.off, _) => null,
      (HapticIntensity.full, final k) => k,
      (HapticIntensity.light, HapticKind.medium) => HapticKind.light,
      (HapticIntensity.light, _) => HapticKind.selection,
    };
    if (effective == null) return;
    final now = _clock();
    final last = _lastFired[effective];
    if (last != null && now.difference(last) < throttle) return;
    _lastFired[effective] = now;
    final sink = _sink;
    if (sink != null) {
      sink(effective);
      return;
    }
    switch (effective) {
      case HapticKind.selection:
        selectionClick();
      case HapticKind.light:
        lightImpact();
      case HapticKind.medium:
        mediumImpact();
    }
  }

  @visibleForTesting
  void resetThrottle() => _lastFired.clear();

  static void selection() => instance.fire(HapticKind.selection);
  static void light() => instance.fire(HapticKind.light);
  static void medium() => instance.fire(HapticKind.medium);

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
