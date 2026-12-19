import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

/// Central haptics with a user intensity setting (B12 haptics/EQ polish).
///
/// Before this, every surface called [HapticFeedback] directly, so there
/// was no way to soften or silence vibration. Call sites now go through
/// [AppHaptics.selection] / [AppHaptics.light] / [AppHaptics.medium];
/// [HapticIntensity.full] (the default) reproduces the old behaviour
/// exactly, [HapticIntensity.light] downgrades each kind one step, and
/// [HapticIntensity.off] silences everything routed here. Rapid repeats
/// of the same kind inside [AppHaptics.throttle] collapse into one tick
/// (seek-tap spam no longer buzzes continuously).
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

  /// Fail-closed to the legacy behaviour: unknown/corrupt means [full],
  /// so a damaged pref never silently changes how the app feels.
  static HapticIntensity parse(Object? value) => values.firstWhere(
        (i) => i.name == value,
        orElse: () => HapticIntensity.full,
      );

  HapticIntensity get next => values[(index + 1) % values.length];
}

enum HapticKind { selection, light, medium }

class AppHaptics {
  AppHaptics({
    HapticIntensity Function()? intensity,
    void Function(HapticKind kind)? sink,
    DateTime Function()? clock,
  })  : _intensity = intensity ?? _storedIntensity,
        _sink = sink ?? _platformSink,
        _clock = clock ?? DateTime.now;

  static final AppHaptics instance = AppHaptics();

  static const Duration throttle = Duration(milliseconds: 50);

  final HapticIntensity Function() _intensity;
  final void Function(HapticKind kind) _sink;
  final DateTime Function() _clock;
  final Map<HapticKind, DateTime> _lastFired = {};

  static void selection() => instance.fire(HapticKind.selection);
  static void light() => instance.fire(HapticKind.light);
  static void medium() => instance.fire(HapticKind.medium);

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
    _sink(effective);
  }

  @visibleForTesting
  void resetThrottle() => _lastFired.clear();

  /// Reads the pref straight from its Hive box (name kept in sync with
  /// PlaybackPrefs.boxName) so this stays usable before DI is ready and
  /// from surfaces that do not hold a prefs instance. Box not open yet
  /// (early boot) means the legacy default: full.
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

  static void _platformSink(HapticKind kind) {
    switch (kind) {
      case HapticKind.selection:
        HapticFeedback.selectionClick();
      case HapticKind.light:
        HapticFeedback.lightImpact();
      case HapticKind.medium:
        HapticFeedback.mediumImpact();
    }
  }
}
