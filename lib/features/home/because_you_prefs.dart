import 'package:hive/hive.dart';

import '../../core/profiles/profile_scope.dart';
import '../../core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The per-profile opt-out for the "Because You…" row (ronde 71).
///
/// Hiding the row in the home-rows editor is per layout and applies
/// to every profile; this switch is per profile, so one profile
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

  /// True unless this profile turned the row off. A missing box or
  /// a wrong-typed value reads as the shipped default (on); the row
  /// still self-hides whenever there is nothing honest to show.
  static bool enabledFor(ProfileId profileId) {
    if (!Hive.isBoxOpen(HomeRowsPrefs.boxName)) return true;
    final value = Hive.box(HomeRowsPrefs.boxName).get(keyFor(profileId));
    return value is bool ? value : true;
  }

  static Future<void> setEnabledFor(ProfileId profileId, bool enabled) async {
    if (!Hive.isBoxOpen(HomeRowsPrefs.boxName)) return;
    // Await the write before signalling: a revision bump ahead of a
    // failed/slow persist would re-merge Home from a value that is
    // not stored yet, and the toggle could revert on restart.
    await Hive.box(HomeRowsPrefs.boxName).put(keyFor(profileId), enabled);
    HomeRowsPrefs.revision.value++;
  }
}
