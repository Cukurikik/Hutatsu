import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../async/serial_queue.dart';
import '../hive/safe_box.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_scope.dart';
import '../types/id_url_types.dart';
import 'echo_track.dart';

/// How the queue behaves at the end of a track (ronde 76).
/// [one] only affects automatic advance: a manual next still
/// moves, so repeat-one can never trap the listener.
enum EchoRepeatMode { off, all, one }

const int echoMaxFavorites = 500;
const int echoMaxPlaylists = 100;
const int echoMaxPlaylistTracks = 500;
const int echoMaxHistory = 200;
const int echoMaxQueueTracks = 500;
const int echoMaxPlaylistName = 80;

/// Upper bound for one persisted opaque [EchoTrack.trackJson],
/// measured as its JSON encoding. A payload beyond this is not
/// truncated (truncation would hand the extension a different
/// track than it issued); the save is refused honestly.
const int echoMaxTrackJsonBytes = 32 * 1024;

/// Aggregate upper bound for one profile's whole library
/// payload (favorites + playlists + history + queue), measured
/// as JSON. Per-track and per-list caps alone still multiply
/// out to gigabytes (100 playlists x 500 tracks x 32 KiB); a
/// write that would cross this is refused, while a write that
/// shrinks an already-oversized legacy payload is allowed so
/// deletions can always recover the bucket.
const int echoMaxLibraryPayloadBytes = 8 * 1024 * 1024;

/// One local playlist: an ordered list of persisted tracks.
/// Stream URLs are never stored; playback re-resolves through
/// the owning extension, exactly like a fresh search result.
class EchoPlaylist {
  const EchoPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final List<EchoTrack> tracks;
  final int createdAtMs;
  final int updatedAtMs;

  EchoPlaylist copyWith({String? name, List<EchoTrack>? tracks, int? updatedAtMs}) =>
      EchoPlaylist(
        id: id,
        name: name ?? this.name,
        tracks: tracks ?? this.tracks,
        createdAtMs: createdAtMs,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );
}

/// One listening-history row, most recent first in the store.
/// Replaying a track refreshes [playedAtMs] and bumps
/// [playCount] instead of duplicating the row.
class EchoHistoryEntry {
  const EchoHistoryEntry({
    required this.track,
    required this.playedAtMs,
    required this.playCount,
  });

  final EchoTrack track;
  final int playedAtMs;
  final int playCount;
}

/// A persisted queue snapshot: play order, position in it, and
/// the shuffle/repeat modes. Restoring never autoplays and
/// never resolves a stream; resume re-resolves fresh. The
/// same track may legitimately appear more than once.
class EchoQueueSnapshot {
  const EchoQueueSnapshot({
    required this.tracks,
    required this.index,
    required this.shuffle,
    required this.repeat,
  });

  final List<EchoTrack> tracks;
  final int index;
  final bool shuffle;
  final EchoRepeatMode repeat;
}

/// Stable identity of a track across search, favorites,
/// playlists, history and the queue.
String echoTrackIdentity(EchoTrack track) =>
    '${track.extensionKey}\n${track.id}';

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// Keys that must never reach disk inside an opaque track
/// payload (R76 review MEDIUM-6): resolved stream material and
/// credentials. An extension's search result should not carry
/// these, but a hostile or sloppy one can, and persisting them
/// would store exactly the stream URL / headers / token this
/// library promises never to store. They are stripped at any
/// depth; everything else stays opaque and verbatim, and
/// playback re-resolves a fresh stream through the extension.
bool _isSensitiveTrackKey(String key) {
  final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  const sensitive = {
    'streamurl', 'streamuri', 'stream', 'streams', 'playbackurl',
    'audiourl', 'mediaurl', 'fileurl', 'downloadurl', 'signedurl',
    'headers', 'header', 'httpheaders', 'authorization', 'auth',
    'authtoken', 'accesstoken', 'refreshtoken', 'idtoken', 'token',
    'cookie', 'cookies', 'setcookie', 'password', 'passwd', 'secret',
    'clientsecret', 'apikey', 'xapikey', 'xauthtoken', 'credential',
    'credentials', 'session', 'sessionid', 'signature', 'sig',
    'bearer', 'privatekey',
  };
  return sensitive.contains(normalized) ||
      normalized.contains('streamurl') ||
      normalized.endsWith('token') ||
      normalized.endsWith('secret') ||
      normalized.endsWith('password') ||
      normalized.endsWith('headers') ||
      normalized.startsWith('authorization');
}

