import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../hive/safe_box.dart';
import '../logging/error_reporting.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../theme/theme_controller.dart';
import '../ui/coach_marks.dart';
import 'profile_orphan_sweep.dart';
import 'profile_scope.dart';
import '../stats/activity_ledger.dart';
import '../translation/translation_runtime_production.dart';

export 'profile_scope.dart' show kDefaultProfileId;
import 'package:json_annotation/json_annotation.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'viewer_profile.g.dart';

/// Mode Anak dihapus (keputusan owner 20 Des 2026: aplikasi hanya
/// untuk remaja). Flag `isKids` lama dari data tersimpan/sync selalu
/// diabaikan: profil lama bertipe kids diperlakukan profil remaja
/// biasa dan tidak pernah terkunci.
bool _isKidsFromJson(Object? value) => false;

/// Sentinel for [ViewerProfile.copyWith] and [ViewerProfileStore.update]:
/// distinguishes "argument omitted" (keep the current value) from an
/// explicit `null` (clear the field).
const Object _unset = Object();

@JsonSerializable()
class ViewerProfile {
  const ViewerProfile({
    required this.id,
    required this.name,
    this.bio = '',
    this.avatar = 0,
    bool isKids = false,
    this.photoUrl,
    this.coverUrl,
    this.accentColor,
    this.materialYou,
    this.amoled,
  });

  final EntityId id;
  final String name;
  final String bio;
  final int avatar;
  /// Selalu false: Mode Anak tidak ada lagi. Parameter konstruktor
  /// lama diterima demi kompatibilitas data/panggilan, lalu diabaikan.
  @JsonKey(fromJson: _isKidsFromJson)
  bool get isKids => false;
  final ImageUrl? photoUrl;
  final ImageUrl? coverUrl;
  final int? accentColor;
  final bool? materialYou;
  final bool? amoled;

  bool get isDefault => id == EntityId(kDefaultProfileId);

  Map<String, dynamic> toJson() => _$ViewerProfileToJson(this);

  factory ViewerProfile.fromJson(Map<String, dynamic> json) =>
      _$ViewerProfileFromJson(json);

  /// Nullable fields ([photoUrl], [coverUrl], [accentColor],
  /// [materialYou], [amoled]) take `Object?` so three states stay
  /// distinct: omitted keeps the current value, explicit `null` clears
  /// it, a value replaces it. Passing a nullable variable therefore
  /// clears on null — callers that mean "keep on null" must omit the
  /// argument instead (see [ViewerProfileStore.updateTheme]).
  ViewerProfile copyWith({
    String? name,
    String? bio,
    int? avatar,
    bool? isKids,
    Object? photoUrl = _unset,
    Object? coverUrl = _unset,
    Object? accentColor = _unset,
    Object? materialYou = _unset,
    Object? amoled = _unset,
  }) => ViewerProfile(
    id: id,
    name: name ?? this.name,
    bio: bio ?? this.bio,
    avatar: avatar ?? this.avatar,
    isKids: isKids ?? this.isKids,
    photoUrl: identical(photoUrl, _unset) ? this.photoUrl : photoUrl as ImageUrl?,
    coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as ImageUrl?,
    accentColor:
        identical(accentColor, _unset) ? this.accentColor : accentColor as int?,
    materialYou:
        identical(materialYou, _unset) ? this.materialYou : materialYou as bool?,
    amoled: identical(amoled, _unset) ? this.amoled : amoled as bool?,
  );
}

/// Transport seam over the `viewer_profiles` sync collection
/// (Cloudflare C5). Profile writes are exclusive operations: their
/// mutations carry the C4 lease profile id, so the engine pushes
/// them only while holding that profile's lease. Deletes are
/// tombstones in the same collection, returned by [listFor] as
/// `deleted: true` rows exactly as the old deletions table did.
class ViewerProfileRemote {
  ViewerProfileRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  Future<List<Map<String, dynamic>>> listFor(UserId userId) async {
    final engine = _sync;
    await syncOrThrow(engine);
    final rows = <Map<String, dynamic>>[];
    for (final item in await engine.effectiveItems('viewer_profiles')) {
      if (item.deleted) {
        rows.add({'profile_id': item.itemId, 'deleted': true});
      } else if (item.payload != null) {
        rows.add(item.payload!);
      }
    }
    return rows;
  }

  Future<void> upsert(UserId userId, ViewerProfile profile) async {
    await _sync.enqueueUpsert(
      collection: 'viewer_profiles',
      itemId: profile.id,
      payload: {
        'user_key': userId,
        'profile_id': profile.id,
        'name': profile.name,
        'bio': profile.bio,
        'avatar': profile.avatar,
        'is_kids': profile.isKids,
        'photo_url': profile.photoUrl,
        // NULL means an older client omitted this field; '' means remove it.
        'cover_url': profile.coverUrl ?? '',
        'accent_color': profile.accentColor,
        'material_you': profile.materialYou,
        'amoled': profile.amoled,
      },
      leaseProfileId: profile.id,
    );
  }

  Future<void> delete(UserId userId, ProfileId profileId) async {
    await _sync.enqueueDelete(
      collection: 'viewer_profiles',
      itemId: profileId,
      leaseProfileId: profileId,
    );
  }
}

enum _PendingProfileWrite { create, update }

