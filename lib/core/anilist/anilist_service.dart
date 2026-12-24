import 'dart:async';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../environment.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../platform/apple_tv.dart';
import '../models/tracker.dart';
import 'anilist_api.dart';
import '../locator/service_locator.dart';
import '../identity/metadata_provider_prefs.dart';
import 'anilist_title.dart';
import 'anilist_store.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Outcome of a single scrobble attempt.
// S66: stale (account changed mid-flight) is its own outcome
// — it is not a sync failure, must not toast "will retry",
// and must stop a pending-queue flush instead of letting the
// next row recapture the new session.
enum _Scrobble { synced, skipped, unmatched, failed, stale }

/// Which [ProviderType] an AniList media of [kind] with this `format` belongs
/// to. AniList has no novel *type* — light novels live on the MANGA list and
/// are only distinguishable by `format: NOVEL`, so without this split every
/// novel would land in manga mode and novel mode would look empty.
///
/// Anything else on the manga list (`MANGA`, `ONE_SHOT`, a format we don't
/// know, or a null when the field wasn't selected) is treated as manga — a
/// wrong-but-visible bucket beats a silently dropped entry.
ProviderType aniListProviderType(MediaKind kind, String? format) {
  if (kind != MediaKind.manga) return ProviderType.anime;
  return format == 'NOVEL' ? ProviderType.novel : ProviderType.manga;
}

// S86+S87: satu definisi parse fail-closed untuk cast mentah
// jalur fetchList/fetchEntry/search/resolve — nilai non-tipe
// dari GraphQL jadi null per-field,
// bukan TypeError yang meruntuhkan seluruh daftar; id hanya num
// integral positif (1.5 tidak terpotong senyap jadi id lain).
String? _svcStr(Object? v) => v is String ? v : null;
// S111 jarum111: non-finite (1e999/NaN) fail-closed null,
// pola _int/_id anilist_api S110; toInt/truncate throw.
int? _svcInt(Object? v) => v is num && v.isFinite ? v.toInt() : null;
double? _svcDouble(Object? v) =>
    v is num && v.isFinite ? v.toDouble() : null;
int? _svcId(Object? v) =>
    v is num && v.isFinite && v == v.truncate() && v > 0 ? v.toInt() : null;
/// S90 jarum90: int baris box — int utuh, double integral
/// dipulihkan (5.0 eksak), sisanya null fail-closed.
int? _svcRowInt(Object? v) =>
    v is int
        ? v
        : (v is double && v.isFinite && v == v.truncate() ? v.toInt() : null);

// Siklus151: box anilist bersama yang terbuka tipe
// asing/tertutup fail-closed (mark tidak diharapkan,
// disconnect/import/flush degradasi), bukan throw
// HiveError mentah dari Hive.box polos. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
const _svcBox = _AniListSvcBox();

class _AniListSvcBox {
  const _AniListSvcBox();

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

  dynamic get(dynamic key) => _raw?.get(key);

