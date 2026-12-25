import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Detail-screen behaviour: whether episode/chapter lists open reversed
/// (newest first). Off by default. The per-screen reverse button keeps working
/// as-is — this only sets what every detail screen starts with.
class DetailPrefs {
  static const String boxName = 'ui_prefs';
  static const String _reverseKey = 'reverseEpisodesDefault';

  static bool reverseEpisodesDefault = false;

  /// The shared box, or null when it is foreign-typed.
  ///
  /// `ui_prefs` is shared with other pickers; if some other owner
  /// opened it with a concrete type, a plain Hive.box call crashes
  /// HiveError. Fail closed instead: reads fall back to the
  /// default and writes stay inert, leaving the foreign box
  /// untouched and never reopening it. A closed box is opened
  /// safely first, as before, so a fresh install still persists.
  static Future<Box<dynamic>?> _openOrNull() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Foreign-typed: fall through to the whitelist.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Not Object?-typed either.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    final box = await _openOrNull();
    if (box == null) {
      reverseEpisodesDefault = false;
      return;
    }
    final Object? raw;
    try {
      raw = box.get(_reverseKey);
    } on HiveError {
      reverseEpisodesDefault = false;
      return;
    }
    reverseEpisodesDefault = raw is bool ? raw : false;
  }

  static Future<void> setReverseEpisodesDefault(bool value) async {
    reverseEpisodesDefault = value;
    final box = await _openOrNull();
    if (box == null) return;
    try {
      await box.put(_reverseKey, value);
    } on HiveError {
      // Foreign-typed box: the in-memory choice still applies.
    }
  }
}