/// AY17: box Hive berkunci profileScopedKey (`p:<id>::...`) yang
/// disapu prefix saat profil dihapus. Satu definisi: gate
/// inventaris test/ay17 memin daftar ini ke setiap pemakai
/// profileScopedKey di lib + disposisi purge per-profil, jadi
/// store per-profil baru tidak bisa lahir yatim senyap.
const List<String> profileSweepBoxNames = [
  'my_list',
  'watch_history',
  'read_history',
  'resume_positions',
  'read_positions',
  'list_status',
  'list_categories',
  'library_sync_meta',
  'activity_ledger',
  // Per-profile "Because You" opt-out keys and the profile's
  // own home-row arrangements (p:<id>::<layout>); the default
  // profile's legacy layout keys carry no prefix and survive.
  'home_rows_prefs',
  // Profile-scoped saved searches (audit B9): the queries are
  // the profile's own words and die with it.
  'saved_searches',
  // Per-profile streak opt-out keys (D8); the unscoped UI
  // prefs in this box are untouched by the prefix sweep.
  'ui_prefs',
  // Per-title remembered choices are profile-scoped; the legacy
  // unprefixed rows belong to the default profile and survive a
  // non-default profile deletion (prefix sweep only).
  'title_prefs',
  // Imported-library entries still waiting for catalogue matching
  // must die with their profile instead of hanging forever.
  'foreign_import_library',
  // AY14: per-profile buckets added after this list was written
  // were never swept, so a reused profile id resurrected them:
  // search history, SearchPrefs filter/sort state, filter
  // presets, saved links, the session snapshot and smart
  // download prefs are all profileScopedKey-keyed.
  'search_history',
  'search_view_prefs',
  'search_filter_presets',
  'saved_links',
  'session_snapshot',
  'download_prefs',
  // Smart collections and the Echo library bucket are also
  // profileScopedKey-keyed; their forgetProfile wiring is
  // registration-guarded, so the sweep must not depend on it.
  'smart_collections',
  'echo_library',
  // Personal-setup picks and support rows live profile-scoped
  // inside the shared app_prefs box; the prefix sweep removes
  // only this profile's rows, device keys stay.
  'app_prefs',
  // AY20 hashed owner+profile stores (rotasi RB2 vc23891):
  // translation history, party-chat mutes and EPUB progress
  // (in the reader prefs box) are keyed by a hash of
  // owner+profile, so the p:<id>:: prefix sweep can never name
  // their rows. They are inventoried here so the AY17 gate
  // pins them, and each is purged explicitly on profile
  // delete where the owner is known (translation via
  // purgeTranslationHistoryForProfile, watch-mute and EPUB
  // progress via the injector onProfileDataDeleted wiring).
  'translation_history',
  'watch_chat_mute',
  'reader_prefs',
];

/// Profiles belong to the signed-in account. Library stores read [activeId]
/// at call time so the existing player and reader APIs do not change.
class ViewerProfileStore {
  ViewerProfileStore({
    ViewerProfileRemote? remote,
    String? Function()? currentUserId,
    Future<bool> Function(WebUrl url)? deleteAvatar,
    this.onProfileDataDeleted,
    Future<void> Function(ViewerProfile profile)? themeApplier,
    Future<void> Function()? saveLocalFaultInjector,
  }) : _remote = remote,
       _currentUserId = currentUserId,
       _deleteAvatar = deleteAvatar,
       _themeApplier = themeApplier,
       _saveLocalFaultInjector = saveLocalFaultInjector;

  static const int maxProfiles = 4;
  static const int maxNameLength = 24;
  static const int maxBioLength = 160;
  static const String boxName = 'viewer_profiles';
  static const String askOnLaunchKey = 'ask_on_launch';
  static const String _isolatedGuestKey = 'isolated_guest_data';

  final ViewerProfileRemote? _remote;
  final String? Function()? _currentUserId;
  final Future<bool> Function(WebUrl url)? _deleteAvatar;
  final Future<void> Function(String owner, ProfileId profileId)?
  onProfileDataDeleted;

  /// Test seam for the cosmetic theme application in
  /// [_finishLoad]: a throwing theme must not skip the
  /// profile-context bump that parks torrents (re-review ke-3
  /// LOW 4). Production leaves this null.
  final Future<void> Function(ViewerProfile profile)? _themeApplier;

  /// Test seam: throws inside [_saveLocal] to prove adopt failure
  /// handling. Production leaves this null.
  final Future<void> Function()? _saveLocalFaultInjector;
  int _loadRequest = 0;