  Future<void> put(dynamic key, dynamic value) async {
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

/// Parse a `MediaListCollection` response into library stubs. Pure + top-level
/// so a test can feed it a recorded response without a live API.
///
/// The malId dedupe set is per-call ON PURPOSE: MAL's anime and manga id
/// spaces overlap (anime 21 and manga 21 are different titles), so sharing one
/// set across kinds would silently swallow manga entries.
List<TrackerListItem> parseAniListCollection(Object? data, MediaKind kind) {
  final collection = (data is Map && data['data'] is Map)
      ? (data['data'] as Map)['MediaListCollection']
      : null;
  final lists = (collection is Map) ? collection['lists'] : null;
  if (lists is! List) return const [];

  final out = <TrackerListItem>[];
  final seen = <int>{}; // dedupe by malId
  var idx = 0;
  for (final list in lists) {
    final entries = (list is Map) ? list['entries'] : null;
    if (entries is! List) continue;
    for (final e in entries) {
      if (e is! Map) continue;
      final status = watchStatusFromAniList(_svcStr(e['status']));
      if (status == null) continue;
      final media = e['media'];
      if (media is! Map) continue;
      final malId = _svcId(media['idMal']);
      if (malId != null && !seen.add(malId)) continue; // already have it

      final t = media['title'];
      // This row used to hardcode English while the browse rows used romaji,
      // so the same show read differently in your library than on Home.
      final title = aniListTitle(t, titleLanguagePref) ?? 'Unknown';
      final altTitle = aniListAltTitle(t, title);
      final cover = (media['coverImage'] is Map)
          ? _svcStr((media['coverImage'] as Map)['large'])
          : null;

      final rawScore = _svcDouble(e['score']);
      final score = (rawScore == null || rawScore == 0) ? null : rawScore;

      final anilistId = _svcId(media['id']);
      // Reading kinds get their own id namespace for the same id-space-overlap
      // reason as `seen`; anime keeps the original, unprefixed id. AniList's
      // own id stands in when there is no MAL one, so the row still has a
      // stable key instead of a loop index.
      final key = malId ?? anilistId ?? idx;
      // `customLists(asArray:true)` does NOT return the names this entry is
      // in — it returns EVERY custom list as {name, enabled}, and membership
      // is the flag. Reading it as a list of strings matched nothing, so all
      // 296 entries parsed as "in no list" while the website showed otherwise.
      final rawLists = e['customLists'];
      final lists = <String>[];
      if (rawLists is List) {
        for (final entry in rawLists) {
          if (entry is Map) {
            if (entry['enabled'] == true && entry['name'] is String) {
              lists.add(entry['name'] as String);
            }
          } else if (entry is String) {
            // Tolerate a plain-name shape too, in case the API ever returns
            // the form the docs describe.
            lists.add(entry);
          }
        }
      }
      // AniList reports updatedAt in unix SECONDS; 0 means never set.
      final updatedSec = _svcInt(e['updatedAt']);
      out.add(TrackerListItem(
        customLists: lists,
        isPrivate: e['private'] == true,
        updatedAt: (updatedSec == null || updatedSec <= 0)
            ? null
            : DateTime.fromMillisecondsSinceEpoch(updatedSec * 1000),
        item: MediaItem(
          id: EntityId(kind == MediaKind.manga
              ? 'tracker:anilist:manga:$key'
              : 'tracker:anilist:$key'),
          title: title,
          // The variant the display isn't, so a tracker entry can still be
          // matched to a source that indexes by the other one.
          englishTitle: altTitle,
          cover: ImageUrl.fromNullable(cover),
          url: WebUrl(''),
          type: aniListProviderType(kind, _svcStr(media['format'])),
          sourceId: SourceId(''),
          malId: MalId.fromNullable(malId),
          anilistId: AnilistId.fromNullable(anilistId),
        ),
        status: status,
        // Chapters read for a reading kind, episodes watched for anime —
        // AniList uses the one `progress` field for both.
        progress: _svcInt(e['progress']),
        score: score,
        // Totals ride along on the same list read (no extra requests); manga
        // reports chapters, anime episodes. nextAiringEpisode nests one level.
        totalEpisodes:
            _svcInt(media['episodes']) ?? _svcInt(media['chapters']),
        nextAiringEpisode: (media['nextAiringEpisode'] is Map)
            ? _svcInt((media['nextAiringEpisode'] as Map)['episode'])
            : null,
        isUnreleased: media['status'] == 'NOT_YET_RELEASED',
      ));
      idx++;
    }
  }
  return out;
}

/// Facade for the AniList integration. Owns the OAuth connect flow (browser +
/// deep-link capture), the persisted session, and the auto-scrobbler. A
/// [ChangeNotifier] so the settings UI rebuilds on connect/disconnect.
class AniListService extends ChangeNotifier implements Tracker {
  AniListService(this._dio) {
    _store = AniListStore();
    _api = AniListApi(_dio, () => _store.token);
    // app_links has no tvOS impl; TV connects trackers via phone QR pairing.
    if (isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    // Cover the cold-start case (browser relaunched the app with the redirect).
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _onLink(uri);
    }).catchError((_) {});
  }

  final Dio _dio;
  late final AniListStore _store;
  late final AniListApi _api;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  Completer<bool>? _pending;

  AniListApi get api => _api;
  AniListStore get store => _store;

  @override
  String get displayName => 'AniList';

  @override
  bool get supportsReading => true; // AniList has manga + light novels

  @override
  bool get isConnected => _store.hasValidToken && _store.viewerId != null;
  @override
  String? get viewerName => _store.viewerName;
  @override
  ImageUrl? get viewerAvatar => _store.viewerAvatar;

  @override
  bool get autoSync => _store.autoSync;
  @override
  set autoSync(bool v) {
    _store.autoSync = v;
    notifyListeners();
  }

  // ── OAuth connect ───────────────────────────────────────────────────────────

  /// AY11: AniList's implicit grant has no PKCE and no verified
  /// state echo, so the callback is bound to a connect this app
  /// actually started instead: [connect] persists a start mark
  /// (survives the browser round-trip killing the process, like
  /// MAL/Simkl) and only a token link inside that window is
  /// honoured, exactly once. An unsolicited
  /// hutatsu://anilist-auth#access_token=... link — any app or
  /// page can fire the scheme — is ignored and stores nothing,
  /// instead of logging the user into the link sender's account.
  /// The mark lives in the AniList Hive box under its own key;
  /// token storage itself is a different slice's territory.
  static const String _loginStartedKey = 'loginStartedAt';

  // S66: owner of the offline scrobble queue (store rows carry
  // no account field and anilist_store is RB5 territory, so
  // the service stamps the queueing viewer beside the queue).
  static const String _pendingOwnerKey = 'pendingOwnerViewerId';
  // S68: named discard record for legacy unstamped queue rows
  // (see _discardLegacyPending) — counted, never silent.
  static const String _pendingLegacyDiscardedKey =
      'pendingLegacyDiscardedCount';
  // S69: per-owner held queue. A failed scrobble while the
  // main queue is owned by another account used to be dropped
  // (S67 fail-closed) and lost if no later scrobble retried
  // it. Held rows sit under their owner's viewer id and only
  // ever promote/flush for that owner. Capped per owner; cap
  // drops are counted, never silent.
  static const String _pendingHeldKey = 'pendingHeldByOwner';
  static const String _pendingHeldDroppedKey =
      'pendingHeldDroppedCount';
  // S70: corrupt held rows (wrong types in the box) are
  // discarded named+counted, never a cast poison-pill.
  static const String _pendingHeldCorruptKey =
      'pendingHeldCorruptDiscardedCount';
  static const int _pendingHeldCap = 200;
  static const Duration _connectWindow = Duration(minutes: 3);
  Future<bool>? _connecting;

  /// S41: generation + synchronous claim. The persisted mark
  /// alone was spent via `await delete`, so two token links
  /// racing could both pass the expected check before the
  /// delete landed, and a disconnect/timeout during the
  /// viewer fetch left viewer residue / false-but-adopted.
  int _loginGeneration = 0;
  bool _callbackClaimed = false;

  bool get _connectExpected {
    final started = _connectMarkStartedAt(
        _svcBox.get(_loginStartedKey));
    if (started == null) return false;
    final age = DateTime.now().millisecondsSinceEpoch - started;
    return age >= 0 && age <= _connectWindow.inMilliseconds;
  }

  /// S46: the mark is a per-attempt identity
  /// (`<startedAtMs>.<nonce>`), not a bare millisecond
  /// timestamp. AniList has no state nonce, so the mark is the
  /// only identity a value-matched cleanup can compare — two
  /// attempts started in the same millisecond used to share
  /// one value, and a stale cleanup could erase the
  /// reconnect's mark. Bare-int marks persisted by older
  /// builds still parse (cold-start window unchanged).
  static int? _connectMarkStartedAt(Object? mark) {
    if (mark is int) return mark;
    if (mark is String) {
      return int.tryParse(mark.split('.').first);
    }
    return null;
  }

  static String _newConnectMark() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    final nonce =
        List.generate(16, (_) => chars[r.nextInt(chars.length)]).join();
    return '${DateTime.now().millisecondsSinceEpoch}.$nonce';
  }

  /// S45: clear the mark only if it is still [value] — a
  /// disconnect/import/error cleanup resuming after a reconnect
  /// must not erase the new attempt's mark (its callback would
  /// then look unsolicited and be ignored).
  Future<void> _clearConnectMarkIf(Object? value) async {
    final box = _svcBox;
    if (box.get(_loginStartedKey) == value) {
      await box.delete(_loginStartedKey);
    }
  }

  Object? get _connectMark =>
      _svcBox.get(_loginStartedKey);

  void _onLink(Uri uri) {
    if (uri.scheme != Environment.anilistRedirectScheme ||
        uri.host != Environment.anilistRedirectHost ||
        uri.userInfo.isNotEmpty) {
      return;
    }
    _handleRedirect(uri);
  }

