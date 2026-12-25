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

  // The shared privacy_prefs box may already be open typed
  // compatibly with the bool stored here (Box<bool>, Box<Object?>
  // or Box<Object>); plain Hive.box<dynamic> then threw
  // HiveError, init ignored a stored explicit opt-in, and
  // set(false) early-returned so the stored true survived and a
  // later dynamic launch resumed broadcasting presence
  // (siklus196, residual195). Whitelist those types for
  // read+write; an incompatible foreign box stays untouched
  // and fail-closed OFF.
  static ({Object? Function() get, Future<void> Function(bool) put})?
  _openBoxOrNull() {
    try {
      final box = Hive.box(boxName);
      if (!box.runtimeType.toString().contains('<dynamic>')) throw HiveError('type');
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through to the bool-compatible typed boxes
    }
    try {
      final box = Hive.box<Object?>(boxName);
      if (!box.runtimeType.toString().contains('<Object?>')) throw HiveError('type');
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<Object>(boxName);
      if (!box.runtimeType.toString().contains('<Object>')) throw HiveError('type');
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<bool>(boxName);
      if (!box.runtimeType.toString().contains('<bool>')) throw HiveError('type');
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    if (Hive.isBoxOpen(boxName)) {
      final box = _openBoxOrNull();
      if (box == null) {
        // Incompatible foreign box: the stored choice is
        // unreadable, so fail closed OFF (the privacy default)
        // without writing into it or throwing into boot.
        notifier.value = false;
        return;
      }
      // Anything that is not exactly `true` reads as opted out.
      notifier.value = box.get() == true;
      return;
    }
    final box = await openBoxSafely(boxName);
    notifier.value = box.get(_key, defaultValue: false) == true;
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value) return;
    if (Hive.isBoxOpen(boxName)) {
      final box = _openBoxOrNull();
      // Incompatible foreign box (jarum153): zero-write and the
      // notifier is NOT flipped without persist — presence must
      // never broadcast on a choice that was not stored.
      if (box == null) {
        // Opt-out selalu berlaku di sesi walau persist mustahil.
        if (value == false) notifier.value = false;
        return;
      }
      await box.put(value);
      notifier.value = value;
      return;
    }
    final box = await openBoxSafely(boxName);
    await box.put(_key, value);
    notifier.value = value;
  }
}