/// A string value that is itself stream/credential material
/// under an innocent key: a direct audio-file URL, or any URL
/// carrying a token/signature-style query parameter.
bool _isSensitiveUrlValue(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !uri.hasScheme) return false;
  final path = uri.path.toLowerCase();
  const audioExtensions = [
    '.mp3', '.m4a', '.aac', '.ogg', '.opus', '.flac', '.wav', '.m3u8',
  ];
  if (audioExtensions.any(path.endsWith)) return true;
  for (final key in uri.queryParameters.keys) {
    if (_isSensitiveTrackKey(key) ||
        key.toLowerCase() == 'expires' ||
        key.toLowerCase() == 'key') {
      return true;
    }
  }
  return false;
}

/// Deep-validates an opaque track payload for persistence.
/// Only JSON-shaped values survive; anything else (a live
/// object, a non-finite number, an over-long string, nesting
/// past the depth cap, a node flood) makes the whole payload
/// unpersistable rather than silently altered. The one
/// deliberate alteration is stripping sensitive keys/values
/// (see [_isSensitiveTrackKey]): stream and credential
/// material is never persisted, even inside an opaque payload.
Map<String, dynamic>? sanitizeEchoTrackJson(Map<String, dynamic> raw) {
  var nodes = 0;
  Object? walk(Object? value, int depth) {
    if (++nodes > 512 || depth > 8) return _invalid;
    if (value == null || value is bool) return value;
    if (value is num) return value.isFinite ? value : _invalid;
    if (value is String) return value.length <= 8192 ? value : _invalid;
    if (value is List) {
      final out = <dynamic>[];
      for (final entry in value) {
        if (entry is String && _isSensitiveUrlValue(entry)) continue;
        final walked = walk(entry, depth + 1);
        if (identical(walked, _invalid)) return _invalid;
        out.add(walked);
      }
      return out;
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String || key.isEmpty || key.length > 256) {
          return _invalid;
        }
        if (_isSensitiveTrackKey(key)) continue;
        if (entry.value is String &&
            _isSensitiveUrlValue(entry.value as String)) {
          continue;
        }
        final walked = walk(entry.value, depth + 1);
        if (identical(walked, _invalid)) return _invalid;
        out[key] = walked;
      }
      return out;
    }
    return _invalid;
  }

  final result = walk(raw, 0);
  if (result is! Map<String, dynamic>) return null;
  if (utf8.encode(jsonEncode(result)).length > echoMaxTrackJsonBytes) {
    return null;
  }
  return result;
}

const Object _invalid = Object();

/// Serializes a track for local persistence, or null when its
/// opaque payload cannot be persisted faithfully. No stream
/// URL, header or token is ever written.
Map<String, dynamic>? echoTrackToStored(EchoTrack track) {
  final trackJson = sanitizeEchoTrackJson(track.trackJson);
  if (trackJson == null) return null;
  if (track.extensionKey.isEmpty ||
      track.extensionKey.length > 512 ||
      track.id.isEmpty ||
      track.id.length > 512 ||
      track.title.trim().isEmpty) {
    return null;
  }
  final coverUrl = track.coverUrl;
  final coverUri = coverUrl == null ? null : Uri.tryParse(coverUrl);
  return {
    'extensionKey': track.extensionKey,
    'id': track.id,
    'title': _cap(track.title, 300),
    'artists': [
      for (final artist in track.artists.take(8))
        if (_cap(artist, 200).isNotEmpty) _cap(artist, 200),
    ],
    if (track.album != null && _cap(track.album, 300).isNotEmpty)
      'album': _cap(track.album, 300),
    if (track.durationMs != null &&
        track.durationMs! > 0 &&
        track.durationMs! <= 7 * 24 * 60 * 60 * 1000)
      'durationMs': track.durationMs,
    if (coverUrl != null &&
        coverUri != null &&
        isPublicHttpsUrl(coverUri) &&
        !_isSensitiveUrlValue(coverUrl))
      'coverUrl': coverUrl,
    'isExplicit': track.isExplicit,
    'trackJson': trackJson,
  };
}

