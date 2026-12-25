import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_track.dart';

/// Metadata-only reference to an Echo track (EA2 dashboard).
///
/// The extension's opaque `trackJson` payload is never persisted
/// (see echo_track.dart: payloads live in memory only), and stream
/// URLs are never stored either. A saved entry therefore carries
/// only what the dashboard can show — title, artists, album, cover
/// — plus the owning extension key and track id. Playing a saved
/// entry re-resolves it through the extension (session cache first,
/// then a fresh search matched on extension key + id), so a stale
/// or removed source fails honestly instead of replaying a dead
/// payload.
class MusicTrackRef {
  const MusicTrackRef({
    required this.extensionKey,
    required this.id,
    required this.title,
    this.artists = const [],
    this.album,
    this.durationMs,
    this.coverUrl,
    this.isExplicit = false,
    this.explicitUnknown = false,
    this.savedAtMs = 0,
  });

  factory MusicTrackRef.fromTrack(EchoTrack track, {int savedAtMs = 0}) =>
      MusicTrackRef(
        extensionKey: track.extensionKey,
        id: track.id,
        title: track.title,
        artists: track.artists,
        album: track.album,
        durationMs: track.durationMs,
        coverUrl: track.coverUrl,
        isExplicit: track.isExplicit,
        explicitUnknown: track.explicitUnknown,
        savedAtMs: savedAtMs,
      );

  final String extensionKey;
  final String id;
  final String title;
  final List<String> artists;
  final String? album;
  final int? durationMs;
  final String? coverUrl;
  final bool isExplicit;
  final bool explicitUnknown;

  /// When this entry was saved/played (epoch ms); 0 = unknown.
  final int savedAtMs;

  String get key => '$extensionKey:$id';
  String get artistLine => artists.join(', ');

  // No age gate on the saved library (owner deleted the age
  // gate 20 Dec): explicit flags above are metadata only and
  // never hide an entry the user saved. The old allowedUnder
  // hid explicit / adult-signalled favourites and history
  // while playlist entries stayed visible.

  Map<String, dynamic> toJson() => {
    'extensionKey': extensionKey,
    'id': id,
    'title': title,
    'artists': artists,
    if (album != null) 'album': album,
    if (durationMs != null) 'durationMs': durationMs,
    if (coverUrl != null) 'coverUrl': coverUrl,
    'isExplicit': isExplicit,
    'explicitUnknown': explicitUnknown,
    'savedAtMs': savedAtMs,
  };

  static MusicTrackRef? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final extensionKey = raw['extensionKey'];
    final id = raw['id'];
    final title = raw['title'];
    if (extensionKey is! String || extensionKey.isEmpty) return null;
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.isEmpty) return null;
    final rawArtists = raw['artists'];
    return MusicTrackRef(
      extensionKey: extensionKey,
      id: id,
      title: title,
      artists: [
        if (rawArtists is List)
          for (final a in rawArtists.take(8))
            if (a is String && a.isNotEmpty) a,
      ],
      album: raw['album'] is String ? raw['album'] as String : null,
      durationMs: raw['durationMs'] is num &&
              (raw['durationMs'] as num).isFinite
          ? (raw['durationMs'] as num).toInt()
          : null,
      coverUrl: raw['coverUrl'] is String ? raw['coverUrl'] as String : null,
      isExplicit: raw['isExplicit'] == true,
      explicitUnknown: raw['explicitUnknown'] == true,
      savedAtMs: raw['savedAtMs'] is num &&
              (raw['savedAtMs'] as num).isFinite
          ? (raw['savedAtMs'] as num).toInt()
          : 0,
    );
  }
}

/// One user playlist on the music dashboard: a name plus ordered
/// metadata-only track refs.
class MusicPlaylist {
  const MusicPlaylist({
    required this.id,
    required this.name,
    this.tracks = const [],
  });

  final String id;
  final String name;
  final List<MusicTrackRef> tracks;

  MusicPlaylist copyWith({String? name, List<MusicTrackRef>? tracks}) =>
      MusicPlaylist(
        id: id,
        name: name ?? this.name,
        tracks: tracks ?? this.tracks,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tracks': [for (final t in tracks) t.toJson()],
  };

