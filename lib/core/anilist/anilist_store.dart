import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../tracker/tracker.dart' show MediaKind, mediaKindFromName;
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

/// Narrow secure-storage boundary so the AniList token migration can be
/// tested without invoking the platform keychain or Android keystore
/// (same seam shape as the manga-translation credential store).
abstract interface class AniListSecureStorage {
  Future<String?> read({required String key});

  Future<void> write({required String key, required String value});

  Future<void> delete({required String key});
}

class _FlutterAniListSecureStorage implements AniListSecureStorage {
  _FlutterAniListSecureStorage()
    : _storage = const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

/// Local persistence for the AniList integration: the implicit-grant access
/// token + the signed-in viewer, the auto-sync preference, the MAL→AniList id
/// cache (so the scrobbler resolves a media id once), and the offline scrobble
/// queue (flushed on reconnect). Viewer/prefs/cache/queue live in a single
/// untyped Hive box; the access token itself lives in platform secure
/// storage (AY3), loaded into a shared in-memory cache by [init] so the
/// synchronous [token] getter every caller uses keeps working unchanged.
class AniListStore {
  AniListStore({Clock? clock, AniListSecureStorage? secureStorage})
    : _clock = clock ?? const SystemClock(),
      _secure = secureStorage ?? _FlutterAniListSecureStorage();

  final Clock _clock;
  final AniListSecureStorage _secure;

  static const String boxName = 'anilist';
  static const String _tokenKey = 'anilist_access_token';
  static const String _legacyTokenKey = 'accessToken';

  /// Shared across instances: the service, settings and relay each build
  /// their own store but must see one session.
  static String? _cachedToken;
  static bool _cacheLoaded = false;

  /// Bumped by every session write (save/import/clear). A slow
  /// [init] read that started before the write must not apply
  /// its stale result over the newer session (review silang 40
  /// probe 1: init/save race reverted or resurrected tokens).
  static int _generation = 0;

  /// Serializes secure-storage writes so concurrent session
  /// writes land in call order - the last call wins on disk,
  /// matching the cache it set synchronously.
  static Future<void> _writeChain = Future<void>.value();

  static Future<void> _enqueueWrite(Future<void> Function() op) {
    final run = _writeChain.then((_) => op());
    _writeChain = run.catchError((_) {});
    return run;
  }

  /// Open the box and load/migrate the token. A legacy plain-Hive token is
  /// copied to secure storage first and removed from Hive only after that
  /// write succeeds; if secure storage is unavailable the Hive copy stays
  /// and the session keeps working (no forced logout), retrying next
  /// launch. A secure-storage token always wins over a stale Hive copy.
  static Future<void> init({AniListSecureStorage? secureStorage}) async {
    final generation = _generation;
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    final box = Hive.box(boxName);
    final legacy = box.get(_legacyTokenKey) as String?;
    final secure = secureStorage ?? _FlutterAniListSecureStorage();
    try {
      final stored = await secure.read(key: _tokenKey);
      // A save/import/clear landed while the read was in
      // flight: that newer session owns the cache and the
      // secure value - applying this stale read would revert
      // or resurrect it.
      if (generation != _generation) return;
      if (stored != null && stored.isNotEmpty) {
        _cachedToken = stored;
        if (legacy != null) await box.delete(_legacyTokenKey);
      } else if (legacy != null && legacy.isNotEmpty) {
        // Migration write joins the write chain and re-checks
        // the generation inside it, so a session saved while
        // the write queues is never overwritten by the stale
        // legacy token.
        var migrated = false;
        await _enqueueWrite(() async {
          if (generation != _generation) return;
          await secure.write(key: _tokenKey, value: legacy);
          migrated = true;
        });
        if (!migrated) return;
        // Siklus43 (review silang 42 jarum 4): a save that
        // landed while the migration write was in flight
        // owns the cache - applying the legacy token here
        // reverted the session in memory even though the
        // queued save still won on disk.
        if (generation != _generation) return;
        _cachedToken = legacy;
        await box.delete(_legacyTokenKey);
      } else {
        _cachedToken = null;
        if (legacy != null) await box.delete(_legacyTokenKey);
      }
    } catch (_) {
      if (generation != _generation) return;
      // Keystore unavailable: keep the legacy session for this
      // launch. With no legacy copy (already migrated, or a
      // restored device) the token is simply absent this
      // launch - fail-soft, viewer hidden by the getters
      // below, nothing destroyed, retry next launch.
      _cachedToken = (legacy != null && legacy.isNotEmpty) ? legacy : null;
    }
    _cacheLoaded = true;
  }

  Box get _box => Hive.box(boxName);

  // ── Session ────────────────────────────────────────────────────────────────
  String? get token => _cacheLoaded
      ? _cachedToken
      : _box.get(_legacyTokenKey) as String?;