/// Reads one persisted track back, validating every field the
/// same way a fresh search result is validated. A corrupt or
/// foreign entry reads as null and is skipped by callers,
/// never crashing the library.
EchoTrack? echoTrackFromStored(Object? raw) {
  if (raw is! Map) return null;
  final extensionKey = _cap(raw['extensionKey'], 512);
  final id = _cap(raw['id'], 512);
  final title = _cap(raw['title'], 300);
  if (extensionKey.isEmpty || id.isEmpty || title.isEmpty) return null;
  final rawTrackJson = raw['trackJson'];
  if (rawTrackJson is! Map) return null;
  final trackJson = sanitizeEchoTrackJson({
    for (final entry in rawTrackJson.entries)
      if (entry.key is String) entry.key as String: entry.value,
  });
  if (trackJson == null) return null;
  final rawArtists = raw['artists'];
  final duration = raw['durationMs'];
  final coverRaw = _cap(raw['coverUrl'], 2048);
  final coverUri = Uri.tryParse(coverRaw);
  return EchoTrack(
    extensionKey: extensionKey,
    id: id,
    title: title,
    artists: <String>[
      if (rawArtists is List)
        for (final artist in rawArtists)
          if (_cap(artist, 200).isNotEmpty) _cap(artist, 200),
    ].take(8).toList(),
    album: _cap(raw['album'], 300).isEmpty ? null : _cap(raw['album'], 300),
    durationMs:
        duration is num &&
            duration > 0 &&
            duration.isFinite &&
            duration <= 7 * 24 * 60 * 60 * 1000
        ? duration.toInt()
        : null,
    coverUrl: coverUri != null &&
            isPublicHttpsUrl(coverUri) &&
            !_isSensitiveUrlValue(coverRaw)
        ? coverRaw
        : null,
    // Fail closed: anything but an explicit false keeps the
    // adult gate on a restored track.
    isExplicit: raw['isExplicit'] != false,
    trackJson: trackJson,
  );
}

/// Parses a stored track list. Favorites/playlists/history
/// dedupe by identity; the queue must not (the same track can
/// be queued twice, and collapsing it corrupts the saved
/// index). Scanning is bounded even for a corrupt flood list.
List<EchoTrack> _tracksFromStored(
  Object? raw,
  int cap, {
  bool dedupe = true,
}) {
  if (raw is! List) return const [];
  final out = <EchoTrack>[];
  final seen = <String>{};
  var scanned = 0;
  for (final entry in raw) {
    if (out.length >= cap || ++scanned > cap * 8 + 64) break;
    final track = echoTrackFromStored(entry);
    if (track == null) continue;
    if (dedupe && !seen.add(echoTrackIdentity(track))) continue;
    out.add(track);
  }
  return out;
}

List<Map<String, dynamic>>? _tracksToStored(List<EchoTrack> tracks) {
  final out = <Map<String, dynamic>>[];
  for (final track in tracks) {
    final stored = echoTrackToStored(track);
    if (stored == null) return null;
    out.add(stored);
  }
  return out;
}

/// The context a mutation was enqueued under (R76 review
/// HIGH-1). Mutations run on a serial queue, so the profile,
/// incognito switch or adult gate can all change between the
/// tap and the write; capturing them at enqueue and refusing
/// when they no longer match means a queued write can never
/// land under a different profile, slip past incognito that
/// was on at tap time, or save an explicit track whose gate
/// has since closed (or was closed at tap time).
class _LibraryContext {
  const _LibraryContext({
    required this.profileId,
    required this.incognito,
    required this.explicitAllowed,
  });

  final ProfileId profileId;
  final bool incognito;
  final bool explicitAllowed;
}

/// Local music library (ronde 76): favorites, playlists,
/// listening history and the persisted queue, per profile.
///
/// Local only and never backed up: [EchoTrack.trackJson] is
/// extension-opaque, so restoring it onto another device or
/// profile would hand a foreign payload to an extension that
/// never issued it there. The box is classified as excluded
/// in the settings-backup guard test for the same reason.
///
/// Gates, fail-closed:
///  * explicit tracks are hidden (not deleted) while the 18+
///    toggle is off or the active profile is Kids, and cannot
///    be newly saved then either;
///  * incognito refuses every content write here — history is
///    never recorded and explicit saves are discarded,
///    matching the saved-links/share-inbox rule. Deletion-only
///    actions (clear history, delete/remove, un-favorite,
///    clear the saved queue) still work under incognito: an
///    explicit delete is the privacy-preserving action;
///  * every read/write is scoped to the active profile's key,
///    a mutation captures its context at enqueue (see
///    [_LibraryContext]), and a deleted profile's bucket is
///    purged by [forgetProfile].
class EchoLibraryStore extends ChangeNotifier {
  EchoLibraryStore({
    ProfileId Function()? currentProfileId,
    bool Function()? nsfwAllowed,
    bool Function()? isKids,
    bool Function()? incognito,
    int Function()? nowMs,
    String Function()? newId,
  }) : _currentProfileId = currentProfileId,
       _nsfwAllowed = nsfwAllowed,
       _isKids = isKids,
       _incognito = incognito,
       _nowMs = nowMs,
       _newId = newId;

