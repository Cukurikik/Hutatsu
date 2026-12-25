import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../models/tracker.dart' show MediaKind, mediaKindFromName;
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';
import 'anilist_avatar_url.dart';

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
  static int? _cacheBoxHash;

  /// Test seam: drop the shared session cache between suites
  /// that reinit Hive in a fresh directory.
  static void resetSessionCacheForTest() {
    _cachedToken = null;
    _cacheLoaded = false;
    _cacheBoxHash = null;
  }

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
    final box = _box;
    final rawLegacy = box.get(_legacyTokenKey);
    final legacy = rawLegacy is String ? rawLegacy : null;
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
    _cacheBoxHash = _box.identityHash;
  }

  static _AniListBox get _box => const _AniListBox();

  // ── Session ────────────────────────────────────────────────────────────────
  String? get token {
    // Box tertutup/dibuka ulang (instance baru): cache sesi lama
    // tidak boleh bocor ke box baru (pin218).
    final hash = _box.identityHash;
    if (hash == null) return null;
    if (_cacheLoaded && hash != _cacheBoxHash) {
      _cachedToken = null;
      _cacheLoaded = false;
      _cacheBoxHash = hash;
    }
    return _cleanToken(
        _cacheLoaded ? _cachedToken : _box.get(_legacyTokenKey));
  }

  /// Persist [value] as the session token: secure storage first, Hive
  /// legacy key removed. If the keystore write fails the token falls back
  /// to the Hive key so the session survives a restart instead of logging
  /// the user out; [init] retries the migration next launch.
  Future<void> _persistToken(String? value) {
    // Cache + generation move synchronously, before any await,
    // so a slow init read or an earlier queued write can never
    // present itself as newer than this session.
    _generation++;
    final token = _cleanToken(value);
    _cachedToken = token;
    _cacheLoaded = true;
    _cacheBoxHash = _box.identityHash;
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
  // S82: cast mentah token/expiresAt/viewerId fail-closed — nilai
  // rusak di box/import (non-tipe, kontrol/whitespace/bidi di token,
  // id non-positif) jadi tidak ada sesi, bukan TypeError di getter/
  // export atau token fail-open tak kedaluwarsa.
  static String? _cleanToken(dynamic v) {
    if (v is! String) return null;
    final t = v.trim();
    if (t.isEmpty || t.length > 16384) return null;
    for (final r in t.runes) {
      if (r <= 0x20 ||
          (r >= 0x7F && r <= 0x9F) ||
          r == 0x00AD ||
          r == 0x061C ||
          r == 0x180E ||
          r == 0x200B ||
          (r >= 0x200E && r <= 0x200F) ||
          (r >= 0x202A && r <= 0x202E) ||
          r == 0x2060 ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xFEFF) {
        return null;
      }
    }
    return t;
  }

  // null = legacy tanpa expiry (0, semantik lama); int negatif =
  // sudah kedaluwarsa; tipe lain rusak = -1 kedaluwarsa fail-closed,
  // bukan 0 yang membuat token dianggap valid selamanya.
  static int _cleanExpiresAt(dynamic v) =>
      v == null ? 0 : (v is int ? v : -1);

  static EntityNumericId? _cleanViewerId(dynamic v) =>
      v is int && v > 0 ? EntityNumericId(v) : null;

  int get expiresAt => _cleanExpiresAt(_box.get('expiresAt'));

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


  /// S78: viewer label fail-closed (pola tracker S73-S77) — kontrol,
  /// bidi/zero-width, >64 rune, atau non-String jadi null, bukan label
  /// spoofing verbatim. ZWNJ/ZWJ sah tetap lolos.
  static String? _cleanLabel(dynamic v) {
    if (v is! String || v.trim().isEmpty) return null;
    final s = v.trim();
    if (s.runes.length > 64) return null;
    for (final r in s.runes) {
      if (r <= 0x1F ||
          (r >= 0x7F && r <= 0x9F) ||
          r == 0x00AD ||
          r == 0x061C ||
          r == 0x180E ||
          r == 0x200B ||
          r == 0x200E ||
          r == 0x200F ||
          (r >= 0x202A && r <= 0x202E) ||
          r == 0x2060 ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xFEFF) {
        return null;
      }
    }
    return s;
  }


  EntityNumericId? get viewerId =>
      _hasToken ? _cleanViewerId(_box.get('viewerId')) : null;
  String? get viewerName =>
      _hasToken ? _cleanLabel(_box.get('viewerName')) : null;
  ImageUrl? get viewerAvatar => _hasToken
      ? ImageUrl.fromNullable(cleanAniListAvatarUrl(_box.get('viewerAvatar')))
      : null;

  Future<void> saveSession({
    required String token,
    required int expiresAt,
  }) async {
    await _persistToken(_cleanToken(token));
    await _box.put('expiresAt', _cleanExpiresAt(expiresAt));
  }

  Future<void> saveViewer({
    required EntityNumericId id,
    required String name,
    ImageUrl? avatar,
  }) async {
    await _box.put('viewerId', id);
    await _box.put('viewerName', _cleanLabel(name));
    await _box.put('viewerAvatar', cleanAniListAvatarUrl(avatar));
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
    final viewerId = _cleanViewerId(_box.get('viewerId'));
    if (token == null || token.isEmpty || viewerId == null) return null;
    return {
      'accessToken': token,
      'expiresAt': _cleanExpiresAt(_box.get('expiresAt')),
      'viewerId': viewerId,
      'viewerName': _cleanLabel(_box.get('viewerName')),
      'viewerAvatar': cleanAniListAvatarUrl(_box.get('viewerAvatar')),
    };
  }

  Future<void> importSession(Map<String, dynamic> s) async {
    await _persistToken(_cleanToken(s['accessToken']));
    await _box.put('expiresAt', _cleanExpiresAt(s['expiresAt']));
    await _box.put('viewerId', _cleanViewerId(s['viewerId']));
    await _box.put('viewerName', _cleanLabel(s['viewerName']));
    await _box.put('viewerAvatar', cleanAniListAvatarUrl(s['viewerAvatar']));
  }

  // ── Preferences ──────────────────────────────────────────────────────────
  // S83: cast mentah autoSync/lastSync fail-closed — nilai
  // rusak di box bukan TypeError getter. autoSync rusak =
  // default legacy true (hanya bool eksplisit yang dihormati,
  // pola tracker lain); lastSync rusak/kontrol/bidi/>512 null.
  bool get autoSync {
    final v = _box.get('autoSync');
    return v is bool ? v : true;
  }

  set autoSync(bool v) => _box.put('autoSync', v);

  static String? _cleanLastSync(dynamic v) {
    if (v is! String) return null;
    final s = v.trim();
    if (s.isEmpty || s.length > 512) return null;
    for (final r in s.runes) {
      if (r <= 0x1F ||
          (r >= 0x7F && r <= 0x9F) ||
          r == 0x00AD ||
          r == 0x061C ||
          r == 0x180E ||
          r == 0x200B ||
          (r >= 0x200E && r <= 0x200F) ||
          (r >= 0x202A && r <= 0x202E) ||
          r == 0x2060 ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xFEFF) {
        return null;
      }
    }
    return s;
  }

  // ── Last sync diagnostic (shown in AniList settings) ───────────────────────
  String? get lastSyncInfo => _cleanLastSync(_box.get('lastSync'));
  Future<void> setLastSync(String info) async =>
      _box.put('lastSync', _cleanLastSync(info));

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

  // S89 jarum89: satu definisi baca map cache di batas
  // box — nilai non-Map (List/String/int/bool dari
  // box/import korup) jadi cache kosong fail-closed,
  // kunci non-String dibuang, entri valid utuh persis;
  // bukan TypeError cast mentah yang meracuni reader
  // DAN writer cache selamanya (penulisnya ikut cast).
  Map<String, dynamic> _cacheMap(String key) {
    final v = _box.get(key);
    if (v is! Map) return {};
    return {
      for (final e in v.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }

  MediaId? cachedMediaId(MalId malId, [MediaKind kind = MediaKind.anime]) {
    final v = _rowInt(_cacheMap(_malMapKey(kind))['$malId']);
    // S92 jarum92: id cache negatif/nol korup = tidak ada.
    return v != null && v > 0 ? MediaId(v) : null;
  }

  Future<void> cacheMediaId(
    MalId malId,
    MediaId mediaId, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final key = _malMapKey(kind);
    final m = _cacheMap(key);
    m['$malId'] = mediaId;
    await _box.put(key, m);
  }

  // ── Title → AniList media id cache (fallback when no MAL id) ────────────────
  int? cachedMediaIdByTitle(String key, [MediaKind kind = MediaKind.anime]) {
    final v = _rowInt(_cacheMap(_titleMapKey(kind))[key]);
    return v != null && v > 0 ? v : null;
  }

  Future<void> cacheMediaIdByTitle(
    String key,
    MediaId mediaId, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final boxKey = _titleMapKey(kind);
    final m = _cacheMap(boxKey);
    m[key] = mediaId;
    await _box.put(boxKey, m);
  }

  // ── Total episodes/chapters per AniList media id (to decide COMPLETED) ─────
  int? cachedEpisodes(MediaId mediaId, [MediaKind kind = MediaKind.anime]) {
    final v = _rowInt(_cacheMap(_epsMapKey(kind))['$mediaId']);
    // S92 jarum92: total negatif/nol korup bukan bukti
    // COMPLETED — null (tidak diketahui), pin positif utuh.
    return v != null && v > 0 ? v : null;
  }

  Future<void> cacheEpisodes(
    MediaId mediaId,
    int episodes, [
    MediaKind kind = MediaKind.anime,
  ]) async {
    final key = _epsMapKey(kind);
    final m = _cacheMap(key);
    m['$mediaId'] = episodes;
    await _box.put(key, m);
  }

  // ── Scrobble high-water mark (never push progress backwards / twice) ───────
  int scrobbledProgress(MediaId mediaId) {
    final v = _rowInt(_cacheMap('scrobbled')['$mediaId']);
    // S92 jarum92: high-water negatif korup = 0, bukan
    // progress mundur yang mendorong push ulang.
    return v != null && v > 0 ? v : 0;
  }

  Future<void> setScrobbledProgress(MediaId mediaId, int progress) async {
    final m = _cacheMap('scrobbled');
    m['$mediaId'] = progress;
    await _box.put('scrobbled', m);
  }

  // ── Offline scrobble queue (failed pushes, retried on reconnect/launch) ────
  // S88 jarum88: satu definisi sanitasi baris pending di
  // batas baca box — field korup (non-tipe dari box/import)
  // jadi null/false per-field, pola _heldByOwner S70 di
  // service, bukan TypeError cast mentah yang meracuni
  // flushPending/queueScrobble/removePending selamanya
  // (penghapusan baris korupnya sendiri ikut cast).
  // Baris valid tidak berubah; kunci tak dikenal utuh.
  // S90 jarum90: double integral (21.0/5.0 dari box/import
  // JSON) eksak dipulihkan int; non-integral tetap null.
  static int? _rowInt(Object? v) =>
      v is int
          ? v
          : (v is double && v.isFinite && v == v.truncate()
              ? v.toInt()
              : null); // S111 jarum111 non-finite fail-closed

  // S104 jarum104: SATU definisi title pending kanonik —
  // String asli ter-trim non-kosong, spasi-saja/bukan-
  // String jadi null (pola trackerEntryTitleText S97 /
  // aniListTitle S103). Dipakai baca baris, kunci
  // identitas, dan tulis entry supaya 'Yuru Camp' vs
  // '  yuru camp  ' satu baris, bukan duplikat yang
  // tidak bisa dihapus judul bersih.
  static String? _canonicalPendingTitle(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  static Map<String, dynamic> _cleanPendingRow(Map e) {
    final row = Map<String, dynamic>.from(e);
    row['malId'] = _rowInt(row['malId']);
    row['title'] = _canonicalPendingTitle(row['title']);
    row['episode'] = _rowInt(row['episode']);
    row['kind'] = row['kind'] is String ? row['kind'] : null;
    row['novel'] = row['novel'] is bool ? row['novel'] : false;
    return row;
  }

  List<Map<String, dynamic>> get pendingScrobbles {
    final l = _box.get('pending');
    // A growable list, not `const []` — `queueScrobble` calls `.add()` on
    // this when nothing's queued yet (the very first offline scrobble),
    // which throws against an unmodifiable literal.
    // S88: pending non-List korup = antrean kosong, bukan
    // TypeError `as List?`.
    if (l is! List) return <Map<String, dynamic>>[];
    return l.whereType<Map>().map(_cleanPendingRow).toList();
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
      '${malId != null ? 'mal:$malId' : 'title:${(_canonicalPendingTitle(title) ?? '').toLowerCase()}'}';

  static MediaKind _rowKind(Map<String, dynamic> e) =>
      mediaKindFromName(e['kind'] is String ? e['kind'] as String : null);

  static bool _rowNovel(Map<String, dynamic> e) =>
      e['novel'] is bool ? e['novel'] as bool : false;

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
            MalId.fromNullable(e['malId'] is int ? e['malId'] as int : null),
            e['title'] is String ? e['title'] as String : null,
            _rowKind(e),
            _rowNovel(e),
          ) ==
          key,
    );
    final entry = {
      'malId': malId,
      'title': _canonicalPendingTitle(title),
      'episode': episode,
      'kind': kind.name,
      'novel': novel,
    };
    if (i >= 0) {
      final prevEp = list[i]['episode'];
      if ((prevEp is int ? prevEp : 0) >= episode) return;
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
              MalId.fromNullable(e['malId'] is int ? e['malId'] as int : null),
              e['title'] is String ? e['title'] as String : null,
              _rowKind(e),
              _rowNovel(e),
            ) ==
            key,
      );
    await _writePending(list);
  }
}

// Siklus150: box anilist yang terbuka tipe asing/tertutup
// fail-closed tanpa sesi/default, bukan throw HiveError
// mentah dari Hive.box polos. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
class _AniListBox {
  const _AniListBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(AniListStore.boxName)) return null;
    try {
      return Hive.box<dynamic>(AniListStore.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(AniListStore.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(AniListStore.boxName);
    } on HiveError {
      return null;
    }
  }

  int? get identityHash => _raw?.hashCode;

  dynamic get(dynamic key) => _raw?.get(key);

  Future<void> put(dynamic key, dynamic value) async {
    // Nilai null (token/viewer/avatar bersih-null) di
    // Box<Object> ditolak TypeError; hapus kunci saja,
    // get tetap null fail-closed yang sama.
    if (value == null) {
      await _raw?.delete(key);
    } else {
      await _raw?.put(key, value);
    }
  }

  Future<void> delete(dynamic key) async {
    await _raw?.delete(key);
  }
}
