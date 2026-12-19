import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Whether the reading/watching streak is shown at all (D8).
///
/// The streak numbers themselves have existed since the statistics
/// round (current + longest, all-time, grace for today). What was
/// missing is the off switch: some people find a daily streak
/// motivating, others find it pressure, and until now there was no
/// way to hide it without losing the whole statistics screen.
///
/// Turning this off hides the streak cards on the statistics screen
/// and drops the streak line from the Wrapped share text. It does
/// NOT stop activity recording and does NOT delete history: the
/// ledger keeps counting exactly as before, so turning it back on
/// shows the true streak, not a restarted one. That is stated in
/// the toggle hint so nobody mistakes hiding for erasing.
class StreakPrefs {
  const StreakPrefs._();

  /// Same box as the other display toggles (AnimationPrefs).
  static const String boxName = 'ui_prefs';
  static const String _key = 'streakEnabled';

  /// Live value read by the statistics screen. On by default so an
  /// existing install sees no change until the user opts out.
  static bool enabled = true;

  /// Bumped on every change so listeners can rebuild.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Pure gate: streak surfaces render only when [enabled]. Kept as
  /// a function so the screen, the share text and tests all agree
  /// on one rule instead of re-deriving it per surface.
  static bool visible(bool enabled) => enabled;

  static Future<Box> _open() async => Hive.isBoxOpen(boxName)
      ? Hive.box(boxName)
      : await openBoxSafely(boxName);

  static Future<void> init() async {
    final box = await _open();
    final stored = box.get(_key);
    // Anything that is not an explicit false means on: an absent
    // key (older install) or a corrupt value must not silently
    // hide a feature the user never turned off.
    enabled = stored != false;
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    revision.value++;
    await (await _open()).put(_key, value);
  }
}
