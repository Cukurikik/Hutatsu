import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Persisted opt-in for Watch Party Presence ("sedang menonton").
///
/// Default OFF (owner privacy gate): nothing about the user is
/// broadcast to a room roster until they explicitly turn this on in
/// Settings -> Privacy. Mirrors [IncognitoMode]'s storage shape so
/// both privacy switches live in the same box and backup policy.
abstract final class WatchPresencePrefs {
  static const String boxName = 'privacy_prefs';
  static const String _key = 'watch_presence_opt_in';

  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(false);

  static bool get optedIn => notifier.value;

  /// The shared box, or null when it is already open as a foreign
  /// typed box. A plain `Hive.box(boxName)` then throws HiveError,
  /// aborting boot init and the settings toggle; only the
  /// dynamic/Object?/Object spellings are read or written, and a
  /// foreign box is left untouched (fail-closed: opted out).
  static Future<Box<dynamic>?> _box() async {
    if (!Hive.isBoxOpen(boxName)) return openBoxSafely(boxName);
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    final box = await _box();
    // Anything that is not exactly `true` reads as opted out.
    notifier.value = box?.get(_key, defaultValue: false) == true;
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value) return;
    final box = await _box();
    // Zero-write on a foreign box: the opt-in is not flipped
    // without a persist behind it (default OFF privacy gate).
    if (box == null) return;
    await box.put(_key, value);
    notifier.value = value;
  }
}
