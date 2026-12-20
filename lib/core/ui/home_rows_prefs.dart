import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

export 'package:hutatsu/core/profiles/profile_scope.dart'
    show kDefaultProfileId, kGuestProfileId;

/// Who a home-row arrangement belongs to, and whether it may be touched.
///
/// Fail-closed (T3): the gate is open only for a profile identity that
/// has finished loading for the current user while incognito is off.
/// A half-loaded identity reads as the default profile whatever profile
/// is actually stored, so reading or writing then could surface or
/// overwrite another profile's arrangement; incognito must neither
/// surface nor record personalisation. Callers resolve this from the
/// real stores per use — a missing store is [HomeRowsIdentity.blocked],
/// never a guessed default.
class HomeRowsIdentity {
  const HomeRowsIdentity({
    required this.profileId,
    required this.identityLoaded,
    required this.incognito,
  });

  /// A loaded, non-incognito identity for [profileId].
  const HomeRowsIdentity.loaded(this.profileId)
    : identityLoaded = true,
      incognito = false;

  /// No identity may be read or written.
  const HomeRowsIdentity.blocked()
    : profileId = kDefaultProfileId,
      identityLoaded = false,
      incognito = false;

  final ProfileId profileId;
  final bool identityLoaded;
  final bool incognito;

  bool get gateOpen => identityLoaded && !incognito;

  @override
  bool operator ==(Object other) =>
      other is HomeRowsIdentity &&
      other.profileId == profileId &&
      other.identityLoaded == identityLoaded &&
      other.incognito == incognito;

  @override
  int get hashCode => Object.hash(profileId, identityLoaded, incognito);
}

/// Saved home-screen row arrangements, per profile and per layout.
///
/// One layout = one way the home screen can be composed: the metadata
/// provider (AniList / MAL / Simkl / TMDB) combined with the app mode, or a
/// non-metadata source. Each (profile, layout) pair maps to ONE ordered
/// list of row ids holding every row that existed when it was saved,
/// hidden rows prefixed with `!` — the exact shape [HomeRowsComposer]
/// sanitizes and merges, so "never customized" and "customized" run
/// through the same code path. Dragging or hiding a rail under one
/// profile never moves another profile's Home: non-default profiles
/// (including the guest bucket) store under their `p:<id>::` prefix,
/// which profile deletion purges, and a profile with nothing saved
/// starts from the shipped arrangement instead of inheriting the
/// default profile's choices. The default profile keeps the plain
/// legacy layout key, so arrangements saved before T3 stay its own.
///
/// This class is deliberately dumb storage: it never interprets an id. The
/// meaning of `!`, the defaults, and the sanitize rules all live in the
/// composer, which is the single home of that logic. The one rule it does
/// enforce is the identity gate above.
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

  static String _keyFor(HomeRowsIdentity identity, String layoutKey) =>
      profileScopedKey(identity.profileId, layoutKey);

  static String keyFor(ProfileId profileId, String layoutKey) =>
      profileScopedKey(profileId, layoutKey);

  /// The saved arrangement for [layoutKey] under [identity], or null when
  /// never customized — the caller then starts from the default layout.
  /// Also null while the gate is closed: incognito and a half-loaded
  /// identity surface the shipped arrangement, never a stored one.
  /// Entries are raw stored strings (a hidden row's id still carries its
  /// `!` prefix); a hand-edited non-list value reads as never customized
  /// instead of throwing.
  static List<String>? savedFor(
    String layoutKey, {
    HomeRowsIdentity? identity,
    ProfileId profileId = kDefaultProfileId,
  }) {
    identity ??= HomeRowsIdentity.loaded(profileId);
    if (!identity.gateOpen) return null;
    final raw = _boxOrNull?.get(_keyFor(identity, layoutKey));
    if (raw is! List) return null;
    return raw.whereType<String>().toList();
  }

  /// Persist the full arrangement for [layoutKey] (order + `!` marks)
  /// under [identity]. Returns false and writes nothing while the gate
  /// is closed or the box is unavailable; callers must not claim a save
  /// that did not land.
  ///
  /// Hive applies the value to the open box synchronously; only the disk flush
  /// is asynchronous, and it is deliberately not awaited — the revision bump
  /// below (and any reload it triggers) must observe the new value now, not
  /// race the flush.
  static Future<bool> save(
    String layoutKey,
    List<String> entries, {
    HomeRowsIdentity? identity,
    ProfileId profileId = kDefaultProfileId,
  }) {
    identity ??= HomeRowsIdentity.loaded(profileId);
    if (!identity.gateOpen) return Future.value(false);
    final box = _boxOrNull;
    if (box == null) return Future.value(false);
    box.put(_keyFor(identity, layoutKey), entries);
    revision.value++;
    return Future.value(true);
  }

  /// Back to the shipped arrangement for one layout under [identity];
  /// other profiles' arrangements are untouched. Same gate and flush
  /// discipline as [save].
  static Future<bool> resetFor(
    String layoutKey, {
    HomeRowsIdentity? identity,
    ProfileId profileId = kDefaultProfileId,
  }) {
    identity ??= HomeRowsIdentity.loaded(profileId);
    if (!identity.gateOpen) return Future.value(false);
    final box = _boxOrNull;
    if (box == null) return Future.value(false);
    box.delete(_keyFor(identity, layoutKey));
    revision.value++;
    return Future.value(true);
  }
}