  /// Persist [value] as the session token: secure storage first, Hive
  /// legacy key removed. If the keystore write fails the token falls back
  /// to the Hive key so the session survives a restart instead of logging
  /// the user out; [init] retries the migration next launch.
  Future<void> _persistToken(String? value) {
    // Cache + generation move synchronously, before any await,
    // so a slow init read or an earlier queued write can never
    // present itself as newer than this session.
    _generation++;
    final token = (value != null && value.isNotEmpty) ? value : null;
    _cachedToken = token;
    _cacheLoaded = true;
    return _enqueueWrite(() async {
      try {
        if (token == null) {
          await _secure.delete(key: _tokenKey);
        } else {
          await _secure.write(key: _tokenKey, value: token);
        }
        await _box.delete(_legacyTokenKey);
      } catch (_) {
        if (token == null) {
          await _box.delete(_legacyTokenKey);
        } else {
          await _box.put(_legacyTokenKey, token);
        }
      }
    });
  }
  int get expiresAt => (_box.get('expiresAt') as int?) ?? 0;

  bool get hasValidToken {
    final t = token;
    if (t == null || t.isEmpty) return false;
    final exp = expiresAt;
    return exp == 0 || _clock.now().millisecondsSinceEpoch < exp;
  }

  // No token, no signed-in viewer (review silang 40 probe 2):
  // after migration the viewer stays in Hive while the token
  // lives in secure storage, so a keystore failure or a
  // restored device would otherwise show a stale viewer with
  // no session behind it. The Hive viewer is kept, not
  // deleted - it reappears when the token reads again.
  bool get _hasToken => (token?.isNotEmpty ?? false);

  EntityNumericId? get viewerId => _hasToken
      ? EntityNumericId.fromNullable(_box.get('viewerId') as int?)
      : null;
  String? get viewerName =>
      _hasToken ? _box.get('viewerName') as String? : null;
  ImageUrl? get viewerAvatar => _hasToken
      ? ImageUrl.fromNullable(_box.get('viewerAvatar') as String?)
      : null;

  Future<void> saveSession({
    required String token,
    required int expiresAt,
  }) async {
    await _persistToken(token);
    await _box.put('expiresAt', expiresAt);
  }

  Future<void> saveViewer({
    required EntityNumericId id,
    required String name,
    ImageUrl? avatar,
  }) async {
    await _box.put('viewerId', id);
    await _box.put('viewerName', name);
    await _box.put('viewerAvatar', avatar);
  }

  /// Forget the session + viewer (on disconnect). Keeps the auto-sync
  /// preference and id cache so reconnecting doesn't re-resolve everything.
  Future<void> clearSession() async {
    await _persistToken(null);
    for (final k in const [
      'expiresAt',
      'viewerId',
      'viewerName',
      'viewerAvatar',
    ]) {
      await _box.delete(k);
    }
  }

  // ── Session export/import (TV relay) ────────────────────────────────────
  Map<String, dynamic>? exportSession() {
    final token = this.token;
    final viewerId = _box.get('viewerId') as int?;
    if (token == null || token.isEmpty || viewerId == null) return null;
    return {
      'accessToken': token,
      'expiresAt': _box.get('expiresAt'),
      'viewerId': viewerId,
      'viewerName': _box.get('viewerName'),
      'viewerAvatar': _box.get('viewerAvatar'),
    };
  }

  Future<void> importSession(Map<String, dynamic> s) async {
    await _persistToken(s['accessToken'] as String?);
    await _box.put('expiresAt', s['expiresAt']);
    await _box.put('viewerId', s['viewerId']);
    await _box.put('viewerName', s['viewerName']);
    await _box.put('viewerAvatar', s['viewerAvatar']);
  }

  // ── Preferences ──────────────────────────────────────────────────────────
  bool get autoSync => (_box.get('autoSync') as bool?) ?? true;
  set autoSync(bool v) => _box.put('autoSync', v);

  // ── Last sync diagnostic (shown in AniList settings) ───────────────────────
  String? get lastSyncInfo => _box.get('lastSync') as String?;
  Future<void> setLastSync(String info) async => _box.put('lastSync', info);

  // ── MAL → AniList media id cache ──────────────────────────────────────────
  // Namespaced by [MediaKind]: MAL's anime and manga id spaces overlap (the
  // same numeric malId can name an unrelated anime AND an unrelated manga),
  // so a shared cache could return a stale cross-kind AniList id. `anime`
  // keeps the ORIGINAL box key ('mal2al' etc.) so every entry cached before
  // this parameter existed keeps working unchanged — manga gets its own key,
  // nothing is migrated or dropped.
  String _malMapKey(MediaKind kind) =>
      kind == MediaKind.manga ? 'mal2al_manga' : 'mal2al';
  String _titleMapKey(MediaKind kind) =>
      kind == MediaKind.manga ? 'title2al_manga' : 'title2al';
  String _epsMapKey(MediaKind kind) =>
      kind == MediaKind.manga ? 'mediaEps_manga' : 'mediaEps';

