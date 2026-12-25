import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../identity/profile_scope.dart';

/// Per-identity opt-out for the reading/watching streak (D8).
///
/// The streak itself is computed by `stats_aggregate.dart` from the
/// activity ledger; this is only the display switch for people who
/// find a streak pressuring. Turning it off hides the streak cards
/// and the streak line of the Wrapped share text. It does NOT stop
/// recording and does NOT erase history: turning it back on shows
/// the real count, never a restart from zero. (Recording already
/// stops on its own in incognito — the ledger credits nothing
/// there.)
///
/// The choice is keyed by owner + profile, because profile ids
/// alone collide across accounts (account A's `default` and
/// account B's `default` are different people). Non-default
/// profiles get a profile-scoped key, so the profile-delete purge
/// sweeps the choice with the rest of that profile's data.
///
/// Default is on: an absent or corrupt value reads as on, so an
/// older install does not change silently.
class StreakPrefs {
  const StreakPrefs._();

  /// Shares the UI prefs box; the profile-delete purge sweeps it
  /// by profile prefix, leaving unscoped UI prefs untouched.
  static const String boxName = 'ui_prefs';

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// The owner is hashed, never stored raw: this box is in the
  /// settings-backup list, and an account id has no business in
  /// an exported backup file just to remember a display switch.
  static String keyFor(String owner, ProfileId profileId) =>
      profileScopedKey(
        profileId,
        'streak_enabled:${md5.convert(utf8.encode(owner))}',
      );

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// Null when the box is closed (never reopened here) or was
  /// opened with a foreign type: a plain Hive.box call crashes
  /// with HiveError in both states, so reads fall back to the
  /// shipped default and writes are inert instead.
  static Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  /// True unless this identity turned the streak off. A missing
  /// box or a wrong-typed value reads as the shipped default.
  static bool enabledFor(String owner, ProfileId profileId) {
    final value = _boxOrNull?.get(keyFor(owner, profileId));
    return value is bool ? value : true;
  }



  static Future<void> setEnabledFor(
    String owner,
    ProfileId profileId,
    bool enabled,
  ) async {
    if (!Hive.isBoxOpen(boxName)) await init();
    // Hive applies the value to the open box synchronously; only
    // the disk flush is asynchronous and deliberately not awaited
    // (same discipline as HomeRowsPrefs.save), so the toggle and
    // its listeners observe the new value now.
    final box = _boxOrNull;
    if (box == null) return;
    box.put(keyFor(owner, profileId), enabled);
    revision.value++;
  }

  /// The one gate every streak surface uses, fail-closed:
  ///
  /// * [enabled] — the per-identity opt-out above.
  /// * [incognito] — while incognito is on, the streak is not
  ///   shown and not shared, even though it was earned earlier.
  /// * [identityLoaded] — the profile identity has not finished
  ///   loading for the current account: hide, never guess.
  /// * [identityMatches] — the numbers on screen were computed
  ///   for a different identity than the one now active (profile
  ///   or account switched under an open screen): hide until the
  ///   recompute for the new identity lands.
  static bool visible({
    required bool enabled,
    required bool incognito,
    required bool identityLoaded,
    required bool identityMatches,
  }) => enabled && !incognito && identityLoaded && identityMatches;
}