  Future<void> _handleRedirect(Uri uri) async {
    // Implicit grant returns the token in the URL fragment:
    //   hutatsu://anilist-auth#access_token=...
    if (!_connectExpected) return; // unsolicited or delayed: ignore
    // S44: bind every resolve below to THIS attempt's pending —
    // the synchronous claim above/below is the one-shot, the
    // completer identity stops a stale handler resolving a
    // reconnect's pending after disconnect+reconnect.
    final pending = _pending;
    final pairs = uri.fragment.split('&');
    final tokenPairs =
        pairs.where((pair) => pair.startsWith('access_token=')).length;
    final params = Uri.splitQueryString(uri.fragment);
    final token = params['access_token'];
    if (token == null || token.isEmpty || tokenPairs > 1) {
      // A malformed probe must not kill the real connect the
      // user is completing in the browser (bridge rule); only
      // a provider error fails it promptly.
      final error = params['error'] ?? uri.queryParameters['error'];
      if (error != null && error.isNotEmpty && !_callbackClaimed) {
        _callbackClaimed = true;
        await _clearConnectMarkIf(_connectMark);
        _resolvePendingFor(pending, false);
      }
      return;
    }
    // One-shot, atomically: claim synchronously before the
    // first await, so a second racing token link is ignored
    // even while the mark delete is still in flight.
    if (_callbackClaimed) return;
    _callbackClaimed = true;
    final generation = _loginGeneration;
    await _clearConnectMarkIf(_connectMark);
    final expiresIn = int.tryParse(params['expires_in'] ?? '') ?? 0;
    final expiresAt = expiresIn > 0
        ? DateTime.now().millisecondsSinceEpoch + expiresIn * 1000
        : 0;
    await _store.saveSession(token: token, expiresAt: expiresAt);
    if (generation != _loginGeneration) {
      await _rollbackSession(token);
      return;
    }

    final v = await _api.viewer();
    if (generation != _loginGeneration) {
      await _rollbackSession(token);
      return;
    }
    if (v == null) {
      await _store.clearSession(); // token didn't actually work
      notifyListeners();
      _resolvePendingFor(pending, false);
      return;
    }
    await _store.saveViewer(id: v.id, name: v.name, avatar: v.avatar);
    if (generation != _loginGeneration) {
      await _rollbackSession(token,
          viewerId: v.id, viewerName: v.name, viewerAvatar: v.avatar);
      return;
    }
    // Adopt the account's title language on first sign-in. This is the whole
    // point of the setting: someone whose AniList reads romaji shouldn't have
    // to find a switch to stop us showing English. A choice already made here
    // wins — seedTitleLanguage is a no-op then.
    final lang = v.titleLanguage;
    if (lang != null && sl.isRegistered<MetadataProviderPrefs>()) {
      await sl<MetadataProviderPrefs>().seedTitleLanguage(lang);
    }
    // S45: disconnect/reconnect during the seed await wins —
    // never resolve true or flush the queue for a session that
    // was cancelled underneath us.
    if (generation != _loginGeneration) {
      await _rollbackSession(token,
          viewerId: v.id, viewerName: v.name, viewerAvatar: v.avatar);
      return;
    }
    notifyListeners();
    _resolvePendingFor(pending, true);
    flushPending(); // push anything that queued while disconnected/offline
  }

  /// S44: resolve only [pending] itself; clear the slot only
  /// when it still holds that same completer.
  void _resolvePendingFor(Completer<bool>? pending, bool ok) {
    if (pending == null) return;
    if (identical(_pending, pending)) _pending = null;
    if (!pending.isCompleted) pending.complete(ok);
  }

  /// S41: undo this attempt's session store after a cancel —
  /// only if the stored token is still this attempt's, never
  /// a newer connect's.
  Future<void> _rollbackSession(
    String token, {
    Object? viewerId,
    String? viewerName,
    Object? viewerAvatar,
  }) async {
    final stored = _store.token;
    if (stored == token) {
      await _store.clearSession();
      notifyListeners();
      return;
    }
    // S42/S43: disconnect already purged the token, but a
    // viewer write that landed after the purge left residue.
    // Delete per-key by value match when the attempt's viewer
    // values are known (never a newer session's viewer, and
    // no blind delete past the store's own writes); with no
    // token and no known values the keys are residue (S42).
    final box = _svcBox;
    final known = <String, Object?>{
      'viewerId': ?viewerId,
      'viewerName': ?viewerName,
      'viewerAvatar': ?viewerAvatar,
    };
    if (known.isNotEmpty) {
      for (final e in known.entries) {
        if (box.get(e.key) == e.value) await box.delete(e.key);
      }
      notifyListeners();
    } else if (stored == null) {
      for (final k in const ['viewerId', 'viewerName', 'viewerAvatar']) {
        await box.delete(k);
      }
      notifyListeners();
    }
  }

  /// Open AniList consent in the browser. Resolves true once the redirect comes
  /// back with a valid token and the viewer is fetched; false on cancel/timeout.
  @override
  Future<bool> connect() {
    // A second tap joins the in-flight connect instead of
    // overwriting its pending completer and orphaning the
    // first caller (the MAL/Simkl guard).
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connecting = future;
    future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
    return future;
  }

  Future<bool> _connectOnce() async {
    final generation = ++_loginGeneration;
    _callbackClaimed = false;
    final authUrl = Uri.parse(
      'https://anilist.co/api/v2/oauth/authorize'
      '?client_id=${Environment.anilistClientId}&response_type=token',
    );
    final pending = Completer<bool>();
    _pending = pending;
    // Mark BEFORE launching, so a redirect can never arrive at
    // a service that does not expect it yet.
    final startedAt = _newConnectMark();
    await _svcBox.put(
      _loginStartedKey,
      startedAt,
    );
    if (generation != _loginGeneration) {
      // Disconnected while the mark was being written: do not
      // leave a live mark behind for a forged link — but only
      // this attempt's mark (S44: a reconnect's mark survives).
      await _clearConnectMarkIf(startedAt);
      return false;
    }
    final launched = await launchUrl(
      authUrl,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      if (identical(_pending, pending)) _pending = null;
      if (generation == _loginGeneration) {
        await _clearConnectMarkIf(startedAt);
      }
      return false;
    }
    try {
      return await pending.future.timeout(_connectWindow);
    } catch (_) {
      // Timeout cancels the attempt even mid-viewer-fetch:
      // the handler rolls its session back instead of
      // adopting after reporting failure.
      if (identical(_pending, pending)) _pending = null;
      if (generation == _loginGeneration) {
        _loginGeneration++;
        _callbackClaimed = true;
        await _clearConnectMarkIf(startedAt);
      }
      return false;
    }
  }

  @override
  Future<void> disconnect() async {
    _loginGeneration++;
    _connecting = null; // S44: reconnect starts fresh, never joins cancelled
    _callbackClaimed = true;
    // S45: capture THIS attempt's pending + mark before the
    // first await. Resolving _pending after the mark delete
    // resolved a reconnect's completer instead (unawaited
    // disconnect + immediate reconnect), and the blind mark
    // delete could erase the reconnect's mark.
    final pending = _pending;
    final mark = _connectMark;
    await _clearConnectMarkIf(mark);
    _resolvePendingFor(pending, false);
    await _store.clearSession();
    notifyListeners();
  }

  // ── Media resolution (MAL id, else title search) ────────────────────────────

