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

  static Future<void> init() async {
    final box = Hive.isBoxOpen(boxName)
        ? Hive.box(boxName)
        : await openBoxSafely(boxName);
    // Anything that is not exactly `true` reads as opted out.
    notifier.value = box.get(_key, defaultValue: false) == true;
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value) return;
    notifier.value = value;
    final box = Hive.isBoxOpen(boxName)
        ? Hive.box(boxName)
        : await openBoxSafely(boxName);
    await box.put(_key, value);
  }
}
