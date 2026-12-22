import 'dart:convert';

import 'package:hutatsu/core/storage/profile_key_value_store.dart';

/// AY21 minimum party moderation: a per-profile mute list for
/// room chat senders. Muted senders' messages are filtered on
/// receipt on this device; nothing is sent to the server and no
/// other participant is affected. Server-side kick/ban stays an
/// owner-gated production change (RPC + policy), not faked here.
///
/// Persistence follows the AY20 per-profile KV contract: hashed
/// owner+profile key, incognito/unloaded identity never writes
/// (the mute still applies for the session), junk restore is
/// empty rather than throwing.
class WatchChatModeration {
  WatchChatModeration({
    ProfileKeyValueStore? store,
    String ownerKey = '',
    String profileId = '',
    bool incognito = false,
  })  : _store = store,
        _ownerKey = ownerKey,
        _profileId = profileId,
        _incognito = incognito;

  static const int maxMuted = 200;
  static const int maxIdLength = 128;

  final ProfileKeyValueStore? _store;
  final String _ownerKey;
  final String _profileId;
  final bool _incognito;
  final Set<String> _muted = {};

  Set<String> get mutedIds => Set.unmodifiable(_muted);
  bool isMuted(String userId) => _muted.contains(_clean(userId));

  /// Whether a chat message from [userId] may be shown.
  bool accepts(String userId) => !isMuted(userId);

  String _clean(String userId) {
    final t = userId.trim();
    return t.length <= maxIdLength ? t : t.substring(0, maxIdLength);
  }

  String get _key => profileScopedKey(
        namespace: 'watch-mute',
        ownerKey: _ownerKey,
        profileId: _profileId,
      );

  bool get _canPersist =>
      _store != null &&
      canPersistForProfile(
        ownerKey: _ownerKey,
        profileId: _profileId,
        incognito: _incognito,
      );

  Future<void> load() async {
    if (!_canPersist) return;
    try {
      final raw = await _store!.read(_key);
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
    final id = _clean(userId);
    if (id.isEmpty || _muted.contains(id)) return;
    if (_muted.length >= maxMuted) _muted.remove(_muted.first);
    _muted.add(id);
    await _persist();
  }

  Future<void> unmute(String userId) async {
    if (!_muted.remove(_clean(userId))) return;
    await _persist();
  }

  Future<void> _persist() async {
    if (!_canPersist) return;
    await _store!.write(_key, jsonEncode(_muted.toList()));
  }
}