  /// Resolve an AniList `(mediaId, total episodes/chapters)` from a MAL id
  /// (cached). The id cache is namespaced by [kind] — MAL's anime and manga
  /// id spaces overlap, so a malId that collided between the two would
  /// otherwise return a stale cross-kind hit.
  // S65: generation-threaded resolve — cache puts after the
  // await must not land cross-session (Beta S64 shape).
  // S66: generation required non-null (jarum66 #1) — a null
  // marker meant "put without a guard" and a future caller
  // forgetting to thread it compiled silently.
  Future<({EntityNumericId id, int? total})?> _resolveByMal(
    MalId malId,
    MediaKind kind,
    int generation,
  ) async {
    if (generation != _loginGeneration) return null;
    final cached = _store.cachedMediaId(malId, kind);
    if (cached != null) {
      return (id: EntityNumericId(cached), total: _store.cachedEpisodes(MediaId(cached), kind));
    }
    final m = await _api.mediaByMalId(malId, kind: kind);
    if (m == null) return null;
    if (generation == _loginGeneration) {
      await _store.cacheMediaId(malId, MediaId(m.id), kind);
      if (m.episodes case final int episodes
          when generation == _loginGeneration) {
        await _store.cacheEpisodes(MediaId(m.id), episodes, kind);
      }
    }
    return (id: m.id, total: m.episodes);
  }

  /// Resolve by title via AniList search (cached). Used when the provider
  /// didn't supply a MAL id (old provider / AllAnime), so scrobbling never
  /// depends on a provider update.
  ///
  /// [novel] narrows the search to `format: NOVEL` — plain [MediaKind.manga]
  /// search picks the top MANGA-or-novel result, which for a light novel is
  /// almost always the wrong (franchise manga) entry. The cache key is
  /// 'novel:'-prefixed so a novel and a same-titled manga never collide in
  /// the shared title→id map.
  Future<({EntityNumericId id, int? total})?> _resolveByTitle(
    String title,
    MediaKind kind,
    bool novel,
    int generation,
  ) async {
    if (generation != _loginGeneration) return null; // S66
    final trimmed = title.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    final key = novel ? 'novel:$trimmed' : trimmed;
    final cached = _store.cachedMediaIdByTitle(key, kind);
    if (cached != null) {
      return (id: EntityNumericId(cached), total: _store.cachedEpisodes(MediaId(cached), kind));
    }
    ({EntityNumericId id, int? episodes})? m;
    if (novel) {
      final results = await _api.searchMedia(
        title,
        kind: kind,
        novelFormat: true,
        perPage: 1,
      );
      final top = results.isEmpty ? null : results.first;
      // S87: top id rusak/non-integral fail-closed null (bukan
      // TypeError `as num`, bukan terpotong jadi id lain).
      final topId = top == null ? null : _svcId(top['id']);
      m = topId == null
          ? null
          : (
              id: EntityNumericId(topId),
              episodes: _svcInt(top!['chapters']),
            );
    } else {
      m = await _api.mediaBySearch(title, kind: kind);
    }
    if (m == null) return null;
    if (generation == _loginGeneration) {
      await _store.cacheMediaIdByTitle(key, MediaId(m.id), kind);
      if (m.episodes case final int episodes
          when generation == _loginGeneration) {
        await _store.cacheEpisodes(MediaId(m.id), episodes, kind);
      }
    }
    return (id: m.id, total: m.episodes);
  }

  /// MAL id first (exact), then title search (fallback). [novel] only affects
  /// the title-search fallback — a [malId] hit is already unambiguous.
  Future<({EntityNumericId id, int? total})?> _resolveMedia(
    MalId? malId,
    String? title,
    MediaKind kind,
    bool novel,
    int generation,
  ) async {
    if (malId != null) {
      final m = await _resolveByMal(malId, kind, generation);
      if (m != null) return m;
    }
    if (title != null && title.trim().isNotEmpty) {
      return _resolveByTitle(title, kind, novel, generation);
    }
    return null;
  }

  // ── Scrobbling ──────────────────────────────────────────────────────────────