  MediaId? cachedMediaId(MalId malId, [MediaKind kind = MediaKind.anime]) {
    final m = _box.get(_malMapKey(kind)) as Map?;
    final v = m?['$malId'];
    return MediaId.fromNullable(v is int ? v : null);
  }

  Future<void> cacheMediaId(
    MalId malId,
    MediaId mediaId, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final key = _malMapKey(kind);
    final m = Map<String, dynamic>.from((_box.get(key) as Map?) ?? {});
    m['$malId'] = mediaId;
    await _box.put(key, m);
  }

  // ── Title → AniList media id cache (fallback when no MAL id) ────────────────
  int? cachedMediaIdByTitle(String key, [MediaKind kind = MediaKind.anime]) {
    final m = _box.get(_titleMapKey(kind)) as Map?;
    final v = m?[key];
    return v is int ? v : null;
  }

  Future<void> cacheMediaIdByTitle(
    String key,
    MediaId mediaId, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final boxKey = _titleMapKey(kind);
    final m = Map<String, dynamic>.from((_box.get(boxKey) as Map?) ?? {});
    m[key] = mediaId;
    await _box.put(boxKey, m);
  }

  // ── Total episodes/chapters per AniList media id (to decide COMPLETED) ─────
  int? cachedEpisodes(MediaId mediaId, [MediaKind kind = MediaKind.anime]) {
    final m = _box.get(_epsMapKey(kind)) as Map?;
    final v = m?['$mediaId'];
    return v is int ? v : null;
  }

  Future<void> cacheEpisodes(
    MediaId mediaId,
    int episodes, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final key = _epsMapKey(kind);
    final m = Map<String, dynamic>.from((_box.get(key) as Map?) ?? {});
    m['$mediaId'] = episodes;
    await _box.put(key, m);
  }

  // ── Scrobble high-water mark (never push progress backwards / twice) ───────
  int scrobbledProgress(MediaId mediaId) {
    final m = _box.get('scrobbled') as Map?;
    final v = m?['$mediaId'];
    return v is int ? v : 0;
  }

  Future<void> setScrobbledProgress(MediaId mediaId, int progress) async {
    final m = Map<String, dynamic>.from((_box.get('scrobbled') as Map?) ?? {});
    m['$mediaId'] = progress;
    await _box.put('scrobbled', m);
  }

  // ── Offline scrobble queue (failed pushes, retried on reconnect/launch) ────
  List<Map<String, dynamic>> get pendingScrobbles {
    final l = _box.get('pending') as List?;
    // A growable list, not `const []` — `queueScrobble` calls `.add()` on
    // this when nothing's queued yet (the very first offline scrobble),
    // which throws against an unmodifiable literal.
    if (l == null) return <Map<String, dynamic>>[];
    return l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> _writePending(List<Map<String, dynamic>> list) async =>
      _box.put('pending', list);

  // Identity for a queued scrobble: the MAL id when known, else the title —
  // plus [kind], since MAL's anime/manga id spaces overlap (the same malId
  // can legitimately be queued for both at once). A row written before
  // [kind] existed has no 'kind' field; [mediaKindFromName] reads that as
  // anime, matching what it always implicitly meant. [novel] is folded in
  // the same way, suffix-only, so a pre-novel row's key is untouched.
  static String _pendingKey(
    MalId? malId,
    String? title,
    MediaKind kind, [
    bool novel = false,
  ]) =>
      '${kind.name}${novel ? ':novel' : ''}:'
      '${malId != null ? 'mal:$malId' : 'title:${(title ?? '').toLowerCase()}'}';

  static MediaKind _rowKind(Map<String, dynamic> e) =>
      mediaKindFromName(e['kind'] as String?);

  static bool _rowNovel(Map<String, dynamic> e) => e['novel'] as bool? ?? false;

  /// Add or update a queued scrobble (keyed by malId/title/kind/novel —
  /// newest ep wins).
  Future<void> queueScrobble({
    MalId? malId,
    String? title,
    required int episode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    final key = _pendingKey(malId, title, kind, novel);
    final list = pendingScrobbles;
    final i = list.indexWhere(
      (e) =>
          _pendingKey(
            MalId.fromNullable(e['malId'] as int?),
            e['title'] as String?,
            _rowKind(e),
            _rowNovel(e),
          ) ==
          key,
    );
    final entry = {
      'malId': malId,
      'title': title,
      'episode': episode,
      'kind': kind.name,
      'novel': novel,
    };
    if (i >= 0) {
      if ((list[i]['episode'] as int? ?? 0) >= episode) return;
      list[i] = entry;
    } else {
      list.add(entry);
    }
    await _writePending(list);
  }

  Future<void> removePending({
    MalId? malId,
    String? title,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    final key = _pendingKey(malId, title, kind, novel);
    final list = pendingScrobbles
      ..removeWhere(
        (e) =>
            _pendingKey(
              MalId.fromNullable(e['malId'] as int?),
              e['title'] as String?,
              _rowKind(e),
              _rowNovel(e),
            ) ==
            key,
      );
    await _writePending(list);
  }
}
