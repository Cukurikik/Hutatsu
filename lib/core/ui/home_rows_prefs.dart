import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Saved home-screen row arrangements, per layout AND per profile.
///
/// One layout = one way the home screen can be composed: the metadata
/// provider (AniList / MAL / Simkl / TMDB) combined with the app mode, or a
/// non-metadata source. Each (profile, layout) pair maps to ONE ordered
/// list of row ids holding every row that existed when it was saved,
/// hidden rows prefixed with `!` — the exact shape [HomeRowsComposer]
/// sanitizes and merges, so "never customized" and "customized" run
/// through the same code path. One profile dragging or hiding a rail
/// never rearranges another profile's Home.
///
/// Keys go through [profileScopedKey]: the default profile keeps the
/// bare legacy layout key (an arrangement saved before per-profile
/// scoping stays exactly where it was, as the default profile's), and
/// every other profile — the guest bucket included — gets its own
/// `p:<id>::` bucket, which the profile-delete purge already sweeps
/// by prefix. A non-default profile with nothing saved starts from
/// the shipped arrangement, not from the default profile's choices.
///
/// This class is deliberately dumb storage: it never interprets an id. The
/// meaning of `!`, the defaults, and the sanitize rules all live in the
/// composer, which is the single home of that logic.
class HomeRowsPrefs {
  const HomeRowsPrefs._();

  static const String boxName = 'home_rows_prefs';

  /// Bumped on every change so listeners (main.dart) can reload Home without
  /// resetting its scroll — same shape as `ZModePrefs.revision`.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  static Box? get _boxOrNull =>
      Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// The storage key of [profileId]'s arrangement for [layoutKey].
  static String keyFor(ProfileId profileId, String layoutKey) =>
      profileScopedKey(profileId, layoutKey);

  /// The saved arrangement of [profileId] for [layoutKey], or null when
  /// that profile never customized it — the caller then starts from the
  /// default layout. Entries are raw stored strings (a hidden row's id
  /// still carries its `!` prefix).
  static List<String>? savedFor(
    String layoutKey, {
    ProfileId profileId = kDefaultProfileId,
  }) =>
      (_boxOrNull?.get(keyFor(profileId, layoutKey)) as List?)?.cast<String>();

  /// Persist [profileId]'s full arrangement for [layoutKey] (order +
  /// `!` marks).
  ///
  /// Hive applies the value to the open box synchronously; only the disk flush
  /// is asynchronous, and it is deliberately not awaited — the revision bump
  /// below (and any reload it triggers) must observe the new value now, not
  /// race the flush.
  static Future<void> save(
    String layoutKey,
    List<String> entries, {
    ProfileId profileId = kDefaultProfileId,
  }) {
    final box = _boxOrNull;
    if (box == null) return Future.value();
    box.put(keyFor(profileId, layoutKey), entries);
    revision.value++;
    return Future.value();
  }

  /// Back to the shipped arrangement for one profile's layout; other
  /// profiles' arrangements for the same layout are untouched. Same
  /// flush discipline as [save].
  static Future<void> resetFor(
    String layoutKey, {
    ProfileId profileId = kDefaultProfileId,
  }) {
    final box = _boxOrNull;
    if (box == null) return Future.value();
    box.delete(keyFor(profileId, layoutKey));
    revision.value++;
    return Future.value();
  }
}