  /// Push that [episode] of an anime was watched. Identify it by [malId] (exact)
  /// or [title] (fallback). Sets status CURRENT (or COMPLETED at the finale),
  /// never moves progress backwards, de-dupes via a high-water mark, and queues
  /// failures for retry. No-op when disconnected or auto-sync is off.
  @override
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season, // seasons are separate entries here — unused
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    if (!isConnected || !autoSync || episode <= 0) return;
    if (malId == null && (title == null || title.trim().isEmpty)) return;
    final r = await _scrobbleResolved(
      malId: malId,
      title: title,
      episode: episode,
      kind: kind,
      novel: novel,
    );
    ErrorReporting.debug('scrobble ep$episode (mal=$malId title="$title") -> $r', context: 'AniList');
    // Stay silent on success — only surface a real failure (so a sync can't
    // break unnoticed). Unmatched/skipped are quiet too.
    if (r == _Scrobble.failed) {
      ErrorReporting.showError('AniList sync failed — will retry');
    }
  }

  Future<_Scrobble> _scrobbleResolved({
    MalId? malId,
    String? title,
    required int episode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
    int? expectedGeneration,
  }) async {
    // S66: flushPending pins the generation it started under;
    // a row must never recapture a newer session.
    final generation = expectedGeneration ?? _loginGeneration;
    if (generation != _loginGeneration) return _Scrobble.stale;
    final media = await _resolveMedia(malId, title, kind, novel, generation);
    if (media == null) {
      ErrorReporting.debug('no AniList match for mal=$malId title="$title"', context: 'AniList');
      return _Scrobble.unmatched;
    }
    if (generation != _loginGeneration) return _Scrobble.stale; // S63/S66
    final mediaId = media.id;
    final total = media.total;

    if (episode <= _store.scrobbledProgress(MediaId(mediaId))) return _Scrobble.skipped;

    var progress = episode;
    if (total != null && total > 0 && progress > total) progress = total;
    final status = (total != null && total > 0 && progress >= total)
        ? 'COMPLETED'
        : 'CURRENT';

    final ok = await _api.saveProgress(
      mediaId: MediaId(mediaId),
      progress: progress,
      status: status,
    );
    // S65: local mark/queue sit inside the generation guard
    // (MAL _setScrobbled S64 shape) — a same-value swap during
    // the mutation must not write the old session's mark, and
    // must never queue a scrobble that would flush onto the
    // new account.
    if (generation != _loginGeneration) return _Scrobble.stale;
    if (ok) {
      await _store.setScrobbledProgress(MediaId(mediaId), progress);
      await _store.removePending(
        malId: malId,
        title: title,
        kind: kind,
        novel: novel,
      );
      if (_store.pendingScrobbles.isEmpty) {
        await _svcBox.delete(_pendingOwnerKey);
      }
      // S69: a synced row must not re-queue from the held
      // queue at the next flush.
      final viewer = _store.viewerId;
      if (viewer != null) {
        await _removeHeld(
          _svcBox,
          viewer.value,
          malId: malId,
          title: title,
          kind: kind,
          novel: novel,
        );
      }
      return _Scrobble.synced;
    }
    // S67: a queue already owned by another account must not
    // be restamped (or mixed into) by this account's failure —
    // restamping adopted the old rows onto the new account at
    // the next flush. S69: fail closed no longer means drop —
    // the row is held under THIS account's viewer id and
    // promotes at a later flush once the main queue is free,
    // so it survives even if no later scrobble retries it.
    final box = _svcBox;
    final existingOwner = box.get(_pendingOwnerKey);
    final owner = _store.viewerId;
    if (existingOwner is int &&
        owner != null &&
        existingOwner != owner.value &&
        _store.pendingScrobbles.isNotEmpty) {
      await _holdPending(
        box,
        owner.value,
        malId: malId,
        title: title,
        episode: episode,
        kind: kind,
        novel: novel,
      );
      return _Scrobble.failed;
    }
    // S68: unstamped rows already queued are legacy rows of
    // unprovable owner — queueing this row and stamping the
    // queue would adopt them onto this account. Discard them
    // named first; only this account's row enters the queue.
    if (existingOwner == null && _store.pendingScrobbles.isNotEmpty) {
      await _discardLegacyPending(box);
    }
    await _store.queueScrobble(
      malId: malId,
      title: title,
      episode: episode,
      kind: kind,
      novel: novel,
    );
    // S66: stamp the queue owner so a later flush under a
    // different account is refused (see flushPending).
    if (owner != null) {
      await box.put(_pendingOwnerKey, owner.value);
    }
    return _Scrobble.failed;
  }

  /// S69: held rows keyed by owner viewer id (string keys so
  /// the map survives Hive round-trips unchanged).
  /// S70: parse tolerantly — a corrupt row (wrong field
  /// types, non-map row, non-list owner entry) is excluded
  /// and counted in [corrupt] for named discard by the
  /// caller that writes; it must never throw a cast and
  /// poison every flush (flushPending has no catch).
  ({Map<String, List<Map<String, dynamic>>> held, int corrupt})
      _heldByOwner(_AniListSvcBox box) {
    final raw = box.get(_pendingHeldKey);
    if (raw == null) return (held: {}, corrupt: 0);
    if (raw is! Map) return (held: {}, corrupt: 1);
    var corrupt = 0;
    final held = <String, List<Map<String, dynamic>>>{};
    for (final e in raw.entries) {
      if (e.value is! List) {
        corrupt++;
        continue;
      }
      final rows = <Map<String, dynamic>>[];
      for (final r in e.value as List) {
        if (r is Map &&
            _svcRowInt(r['episode']) != null &&
            (r['malId'] == null || _svcRowInt(r['malId']) != null) &&
            (r['title'] == null || r['title'] is String) &&
            (r['kind'] == null || r['kind'] is String) &&
            (r['novel'] == null || r['novel'] is bool)) {
          // S90: double integral dipulihkan int persis pola
          // _cleanPendingRow store, bukan corrupt dibuang.
          rows.add(Map<String, dynamic>.from(r)
            ..['episode'] = _svcRowInt(r['episode'])
            ..['malId'] = _svcRowInt(r['malId']));
        } else {
          corrupt++;
        }
      }
      held['${e.key}'] = rows;
    }
    return (held: held, corrupt: corrupt);
  }

  Future<void> _countHeldCorrupt(_AniListSvcBox box, int corrupt) async {
    if (corrupt <= 0) return;
    final prev = box.get(_pendingHeldCorruptKey);
    await box.put(
        _pendingHeldCorruptKey, (prev is int ? prev : 0) + corrupt);
  }

  Future<void> _writeHeld(
    _AniListSvcBox box,
    Map<String, List<Map<String, dynamic>>> held,
  ) async {
    held.removeWhere((_, rows) => rows.isEmpty);
    if (held.isEmpty) {
      await box.delete(_pendingHeldKey);
    } else {
      await box.put(_pendingHeldKey, held);
    }
  }

  // Same identity as the store queue: kind/novel + malId or
  // title, so a held row dedupes exactly like a queued row.
  static String _heldKey(
    MalId? malId,
    String? title,
    MediaKind kind,
    bool novel,
  ) =>
      '${kind.name}${novel ? ':novel' : ''}:'
      '${malId != null ? 'mal:$malId' : 'title:${(title ?? '').toLowerCase()}'}';

  static String _heldRowKey(Map<String, dynamic> r) => _heldKey(
        MalId.fromNullable(r['malId'] is int ? r['malId'] as int : null),
        r['title'] is String ? r['title'] as String : null,
        mediaKindFromName(r['kind'] is String ? r['kind'] as String : null),
        r['novel'] is bool ? r['novel'] as bool : false,
      );

  Future<void> _holdPending(
    _AniListSvcBox box,
    int owner, {
    MalId? malId,
    String? title,
    required int episode,
    required MediaKind kind,
    required bool novel,
  }) async {
    final parsed = _heldByOwner(box);
    final held = parsed.held;
    final rows = held.putIfAbsent('$owner', () => []);
    final key = _heldKey(malId, title, kind, novel);
    final i = rows.indexWhere((r) => _heldRowKey(r) == key);
    final entry = {
      'malId': malId,
      'title': title,
      'episode': episode,
      'kind': kind.name,
      'novel': novel,
    };
    if (i >= 0) {
      if ((rows[i]['episode'] as int? ?? 0) >= episode) return;
      rows[i] = entry;
    } else {
      rows.add(entry);
    }
    var dropped = 0;
    while (rows.length > _pendingHeldCap) {
      rows.removeAt(0);
      dropped++;
    }
    await _writeHeld(box, held);
    await _countHeldCorrupt(box, parsed.corrupt);
    if (dropped > 0) {
      final prev = box.get(_pendingHeldDroppedKey);
      await box.put(
          _pendingHeldDroppedKey, (prev is int ? prev : 0) + dropped);
    }
  }

  Future<void> _removeHeld(
    _AniListSvcBox box,
    int owner, {
    MalId? malId,
    String? title,
    required MediaKind kind,
    required bool novel,
  }) async {
    final parsed = _heldByOwner(box);
    final held = parsed.held;
    final rows = held['$owner'] ?? <Map<String, dynamic>>[];
    final key = _heldKey(malId, title, kind, novel);
    final before = rows.length;
    rows.removeWhere((r) => _heldRowKey(r) == key);
    if (rows.length != before || parsed.corrupt > 0) {
      await _writeHeld(box, held);
      await _countHeldCorrupt(box, parsed.corrupt);
    }
  }

  /// S69: promote [viewer]'s held rows into the main queue.
  /// Only when the main queue is empty or already this
  /// viewer's — a foreign-owned queue is left untouched and
  /// the held rows stay held. Legacy unstamped main rows are
  /// discarded named first (S68), never adopted by promotion.
  Future<void> _promoteHeld(_AniListSvcBox box, int viewer) async {
    final parsed = _heldByOwner(box);
    final held = parsed.held;
    final rows = held['$viewer'];
    if (rows == null || rows.isEmpty) {
      // S70: clear+count corrupt rows even with nothing valid
      // to promote, so they cannot poison later flushes.
      if (parsed.corrupt > 0) {
        await _writeHeld(box, held);
        await _countHeldCorrupt(box, parsed.corrupt);
      }
      return;
    }
    final owner = box.get(_pendingOwnerKey);
    if (owner is int && owner != viewer) return;
    if (owner == null && _store.pendingScrobbles.isNotEmpty) {
      await _discardLegacyPending(box);
    }
    for (final r in rows) {
      final episode = r['episode'] as int?;
      if (episode == null) continue;
      await _store.queueScrobble(
        malId: MalId.fromNullable(r['malId'] as int?),
        title: r['title'] as String?,
        episode: episode,
        kind: mediaKindFromName(r['kind'] as String?),
        novel: r['novel'] as bool? ?? false,
      );
    }
    held.remove('$viewer');
    await _writeHeld(box, held);
    await _countHeldCorrupt(box, parsed.corrupt);
    if (_store.pendingScrobbles.isNotEmpty) {
      await box.put(_pendingOwnerKey, viewer);
    }
  }

  /// S68: discard legacy unstamped pending rows by name.
  /// Rows queued before the S66 owner stamp carry only
  /// malId/title/episode — nothing that proves which account
  /// queued them — so no adoption is safe. Each row is
  /// removed through the store and the discard is counted
  /// under [_pendingLegacyDiscardedKey] for observability.
  Future<void> _discardLegacyPending(_AniListSvcBox box) async {
    final rows = _store.pendingScrobbles;
    if (rows.isEmpty) return;
    for (final p in rows) {
      await _store.removePending(
        malId: MalId.fromNullable(p['malId'] as int?),
        title: p['title'] as String?,
        kind: mediaKindFromName(p['kind'] as String?),
        novel: p['novel'] as bool? ?? false,
      );
    }
    final prev = box.get(_pendingLegacyDiscardedKey);
    await box.put(
        _pendingLegacyDiscardedKey, (prev is int ? prev : 0) + rows.length);
  }

  /// Retry any queued scrobbles (called on launch + after connect). Silent.
  /// Replays each row against ITS OWN [MediaKind] (a manga scrobble that
  /// failed offline must replay as manga, not silently default to anime —
  /// [mediaKindFromName] reads a pre-kind-field row as anime, same as before)
  /// and its own [novel] bit — a novel that failed offline must resolve by
  /// the format:NOVEL search again, not fall back to plain manga.
  bool _flushingPending = false;

  Future<void> flushPending() async {
    // S67: concurrent flushes (launch + connect + hub retry)
    // iterated the same rows and double-sent mutations.
    if (_flushingPending) return;
    _flushingPending = true;
    try {
      await _flushPendingOnce();
    } finally {
      _flushingPending = false;
    }
  }

  Future<void> _flushPendingOnce() async {
    if (!isConnected) return;
    // S69: this viewer's held rows join the main queue first
    // (only if it is free or already theirs); another
    // viewer's held rows are never touched here.
    final activeViewer = _store.viewerId?.value;
    if (activeViewer != null) {
      await _promoteHeld(_svcBox, activeViewer);
    }
    final rows = _store.pendingScrobbles;
    if (rows.isEmpty) return;
    // S66: the queue is scoped to the viewer that queued it.
    // A queue stamped for another account is left untouched —
    // never flushed onto whoever connected next. S68: a legacy
    // unstamped queue (pre-S66 rows) carries no proof of its
    // owner — adopting it onto the current viewer repeats the
    // stamp bug in migration form, so it is discarded named
    // (counted in the box), never flushed.
    final box = _svcBox;
    final owner = box.get(_pendingOwnerKey);
    final viewer = _store.viewerId?.value;
    if (owner is int && owner != viewer) return;
    if (owner == null) {
      await _discardLegacyPending(box);
      return;
    }
    final generation = _loginGeneration;
    for (final p in rows) {
      if (generation != _loginGeneration ||
          _store.viewerId?.value != viewer) {
        break;
      }
      final episode = p['episode'] as int?;
      if (episode == null) continue;
      final r = await _scrobbleResolved(
        malId: MalId.fromNullable(p['malId'] as int?),
        title: p['title'] as String?,
        episode: episode,
        kind: mediaKindFromName(p['kind'] as String?),
        novel: p['novel'] as bool? ?? false,
        expectedGeneration: generation,
      );
      // failed: still offline — retry next time. stale: the
      // account changed mid-flush — remaining rows stay queued
      // for their owner, never recaptured by the new session.
      if (r == _Scrobble.failed || r == _Scrobble.stale) break;
    }
  }

  // ── List status (from the "Add to List" sheet) ──────────────────────────────

  /// Set the AniList list status for an anime ([malId] or [title]). COMPLETED
  /// also pushes progress to the total. Best-effort.
  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) return;
    final generation = _loginGeneration; // S63: write-path marker
    final media = await _resolveMedia(malId, title, kind, false, generation);
    if (media == null) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'AniList status write aborted: account changed',
          transient: true);
    }
    final total = media.total;
    if (status == WatchStatus.completed && total != null && total > 0) {
      final ok = await _api.saveProgress(
        mediaId: MediaId(media.id),
        progress: total,
        status: 'COMPLETED',
      );
      // S65: mark inside the generation guard (see scrobble).
      if (ok && generation == _loginGeneration) {
        await _store.setScrobbledProgress(MediaId(media.id), total);
      }
      if (!ok) {
        throw const TrackerWriteException('AniList rejected the status write',
            transient: true);
      }
    } else {
      final ok =
          await _api.saveStatus(mediaId: MediaId(media.id), status: status.anilist);
      if (!ok) {
        throw const TrackerWriteException('AniList rejected the status write',
            transient: true);
      }
    }
  }

  /// Mark an anime as CURRENT (Watching) the moment playback starts — so it
  /// appears on AniList immediately, before any episode crosses the 92% scrobble
  /// threshold. Does not touch progress (the per-episode scrobbler owns that)
  /// and won't flip an already-completed title back to Watching on a re-open.
  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected || !autoSync) return;
    if (malId == null && (title == null || title.trim().isEmpty)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final media = await _resolveMedia(malId, title, kind, false, generation);
    if (media == null) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'AniList markWatching aborted: account changed',
          transient: true);
    }
    final total = media.total;
    if (total != null && total > 0 &&
        _store.scrobbledProgress(MediaId(media.id)) >= total) {
      return; // already completed — don't downgrade to Watching
    }
    final ok = await _api.saveStatus(mediaId: MediaId(media.id), status: 'CURRENT');
    ErrorReporting.debug('markWatching (mal=$malId title="$title") -> $ok', context: 'AniList');
    if (!ok) {
      throw const TrackerWriteException('AniList rejected markWatching',
          transient: true);
    }
  }

  // ── Library read-back (for the My List tracker switcher) ────────────────────

  /// Read the connected user's full AniList library as metadata stubs +
  /// status — the anime list AND the manga list (which is where AniList keeps
  /// light novels too; [parseAniListCollection] splits them back out).
  /// Best-effort: `[]` when disconnected or on ANY error (never throws).
  @override
  Future<List<TrackerListItem>> fetchList() async {
    final user = _store.viewerName;
    if (!isConnected || user == null || user.isEmpty) return const [];
    // S63: capture generation + token up front (fetchEntry S62
    // shape) — the token used to be read lazily at request
    // time, so a swap before the request read the new
    // account's library and a swap mid-request returned the
    // old one; a same-value re-login passed value-only guards.
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    if (tokenUsed == null || tokenUsed.isEmpty) return const [];
    bool stillCurrent() =>
        generation == _loginGeneration && _store.token == tokenUsed;
    await _seedTitleLanguageOnce();
    if (!stillCurrent()) return const [];
    // Each kind is fetched + caught independently, so a failing manga read
    // can't take the anime list down with it.
    final both = await Future.wait([
      _fetchListOf(MediaKind.anime, user, tokenUsed),
      _fetchListOf(MediaKind.manga, user, tokenUsed),
    ]);
    if (!stillCurrent()) return const [];
    return [...both[0], ...both[1]];
  }

  /// Adopt the AniList account's title language, for accounts that were
  /// already signed in when the setting arrived.
  ///
  /// Seeding at sign-in alone would never reach them — [AniListApi.viewer] is
  /// called once, on connect. Guarded on the pref never having been chosen, so
  /// this is one extra request exactly once per install, and none afterwards.
  bool _titleLanguageSeeded = false;
  Future<void> _seedTitleLanguageOnce() async {
    if (_titleLanguageSeeded) return;
    if (!sl.isRegistered<MetadataProviderPrefs>()) return;
    final prefs = sl<MetadataProviderPrefs>();
    if (prefs.titleLanguageChosen) {
      _titleLanguageSeeded = true; // nothing to adopt, and never ask again
      return;
    }
    // S67: generation+token guard — a swap during the viewer
    // read must not seed the new account's language (or mark
    // seeding done) from the old session's fetch.
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    try {
      final lang = (await _api.viewer())?.titleLanguage;
      if (generation != _loginGeneration || _store.token != tokenUsed) {
        return;
      }
      if (lang != null) await prefs.seedTitleLanguage(lang);
      _titleLanguageSeeded = true;
    } catch (_) {
      // Offline or AniList down — leave it unseeded and retry next load.
    }
  }

  Future<List<TrackerListItem>> _fetchListOf(
      MediaKind kind, String user, String tokenUsed) async {
    try {
      final res = await _dio.post<dynamic>(
        'https://graphql.anilist.co',
        data: {
          'query': mediaListCollectionQuery(kind),
          'variables': {'u': user},
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Authorization': 'Bearer $tokenUsed',
          },
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      return parseAniListCollection(res.data, kind);
    } catch (_) {
      return const [];
    }
  }

  /// Remove an anime from the user's AniList list (when removed from My List).
  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) return;
    final generation = _loginGeneration; // S63: see updateEntry
    // A pinned id wins over title/malId resolution — same precedence as
    // fetchEntry, so a corrected match is deleted instead of the guess.
    final mediaId = int.tryParse(pinnedId ?? '') ??
        (await _resolveMedia(malId, title, kind, false, generation))?.id;
    if (mediaId == null) return;
    // S63: recheck in the same synchronous segment that
    // invokes deleteEntry (the API layer reads the token in
    // its first synchronous segment).
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'AniList removal aborted: account changed',
          transient: true);
    }
    final ok = await _api.deleteEntry(MediaId(mediaId));
    if (!ok) {
      throw const TrackerWriteException('AniList rejected the removal',
          transient: true);
    }
    // S65: never reset the new owner's mark for a stale removal.
    if (generation == _loginGeneration) {
      await _store.setScrobbledProgress(MediaId(mediaId), 0);
    }
  }

  // ── Custom lists (AniList only) ─────────────────────────────────────────

  /// The custom lists this user has defined, in their own order.
  ///
  /// Deliberately NOT on the [Tracker] interface: MAL's API has no such
  /// concept and Simkl's lists are a fixed set, so putting it there would mean
  /// two trackers implementing a permanent no-op — and every test fake growing
  /// a method for a feature one tracker has. Callers ask for it with an
  /// `is AniListService` check instead.
  Future<List<String>> customListNames({
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) return const [];
    // S64: generation+token marker (review63 jarum64).
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    bool stillCurrent() =>
        generation == _loginGeneration && _store.token == tokenUsed;
    try {
      final names =
          await _api.customListNames(kind, stillCurrent: stillCurrent);
      return stillCurrent() ? names : const [];
    } catch (_) {
      return const [];
    }
  }

  /// Create a custom list on the user's AniList account and return the new
  /// full set, or null on failure.
  ///
  /// The underlying field is the whole array, so the API layer reads before it
  /// writes — see [AniListApi.addCustomList]. Getting this wrong deletes
  /// someone's lists, so failures return null rather than guessing.
  Future<List<String>?> createCustomList(
    String name, {
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) return null;
    // S64: generation+token marker threaded into the _api
    // read-write so the mutation itself fails closed.
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    bool stillCurrent() =>
        generation == _loginGeneration && _store.token == tokenUsed;
    try {
      final names = await _api.addCustomList(kind, name,
          stillCurrent: stillCurrent);
      return stillCurrent() ? names : null;
    } catch (e) {
      ErrorReporting.debug('createCustomList failed: $e', context: 'AniList');
      return null;
    }
  }

  /// Put a title into exactly [names] — AniList treats this as the whole
  /// membership, so a name left out is removed from that list.
  ///
  /// The media is resolved the same way every other write here resolves it, so
  /// a caller only needs what it already has.
  Future<bool> setCustomLists({
    MalId? malId,
    String? title,
    EntityId? pinnedId,
    required List<String> names,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) return false;
    final generation = _loginGeneration; // S63: see updateEntry
    final mediaId = int.tryParse(pinnedId ?? '') ??
        (await _resolveMedia(malId, title, kind, false, generation))?.id;
    if (mediaId == null) {
      ErrorReporting.debug('[AniList] setCustomLists: could not resolve media '
          '(malId=$malId title="$title")');
      return false;
    }
    if (generation != _loginGeneration) return false; // S63
    final tokenUsed = _store.token;
    bool stillCurrent() =>
        generation == _loginGeneration && _store.token == tokenUsed;
    try {
      final ok = await _api.saveCustomLists(MediaId(mediaId), names,
          stillCurrent: stillCurrent);
      // S67: a swap mid-mutation must not report stale success
      // as the current account's.
      return ok && stillCurrent();
    } catch (e) {
      ErrorReporting.debug('setCustomLists failed: $e', context: 'AniList');
      return false;
    }
  }

  // ── Single-entry read/write + search (sync sheet + match-fixer) ─────────────

  @override
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    if (!isConnected) return null;
    // S62: capture generation + token up front — this read used
    // to capture nothing and the API layer reads the token
    // lazily at request time, so a swap before the request read
    // the new account's entry for the old account's sheet and a
    // swap mid-request returned the old entry. Generation also
    // catches a same-value re-login. Token is read through the
    // store's getter only; anilist_store itself is untouched.
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    if (tokenUsed == null || tokenUsed.isEmpty) return null;
    bool stillCurrent() =>
        generation == _loginGeneration && _store.token == tokenUsed;
    final mediaId =
        int.tryParse(pinnedId ?? '') ??
        (await _resolveMedia(malId, title, kind, novel, generation))?.id;
    if (mediaId == null || !stillCurrent()) return null;
    final m = await _api.mediaEntry(MediaId(mediaId), kind: kind);
    if (m == null || !stillCurrent()) return null;
    final entry = m['mediaListEntry'];
    final na = m['nextAiringEpisode'];
    final airAt = (na is Map) ? _svcInt(na['airingAt']) : null;
    final rawScore = (entry is Map) ? _svcDouble(entry['score']) : null;
    final t = m['title'];
    return TrackerEntry(
      trackerName: displayName,
      onList: entry is Map,
      isPrivate: entry is Map && entry['private'] == true,
      url: WebUrl('https://anilist.co/'
          '${kind == MediaKind.manga ? 'manga' : 'anime'}/$mediaId'),
      title: aniListTitle(t, titleLanguagePref),
      status: (entry is Map)
          ? watchStatusFromAniList(_svcStr(entry['status']))
          : null,
      score: (rawScore == null || rawScore == 0) ? null : rawScore,
      progress: (entry is Map) ? _svcInt(entry['progress']) : null,
      // Only one of these two is ever selected by the query per [kind], so
      // the field that wasn't asked for is simply absent from the response.
      maxEpisodes: _svcInt(m['episodes']),
      chapters: _svcInt(m['chapters']),
      nextAiringEpisode: (na is Map) ? _svcInt(na['episode']) : null,
      nextAiringAt: airAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(airAt * 1000),
    );
  }

  @override
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!isConnected) {
      throw const TrackerWriteException('AniList is disconnected',
          transient: true);
    }
    // S63: generation marker for the write path — a same-value
    // re-login during resolution must not let this write land
    // under the new session (value-only guards pass it).
    final generation = _loginGeneration;
    final mediaId =
        int.tryParse(pinnedId ?? '') ??
        (await _resolveMedia(malId, title, kind, false, generation))?.id;
    if (mediaId == null) {
      throw const TrackerWriteException('AniList entry not found',
          transient: false);
    }
    // S63: recheck in the same synchronous segment that
    // invokes saveEntry (the API layer reads the token in its
    // first synchronous segment).
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'AniList update aborted: account changed',
          transient: true);
    }
    final ok = await _api.saveEntry(
      mediaId: MediaId(mediaId),
      status: status?.anilist,
      isPrivate: isPrivate,
      progress: progress,
      scoreRaw: score == null ? null : (score * 10).round().clamp(0, 100),
    );
    if (!ok) {
      throw const TrackerWriteException('AniList rejected the entry update',
          transient: true);
    }
    // Keep the scrobbler's high-water mark in step with a manual progress edit,
    // so auto-scrobble won't later "undo" it or re-push an older episode.
    // S65: mark inside the generation guard (see scrobble).
    if (ok && progress != null && generation == _loginGeneration) {
      await _store.setScrobbledProgress(MediaId(mediaId), progress);
    }
  }

  /// [novelFormat] narrows a [MediaKind.manga] search to light novels only
  /// (`format_in: [NOVEL]`) — not part of the [Tracker] interface, so it's
  /// only reachable by callers holding a concrete [AniListService]. Ignored
  /// for anime.
  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
    bool novelFormat = false,
  }) async {
    // AniList indexes anime and manga only. Answering a movie/TV query from
    // its anime catalogue would hand back confident nonsense, so decline.
    if (kind == MediaKind.movie || kind == MediaKind.tv) return const [];
    if (query.trim().isEmpty) return const [];
    // S64: search marker — stale results fail closed.
    final generation = _loginGeneration;
    final tokenUsed = _store.token;
    final results = await _api.searchMedia(
      query,
      kind: kind,
      novelFormat: novelFormat,
    );
    if (generation != _loginGeneration || _store.token != tokenUsed) {
      return const [];
    }
    // S90 jarum90: id search hanya num integral positif
    // (pola _svcId) — stringify mentah membuat EntityId
    // 'null'/'12.5'/'-3'/'55' yang tidak pernah ter-resolve.
    return [
      for (final m in results)
        if (_svcId(m['id']) case final int id)
          TrackerSearchResult(
            trackerName: displayName,
            id: EntityId('$id'),
            title: _bestTitle(m['title']),
            cover: ImageUrl.fromNullable((m['coverImage'] is Map)
                ? _svcStr((m['coverImage'] as Map)['medium'])
                : null),
            subtitle: _searchSubtitle(m),
            maxEpisodes: _svcInt(m['episodes']),
          ),
    ];
  }

  static String _bestTitle(Object? t) =>
      aniListTitle(t, titleLanguagePref) ?? 'Unknown';

  static String? _searchSubtitle(Map m) {
    final format = _svcStr(m['format'])?.replaceAll('_', ' ');
    final year = _svcInt(m['seasonYear']);
    final parts = [
      if (format != null && format.isNotEmpty) format,
      if (year != null) '$year',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  // ── Session export/import (TV relay) ────────────────────────────────────

  @override
  Map<String, dynamic>? exportSession() => _store.exportSession();

  @override
  Future<void> importSession(Map<String, dynamic> session) async {
    // S43: import cancels a pending connect (mark spent, late
    // links ignored); a disconnect during the store's
    // sequential puts aborts it — imported values that landed
    // after the purge are removed per-key by value match,
    // without touching anilist_store (RB5 territory).
    final generation = ++_loginGeneration;
    _connecting = null;
    _callbackClaimed = true;
    // S46: capture this attempt's pending + mark synchronously
    // (the S45 disconnect pattern) instead of resolving
    // whatever _pending holds when this line runs.
    final pending = _pending;
    final mark = _connectMark;
    _resolvePendingFor(pending, false);
    await _clearConnectMarkIf(mark);
    await _store.importSession(session);
    if (generation != _loginGeneration) {
      final box = _svcBox;
      for (final k in const [
        'accessToken',
        'expiresAt',
        'viewerId',
        'viewerName',
        'viewerAvatar',
      ]) {
        if (session[k] != null && box.get(k) == session[k]) {
          await box.delete(k);
        }
      }
      notifyListeners();
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }
}
