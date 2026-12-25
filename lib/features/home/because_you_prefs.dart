import 'package:hive/hive.dart';

import '../../core/profiles/profile_scope.dart';
import '../../core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The per-profile opt-out for the "Because You…" row (ronde 71).
///
/// Hiding the row in the home-rows editor is per layout and per
/// profile; this switch is per profile too, so one profile
/// turning personal picks off never takes them from another. It
/// lives in the home-rows prefs box under a profile-scoped key —
/// the profile-delete purge already sweeps that box by prefix, and
/// no taste data is stored here, only the on/off choice. Changing
/// it bumps [HomeRowsPrefs.revision], the same signal an arrangement
/// save uses, so Home re-merges live without a refetch.
class BecauseYouPrefs {
  const BecauseYouPrefs._();

  static const String _key = 'because_you_enabled';

  static String keyFor(ProfileId profileId) =>
      profileScopedKey(profileId, _key);

  /// The shared home-rows box, or null when closed or already
  /// open with a foreign value type. Plain `Hive.box` throws on
  /// a foreign type; only dynamic/Object?/Object boxes (the
  /// shapes other paths open this box as) are safe to touch.
  /// Callers fail closed on null: default on, zero-write, the
  /// foreign box left untouched.
  static Box? _boxOrNull() {
    if (!Hive.isBoxOpen(HomeRowsPrefs.boxName)) return null;
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(HomeRowsPrefs.boxName),
      () => Hive.box<Object?>(HomeRowsPrefs.boxName),
      () => Hive.box<Object>(HomeRowsPrefs.boxName),
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  /// True unless this profile turned the row off. A missing box or
  /// a wrong-typed value reads as the shipped default (on); the row
  /// still self-hides whenever there is nothing honest to show.
  static bool enabledFor(ProfileId profileId) {
    final value = _boxOrNull()?.get(keyFor(profileId));
    return value is bool ? value : true;
  }

  static Future<void> setEnabledFor(ProfileId profileId, bool enabled) async {
    final box = _boxOrNull();
    if (box == null) return;
    // Await the write before signalling: a revision bump ahead of a
    // failed/slow persist would re-merge Home from a value that is
    // not stored yet, and the toggle could revert on restart.
    await box.put(keyFor(profileId), enabled);
    HomeRowsPrefs.revision.value++;
  }
}