  static MusicPlaylist? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty) return null;
    final rawTracks = raw['tracks'];
    return MusicPlaylist(
      id: id,
      name: name,
      tracks: [
        if (rawTracks is List)
          for (final t in rawTracks.take(MusicLibraryStore.maxPlaylistTracks))
            ?MusicTrackRef.fromJson(t),
      ],
    );
  }
}

/// Local music library for the EA2 dashboard: favourites, listening
/// history (the "continue listening" rail reads its head), user
/// playlists and the offline-downloads list.
///
/// Everything is per profile (keyed by [profileId], read live so a
/// profile switch never surfaces another profile's library) and
/// metadata-only — see [MusicTrackRef]. Real offline audio files
/// live in EchoAudioDownloadStore (LibriVox chapters); the legacy
/// [downloads] ref list below is no longer written by the
/// dashboard.
class MusicLibraryStore extends ChangeNotifier {
  MusicLibraryStore({required String Function() profileId})
    : _profileId = profileId;

  static const String boxName = 'music_library';
  static const int maxHistory = 100;
  static const int maxFavorites = 500;
  static const int maxPlaylists = 100;
  static const int maxPlaylistTracks = 500;

  final String Function() _profileId;

  /// Full tracks seen this session, keyed by [MusicTrackRef.key],
  /// so a favourite/history tap replays instantly while the
  /// payload is still in memory. Never persisted.
  final Map<String, EchoTrack> _sessionTracks = {};

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  // Siklus201: box music_library bisa sudah terbuka jalur
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain, atau
  // tipe asing (Box<int>/Box<bool>) - Hive.box polos throw
  // HiveError dan bocor lewat favorites/history/playlists.
  // Baca/tulis lewat tipe benar-benar; tipe asing fail-closed
  // (default kosong, tulis ditolak zero-write box asing utuh
  // tanpa reopen/quarantine, tanpa notify), tertutup dibuka
  // lagi seperti semula lewat init/openBoxSafely pada jalur
  // tulis. Gate profil/incognito di atas lapisan ini utuh.
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final get in <Object? Function(String)>[
      (k) => Hive.box<dynamic>(boxName).get(k),
      (k) => Hive.box<Object?>(boxName).get(k),
      (k) => Hive.box<Object>(boxName).get(k),
      (k) => Hive.box<String>(boxName).get(k),
    ]) {
      try {
        return get(key);
      } catch (_) {}
    }
    return null;
  }

  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final put in <Future<void> Function(String, Object)>[
      (k, v) => Hive.box<dynamic>(boxName).put(k, v),
      (k, v) => Hive.box<Object?>(boxName).put(k, v),
      (k, v) => Hive.box<Object>(boxName).put(k, v),
      (k, v) => Hive.box<String>(boxName).put(k, v as String),
    ]) {
      try {
        await put(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }


  Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final delete in <Future<void> Function(String)>[
      (k) => Hive.box<dynamic>(boxName).delete(k),
      (k) => Hive.box<Object?>(boxName).delete(k),
      (k) => Hive.box<Object>(boxName).delete(k),
      (k) => Hive.box<String>(boxName).delete(k),
    ]) {
      try {
        await delete(key);
        return true;
      } catch (_) {}
    }
    return false;
  }

  String _key(String kind) => '$kind:${_profileId()}';

  /// Profile-deletion purge (AY15): the deleted profile's
  /// favourites/history/playlists/downloads buckets die with it,
  /// so a reused profile id never resurrects its music library.
  /// Exact kind keys only — other profiles (including ids that
  /// merely share a prefix) and unknown keys are untouched.
  Future<void> forgetProfile(String profileId) async {
    if (profileId.isEmpty) return;
    var removed = false;
    for (final kind in const [
      'favorites',
      'history',
      'playlists',
      'downloads',
    ]) {
      final key = '$kind:$profileId';
      if (_getOrNull(key) != null && await _deleteOrFalse(key)) {
        removed = true;
      }
    }
    if (removed) notifyListeners();
  }

  List<MusicTrackRef> _readRefs(String kind) {
    final raw = _getOrNull(_key(kind));
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          ?MusicTrackRef.fromJson(entry),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeRefs(String kind, List<MusicTrackRef> refs) async {
    final written = await _putOrFalse(
      _key(kind),
      jsonEncode([for (final r in refs) r.toJson()]),
    );
    if (written) notifyListeners();
  }

  List<MusicTrackRef> get favorites => _readRefs('favorites');
  List<MusicTrackRef> get history => _readRefs('history');

  /// Legacy offline-download refs. Superseded by
  /// EchoAudioDownloadStore, which stores the actual MP3 files;
  /// nothing writes this list any more.
  List<MusicTrackRef> get downloads => _readRefs('downloads');

  bool isFavorite(EchoTrack track) =>
      favorites.any((r) => r.key == '${track.extensionKey}:${track.id}');

  bool isFavoriteRef(MusicTrackRef ref) =>
      favorites.any((r) => r.key == ref.key);

  /// Remembers the full in-memory track for instant replay.
  void rememberSessionTrack(EchoTrack track) {
    _sessionTracks['${track.extensionKey}:${track.id}'] = track;
    if (_sessionTracks.length > 200) {
      _sessionTracks.remove(_sessionTracks.keys.first);
    }
  }

  EchoTrack? sessionTrack(MusicTrackRef ref) => _sessionTracks[ref.key];

  Future<void> toggleFavorite(EchoTrack track) async {
    rememberSessionTrack(track);
    final ref = MusicTrackRef.fromTrack(
      track,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final current = favorites;
    if (current.any((r) => r.key == ref.key)) {
      await _writeRefs('favorites', [
        for (final r in current)
          if (r.key != ref.key) r,
      ]);
    } else {
      await _writeRefs('favorites', [ref, ...current].take(maxFavorites).toList());
    }
  }

  Future<void> removeFavorite(MusicTrackRef ref) => _writeRefs('favorites', [
    for (final r in favorites)
      if (r.key != ref.key) r,
  ]);

  /// Records a play at the head of history. Incognito plays are
  /// never recorded — the caller passes the live flag and this
  /// fails closed on it.
  Future<void> recordHistory(
    EchoTrack track, {
    required bool incognito,
  }) async {
    rememberSessionTrack(track);
    if (incognito) return;
    final ref = MusicTrackRef.fromTrack(
      track,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _writeRefs('history', [
      ref,
      for (final r in history)
        if (r.key != ref.key) r,
    ].take(maxHistory).toList());
  }

  Future<void> clearHistory() => _writeRefs('history', const []);

  List<MusicPlaylist> get playlists {
    final raw = _getOrNull(_key('playlists'));
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          ?MusicPlaylist.fromJson(entry),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<bool> _writePlaylists(List<MusicPlaylist> playlists) async {
    final written = await _putOrFalse(
      _key('playlists'),
      jsonEncode([for (final p in playlists) p.toJson()]),
    );
    if (written) notifyListeners();
    return written;
  }

  Future<MusicPlaylist?> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final current = playlists;
    if (current.length >= maxPlaylists) return null;
    final playlist = MusicPlaylist(
      id: 'pl-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
    );
    final written = await _writePlaylists([...current, playlist]);
    return written ? playlist : null;
  }

  Future<void> deletePlaylist(String playlistId) => _writePlaylists([
    for (final p in playlists)
      if (p.id != playlistId) p,
  ]);

  Future<void> addToPlaylist(String playlistId, EchoTrack track) async {
    rememberSessionTrack(track);
    final ref = MusicTrackRef.fromTrack(
      track,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _writePlaylists([
      for (final p in playlists)
        if (p.id == playlistId)
          p.copyWith(
            tracks: [
              for (final r in p.tracks)
                if (r.key != ref.key) r,
              ref,
            ].take(maxPlaylistTracks).toList(),
          )
        else
          p,
    ]);
  }

  Future<void> removeFromPlaylist(
    String playlistId,
    MusicTrackRef ref,
  ) => _writePlaylists([
    for (final p in playlists)
      if (p.id == playlistId)
        p.copyWith(
          tracks: [
            for (final r in p.tracks)
              if (r.key != ref.key) r,
          ],
        )
      else
        p,
  ]);
}
