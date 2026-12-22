import 'dart:convert';

import 'package:hutatsu/core/storage/profile_key_value_store.dart';

/// Live identity for mute persistence (AY8 wiring). Re-read on
/// every load/persist: the moderation singleton is born at
/// bootstrap, before login and before the profile store loads,
/// so a static snapshot would never persist — and a profile
/// switch must reload instead of leaking the previous profile's
/// mute list into the new one. Empty owner/profile (guest,
/// unloaded) and incognito are fail-closed: session-only.
class WatchMuteIdentity {
  const WatchMuteIdentity({
    this.ownerKey = '',
    this.profileId = '',
    this.incognito = false,
  });

  final String ownerKey;
  final String profileId;
  final bool incognito;
}

/// AY21 minimum party moderation: a per-profile mute list for
/// room chat senders. Muted senders' messages are filtered on
/// receipt on this device; nothing is sent to the server and no
/// other participant is affected. Server-side kick/ban stays an
/// owner-gated production change (RPC + policy), not faked here.
///
/// Persistence follows the AY20 per-profile KV contract: hashed
/// owner+profile key, incognito/unloaded identity never writes
/// (the mute still applies for the session), junk restore is
/// empty rather than throwing. AY8: identity is live (see
/// [WatchMuteIdentity]); the in-memory list is only trusted for
/// the identity key it was loaded under.
class WatchChatModeration {
  WatchChatModeration({
    ProfileKeyValueStore? store,
    String ownerKey = '',
    String profileId = '',
    bool incognito = false,
    WatchMuteIdentity Function()? identity,
  })  : _store = store,
        _identity = identity ??
            (() => WatchMuteIdentity(
                  ownerKey: ownerKey,
                  profileId: profileId,
                  incognito: incognito,
                ));

  /// Own Hive box (hashed owner+profile keys; see purgeProfile).
  static const String boxName = 'watch_chat_mute';

  static const int maxMuted = 200;
  static const int maxIdLength = 128;

  final ProfileKeyValueStore? _store;
  final WatchMuteIdentity Function() _identity;
  final Set<String> _muted = {};

  /// Storage key [_muted] belongs to; null = session-only list
  /// (incognito/guest/unloaded), [_unloaded] = never loaded.
  String? _loadedKey = _unloaded;
  static const String _unloaded = '\u0000unloaded';

  WatchMuteIdentity get _id {
    try {
      return _identity();
    } catch (_) {
      return const WatchMuteIdentity(); // broken source = unloaded
    }
  }

  /// Persistable storage key for the current identity, or null
  /// when this identity may never write (fail-closed).
  String? get _key {
    if (_store == null) return null;
    final id = _id;
    if (!canPersistForProfile(
      ownerKey: id.ownerKey,
      profileId: id.profileId,
      incognito: id.incognito,
    )) {
      return null;
    }
    return profileScopedKey(
      namespace: 'watch-mute',
      ownerKey: id.ownerKey,
      profileId: id.profileId,
    );
  }

  Set<String> get mutedIds =>
      _loadedKey == _key ? Set.unmodifiable(_muted) : const {};
  bool isMuted(String userId) =>
      _loadedKey == _key && _muted.contains(_clean(userId));

  /// Whether a chat message from [userId] may be shown. A stale
  /// list from another identity never filters: callers load on
  /// room entry / panel open / mute actions.
  bool accepts(String userId) => !isMuted(userId);

  String _clean(String userId) {
    final t = userId.trim();
    return t.length <= maxIdLength ? t : t.substring(0, maxIdLength);
  }

  /// Loads (or reloads after an identity change) the mute list
  /// for the current identity. Session-only identities start
  /// empty; their mutes live only until the identity changes.
  Future<void> load() async {
    final key = _key;
    if (_loadedKey == key) return;
    _muted.clear();
    _loadedKey = key;
    if (key == null) return;
    try {
      final raw = await _store?.read(key);
      // Identity moved while reading: drop the stale result.
      if (_key != key) return;
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final e in decoded) {
        if (e is! String) continue;
        final id = _clean(e);
        if (id.isEmpty) continue;
        _muted.add(id);
        if (_muted.length >= maxMuted) break;
      }
    } catch (_) {
      // Junk restore: empty mute list, never a crash in the room.
    }
  }

  Future<void> mute(String userId) async {
    await load(); // never clobber the persisted list unread
    final id = _clean(userId);
    if (id.isEmpty || _muted.contains(id)) return;
    if (_muted.length >= maxMuted) _muted.remove(_muted.first);
    _muted.add(id);
    await _persist();
  }

  Future<void> unmute(String userId) async {
    await load();
    if (!_muted.remove(_clean(userId))) return;
    await _persist();
  }

  /// Profile-deletion purge: the deleted profile's mute row
  /// dies even though its key is a hash the prefix sweep can
  /// never match. Identity is passed in because the live
  /// identity at delete time may already name another profile.
  /// Returns whether the row is gone; never throws into the
  /// profile-delete path.
  Future<bool> purgeProfile({
    required String ownerKey,
    required String profileId,
  }) async {
    if (_store == null ||
        ownerKey.trim().isEmpty ||
        profileId.trim().isEmpty) {
      return false;
    }
    final key = profileScopedKey(
      namespace: 'watch-mute',
      ownerKey: ownerKey,
      profileId: profileId,
    );
    try {
      await _store.delete(key);
    } catch (_) {
      return false;
    }
    if (_loadedKey == key) {
      _muted.clear();
      _loadedKey = _unloaded;
    }
    return true;
  }

  Future<void> _persist() async {
    final key = _key;
    if (key == null || _loadedKey != key) return;
    await _store?.write(key, jsonEncode(_muted.toList()));
  }
}