  static const String boxName = 'echo_library';
  static const String payloadKey = '__echo_library__';
  static const int payloadVersion = 1;

  final ProfileId Function()? _currentProfileId;
  final bool Function()? _nsfwAllowed;
  final bool Function()? _isKids;
  final bool Function()? _incognito;
  final int Function()? _nowMs;
  final String Function()? _newId;

  /// Every mutation is a read-modify-write of one payload;
  /// serializing them keeps rapid track changes (history +
  /// queue persistence firing together) from overwriting
  /// each other's updates.
  final SerialQueue _serial = SerialQueue();

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;
  int get _now => _nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
  bool get incognitoOn => _incognito?.call() ?? false;

  /// Whether an explicit track may be shown/saved right now.
  bool get explicitAllowed =>
      (_nsfwAllowed?.call() ?? false) && !(_isKids?.call() ?? false);

  bool isVisible(EchoTrack track) => !track.isExplicit || explicitAllowed;

  bool _visibleUnder(EchoTrack track, bool allowed) =>
      !track.isExplicit || allowed;

  _LibraryContext _capture() => _LibraryContext(
    profileId: _profileId,
    incognito: incognitoOn,
    explicitAllowed: explicitAllowed,
  );

  bool _stillCurrent(_LibraryContext ctx) =>
      ctx.profileId == _profileId &&
      ctx.incognito == incognitoOn &&
      ctx.explicitAllowed == explicitAllowed;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  String _scopedKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, payloadKey);

  Map<String, dynamic> _read([ProfileId? profileId]) {
    final raw = _box.get(_scopedKey(profileId));
    if (raw is! Map || raw['v'] != payloadVersion) return const {};
    return {for (final e in raw.entries) if (e.key is String) e.key as String: e.value};
  }

  int? _payloadBytes(Object? payload) {
    try {
      return utf8.encode(jsonEncode(payload)).length;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _write(
    Map<String, dynamic> payload,
    _LibraryContext ctx, {
    bool allowIncognito = false,
  }) async {
    // A profile switch, incognito flip or gate change since
    // enqueue must not land this payload under the new context.
    if (!_stillCurrent(ctx)) return false;
    if (ctx.incognito && !allowIncognito) return false;
    final stored = {'v': payloadVersion, ...payload};
    final bytes = _payloadBytes(stored);
    if (bytes == null) return false;
    if (bytes > echoMaxLibraryPayloadBytes) {
      // Refuse growth past the aggregate cap, but always allow
      // a shrinking write so deletions can recover a bucket
      // that is already oversized.
      final existing = _payloadBytes(_box.get(_scopedKey(ctx.profileId)));
      if (existing == null || bytes >= existing) return false;
    }
    await _box.put(_scopedKey(ctx.profileId), stored);
    _invalidateFavoritesCache();
    notifyListeners();
    return true;
  }

  Map<String, dynamic> _payloadWith(
    Map<String, dynamic> current, {
    List<Map<String, dynamic>>? favorites,
    List<Map<String, dynamic>>? playlists,
    List<Map<String, dynamic>>? history,
    Map<String, dynamic>? queue,
    bool clearQueue = false,
  }) => {
    'favorites': favorites ?? current['favorites'] ?? const [],
    'playlists': playlists ?? current['playlists'] ?? const [],
    'history': history ?? current['history'] ?? const [],
    if (!clearQueue && (queue ?? current['queue']) != null)
      'queue': queue ?? current['queue'],
  };

  // ---- favorites ----

  // Parsed-favorites memo (R76 review MEDIUM-7): a track row
  // asking isFavorite must not re-parse up to 500 stored
  // tracks per row. Keyed on the stored list object itself,
  // which Hive replaces wholesale on every put.
  Object? _favoritesCacheRaw;
  ProfileId? _favoritesCacheProfile;
  List<EchoTrack>? _favoritesCache;

  void _invalidateFavoritesCache() {
    _favoritesCacheRaw = null;
    _favoritesCacheProfile = null;
    _favoritesCache = null;
  }

  List<EchoTrack> _storedFavorites(
    ProfileId profileId,
    Map<String, dynamic> current,
  ) {
    final raw = current['favorites'];
    final cached = _favoritesCache;
    if (cached != null &&
        _favoritesCacheProfile == profileId &&
        identical(_favoritesCacheRaw, raw)) {
      return cached;
    }
    final parsed = _tracksFromStored(raw, echoMaxFavorites);
    _favoritesCacheRaw = raw;
    _favoritesCacheProfile = profileId;
    _favoritesCache = parsed;
    return parsed;
  }

  List<EchoTrack> get favorites => [
    for (final track in _storedFavorites(_profileId, _read()))
      if (isVisible(track)) track,
  ];

  /// Identities of every stored favorite, computed once so a
  /// screen rendering many rows does one parse, not one per
  /// row (R76 review MEDIUM-7).
  Set<String> get favoriteIdentities => {
    for (final track in _storedFavorites(_profileId, _read()))
      echoTrackIdentity(track),
  };

  bool isFavorite(EchoTrack track) =>
      favoriteIdentities.contains(echoTrackIdentity(track));

  /// Toggles [track] in favorites. Returns the new state, or
  /// null when the write was refused (incognito add, explicit
  /// while gated, unpersistable payload, cap reached, context
  /// changed since enqueue). Removing an existing favorite is
  /// a deletion and works under incognito.
  Future<bool?> toggleFavorite(EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _toggleFavorite(track, ctx));
  }

  Future<bool?> _toggleFavorite(EchoTrack track, _LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return null;
    final current = _read(ctx.profileId);
    final stored = _storedFavorites(ctx.profileId, current);
    final identity = echoTrackIdentity(track);
    final exists = stored.any((t) => echoTrackIdentity(t) == identity);
    final List<EchoTrack> next;
    if (exists) {
      next = [for (final t in stored) if (echoTrackIdentity(t) != identity) t];
    } else {
      if (ctx.incognito ||
          !_visibleUnder(track, ctx.explicitAllowed) ||
          stored.length >= echoMaxFavorites) {
        return null;
      }
      next = [track, ...stored];
    }
    final encoded = _tracksToStored(next);
    if (encoded == null) return null;
    final ok = await _write(
      _payloadWith(current, favorites: encoded),
      ctx,
      allowIncognito: exists,
    );
    return ok ? !exists : null;
  }

  // ---- playlists ----

  /// Playlists with every stored track, gated or not, in
  /// stored order. Mutations operate on this raw view so a
  /// hidden explicit track keeps its exact position, counts
  /// toward the cap, and can still be removed while gated
  /// (R76 review LOW: hidden remove/cap/order).
  List<EchoPlaylist> _playlistsRaw(
    ProfileId profileId,
    Map<String, dynamic> current,
  ) {
    final raw = current['playlists'];
    if (raw is! List) return const [];
    final out = <EchoPlaylist>[];
    final seen = <String>{};
    var scanned = 0;
    for (final entry in raw) {
      if (out.length >= echoMaxPlaylists ||
          ++scanned > echoMaxPlaylists * 8 + 64) {
        break;
      }
      if (entry is! Map) continue;
      final id = _cap(entry['id'], 128);
      final name = _cap(entry['name'], echoMaxPlaylistName);
      if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
      out.add(
        EchoPlaylist(
          id: id,
          name: name,
          tracks: _tracksFromStored(entry['tracks'], echoMaxPlaylistTracks),
          createdAtMs: entry['createdAtMs'] is num
              ? (entry['createdAtMs'] as num).toInt()
              : 0,
          updatedAtMs: entry['updatedAtMs'] is num
              ? (entry['updatedAtMs'] as num).toInt()
              : 0,
        ),
      );
    }
    out.sort((a, b) {
      final byUpdated = b.updatedAtMs.compareTo(a.updatedAtMs);
      return byUpdated != 0 ? byUpdated : a.name.compareTo(b.name);
    });
    return out;
  }

  List<EchoPlaylist> get playlists => [
    for (final playlist in _playlistsRaw(_profileId, _read()))
      playlist.copyWith(
        tracks: [
          for (final track in playlist.tracks)
            if (isVisible(track)) track,
        ],
      ),
  ];

  /// Encodes raw playlists, or null when any track cannot be
  /// persisted — a mutation must refuse rather than silently
  /// dropping a playlist's tracks.
  List<Map<String, dynamic>>? _playlistsToStored(
    List<EchoPlaylist> playlists,
  ) {
    final out = <Map<String, dynamic>>[];
    for (final playlist in playlists) {
      final tracks = _tracksToStored(playlist.tracks);
      if (tracks == null) return null;
      out.add({
        'id': playlist.id,
        'name': playlist.name,
        'createdAtMs': playlist.createdAtMs,
        'updatedAtMs': playlist.updatedAtMs,
        'tracks': tracks,
      });
    }
    return out;
  }

  String _generateId() {
    final custom = _newId?.call();
    if (custom != null && custom.isNotEmpty) return custom;
    final random = Random.secure();
    return 'pl-${_now.toRadixString(36)}-'
        '${random.nextInt(1 << 32).toRadixString(36)}';
  }

  /// Creates a playlist, optionally seeded with [tracks].
  /// Null when refused (incognito, blank/duplicate name, cap,
  /// unpersistable or gated seed track, context changed).
  Future<EchoPlaylist?> createPlaylist(
    String name, {
    List<EchoTrack> tracks = const [],
  }) {
    final ctx = _capture();
    final seedCopy = List<EchoTrack>.of(tracks);
    return _serial.run(() => _createPlaylist(name, seedCopy, ctx));
  }

  Future<EchoPlaylist?> _createPlaylist(
    String name,
    List<EchoTrack> tracks,
    _LibraryContext ctx,
  ) async {
    if (ctx.incognito || !_stillCurrent(ctx)) return null;
    final trimmed = _cap(name, echoMaxPlaylistName);
    if (trimmed.isEmpty) return null;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.length >= echoMaxPlaylists) return null;
    if (existing.any((p) => p.name.toLowerCase() == trimmed.toLowerCase())) {
      return null;
    }
    final seed = <EchoTrack>[];
    final seen = <String>{};
    for (final track in tracks) {
      if (!_visibleUnder(track, ctx.explicitAllowed)) return null;
      if (seen.add(echoTrackIdentity(track))) seed.add(track);
    }
    if (seed.length > echoMaxPlaylistTracks ||
        _tracksToStored(seed) == null) {
      return null;
    }
    final now = _now;
    final playlist = EchoPlaylist(
      id: _generateId(),
      name: trimmed,
      tracks: seed,
      createdAtMs: now,
      updatedAtMs: now,
    );
    final encoded = _playlistsToStored([playlist, ...existing]);
    if (encoded == null) return null;
    final ok = await _write(
      _payloadWith(current, playlists: encoded),
      ctx,
    );
    return ok ? playlist : null;
  }

  Future<bool> renamePlaylist(String id, String name) {
    final ctx = _capture();
    return _serial.run(() => _renamePlaylist(id, name, ctx));
  }

  Future<bool> _renamePlaylist(
    String id,
    String name,
    _LibraryContext ctx,
  ) async {
    if (ctx.incognito || !_stillCurrent(ctx)) return false;
    final trimmed = _cap(name, echoMaxPlaylistName);
    if (trimmed.isEmpty) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != id)) return false;
    if (existing.any(
      (p) => p.id != id && p.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      return false;
    }
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == id ? p.copyWith(name: trimmed, updatedAtMs: _now) : p,
    ]);
    if (encoded == null) return false;
    return _write(_payloadWith(current, playlists: encoded), ctx);
  }

  /// Deleting a playlist is a deletion-only action and works
  /// under incognito.
  Future<bool> deletePlaylist(String id) {
    final ctx = _capture();
    return _serial.run(() => _deletePlaylist(id, ctx));
  }

  Future<bool> _deletePlaylist(String id, _LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != id)) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        if (p.id != id) p,
    ]);
    if (encoded == null) return false;
    return _write(
      _payloadWith(current, playlists: encoded),
      ctx,
      allowIncognito: true,
    );
  }

  /// Adds [track] to a playlist (appended; a duplicate —
  /// including a currently hidden gated one — is a no-op
  /// success). The cap counts hidden tracks too. False when
  /// refused.
  Future<bool> addToPlaylist(String playlistId, EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _addToPlaylist(playlistId, track, ctx));
  }

  Future<bool> _addToPlaylist(
    String playlistId,
    EchoTrack track,
    _LibraryContext ctx,
  ) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    final target = existing.where((p) => p.id == playlistId).firstOrNull;
    if (target == null) return false;
    // Already there (visible or hidden gated): a no-op
    // success that writes nothing, so gate/incognito do not
    // turn it into a spurious failure.
    if (target.tracks.any(
      (t) => echoTrackIdentity(t) == echoTrackIdentity(track),
    )) {
      return true;
    }
    if (ctx.incognito || !_visibleUnder(track, ctx.explicitAllowed)) {
      return false;
    }
    if (echoTrackToStored(track) == null) return false;
    if (target.tracks.length >= echoMaxPlaylistTracks) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == playlistId
            ? p.copyWith(tracks: [...p.tracks, track], updatedAtMs: _now)
            : p,
    ]);
    if (encoded == null) return false;
    return _write(_payloadWith(current, playlists: encoded), ctx);
  }

  /// Removing a track — including a hidden gated one — is a
  /// deletion-only action and works under incognito.
  Future<bool> removeFromPlaylist(String playlistId, EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _removeFromPlaylist(playlistId, track, ctx));
  }

  Future<bool> _removeFromPlaylist(
    String playlistId,
    EchoTrack track,
    _LibraryContext ctx,
  ) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != playlistId)) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == playlistId
            ? p.copyWith(
                tracks: [
                  for (final t in p.tracks)
                    if (echoTrackIdentity(t) != echoTrackIdentity(track)) t,
                ],
                updatedAtMs: _now,
              )
            : p,
    ]);
    if (encoded == null) return false;
    return _write(
      _payloadWith(current, playlists: encoded),
      ctx,
      allowIncognito: true,
    );
  }

  // ---- history ----

  List<EchoHistoryEntry> get history {
    final raw = _read()['history'];
    if (raw is! List) return const [];
    final out = <EchoHistoryEntry>[];
    final seen = <String>{};
    var scanned = 0;
    for (final entry in raw) {
      if (out.length >= echoMaxHistory ||
          ++scanned > echoMaxHistory * 8 + 64) {
        break;
      }
      if (entry is! Map) continue;
      final track = echoTrackFromStored(entry['track']);
      if (track == null || !seen.add(echoTrackIdentity(track))) continue;
      if (!isVisible(track)) continue;
      out.add(
        EchoHistoryEntry(
          track: track,
          playedAtMs: entry['playedAtMs'] is num
              ? (entry['playedAtMs'] as num).toInt()
              : 0,
          playCount: entry['playCount'] is num
              ? (entry['playCount'] as num).toInt().clamp(1, 1000000)
              : 1,
        ),
      );
    }
    out.sort((a, b) => b.playedAtMs.compareTo(a.playedAtMs));
    return out;
  }

  /// Records a track that actually started playing. Incognito
  /// records nothing; a gated explicit track records nothing.
  /// [expectedProfileId] is the profile playback started
  /// under: if it is no longer active at enqueue, the record
  /// is refused instead of landing in the new profile.
  Future<bool> recordHistory(
    EchoTrack track, {
    ProfileId? expectedProfileId,
  }) {
    final ctx = _capture();
    if (expectedProfileId != null && expectedProfileId != ctx.profileId) {
      return Future<bool>.value(false);
    }
    return _serial.run(() => _recordHistory(track, ctx));
  }

  Future<bool> _recordHistory(EchoTrack track, _LibraryContext ctx) async {
    if (ctx.incognito ||
        !_stillCurrent(ctx) ||
        !_visibleUnder(track, ctx.explicitAllowed)) {
      return false;
    }
    final storedTrack = echoTrackToStored(track);
    if (storedTrack == null) return false;
    final current = _read(ctx.profileId);
    final identity = echoTrackIdentity(track);
    var playCount = 1;
    final kept = <Map<String, dynamic>>[];
    final raw = current['history'];
    if (raw is List) {
      var scanned = 0;
      for (final entry in raw) {
        if (++scanned > echoMaxHistory * 8 + 64) break;
        if (entry is! Map) continue;
        final existing = echoTrackFromStored(entry['track']);
        if (existing == null) continue;
        if (echoTrackIdentity(existing) == identity) {
          playCount = min(
            (entry['playCount'] is num
                    ? (entry['playCount'] as num).toInt()
                    : 1) +
                1,
            1000000,
          );
          continue;
        }
        if (kept.length >= echoMaxHistory - 1) continue;
        // Preserve gated rows the visible read hides.
        final encoded = echoTrackToStored(existing);
        if (encoded == null) continue;
        kept.add({
          'track': encoded,
          'playedAtMs': entry['playedAtMs'] is num
              ? (entry['playedAtMs'] as num).toInt()
              : 0,
          'playCount': entry['playCount'] is num
              ? (entry['playCount'] as num).toInt().clamp(1, 1000000)
              : 1,
        });
      }
    }
    final next = [
      {'track': storedTrack, 'playedAtMs': _now, 'playCount': playCount},
      ...kept,
    ];
    return _write(_payloadWith(current, history: next), ctx);
  }

  /// Clearing history is a deletion-only action and works
  /// under incognito.
  Future<bool> clearHistory() {
    final ctx = _capture();
    return _serial.run(() => _clearHistory(ctx));
  }

  Future<bool> _clearHistory(_LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return false;
    return _write(
      _payloadWith(_read(ctx.profileId), history: const []),
      ctx,
      allowIncognito: true,
    );
  }

  // ---- persisted queue ----

  EchoQueueSnapshot? get savedQueue {
    final raw = _read()['queue'];
    if (raw is! Map) return null;
    // Duplicates are legitimate in a queue: no dedupe, or the
    // saved index points at the wrong entry (MEDIUM-1).
    final stored = _tracksFromStored(
      raw['tracks'],
      echoMaxQueueTracks,
      dedupe: false,
    );
    final rawIndex = raw['index'] is num
        ? (raw['index'] as num).toInt().clamp(0, max(0, stored.length - 1))
        : 0;
    final tracks = <EchoTrack>[];
    int? index;
    int? firstVisibleAfter;
    var lastVisibleBefore = 0;
    for (var i = 0; i < stored.length; i++) {
      if (!isVisible(stored[i])) continue;
      if (i < rawIndex) lastVisibleBefore = tracks.length;
      if (i == rawIndex) index = tracks.length;
      if (i > rawIndex) firstVisibleAfter ??= tracks.length;
      tracks.add(stored[i]);
    }
    if (tracks.isEmpty) return null;
    return EchoQueueSnapshot(
      tracks: tracks,
      // Land on the saved track; when the gate hides it, the
      // first visible one after it, else the last before it.
      index: index ?? firstVisibleAfter ?? lastVisibleBefore,
      shuffle: raw['shuffle'] == true,
      repeat: switch (raw['repeat']) {
        'all' => EchoRepeatMode.all,
        'one' => EchoRepeatMode.one,
        _ => EchoRepeatMode.off,
      },
    );
  }

  /// Persists the live queue. An empty queue clears the
  /// snapshot (a deletion, allowed under incognito). A queue
  /// containing explicit tracks is refused while the gate is
  /// closed, so a new explicit track can never be introduced
  /// into storage then — and the previously saved queue,
  /// explicit tracks included, survives untouched instead of
  /// being silently stripped. [expectedProfileId] is the
  /// profile the queue belongs to.
  Future<bool> saveQueue(
    List<EchoTrack> tracks,
    int index, {
    required bool shuffle,
    required EchoRepeatMode repeat,
    ProfileId? expectedProfileId,
  }) {
    final ctx = _capture();
    if (expectedProfileId != null && expectedProfileId != ctx.profileId) {
      return Future<bool>.value(false);
    }
    final copy = List<EchoTrack>.of(tracks);
    return _serial.run(
      () => _saveQueue(copy, index, shuffle: shuffle, repeat: repeat, ctx: ctx),
    );
  }

  Future<bool> _saveQueue(
    List<EchoTrack> tracks,
    int index, {
    required bool shuffle,
    required EchoRepeatMode repeat,
    required _LibraryContext ctx,
  }) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    if (tracks.isEmpty) {
      return _write(
        _payloadWith(current, clearQueue: true),
        ctx,
        allowIncognito: true,
      );
    }
    if (ctx.incognito) return false;
    if (!ctx.explicitAllowed && tracks.any((t) => t.isExplicit)) {
      return false;
    }
    // Cap by windowing around the current index, so the saved
    // index always points at the track that was current.
    final clampedIndex = index.clamp(0, tracks.length - 1);
    var start = 0;
    if (tracks.length > echoMaxQueueTracks) {
      start = (clampedIndex - echoMaxQueueTracks ~/ 2).clamp(
        0,
        tracks.length - echoMaxQueueTracks,
      );
    }
    final capped = tracks.sublist(
      start,
      min(tracks.length, start + echoMaxQueueTracks),
    );
    final encoded = _tracksToStored(capped);
    if (encoded == null) return false;
    return _write(
      _payloadWith(
        current,
        queue: {
          'tracks': encoded,
          'index': clampedIndex - start,
          'shuffle': shuffle,
          'repeat': repeat.name,
        },
      ),
      ctx,
    );
  }

  /// A deleted profile's library must not resurrect under a
  /// later profile reusing the id. The default bucket is the
  /// legacy home and is never purged here.
  Future<void> forgetProfile(ProfileId profileId) =>
      _serial.run(() => _forgetProfile(profileId));

  Future<void> _forgetProfile(ProfileId profileId) async {
    if (profileId == kDefaultProfileId) return;
    await _box.delete(_scopedKey(profileId));
    _invalidateFavoritesCache();
    notifyListeners();
  }
}