  /// AY16 orphan sweep runs once per process, awaited on the
  /// first landed load: the grace period is days, so rescanning
  /// on every owner switch buys nothing, and an unawaited sweep
  /// opening its ledger box would race Hive teardown.
  static bool _orphanSweepDone = false;
  String? _loadedOwner;
  List<ViewerProfile> _profiles = const [];
  final ValueNotifier<ViewerProfile?> active = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);
  final ValueNotifier<int> contextRevision = ValueNotifier(0);

  /// Bumps on EVERY identity load that lands — including the
  /// FIRST load at boot and same-owner reloads, which
  /// deliberately do not bump [contextRevision] (nothing of a
  /// previous profile is running yet, and a cloud merge must not
  /// churn pause/resume). Work that is merely WAITING for an
  /// identity to exist — the iOS BGTask cold-launch pickup
  /// (ronde 74 fix2 F1) — listens here instead: listening only
  /// to [contextRevision] meant the first boot load never
  /// released it and a parked background task was never picked
  /// up at all. Listeners must compare the loaded identity
  /// themselves before cancelling work; a same-identity reload
  /// is not a profile switch.
  final ValueNotifier<int> identityRevision = ValueNotifier(0);

  List<ViewerProfile> get profiles => List.unmodifiable(_profiles);
  List<ViewerProfile> get recoverableProfiles {
    final owner = _loadedOwner ?? _owner;
    final dismissed = _dismissedRecoveryIds(owner);
    return List.unmodifiable(
      _readProfiles(
        _recoveryKey(owner),
      ).where((profile) => !dismissed.contains(ProfileId(profile.id))),
    );
  }

  String _dismissedRecoveryKey(String owner) => 'dismissed-recovery:$owner';

  Set<ProfileId> _dismissedRecoveryIds(String owner) {
    final saved = _box.get(_dismissedRecoveryKey(owner));
    return saved is List
        ? saved.whereType<String>().map(ProfileId.new).toSet()
        : <ProfileId>{};
  }

  Future<void> dismissRecovery(ProfileId profileId, {required String owner}) {
    if (owner != _owner || owner != (_loadedOwner ?? _owner)) {
      return Future.value();
    }
    return _box
        .put(_dismissedRecoveryKey(owner), [
          ..._dismissedRecoveryIds(owner)..add(profileId),
        ])
        .then((_) {
          if (owner == _owner) revision.value++;
        });
  }

  ViewerProfile get activeProfile =>
      active.value ?? const ViewerProfile(id: EntityId(kDefaultProfileId), name: 'Home');
  EntityId get activeId => activeProfile.id;

  /// Guest mode must not read a signed-in account's legacy default bucket.
  ProfileId get dataProfileId {
    if (_currentUserId?.call() != null) return ProfileId(activeId);
    final hasAccountData =
        _box.get(_isolatedGuestKey) == true ||
        _box.keys.any(
          (key) =>
              key is String &&
              key.startsWith('profiles:') &&
              key != _profilesKey('local'),
        );
    return ProfileId(hasAccountData ? kGuestProfileId : activeId);
  }

  Future<void> isolateGuestData() async {
    if (_box.get(_isolatedGuestKey) == true) return;
    await _box.put(_isolatedGuestKey, true);
    if (_currentUserId?.call() != null) return;
    contextRevision.value++;
    active.value = activeProfile.copyWith();
    revision.value++;
  }

  String get ownerKey => _loadedOwner ?? _owner;

  /// Owner-scoped torrent consent/download identity:
  /// `<owner>:<dataProfileId>`. Profile ids alone collide
  /// across accounts — account A's consented `default` profile
  /// and account B's never-consented `default` profile are
  /// different people, so keying consent (and the native
  /// download tag) by profile id alone let an
  /// authenticated -> authenticated account switch resume A's
  /// downloads under B with A's consent (re-review ke-3
  /// HIGH 1). Only meaningful once [isLoadedForCurrentUser];
  /// before that the injector reads the never-consented
  /// sentinel instead.
  String get torrentIdentity => '$ownerKey:$dataProfileId';
  bool get adultMetadataAllowed => !activeProfile.isKids;
  bool get isLoadedForCurrentUser => _loadedOwner == _owner;
  bool get askOnLaunch => _box.get(askOnLaunchKey) != false;

  Future<void> setAskOnLaunch(bool value) async {
    await _box.put(askOnLaunchKey, value);
    revision.value++;
  }

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// Whitelist adapter: only a box opened as dynamic/Object?/Object is
  /// touched. A foreign-typed or closed box yields the inert sink, so
  /// reads fail closed (ask-on-launch default, no recoverable profile,
  /// guest isolation unread) and writes never reopen or mutate the
  /// foreign box. Plain `Hive.box` (dynamic) throws on
  /// Object?/Object/foreign, which used to abort profile load and
  /// every gate read here.
  _ProfileBox? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_ProfileBox Function()>[
      () => _ProfileBox.of(Hive.box<dynamic>(boxName)),
      () => _ProfileBox.of(Hive.box<Object?>(boxName)),
      () => _ProfileBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } catch (_) {
        // Wrong box type; try the next whitelisted type.
      }
    }
    return null;
  }

  _ProfileBox get _box => _boxOrNull ?? _ProfileBox.inert;

  String get _owner => _currentUserId?.call() ?? 'local';
  String _profilesKey(String owner) => 'profiles:$owner';
  String _activeKey(String owner) => 'active:$owner';
  String _pendingKey(String owner) => 'pending:$owner';
  String _recoveryKey(String owner) => 'recoverable:$owner';

  Map<String, _PendingProfileWrite> _pending(String owner) {
    final raw = _box.get(_pendingKey(owner));
    if (raw is Map) {
      final pending = <String, _PendingProfileWrite>{};
      for (final entry in raw.entries) {
        final id = entry.key;
        final operation = entry.value;
        if (id is! String || operation is! String) continue;
        if (operation == 'create') {
          pending[id] = _PendingProfileWrite.create;
        } else if (operation == 'update') {
          pending[id] = _PendingProfileWrite.update;
        }
      }
      return pending;
    }
    // Preserve queued offline profiles from the earlier, unreleased test build.
    if (raw is List) {
      return {
        for (final id in raw.whereType<String>())
          id: _PendingProfileWrite.create,
      };
    }
    return {};
  }

  Future<void> _setPending(
    String owner,
    EntityId id,
    _PendingProfileWrite? operation,
  ) async {
    final pending = _pending(owner);
    if (operation == null) {
      pending.remove(id);
    } else {
      // A profile created offline must remain a create even if edited again
      // before its first successful upload.
      if (operation == _PendingProfileWrite.create ||
          pending[id] != _PendingProfileWrite.create) {
        pending[id] = operation;
      }
    }
    await _box.put(_pendingKey(owner), {
      for (final entry in pending.entries) entry.key: entry.value.name,
    });
  }

  Future<void> loadForUser({
    String displayName = 'Home',
    bool attemptRemote = true,
  }) async {
    final request = ++_loadRequest;
    final userId = _currentUserId?.call();
    final owner = userId ?? 'local';
    // An owner change parks the previous identity's torrent
    // downloads/stream NOW, before the new profile loads or
    // becomes active: waiting for _finishLoad left the old
    // account seeding under the new session for the whole
    // load (and forever when the auth emission that changed
    // the owner never triggered a load at all — the
    // authenticated -> authenticated switch, re-review ke-3
    // HIGH 1). The context listener pause-alls + stops the
    // stream; its resume half reads the sentinel identity
    // until the load lands, so nothing revives in between.
    // _finishLoad bumps again when the new identity lands,
    // which is what may resume the new profile's own gated
    // downloads. The first load (nothing loaded yet) and
    // same-owner reloads do not bump here.
    final previousLoadedOwner = _loadedOwner;
    if (previousLoadedOwner != null && previousLoadedOwner != owner) {
      contextRevision.value++;
    }
    // Declared outside the try: the remote merge below reuses them, and the
    // catch returns early, so they are only read after a successful load.
    var local = const <ViewerProfile>[];
    var recoverable = const <ViewerProfile>[];
    try {
      if (userId != null && _box.get(_isolatedGuestKey) != true) {
        await _box.put(_isolatedGuestKey, true);
        if (request != _loadRequest || owner != _owner) return;
      }

      local = _readLocal(owner);
      recoverable = _readProfiles(_recoveryKey(owner));
      final next = local.isEmpty ? [_defaultProfile(displayName)] : local;
      // Local first: boot (and the splash) never waits on the network. The
      // cloud merge below re-applies over this when it arrives.
      await _finishLoad(
        recoverable: recoverable,
        next: next,
        owner: owner,
        displayName: displayName,
        request: request,
      );
    } catch (e, stack) {
      // A broken local box (closed/corrupt Hive box) must not trap boot on
      // the error screen (ronde 20): fall back to an in-memory default
      // profile and keep going. The remote merge below is skipped - it
      // cannot persist anything while the box is unusable.
      ErrorReporting.logError(e, stack);
      final fallback = _defaultProfile(displayName);
      final previousOwner = _loadedOwner;
      final previousActiveId = active.value?.id;
      final previousActiveIsKids = active.value?.isKids;
      _loadedOwner = owner;
      _profiles = [fallback];
      active.value = fallback;
      try {
        await _applyTheme(fallback);
      } catch (_) {}
      revision.value++;
      identityRevision.value++;
      // Same identity rule as _finishLoad: a load that replaces
      // the loaded owner/active profile is a context change, so
      // per-profile work (torrent downloads/stream) parks.
      if (previousOwner != null &&
          (previousOwner != owner ||
              previousActiveId != fallback.id ||
              previousActiveIsKids != fallback.isKids)) {
        contextRevision.value++;
      }
      return;
    }

    final remote = _remote;
    // A blackholed network hangs every RPC until its timeout; when the
    // caller already probed offline, skip the merge instead of burning ~10s.
    if (userId == null || remote == null || !attemptRemote) return;
    try {
      await _mergeRemote(
        remote: remote,
        userId: UserId(userId),
        local: local,
        recoverable: recoverable,
        owner: owner,
        displayName: displayName,
        request: request,
      ).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Offline or too slow: the local list applied above stays.
    }
  }

  /// Cloud half of [loadForUser]: merge remote profiles over the locally
  /// applied list, push pending writes, then re-apply. Runs bounded (see the
  /// timeout at the call site) so a dead network can't trap boot.
  Future<void> _mergeRemote({
    required ViewerProfileRemote remote,
    required UserId userId,
    required List<ViewerProfile> local,
    required List<ViewerProfile> recoverable,
    required String owner,
    required String displayName,
    required int request,
  }) async {
    bool isCurrentLoad() => request == _loadRequest && owner == _owner;
    var mergedRecoverable = recoverable;
    try {
      final rows = await remote.listFor(userId);
      if (!isCurrentLoad()) return;
      final deletedIds = {
        for (final row in rows)
          if (row['deleted'] == true &&
              row['profile_id'] is String &&
              row['profile_id'] != kDefaultProfileId)
            row['profile_id'] as String,
      };
      final cloud = [
        for (final row in rows)
          if (!deletedIds.contains(row['profile_id']) &&
              _validRemoteProfile(row))
            _fromRemote(row),
      ];
      final pending = _pending(owner);
      // C5 first-sync seed: a completely empty cloud (no profile
      // rows and no deletion tombstones) has never seen this
      // account — the pre-C5 backend's profiles were never migrated
      // — so local profiles are unsynced seeds to push, not stale
      // copies to demote to recoverable. Any tombstone means
      // another device really deleted profiles; respect that.
      final seedLocal = rows.isEmpty && local.isNotEmpty;
      final cloudIds = cloud.map((profile) => profile.id).toSet();
      mergedRecoverable = {
        for (final profile in recoverable)
          if (!deletedIds.contains(profile.id) &&
              !cloudIds.contains(profile.id))
            profile.id: profile,
        for (final profile in local)
          if (profile.id != EntityId(kDefaultProfileId) &&
              !deletedIds.contains(profile.id) &&
              !cloudIds.contains(profile.id) &&
              pending[profile.id] == null)
            profile.id: profile,
      }.values.toList();
      final unsynced = [
        for (final profile in local)
          if (!deletedIds.contains(profile.id) &&
              (seedLocal ||
                  pending[profile.id] == _PendingProfileWrite.create ||
                  (pending[profile.id] == _PendingProfileWrite.update &&
                      cloudIds.contains(profile.id))))
            profile,
      ];
      final deletedWhileOffline = {
        for (final profile in [...local, ...recoverable])
          if (deletedIds.contains(profile.id)) profile.id,
        for (final profile in local)
          if (profile.id != EntityId(kDefaultProfileId) &&
              pending[profile.id] == _PendingProfileWrite.update &&
              !cloudIds.contains(profile.id))
            profile.id,
      };
      var merged = {
        for (final profile in cloud) profile.id: profile,
        for (final profile in unsynced) profile.id: profile,
      }.values.toList();
      if (!merged.any((p) => p.id == EntityId(kDefaultProfileId))) {
        final fallback =
            local.where((p) => p.id == EntityId(kDefaultProfileId)).firstOrNull ??
            _defaultProfile(displayName);
        merged.insert(0, fallback);
        await remote.upsert(userId, fallback);
        if (!isCurrentLoad()) return;
      }
      for (final profileId in deletedWhileOffline) {
        await _deleteLocalProfileData(ProfileId(profileId));
        await _setPending(owner, profileId, null);
        if (!isCurrentLoad()) return;
      }
      for (final profile in unsynced) {
        await remote.upsert(userId, profile);
        if (!isCurrentLoad()) return;
        await _setPending(owner, profile.id, null);
      }
      await _finishLoad(
        recoverable: mergedRecoverable,
        next: merged,
        owner: owner,
        displayName: displayName,
        request: request,
      );
    } catch (_) {
      // Offline: the local list applied by loadForUser stays.
      return;
    }
  }

  /// Applies a profile list: guarantees a default profile first, persists the
  /// recovery + local copies, then picks the active profile and theme.
  /// Idempotent — [loadForUser] runs it for local data first, then again
  /// after a cloud merge arrives.
  Future<void> _finishLoad({
    required List<ViewerProfile> recoverable,
    required List<ViewerProfile> next,
    required String owner,
    required String displayName,
    required int request,
  }) async {
    bool isCurrentLoad() => request == _loadRequest && owner == _owner;
    final result = [...next];
    // Do not trim older profiles to make room for Home; let users remove them.
    if (!result.any((p) => p.id == EntityId(kDefaultProfileId))) {
      result.insert(0, _defaultProfile(displayName));
    }
    final defaultIndex = result.indexWhere((p) => p.id == EntityId(kDefaultProfileId));
    if (defaultIndex > 0) result.insert(0, result.removeAt(defaultIndex));
    if (!isCurrentLoad()) return;
    await _box.put(_recoveryKey(owner), [
      for (final profile in recoverable) profile.toJson(),
    ]);
    if (!isCurrentLoad()) return;
    await _saveLocal(owner, result);
    if (!isCurrentLoad()) return;
    final previousOwner = _loadedOwner;
    final previousActiveId = active.value?.id;
    final previousActiveIsKids = active.value?.isKids;
    _loadedOwner = owner;
    _profiles = result;
    final rawStoredId = _box.get(_activeKey(owner));
    final storedId = rawStoredId is String ? rawStoredId : null;
    final chosen =
        result.where((p) => p.id == storedId).firstOrNull ??
        result.firstWhere((p) => p.id == EntityId(kDefaultProfileId));
    active.value = chosen;
    // A load that replaces the loaded identity — an in-session
    // auth transition (login/logout/retry/cloud sync, or an
    // authenticated -> authenticated account switch) landing
    // on another owner or another stored active profile — is a
    // profile-context change exactly like switchTo: listeners
    // park the previous profile's torrent downloads and stop
    // its stream, then may resume the new profile's own gated
    // downloads (ronde 58 re-review ke-2 HIGH 1). The FIRST load
    // (previousOwner null) does not bump: nothing of a previous
    // profile is running yet, and boot resume is triggered
    // explicitly after it, under the actual loaded profile.
    // A reload landing on the same owner + active id (cloud
    // merge, syncBootCloud) does not bump either, so it cannot
    // churn pause/resume or kill a running stream — unless the
    // merge flipped the active profile's Kids policy: that is
    // a context change exactly like update(isKids:), and
    // without the bump no gate listener fires, so an explicit
    // Echo track started as adult keeps playing under Kids
    // (R78 review MEDIUM).
    final identityChanged =
        previousOwner != null &&
        (previousOwner != owner ||
            previousActiveId != chosen.id ||
            previousActiveIsKids != chosen.isKids);
    try {
      await _applyTheme(chosen);
    } catch (error, stack) {
      // Theme is cosmetic; a broken theme box must neither
      // trap the identity load in the broken-box fallback
      // (which would replace the loaded profiles) nor skip
      // the context bump below (re-review ke-3 LOW 4).
      ErrorReporting.logError(error, stack);
    } finally {
      revision.value++;
      // Every landed load releases identity waiters, first load
      // included (fix2 F1); only an identity REPLACEMENT is a
      // context change.
      identityRevision.value++;
      if (identityChanged) contextRevision.value++;
    }
    if (!_orphanSweepDone) {
      _orphanSweepDone = true;
      await ProfileOrphanSweep.run(
        profilesBoxName: boxName,
        extraLiveIds: {for (final p in _profiles) p.id.value},
      );
    }
  }

  Future<ViewerProfile?> create(
    String name, {
    String bio = '',
    int avatar = 0,
    bool isKids = false,
    ImageUrl? photoUrl,
    ImageUrl? coverUrl,
  }) async {
    final normalized = name.trim();
    if (!_validName(normalized) ||
        bio.trim().runes.length > maxBioLength ||
        _profiles.length >= maxProfiles) {
      return null;
    }
    final profile = ViewerProfile(
      id: EntityId(_uuidV4()),
      name: normalized,
      bio: bio.trim(),
      avatar: avatar.clamp(0, 11).toInt(),
      isKids: isKids,
      photoUrl: photoUrl,
      coverUrl: coverUrl,
    );
    _profiles = [..._profiles, profile];
    await _saveLocal(_loadedOwner ?? _owner);
    await _saveRemote(profile, operation: _PendingProfileWrite.create);
    revision.value++;
    return profile;
  }

  /// Adopts a profile definition that arrived by LAN transfer.
  ///
  /// The transfer commit writes the profile list to the box as part
  /// of its atomic plan; this brings the in-memory cache, revision,
  /// bounds, and remote pending-create queue in step through the
  /// store, so a later [_saveLocal] cannot silently overwrite the
  /// transferred profile and listeners rebuild. Returns false when
  /// the profile is invalid or the store is already at
  /// [maxProfiles]; an id that already exists is a no-op success
  /// (never overwritten).
  /// Whether [adoptTransferredProfile] would accept [json] right
  /// now, without mutating anything. The transfer screen checks
  /// this BEFORE committing, so a profile that cannot be adopted
  /// fails the session before any row lands.
  bool canAdoptTransferredProfile(Map<String, dynamic> json) {
    final id = json['id'];
    if (!isValidProfileId(id)) return false;
    if (_profiles.any((profile) => profile.id == EntityId(id as String))) {
      return true;
    }
    final name = json['name'];
    if (name is! String || !_validName(name.trim())) return false;
    if (profileTextHasUnsafeChars(name)) return false;
    final bio = json['bio'];
    if (bio != null && bio is! String) return false;
    if (bio is String &&
        (bio.trim().runes.length > maxBioLength ||
            profileTextHasUnsafeChars(bio))) {
      return false;
    }
    // Flag isKids lama (tipe apa pun) diabaikan: bukan lagi penolakan.
    // Non-finite numbers (NaN/Infinity) must refuse cleanly:
    // toInt() on them throws, which would crash adoption after
    // the transfer commit instead of returning false.
    for (final field in const ['avatar', 'accentColor']) {
      final value = json[field];
      if (value != null && value is! num) return false;
      if (value is num && !value.isFinite) return false;
    }
    if (_profiles.length >= maxProfiles) return false;
    return true;
  }

  Future<bool> adoptTransferredProfile(Map<String, dynamic> json) async {
    if (!canAdoptTransferredProfile(json)) return false;
    final id = json['id'] as String;
    if (_profiles.any((profile) => profile.id == EntityId(id))) {
      return true;
    }
    final name = json['name'] as String;
    final bio = json['bio'];
    String? url(Object? value) =>
        value is String &&
            value.length <= 2048 &&
            value.startsWith('https://')
        ? value
        : null;
    final avatar = json['avatar'];
    final accent = json['accentColor'];
    final profile = ViewerProfile(
      id: EntityId(id),
      name: name.trim(),
      bio: bio is String ? bio.trim() : '',
      avatar: avatar is num && avatar.isFinite
          ? avatar.toInt().clamp(0, 11)
          : 0,
      isKids: false, // gate umur dihapus total; flag lama diabaikan
      photoUrl: ImageUrl.fromNullable(url(json['photoUrl'])),
      coverUrl: ImageUrl.fromNullable(url(json['coverUrl'])),
      accentColor: accent is num && accent.isFinite
          ? accent.toInt().clamp(0, 4294967295)
          : null,
      materialYou: json['materialYou'] is bool
          ? json['materialYou'] as bool
          : null,
      amoled: json['amoled'] is bool ? json['amoled'] as bool : null,
    );
    final previous = _profiles;
    final owner = _loadedOwner ?? _owner;
    _profiles = [..._profiles, profile];
    try {
      await _saveLocal(owner);
    } catch (_) {
      // Persisting failed after the transfer commit already wrote
      // the profile list to the box. Sync the cache FROM the box
      // so it cannot diverge from disk (a later save must not
      // overwrite the committed profile), and still fail
      // honestly: the remote pending-create was not queued. When
      // the box itself is unreadable, revert to the prior cache.
      try {
        final fromBox = _readLocal(owner);
        _profiles = fromBox.isNotEmpty ? fromBox : previous;
      } catch (_) {
        _profiles = previous;
      }
      revision.value++;
      return false;
    }
    await _saveRemote(profile, operation: _PendingProfileWrite.create);
    revision.value++;
    return true;
  }

  Future<bool> restoreRecoverable(ProfileId profileId) async {
    final owner = _loadedOwner;
    final remote = _remote;
    if (owner == null ||
        owner != _owner ||
        remote == null ||
        _currentUserId?.call() == null ||
        _profiles.length >= maxProfiles) {
      return false;
    }
    final recoverable = _readProfiles(_recoveryKey(owner));
    final profile = recoverable.where((p) => p.id == EntityId(profileId)).firstOrNull;
    if (profile == null) return false;
    try {
      await remote.upsert(UserId(owner), profile);
    } catch (_) {
      return false;
    }
    if (owner != _owner) return false;
    _profiles = [..._profiles, profile];
    await _saveLocal(owner);
    await _box.put(_recoveryKey(owner), [
      for (final candidate in recoverable)
        if (candidate.id != EntityId(profileId)) candidate.toJson(),
    ]);
    revision.value++;
    return true;
  }

  Future<bool> rename(ProfileId profileId, String name) async {
    final normalized = name.trim();
    if (!_validName(normalized) || !_profiles.any((p) => p.id == EntityId(profileId))) {
      return false;
    }
    _profiles = [
      for (final profile in _profiles)
        if (profile.id == EntityId(profileId))
          profile.copyWith(name: normalized)
        else
          profile,
    ];
    await _saveLocal(_loadedOwner ?? _owner);
    final synced = await _saveRemote(
      _profiles.firstWhere((p) => p.id == EntityId(profileId)),
    );
    _refreshActive(profileId);
    return synced;
  }

  /// [photoUrl]/[coverUrl] follow [ViewerProfile.copyWith]: omitted keeps
  /// the current image, explicit `null` clears it, a value replaces it.
  Future<bool> update(
    ProfileId profileId, {
    String? bio,
    int? avatar,
    bool? isKids,
    Object? photoUrl = _unset,
    Object? coverUrl = _unset,
  }) async {
    final index = _profiles.indexWhere((p) => p.id == EntityId(profileId));
    if (index < 0 || (bio != null && bio.trim().runes.length > maxBioLength)) {
      return false;
    }
    final profile = _profiles[index].copyWith(
      bio: bio?.trim(),
      avatar: avatar?.clamp(0, 11).toInt(),
      isKids: isKids,
      photoUrl: photoUrl,
      coverUrl: coverUrl,
    );
    final activePolicyChanged =
        activeId == EntityId(profileId) && _profiles[index].isKids != profile.isKids;
    _profiles = [
      for (var i = 0; i < _profiles.length; i++)
        if (i == index) profile else _profiles[i],
    ];
    await _saveLocal(_loadedOwner ?? _owner);
    final synced = await _saveRemote(profile);
    _refreshActive(profileId);
    if (activePolicyChanged) contextRevision.value++;
    return synced;
  }

  Future<bool> updateTheme(
    ProfileId profileId, {
    int? accentColor,
    bool? materialYou,
    bool? amoled,
  }) async {
    final index = _profiles.indexWhere((profile) => profile.id == EntityId(profileId));
    if (index < 0) return false;
    // Here null means "keep" (the appearance screen changes one setting
    // at a time), so translate it to the copyWith sentinel instead of
    // forwarding it as an explicit clear.
    final profile = _profiles[index].copyWith(
      accentColor: accentColor ?? _unset,
      materialYou: materialYou ?? _unset,
      amoled: amoled ?? _unset,
    );
    _profiles = [
      for (var i = 0; i < _profiles.length; i++)
        if (i == index) profile else _profiles[i],
    ];
    await _saveLocal(_loadedOwner ?? _owner);
    if (activeId == EntityId(profileId)) {
      active.value = profile;
      await _applyTheme(profile);
    }
    revision.value++;
    return _saveRemote(profile);
  }

  Future<void> switchTo(ProfileId profileId) async {
    final profile = _profiles.where((p) => p.id == EntityId(profileId)).firstOrNull;
    if (profile == null || profile.id == activeId) return;
    final owner = _loadedOwner ?? _owner;
    await _applyTheme(profile);
    if (owner != _owner || owner != (_loadedOwner ?? _owner)) return;
    active.value = profile;
    await _box.put(_activeKey(owner), profile.id);
    revision.value++;
    contextRevision.value++;
  }

  Future<bool> delete(ProfileId profileId) async {
    final owner = _loadedOwner ?? _owner;
    if (owner != _owner ||
        profileId == kDefaultProfileId ||
        _profiles.length <= 1 ||
        !_profiles.any((profile) => profile.id == EntityId(profileId))) {
      return false;
    }
    final profile = _profiles.firstWhere((profile) => profile.id == EntityId(profileId));
    final photoUrl = profile.photoUrl;
    final coverUrl = profile.coverUrl;
    final photoIsShared =
        photoUrl != null &&
        _profiles.any(
          (other) => other.id != EntityId(profileId) && other.photoUrl == photoUrl,
        );
    final userId = _currentUserId?.call();
    if (userId != null && _remote != null) {
      try {
        await _remote.delete(UserId(userId), profileId);
      } catch (_) {
        return false;
      }
    }
    if (owner != _owner || owner != (_loadedOwner ?? _owner)) return false;
    // A cloud list fetched before deletion must not resurrect the profile.
    _loadRequest++;
    final remaining = _profiles.where((p) => p.id != EntityId(profileId)).toList();
    _profiles = remaining;
    final saved = _saveLocal(owner, remaining);
    revision.value++;
    if (activeId == EntityId(profileId)) await switchTo(kDefaultProfileId);
    await saved;
    await _setPending(owner, EntityId(profileId), null);
    await dismissRecovery(profileId, owner: owner);
    await _deleteLocalProfileData(profileId);
    await onProfileDataDeleted?.call(owner, profileId);
    if (photoUrl != null && !photoIsShared) {
      try {
        await _deleteAvatar?.call(WebUrl(photoUrl));
      } catch (_) {}
    }
    if (coverUrl != null &&
        coverUrl != photoUrl &&
        !_profiles.any(
          (other) => other.photoUrl == coverUrl || other.coverUrl == coverUrl,
        )) {
      try {
        await _deleteAvatar?.call(WebUrl(coverUrl));
      } catch (_) {}
    }
    return true;
  }

  Future<void> _deleteLocalProfileData(ProfileId profileId) async {
    // Pending in-memory statistics credit must die with the profile too,
    // or a later ledger flush would resurrect its rows.
    ActivityLedger.dropPendingForProfile(profileId);
    // AY16: one registry for the delete path and the two-phase
    // orphan sweep, so a per-profile store can never again be
    // swept by one and missed by the other. Legacy unprefixed
    // rows belong to the default profile and survive a
    // non-default deletion (the registry never claims them).
    await ProfileOrphanSweep.purgeProfileNow(profileId);
    // AY10: translation history rows are keyed by a hash of
    // owner+profile, outside the orphan-sweep registry; purge
    // them here where the owner is known.
    await purgeTranslationHistoryForProfile(ownerKey, profileId.value);
    // The coach-seen cache is in memory as well as in ui_prefs;
    // both die with the profile.
    await CoachMarks.forgetProfile(profileId.value);
  }

  /// Name length counts UTF-16 units (String.length), the same
  /// count transfer validation uses, so a name accepted on the
  /// wire is always adoptable here.
  bool _validName(String name) =>
      name.isNotEmpty &&
      name.length <= maxNameLength &&
      !profileTextHasUnsafeChars(name);

  ViewerProfile _defaultProfile(String name) => ViewerProfile(
    id: EntityId(kDefaultProfileId),
    name: name.trim().isEmpty
        ? 'Home'
        : name.trim().substring(0, min(name.trim().length, maxNameLength)),
  );

  bool _validRemoteProfile(Map<String, dynamic> row) =>
      row['profile_id'] is String &&
      row['name'] is String &&
      (row['name'] as String).trim().isNotEmpty;

  ViewerProfile _fromRemote(Map<String, dynamic> row) => ViewerProfile(
    id: EntityId(row['profile_id'] as String),
    name: row['name'] as String,
    bio: row['bio'] as String? ?? '',
    avatar: (row['avatar'] as num?)?.toInt() ?? 0,
    isKids: row['is_kids'] == true,
    photoUrl: ImageUrl.fromNullable(row['photo_url'] as String?),
    coverUrl: ImageUrl.fromNullable((row['cover_url'] as String?)?.isNotEmpty == true
        ? row['cover_url'] as String
        : null),
    accentColor: (row['accent_color'] as num?)?.toInt(),
    materialYou: row['material_you'] as bool?,
    amoled: row['amoled'] as bool?,
  );

  Future<void> _applyTheme(ViewerProfile profile) =>
      _themeApplier?.call(profile) ??
      ThemeController.applyProfileTheme(
        accentColor: profile.accentColor,
        materialYou: profile.materialYou,
        amoled: profile.amoled,
      );

  List<ViewerProfile> _readLocal(String owner) =>
      _readProfiles(_profilesKey(owner));

  List<ViewerProfile> _readProfiles(String key) {
    final raw = _box.get(key);
    if (raw is! List) return const [];
    final profiles = <ViewerProfile>[];
    for (final value in raw) {
      if (value is! Map) continue;
      try {
        profiles.add(ViewerProfile.fromJson(Map<String, dynamic>.from(value)));
      } catch (_) {
        // Ignore one malformed cached profile without losing the rest.
      }
    }
    return profiles;
  }

  Future<void> _saveLocal(String owner, [List<ViewerProfile>? profiles]) async {
    await _saveLocalFaultInjector?.call();
    await _box.put(_profilesKey(owner), [
      for (final profile in profiles ?? _profiles) profile.toJson(),
    ]);
  }

  Future<bool> _saveRemote(
    ViewerProfile profile, {
    _PendingProfileWrite operation = _PendingProfileWrite.update,
  }) async {
    final userId = _currentUserId?.call();
    final remote = _remote;
    if (userId == null || remote == null) return true;
    try {
      await remote.upsert(UserId(userId), profile);
      await _setPending(userId, profile.id, null);
      return true;
    } catch (_) {
      await _setPending(userId, profile.id, operation);
      return false;
    }
  }

  void _refreshActive(ProfileId profileId) {
    if (activeId == EntityId(profileId)) {
      active.value = _profiles.firstWhere((p) => p.id == EntityId(profileId));
    }
    revision.value++;
  }
}

String _uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int start, int end) => bytes
      .sublist(start, end)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

class _ProfileBox {
  _ProfileBox(this.get, this.put, this.keys);

  static _ProfileBox of<E>(Box<E> box) => _ProfileBox(
    (key) => box.get(key),
    (key, value) => box.put(key, value as E),
    box.keys,
  );

  static final _ProfileBox inert = _ProfileBox(
    (_) => null,
    (_, _) async {},
    const [],
  );

  final Object? Function(String key) get;
  final Future<void> Function(String key, Object? value) put;
  final Iterable<dynamic> keys;
}
