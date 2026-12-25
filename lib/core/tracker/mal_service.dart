import 'dart:async';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';

import '../environment.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../platform/apple_tv.dart';
import 'tracker.dart';
import 'tracker_avatar_url.dart';
import 'tracker_login_bridge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// MAL's list-endpoint root for [kind] — `anime` or `manga` (novels are
/// filed under manga on MAL; there's no separate novel list).
String malRoot(MediaKind kind) => kind == MediaKind.manga ? 'manga' : 'anime';

/// MAL's total-count field for [kind].
String malTotalField(MediaKind kind) =>
    kind == MediaKind.manga ? 'num_chapters' : 'num_episodes';

/// MAL's `my_list_status` progress WRITE field for [kind] (the PATCH body
/// key). For manga this is also the read name; for anime it is NOT — MAL's
/// anime API is asymmetric (see [malProgressReadField]).
String malProgressField(MediaKind kind) =>
    kind == MediaKind.manga ? 'num_chapters_read' : 'num_watched_episodes';

/// MAL's `my_list_status` progress READ field for [kind] (the field name in
/// a GET response). Manga shares the write name (`num_chapters_read`); anime
/// does NOT — the response uses `num_episodes_watched`, not
/// `num_watched_episodes`. Collapsing these into one builder is exactly the
/// bug that regressed anime progress reads.
String malProgressReadField(MediaKind kind) =>
    kind == MediaKind.manga ? 'num_chapters_read' : 'num_episodes_watched';

/// Path (relative to `_api`) for the title-search a resolver hits
/// (`_resolve`/`_resolveManga`). Pure + exposed so a test can pin the anime
/// text byte-for-byte — same golden-string technique Task 15 used for
/// AniList's queries.
String malSearchPath(MediaKind kind, String title) =>
    '${malRoot(kind)}?q=${Uri.encodeComponent(title)}&limit=1&fields=${malTotalField(kind)}';

/// Path for the by-id total-count lookup (`_totalEpisodes`/`_totalChapters`).
String malTotalPath(MediaKind kind, EntityNumericId id) =>
    '${malRoot(kind)}/$id?fields=${malTotalField(kind)}';

/// Path for the single-entry read ([MalService.fetchEntry]).
String malEntryPath(MediaKind kind, EntityNumericId id) =>
    '${malRoot(kind)}/$id?fields=${malTotalField(kind)},my_list_status';

/// Path for the match-fixer search ([MalService.searchEntries]).
String malSearchEntriesPath(MediaKind kind, String query) =>
    '${malRoot(kind)}?q=${Uri.encodeComponent(query)}&limit=12'
    '&fields=${malTotalField(kind)},media_type,start_season,main_picture';

/// Path for a write/delete against `my_list_status` (`_patch`/`removeFromList`).
String malListStatusPath(MediaKind kind, EntityNumericId id) =>
    '${malRoot(kind)}/$id/my_list_status';

/// Path for the whole-library read-back ([MalService.fetchList]) — MAL's
/// `animelist`/`mangalist` user endpoints. Same envelope for both
/// (`data[].node` + `data[].list_status` + `paging.next`); what differs is
/// the total-count field ([malTotalField]) and, for manga only, `media_type`
/// — the field that tells a light novel apart from a manga. Anime doesn't
/// select `media_type`, so its request stays byte-identical.
String malUserListPath(MediaKind kind) =>
    'users/@me/${malRoot(kind)}list'
    '?fields=list_status,${malTotalField(kind)},main_picture'
    '${kind == MediaKind.manga ? ',media_type' : ''}&limit=1000&nsfw=true';

/// Map a MAL `list_status.status` to our [WatchStatus] (null → skip). Handles
/// both the anime strings (`watching`/`plan_to_watch`) and the manga ones
/// (`reading`/`plan_to_read`) — the shared values (`completed`/`on_hold`/
/// `dropped`) are spelled the same on both lists.
// S100 jarum100: status ' Watching '/'COMPLETED' entri
// dibuang senyap — definisi enum kanonik S99.
WatchStatus? malWatchStatus(String? status) =>
    switch (trackerEnumText(status)) {
  'watching' || 'reading' => WatchStatus.watching,
  'plan_to_watch' || 'plan_to_read' => WatchStatus.planning,
  'completed' => WatchStatus.completed,
  'on_hold' => WatchStatus.paused,
  'dropped' => WatchStatus.dropped,
  _ => null,
};

/// Which [ProviderType] a MAL manga-list node with this `media_type` belongs
/// to. MAL has no novel list — light novels sit on the manga list and are only
/// distinguishable by `media_type`, so without this split novel mode is empty.
/// Anything else (`manga`, `manhwa`, `one_shot`, an unknown value, or a null
/// when the field wasn't selected) is treated as manga: a wrong-but-visible
/// bucket beats a silently dropped entry.
ProviderType malProviderType(MediaKind kind, String? mediaType) {
  if (kind != MediaKind.manga) return ProviderType.anime;
  // S99 jarum99: ' novel '/'LIGHT_NOVEL' jatuh ke manga
  // (mode novel kosong) — definisi enum kanonik.
  final t = trackerEnumText(mediaType);
  return (t == 'novel' || t == 'light_novel')
      ? ProviderType.novel
      : ProviderType.manga;
}

/// Parse ONE page of a MAL user-list response into library stubs. Pure +
/// top-level so a test can feed it a recorded response without a live API.
///
/// Progress is read with [malProgressReadField], NOT [malProgressField] — for
/// anime MAL answers with `num_episodes_watched` while accepting
/// `num_watched_episodes` on a write, and reading with the write name silently
/// nulls every user's progress.
List<TrackerListItem> parseMalListPage(Object? body, MediaKind kind) {
  if (body is! Map) return const [];
  final data = body['data'];
  if (data is! List) return const [];
  final progressField = malProgressReadField(kind);
  final out = <TrackerListItem>[];
  for (final e in data) {
    if (e is! Map) continue;
    // S93 jarum93: cast mentah String membunuh SELURUH
    // halaman, id pecahan dipotong/negatif lolos — guard
    // per-baris satu definisi, baris rusak dibuang saja.
    final node = e['node'] is Map ? e['node'] as Map : null;
    final ls = e['list_status'] is Map ? e['list_status'] as Map : null;
    if (node == null || ls == null) continue;
    final id = trackerPositiveId(node['id']);
    if (id == null) continue;
    final status =
        malWatchStatus(ls['status'] is String ? ls['status'] as String : null);
    if (status == null) continue;
    final pic = node['main_picture'] is Map
        ? node['main_picture'] as Map
        : null;
    // S96 jarum96: cover bukan-url tidak memblokir
    // fallback medium — satu definisi http(s) berhost.
    final cover =
        trackerHttpUrlText(pic?['large']) ?? trackerHttpUrlText(pic?['medium']);
    // S95 jarum95: score Infinity/11 lolos score>0.
    final score = trackerScore10(ls['score']);
    // MAL returns updated_at inside list_status by default, so this needs no
    // change to the request — it was simply being dropped.
    // S96 jarum96: updated_at num/Map tidak jadi
    // tanggal karangan — hanya String asli.
    final updated = trackerDateText(ls['updated_at']);
    out.add(
      TrackerListItem(
        updatedAt: updated,
        item: MediaItem(
          // Reading kinds get their own id namespace — MAL's anime and manga
          // id spaces overlap, so `tracker:mal:21` would otherwise name two
          // different titles.
          id: EntityId(kind == MediaKind.manga
              ? 'tracker:mal:manga:$id'
              : 'tracker:mal:$id'),
          // S99 jarum99: title list trim, spasi jadi kosong.
          title: trackerEntryTitleText(node['title']) ?? '',
          cover: ImageUrl.fromNullable(cover),
          type: malProviderType(
              kind,
              node['media_type'] is String
                  ? node['media_type'] as String
                  : null),
          malId: MalId(id),
          url: WebUrl(''),
          sourceId: SourceId(''),
        ),
        status: status,
        // Chapters read for manga/novel, episodes watched for anime.
        progress: trackerCountText(ls[progressField]),
        score: score,
        // The list request already selects the total ([malUserListPath]) —
        // read it instead of dropping it. MAL's list response carries no
        // next-airing field, so that one stays null here.
        totalEpisodes: trackerPositiveIdText(node[malTotalField(kind)]),
      ),
    );
  }
  return out;
}

/// jarum148: the mal box may already be open as a
/// typed box, or not open at all. A plain Hive.box call
/// then throws HiveError, aborting the S48 fail-closed
/// session reads (disconnected / defaults, never a cast
/// throw) and every write/delete. Only the untyped /
/// Object spellings can hold our mixed session values;
/// any other open type (or closed) reads as the caller's
/// default and writes/deletes are zero-write, foreign
/// box untouched.
class _MalBox {
  const _MalBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(MalService.boxName)) return null;
    try {
      return Hive.box<dynamic>(MalService.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(MalService.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(MalService.boxName);
    } on HiveError {
      return null;
    }
  }

  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _raw?.get(key, defaultValue: defaultValue) ?? defaultValue;

  Future<void> put(dynamic key, dynamic value) async {
    await _raw?.put(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _raw?.delete(key);
  }
}

/// MyAnimeList tracker. OAuth2 with PKCE (plain method, no client secret).
/// Access tokens expire (~31 days) so we persist the refresh token and renew
/// on demand. Anime is identified by its MAL id directly (or a title search
/// fallback). Writes go to `PATCH /v2/anime/{id}/my_list_status`.
class MalService extends ChangeNotifier implements Tracker {
  MalService(this._dio) {
    // app_links has no tvOS impl; TV connects trackers via phone QR pairing.
    if (isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _onLink(uri);
        })
        .catchError((_) {});
  }

  final Dio _dio;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  Completer<bool>? _pending;
  Future<bool>? _connecting;
  DateTime? _pendingSince;
  int _loginGeneration = 0;
  // S50: generation of the last disconnect, so an aborted
  // import can tell disconnect (delete) from a superseding
  // connect/import (restore the previous session).
  int _disconnectGeneration = 0;
  /// S44: generation whose callback is exchanging, not a global
  /// bool — a stale handler must neither block a reconnect's
  /// callback nor open the gate for its duplicate.
  int? _exchangingGeneration;
  final Set<String> _consumedCodes = <String>{};

  static const String boxName = 'mal';
  static const String _authBase = 'https://myanimelist.net/v1/oauth2';
  static const String _api = 'https://api.myanimelist.net/v2';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  _MalBox get _box => const _MalBox();

  @override
  String get displayName => 'MyAnimeList';

  @override
  bool get supportsReading => true; // MAL has a manga list (incl. light novels)

  @override
  // S48: persisted values are read type-safely — a malformed relay
  // import, downgrade residue or corrupt box must fail closed
  // (disconnected / defaults), never throw a cast error on read.
  bool get isConnected {
    final token = _box.get('accessToken');
    final viewer = _box.get('viewerName');
    // S49/S50: an empty or whitespace-only viewer/token is
    // no viewer/token (review48 jarum 2, review49 jarum 1).
    return token is String &&
        token.trim().isNotEmpty &&
        viewer is String &&
        viewer.trim().isNotEmpty;
  }

  @override
  String? get viewerName {
    final v = _box.get('viewerName');
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  @override
  ImageUrl? get viewerAvatar {
    final v = _box.get('viewerAvatar');
    return ImageUrl.fromNullable(cleanTrackerAvatarUrl(v));
  }

  @override
  bool get autoSync {
    final v = _box.get('autoSync');
    return v is bool ? v : true;
  }
  @override
  set autoSync(bool value) {
    _box.put('autoSync', value);
    notifyListeners();
  }

  // ── OAuth (PKCE) ────────────────────────────────────────────────────────────

  String _randomString(int len) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }

  @override
  Future<bool> connect() {
    // A second tap joins the login already in flight instead of
    // overwriting its verifier/state and orphaning the first caller.
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<bool> _connectOnce() async {
    final generation = ++_loginGeneration;
    final verifier = _randomString(96); // plain: challenge == verifier
    final state = _randomString(32);
    await _box.put('codeVerifier', verifier);
    // S44: never initiate a put for a cancelled attempt — it
    // could land after a reconnect's pair and overwrite it.
    if (generation != _loginGeneration) {
      await _clearLoginSecretsIf(
          verifier, state, 0); // mark not written yet
      return false;
    }
    await _box.put('state', state);
    // Persisted so a redirect that cold-starts the app (process killed
    // while the browser was in front) can still complete this login —
    // but only inside the window and only with the matching state.
    final startedAt = DateTime.now().millisecondsSinceEpoch;
    if (generation != _loginGeneration) {
      await _clearLoginSecretsIf(verifier, state, startedAt);
      return false;
    }
    await _box.put('loginStartedAt', startedAt);
    if (generation != _loginGeneration) {
      // S42: disconnected while the secrets were being
      // written — puts can land after disconnect's deletes,
      // so clear this attempt's pair/mark by value match
      // instead of leaving a live window behind.
      await _clearLoginSecretsIf(verifier, state, startedAt);
      return false;
    }
    final url = trackerAuthorizeUri('$_authBase/authorize', {
      'response_type': 'code',
      'client_id': '${Environment.malClientId}',
      'code_challenge': verifier,
      'code_challenge_method': 'plain',
      'state': state,
      'redirect_uri': '${Environment.malRedirectUri}',
    });
    // Pending BEFORE launching, so a redirect can never arrive at a
    // bridge that does not yet know a login is expected.
    final pending = Completer<bool>();
    _pending = pending;
    _pendingSince = DateTime.now();
    bool launched;
    try {
      launched = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false; // no browser / platform refusal: fail, don't throw
    }
    if (!launched) {
      await _clearLoginSecrets(generation);
      _resolvePendingFor(pending, false);
      return false;
    }
    try {
      return await pending.future.timeout(trackerLoginWindow);
    } catch (_) {
      // Timed out: retire the verifier/state so a delayed redirect is
      // ignored instead of exchanged, and fail the caller.
      await _clearLoginSecrets(generation);
      // Cancel an exchange still in flight past the window, so the
      // reported failure and the stored state cannot disagree.
      if (generation == _loginGeneration) _loginGeneration++;
      _resolvePendingFor(pending, false);
      return false;
    }
  }

  /// One-shot login secrets: deleted on accept, failure, timeout and
  /// disconnect. Generation-guarded so retiring an old attempt can never
  /// delete a newer attempt's verifier.
  /// Value-matched variant for a cancelled attempt: only
  /// this attempt's verifier/state/mark are removed, never a
  /// newer attempt's. Disconnect may have deleted the state
  /// before the mark put landed, so the mark is matched by
  /// its timestamp when no state is stored.
  Future<void> _clearLoginSecretsIf(
      String verifier, String state, int startedAt) async {
    // S43: per-key value match — an OR cleanup could delete a
    // newer attempt's verifier/state when only one key was ours.
    if (_box.get('codeVerifier') == verifier) {
      await _box.delete('codeVerifier');
    }
    if (_box.get('state') == state) await _box.delete('state');
    if (_box.get('loginStartedAt') == startedAt &&
        (_box.get('state') == null || _box.get('state') == state)) {
      await _box.delete('loginStartedAt');
    }
  }

  /// S42: undo this attempt's token store after a cancel —
  /// only the exact token it stored, never a newer session's.
  /// With no token stored, viewer keys are residue and go too.
  Future<void> _rollbackStoredToken(
    String token, {
    String? refresh,
    int? expiresAt,
    bool refreshLanded = false,
    bool expiresLanded = false,
  }) async {
    final stored = _box.get('accessToken');
    if (stored != token && stored != null) {
      // S43: a newer session owns the access token, but this
      // attempt's refresh/expires may have landed after it —
      // remove exactly those values, never the newer pair.
      // S55: only values this attempt provably wrote may be
      // rolled back, and expiresAt 0 (abort sentinel / a new
      // owner's no-expiry) is never deleted (review54 jarum 1).
      if (refreshLanded &&
          refresh != null &&
          _box.get('refreshToken') == refresh) {
        await _box.delete('refreshToken');
      }
      if (expiresLanded &&
          expiresAt != null &&
          expiresAt != 0 &&
          _box.get('expiresAt') == expiresAt) {
        await _box.delete('expiresAt');
      }
      return;
    }
    // S56 audit (pin-proven): with the token already gone
    // (disconnect cleared it), viewer keys may be a new
    // owner's — only delete them while this attempt's token
    // is still the stored one. Token keys are value-matched /
    // landed-flagged, never blind (review55 jarum 1 family;
    // S42 blind-delete residue).
    final captured = <String, Object?>{
      for (final k in const ['viewerName', 'viewerAvatar']) k: _box.get(k),
    };
    if (stored == token && _box.get('accessToken') == token) {
      await _box.delete('accessToken');
    }
    if (refreshLanded &&
        refresh != null &&
        _box.get('refreshToken') == refresh) {
      await _box.delete('refreshToken');
    }
    if (expiresLanded &&
        expiresAt != null &&
        expiresAt != 0 &&
        _box.get('expiresAt') == expiresAt) {
      await _box.delete('expiresAt');
    }
    if (stored == token) {
      for (final e in captured.entries) {
        if (e.value != null && _box.get(e.key) == e.value) {
          await _box.delete(e.key);
        }
      }
    }
    notifyListeners();
  }

  Future<void> _clearLoginSecrets(int generation) async {
    // S44: re-check before every delete — a disconnect+
    // reconnect between deletes must not lose its new pair
    // to this attempt's cleanup.
    for (final k in const ['codeVerifier', 'state', 'loginStartedAt']) {
      if (generation != _loginGeneration) return;
      await _box.delete(k);
    }
  }

  void _onLink(Uri uri) {
    if (uri.scheme != Environment.malRedirectScheme ||
        uri.host != Environment.malRedirectHost) {
      return;
    }
    _handleRedirect(uri);
  }

  Future<void> _handleRedirect(Uri uri) async {
    final decision = evaluateTrackerRedirect(
      uri: uri,
      expectedScheme: Environment.trackerRedirectScheme,
      expectedHost: '${Environment.malRedirectHost}',
      hasPendingLogin: _exchangingGeneration != _loginGeneration &&
          (_pending != null || _box.get('loginStartedAt') != null),
      pendingSince: _pendingSince ??
          trackerPendingSinceOrEpoch(
              _box.get('loginStartedAt'), DateTime.now()),
      now: DateTime.now(),
      requireState: true,
      expectedState:
          _box.get('state') is String ? _box.get('state') as String : null,
      consumedCodes: _consumedCodes,
    );
    // S44: bind every resolve below to THIS attempt's pending.
    final pending = _pending;
    final generation = _loginGeneration;
    if (!decision.accepted) {
      if (decision.failsPendingLogin) {
        await _clearLoginSecrets(generation);
        _resolvePendingFor(pending, false);
      }
      return;
    }
    final code = decision.code!;
    _rememberConsumed(code);
    _exchangingGeneration = generation;
    final rawVerifier = _box.get('codeVerifier');
    final verifier = rawVerifier is String ? rawVerifier : null;
    // One-shot: the verifier/state die before the exchange, so a replay
    // of this link (or a second delivery) has nothing left to spend.
    await _clearLoginSecrets(generation);
    if (verifier == null || verifier.isEmpty) {
      if (_exchangingGeneration == generation) {
        _exchangingGeneration = null;
      }
      _resolvePendingFor(pending, false);
      return;
    }
    try {
      final res = await _dio.post<dynamic>(
        '$_authBase/token',
        data: {
          'client_id': Environment.malClientId,
          'grant_type': 'authorization_code',
          'code': code,
          'code_verifier': verifier,
          'redirect_uri': Environment.malRedirectUri,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // Disconnect (or a newer login) during the exchange wins: never
      // store a token for a login that was cancelled underneath us.
      if (generation != _loginGeneration) {
        _resolvePendingFor(pending, false);
        return;
      }
      final stored = await _storeToken(res.data, generation);
      final expiresAt = stored?.expiresAt;
      if (expiresAt == null) {
        _resolvePendingFor(pending, false);
        return;
      }
      final token =
          ((res.data as Map)['access_token'] as String).trim();
      final rawRefresh = (res.data as Map)['refresh_token'];
      final refresh =
          rawRefresh is String && rawRefresh.trim().isNotEmpty
              ? rawRefresh.trim()
              : null;
      // S42: disconnect during the token write / viewer fetch
      // wins — roll back exactly this attempt's token.
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token,
            refresh: refresh,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        _resolvePendingFor(pending, false);
        return;
      }
      // A new token must not inherit the previous account's identity if
      // the viewer fetch fails.
      // S56: recheck between deletes (review55 jarum 1 family).
      await _box.delete('viewerName');
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token,
            refresh: refresh,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        _resolvePendingFor(pending, false);
        return;
      }
      await _box.delete('viewerAvatar');
      await _fetchViewer(generation);
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token,
            refresh: refresh,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        _resolvePendingFor(pending, false);
        return;
      }
      notifyListeners();
      _resolvePendingFor(pending, viewerName != null);
    } catch (_) {
      _resolvePendingFor(pending, false);
    } finally {
      if (_exchangingGeneration == generation) {
        _exchangingGeneration = null;
      }
    }
  }

  void _rememberConsumed(String code) {
    _consumedCodes.add(code);
    while (_consumedCodes.length > 4) {
      _consumedCodes.remove(_consumedCodes.first);
    }
  }

  /// S44: resolve only [pending] itself; clear the slot only
  /// when it still holds that same completer.
  void _resolvePendingFor(Completer<bool>? pending, bool ok) {
    if (pending == null) return;
    if (identical(_pending, pending)) {
      _pending = null;
      _pendingSince = null;
    }
    if (!pending.isCompleted) pending.complete(ok);
  }

  /// Stores the pair; returns the expiresAt written (S43, so a
  /// rollback can value-match it), or null when no usable token.
  /// S55: refreshLanded/expiresLanded mark which residue writes
  /// landed before a cancel aborted the store (review54 jarum 1).
  Future<({int expiresAt, bool refreshLanded, bool expiresLanded})?>
      _storeToken(dynamic data, int generation) async {
    if (data is! Map) return null;
    // S52: a padded/whitespace network token is normalised at
    // the store boundary like import (S51); whitespace-only is
    // no token and must never overwrite a stored session.
    final rawAccess = data['access_token'];
    final access = rawAccess is String ? rawAccess.trim() : null;
    if (access == null || access.isEmpty) return null;
    // S53: mistyped expires_in (string/bool) must not throw a
    // cast error and kill the store (review52 jarum 3 family).
    // S54: bounded expires_in (review53 jarum 3): negative or
    // absurd values fall back to the 30-day default instead of
    // a past/overflowed deadline. Cap 10 years.
    // S55: fractional 0<x<1 is invalid too — toInt() made it a
    // now deadline and a refresh loop on every call (review54
    // jarum 2). Invalid/absent keeps the bounded 30-day
    // default; the API 401 stays the final guard.
    final rawExpiresIn = data['expires_in'];
    final expiresIn = rawExpiresIn is num &&
            rawExpiresIn.isFinite &&
            rawExpiresIn >= 1 &&
            rawExpiresIn <= 315576000
        ? rawExpiresIn.toInt()
        : 2592000;
    final expiresAt =
        DateTime.now().millisecondsSinceEpoch + expiresIn * 1000;
    await _box.put('accessToken', access);
    // S54: cancel during the access put aborts residue writes
    // so a new owner's refresh/expires survive (jarum 2).
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: false, expiresLanded: false);
    }
    final rawRefresh = data['refresh_token'];
    await _box.put(
        'refreshToken',
        rawRefresh is String && rawRefresh.trim().isNotEmpty
            ? rawRefresh.trim()
            : null);
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: true, expiresLanded: false);
    }
    await _box.put('expiresAt', expiresAt);
    return (expiresAt: expiresAt, refreshLanded: true, expiresLanded: true);
  }

  /// A valid access token, refreshing if expired. Null if not connectable.
  Future<String?> _validToken() async {
    final rawToken = _box.get('accessToken');
    final token = rawToken is String ? rawToken.trim() : null;
    if (token == null || token.isEmpty) return null;
    final rawExpiry = _box.get('expiresAt');
    // S51: absurd expiry in an old box (int64-max) is expired,
    // never valid forever (review50 jarum 3).
    final expiresAt = rawExpiry is int &&
            rawExpiry > 0 &&
            rawExpiry <= 253402300799999
        ? rawExpiry
        : 0;
    if (DateTime.now().millisecondsSinceEpoch < expiresAt - 60000) return token;
    // Expired — refresh.
    final generation = _loginGeneration;
    final rawRefresh = _box.get('refreshToken');
    final refresh = rawRefresh is String ? rawRefresh.trim() : null;
    if (refresh == null) return token; // try anyway
    try {
      final res = await _dio.post<dynamic>(
        '$_authBase/token',
        data: {
          'client_id': Environment.malClientId,
          'grant_type': 'refresh_token',
          'refresh_token': refresh,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // S42: logout/newer login during the refresh wins — a
      // delayed refresh must not resurrect the dropped session.
      final storedRefresh = _box.get('refreshToken');
      if (generation != _loginGeneration ||
          (storedRefresh is String ? storedRefresh.trim() : null) !=
              refresh) {
        return null;
      }
      final storedPair = await _storeToken(res.data, generation);
      final expiresAt = storedPair?.expiresAt;
      if (expiresAt != null) {
        if (generation != _loginGeneration) {
          final stored = (res.data as Map)['access_token'];
          if (stored is String) {
            final rawRefresh = (res.data as Map)['refresh_token'];
            await _rollbackStoredToken(stored.trim(),
                refresh: rawRefresh is String &&
                        rawRefresh.trim().isNotEmpty
                    ? rawRefresh.trim()
                    : null,
                expiresAt: expiresAt,
                refreshLanded: storedPair?.refreshLanded ?? false,
                expiresLanded: storedPair?.expiresLanded ?? false);
          }
          return null;
        }
        final stored = _box.get('accessToken');
        // S52: the refresh return is trimmed like the entry
        // read (review51 jarum 3) — never hand a padded token
        // to a header.
        return stored is String && stored.trim().isNotEmpty
            ? stored.trim()
            : null;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _fetchViewer(int generation) async {
    // S56: a standalone fetch still owns a generation snapshot,
    // so a login change mid-fetch stops its deletes too.
    // S67: generation required — the single caller already
    // threads it; an omitted marker compiled silently.
    final rawToken = _box.get('accessToken');
    final token = rawToken is String ? rawToken.trim() : null;
    if (token == null || token.isEmpty) return;
    try {
      final res = await _dio.get<dynamic>(
        '$_api/users/@me?fields=name,picture',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (generation != _loginGeneration) return;
      final d = res.data;
      // S53: mistyped viewer name is no viewer, never
      // stringified into a label (jarum 4 family).
      final viewer = d is Map ? d['name'] : null;
      if (viewer is String && viewer.trim().isEmpty) {
        // S55: explicit whitespace name is no viewer — clear a
        // retained name/avatar pair (review54 jarum 3).
        // S56: recheck generation + value-match before each
        // delete — a new owner landing between the two deletes
        // must not lose its avatar (review55 jarum 1).
        final retainedName = _box.get('viewerName');
        final retainedAvatar = _box.get('viewerAvatar');
        if (generation != _loginGeneration) return;
        if (retainedName != null &&
            _box.get('viewerName') == retainedName) {
          await _box.delete('viewerName');
        }
        if (generation != _loginGeneration) return;
        if (retainedAvatar != null &&
            _box.get('viewerAvatar') == retainedAvatar) {
          await _box.delete('viewerAvatar');
        }
      } else if (viewer is String && viewer.trim().isNotEmpty) {
        await _box.put('viewerName', viewer.trim());
        if (generation != _loginGeneration) {
          if (_box.get('viewerName') == viewer.trim()) {
            await _box.delete('viewerName');
          }
          return;
        }
        // S83: avatar https-host fail-closed.
        final pic = cleanTrackerAvatarUrl(d['picture']);
        if (pic != null) {
          await _box.put('viewerAvatar', pic);
          if (generation != _loginGeneration &&
              _box.get('viewerAvatar') == pic) {
            await _box.delete('viewerAvatar');
          }
        } else {
          // S55: a valid name with no usable picture clears a
          // retained avatar instead of pairing the new name
          // with the old account's picture (review54 jarum 3).
          // S56: generation + value-match guard (see above).
          final retainedAvatar = _box.get('viewerAvatar');
          if (generation != _loginGeneration) return;
          if (retainedAvatar != null &&
              _box.get('viewerAvatar') == retainedAvatar) {
            await _box.delete('viewerAvatar');
          }
        }
      }
    } catch (_) {}
  }

  @override
  Future<void> disconnect() async {
    // Cancel any login in flight: its redirect/exchange must not
    // resurrect a session after disconnect.
    _disconnectGeneration = ++_loginGeneration;
    _connecting = null; // S44: reconnect starts fresh, never joins cancelled
    // S46: capture pending + values synchronously, delete only
    // values still captured. The blind delete loop erased a
    // reconnect's verifier/state/mark when disconnect was not
    // awaited (proven red, S45 AniList pattern).
    final pending = _pending;
    final captured = <String, Object?>{
      for (final k in const [
        'accessToken',
        'refreshToken',
        'expiresAt',
        'viewerName',
        'viewerAvatar',
        'codeVerifier',
        'state',
        'loginStartedAt',
      ])
        k: _box.get(k),
    };
    _resolvePendingFor(pending, false);
    for (final e in captured.entries) {
      if (e.value != null && _box.get(e.key) == e.value) {
        await _box.delete(e.key);
      }
    }
    notifyListeners();
  }

  // ── Anime resolution (MAL id is direct; else title search) ──────────────────

  // S49: persisted cache maps are read type-safely — a poisoned /
  // downgrade-residue value (or non-string keys) fails closed to an
  // empty cache instead of a cast throw on every resolve/scrobble.
  Map<String, dynamic> _cacheMap(String key) {
    final v = _box.get(key);
    if (v is! Map) return {};
    return {
      for (final e in v.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }

  /// Returns `(id, total episodes)` for the anime, or null.
  // S66: generation required non-null across the resolve
  // chain (jarum66 #1) — null meant cache puts without a
  // guard and a forgotten threading compiled silently.
  Future<({EntityNumericId id, int? total})?> _resolve(MalId? malId, String? title,
      {required int generation}) async {
    if (generation != _loginGeneration) return null;
    final token = await _validToken();
    if (token == null) return null;
    if (malId != null) {
      return (id: EntityNumericId(malId), total: await _totalEpisodes(EntityNumericId(malId), token, generation: generation));
    }
    if (title == null || title.trim().isEmpty) return null;
    final key = title.trim().toLowerCase();
    // S94 jarum94: cached resolve negatif/nol tidak
    // dipakai (cache poison sekelas cast mentah di bawah).
    final cached = trackerPositiveId(_cacheMap('title2mal')[key]);
    if (cached != null) {
      return (id: EntityNumericId(cached), total: await _totalEpisodes(EntityNumericId(cached), token, generation: generation));
    }
    try {
      final res = await _dio.get<dynamic>(
        '$_api/anime?q=${Uri.encodeComponent(title)}&limit=1&fields=num_episodes',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // S94 jarum94: cast mentah id/total — String
      // membunuh resolve, pecahan dipotong, -3/0 lolos +
      // cache poison. Satu definisi kanonik tracker.dart.
      final rawList = res.data is Map ? res.data['data'] : null;
      final list = rawList is List ? rawList : null;
      final first = (list != null && list.isNotEmpty) ? list.first : null;
      final nodeRaw = first is Map ? first['node'] : null;
      final node = nodeRaw is Map ? nodeRaw : null;
      final id = trackerPositiveIdText(node?['id']);
      if (id == null) return null;
      // S65: resolve cache puts sit inside the generation
      // guard (Beta S64 shape) — no cross-session cache write.
      if (generation == _loginGeneration) {
        final m = _cacheMap('title2mal');
        m[key] = id;
        await _box.put('title2mal', m);
      }
      final total = trackerPositiveIdText(node?['num_episodes']);
      if (total != null && total > 0) {
        await _cacheEps(EntityNumericId(id), total, generation: generation);
      }
      return (id: EntityNumericId(id), total: total);
    } catch (_) {
      return null;
    }
  }

  Future<int?> _totalEpisodes(EntityNumericId id, String token,
      {required int generation}) async {
    final cached = trackerPositiveId(_cacheMap('eps')['$id']);
    if (cached != null) {
      return generation == _loginGeneration ? cached : null;
    }
    try {
      final res = await _dio.get<dynamic>(
        '$_api/anime/$id?fields=num_episodes',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final n = res.data is Map
          ? trackerPositiveIdText(res.data['num_episodes'])
          : null;
      if (n != null && n > 0) await _cacheEps(id, n, generation: generation);
      return (n != null && n > 0) ? n : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheEps(EntityNumericId id, int total,
      {required int generation}) async {
    if (generation != _loginGeneration) return;
    final m = _cacheMap('eps');
    m['$id'] = total;
    await _box.put('eps', m);
  }

  // ── Manga/novel resolution — a SEPARATE id-resolver cache. MAL's anime and
  // manga id spaces overlap (a manga malId can equal an unrelated anime's
  // malId), so this must not share `_resolve`'s `title2mal`/`eps` maps — a
  // shared cache could return a stale cross-kind id/total for the same
  // numeric malId. Same shape as `_resolve`/`_totalEpisodes`, hitting the
  // `/v2/manga` root instead. ─────────────────────────────────────────────

  /// Returns `(id, total chapters)` for the manga/novel, or null.
  Future<({EntityNumericId id, int? total})?> _resolveManga(
    MalId? malId,
    String? title, {
    required int generation,
  }) async {
    if (generation != _loginGeneration) return null;
    final token = await _validToken();
    if (token == null) return null;
    if (malId != null) {
      return (id: EntityNumericId(malId), total: await _totalChapters(EntityNumericId(malId), token, generation: generation));
    }
    if (title == null || title.trim().isEmpty) return null;
    final key = title.trim().toLowerCase();
    final cached = trackerPositiveId(_cacheMap('title2mal_manga')[key]);
    if (cached != null) {
      return (id: EntityNumericId(cached), total: await _totalChapters(EntityNumericId(cached), token, generation: generation));
    }
    try {
      final res = await _dio.get<dynamic>(
        '$_api/${malSearchPath(MediaKind.manga, title)}',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // S94 jarum94: cast mentah id/total — String
      // membunuh resolve, pecahan dipotong, -3/0 lolos +
      // cache poison. Satu definisi kanonik tracker.dart.
      final rawList = res.data is Map ? res.data['data'] : null;
      final list = rawList is List ? rawList : null;
      final first = (list != null && list.isNotEmpty) ? list.first : null;
      final nodeRaw = first is Map ? first['node'] : null;
      final node = nodeRaw is Map ? nodeRaw : null;
      final id = trackerPositiveIdText(node?['id']);
      if (id == null) return null;
      if (generation == _loginGeneration) {
        final m = _cacheMap('title2mal_manga');
        m[key] = id;
        await _box.put('title2mal_manga', m);
      }
      final total = trackerPositiveIdText(node?['num_chapters']);
      if (total != null && total > 0) {
        await _cacheChapters(EntityNumericId(id), total,
            generation: generation);
      }
      return (id: EntityNumericId(id), total: total);
    } catch (_) {
      return null;
    }
  }

  Future<int?> _totalChapters(EntityNumericId id, String token,
      {required int generation}) async {
    final cached = trackerPositiveId(_cacheMap('eps_manga')['$id']);
    if (cached != null) {
      return generation == _loginGeneration ? cached : null;
    }
    try {
      final res = await _dio.get<dynamic>(
        '$_api/${malTotalPath(MediaKind.manga, id)}',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final n = res.data is Map
          ? trackerPositiveIdText(res.data['num_chapters'])
          : null;
      if (n != null && n > 0) await _cacheChapters(id, n, generation: generation);
      return (n != null && n > 0) ? n : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheChapters(EntityNumericId id, int total,
      {required int generation}) async {
    if (generation != _loginGeneration) return;
    final m = _cacheMap('eps_manga');
    m['$id'] = total;
    await _box.put('eps_manga', m);
  }

  /// [malId]/[title] resolution for [kind] — routes to the anime or manga
  /// resolver (and its own cache). Anime is [_resolve], unchanged.
  Future<({EntityNumericId id, int? total})?> _resolveFor(
    MediaKind kind,
    MalId? malId,
    String? title, {
    required int generation,
  }) => kind == MediaKind.manga
      ? _resolveManga(malId, title, generation: generation)
      : _resolve(malId, title, generation: generation);

  // ── Scrobble high-water mark + writes — kind-namespaced for the same
  // overlapping-id-space reason as the resolver cache above. ───────────────

  int _scrobbled(EntityNumericId id, MediaKind kind) {
    final box = kind == MediaKind.manga ? 'scrobbled_manga' : 'scrobbled';
    final v = _cacheMap(box)['$id'];
    return v is int ? v : 0;
  }

  Future<void> _setScrobbled(EntityNumericId id, MediaKind kind, int progress,
      {required int generation}) async {
    // S64: the local mark sits inside the generation guard —
    // a swap in the window before this call must not write
    // the old session's mark under the new owner.
    // S65: generation required (review64 jarum65).
    if (generation != _loginGeneration) return;
    final box = kind == MediaKind.manga ? 'scrobbled_manga' : 'scrobbled';
    final m = _cacheMap(box);
    m['$id'] = progress;
    await _box.put(box, m);
  }

  Future<bool> _patch(
    EntityNumericId id,
    MediaKind kind,
    Map<String, dynamic> fields, {
    required int generation,
  }) async {
    final token = await _validToken();
    if (token == null) return false;
    // S63: a swap during _validToken (refresh await) must not
    // let this write land under the new session — recheck in
    // the same synchronous segment that builds the request.
    // S67: generation required — every caller already threads
    // it; an omitted marker compiled silently.
    if (generation != _loginGeneration) {
      return false;
    }
    try {
      final res = await _dio.patch<dynamic>(
        '$_api/${malListStatusPath(kind, id)}',
        data: fields,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      return res.statusCode != null && res.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  // ── Tracker writes ──────────────────────────────────────────────────────────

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
    final generation = _loginGeneration; // S63: see updateEntry
    final a = await _resolveFor(kind, malId, title, generation: generation);
    if (a == null) return;
    final total = a.total;
    if (total != null && total > 0 && _scrobbled(a.id, kind) >= total) {
      return;
    }
    final ok = await _patch(a.id, kind, {
      'status': malStatusFor(
        WatchStatus.watching,
        reading: kind == MediaKind.manga,
      ),
    }, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MyAnimeList rejected markWatching',
          transient: true);
    }
  }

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
    bool novel = false, // MAL has no format filter for this yet — ignored
  }) async {
    if (!isConnected || !autoSync || episode <= 0) return;
    final generation = _loginGeneration; // S63: see updateEntry
    final a = await _resolveFor(kind, malId, title, generation: generation);
    if (a == null) return;
    if (episode <= _scrobbled(a.id, kind)) {
      return; // never go backwards / repeat
    }
    var ep = episode;
    final total = a.total;
    if (total != null && total > 0 && ep > total) ep = total;
    final status = (total != null && total > 0 && ep >= total)
        ? 'completed'
        : malStatusFor(WatchStatus.watching, reading: kind == MediaKind.manga);
    final ok = await _patch(a.id, kind, {
      'status': status,
      malProgressField(kind): ep,
    }, generation: generation);
    if (ok) await _setScrobbled(a.id, kind, ep, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MyAnimeList rejected the scrobble',
          transient: true);
    }
  }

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
    final generation = _loginGeneration; // S63: see updateEntry
    final a = await _resolveFor(kind, malId, title, generation: generation);
    if (a == null) return;
    final fields = <String, Object?>{
      'status': malStatusFor(status, reading: kind == MediaKind.manga),
    };
    final total = a.total;
    if (status == WatchStatus.completed && total != null && total > 0) {
      fields[malProgressField(kind)] = total;
      await _setScrobbled(a.id, kind, total, generation: generation);
    }
    final ok = await _patch(a.id, kind, fields, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MyAnimeList rejected the status write',
          transient: true);
    }
  }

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
    final id = trackerPositiveIdText(pinnedId) ??
        (await _resolveFor(kind, malId, title, generation: generation))?.id;
    if (id == null) return;
    final token = await _validToken();
    if (token == null || generation != _loginGeneration) {
      throw const TrackerWriteException('MyAnimeList session unavailable',
          transient: true);
    }
    final res = await _dio.delete<dynamic>(
      '$_api/${malListStatusPath(kind, EntityNumericId(id))}',
      options: Options(
        headers: {'Authorization': 'Bearer $token'},
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    if (res.statusCode == null || res.statusCode! >= 300) {
      throw TrackerWriteException(
          'MyAnimeList rejected the removal (${res.statusCode})',
          transient: true);
    }
    await _setScrobbled(EntityNumericId(id), kind, 0,
        generation: generation);
  }

  // ── Tracker reads ───────────────────────────────────────────────────────────

  /// Read the connected user's full MAL library — the anime list AND the manga
  /// list (which is where MAL keeps light novels too; [parseMalListPage]
  /// splits them back out). Best-effort: `[]` on any error, never throws.
  @override
  Future<List<TrackerListItem>> fetchList() async {
    if (!isConnected) return const [];
    // S63: capture generation + token and recheck after every
    // await (fetchEntry S62 shape) — a swap mid-fetch served
    // the old account's library under the new owner, and a
    // same-value re-login passed any value-only guard.
    final generation = _loginGeneration;
    final token = await _validToken();
    if (token == null || generation != _loginGeneration) return const [];
    bool stillCurrent() {
      final raw = _box.get('accessToken');
      return generation == _loginGeneration &&
          raw is String &&
          raw.trim() == token;
    }

    // Each list is fetched + caught independently, so a failing manga read
    // can't take the anime list down with it.
    final both = await Future.wait([
      _fetchListOf(MediaKind.anime, token),
      _fetchListOf(MediaKind.manga, token),
    ]);
    if (!stillCurrent()) return const [];
    return [...both[0], ...both[1]];
  }

  Future<List<TrackerListItem>> _fetchListOf(
    MediaKind kind,
    String token,
  ) async {
    try {
      final items = <TrackerListItem>[];
      var url = '$_api/${malUserListPath(kind)}';
      for (var page = 0; page < 5; page++) {
        final res = await _dio.get<dynamic>(
          url,
          options: Options(
            headers: {'Authorization': 'Bearer $token'},
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final body = res.data;
        items.addAll(parseMalListPage(body, kind));
        final paging = (body is Map) ? body['paging'] : null;
        final next = (paging is Map) ? paging['next'] : null;
        if (next is! String || next.isEmpty) break;
        url = next;
      }
      return items;
    } catch (_) {
      return const [];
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
    bool novel = false, // MAL has no format filter for this yet — ignored
  }) async {
    if (!isConnected) return null;
    // S62: capture generation + token and recheck after every
    // await — a swap mid-fetch returned the old account's
    // my_list_status under the new owner (Beta/MangaBaka S61
    // shape). Generation also catches a same-value re-login
    // (disconnect + re-import of the identical token), which a
    // value-only guard passes.
    final generation = _loginGeneration;
    final token = await _validToken();
    if (token == null || generation != _loginGeneration) return null;
    bool stillCurrent() {
      final raw = _box.get('accessToken');
      return generation == _loginGeneration &&
          raw is String &&
          raw.trim() == token;
    }

    final pinned = trackerPositiveIdText(pinnedId);
    final id = pinned ?? (await _resolveFor(kind, malId, title, generation: generation))?.id;
    if (id == null || !stillCurrent()) return null;
    try {
      final res = await _dio.get<dynamic>(
        '$_api/${malEntryPath(kind, EntityNumericId(id))}',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (!stillCurrent()) return null;
      final d = res.data;
      if (d is! Map) return null;
      // S93 jarum93: field rusak tidak membunuh entry
      // (catch null) — guard tipe + satu definisi hitungan.
      final ls =
          d['my_list_status'] is Map ? d['my_list_status'] as Map : null;
      final totalOrNull = trackerPositiveIdText(d[malTotalField(kind)]);
      final score = trackerScore10(ls?['score']);
      final reading = kind == MediaKind.manga;
      return TrackerEntry(
        trackerName: displayName,
        onList: ls != null,
        url: WebUrl('https://myanimelist.net/${reading ? 'manga' : 'anime'}/$id'),
        // MAL returns id/title/main_picture whether or not `fields` asks for
        // them, so this needs no change to the request path.
        // S101 jarum101: title kosong bukan null.
        title: trackerEntryTitleText(d['title']),
        status: malWatchStatus(
            ls?['status'] is String ? ls!['status'] as String : null),
        score: score,
        progress: trackerCountText(ls?[malProgressReadField(kind)]),
        maxEpisodes: reading ? null : totalOrNull,
        chapters: reading ? totalOrNull : null,
      );
    } catch (_) {
      return null;
    }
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
      throw const TrackerWriteException('MyAnimeList is disconnected',
          transient: true);
    }
    // S63: generation marker for the write path — a same-value
    // re-login during resolution must not let this write land
    // under the new session (value-only guards pass it).
    final generation = _loginGeneration;
    final pinned = trackerPositiveIdText(pinnedId);
    final id = pinned ?? (await _resolveFor(kind, malId, title, generation: generation))?.id;
    if (id == null) {
      throw const TrackerWriteException('MyAnimeList entry not found',
          transient: false);
    }
    final fields = <String, Object?>{};
    if (status != null) {
      fields['status'] = malStatusFor(status, reading: kind == MediaKind.manga);
    }
    if (progress != null) fields[malProgressField(kind)] = progress;
    if (score != null) fields['score'] = score.round().clamp(0, 10);
    if (fields.isEmpty) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'MyAnimeList update aborted: account changed',
          transient: true);
    }
    final ok = await _patch(EntityNumericId(id), kind, fields,
        generation: generation);
    if (ok && progress != null) {
      await _setScrobbled(EntityNumericId(id), kind, progress,
          generation: generation);
    }
    if (!ok) {
      throw const TrackerWriteException('MyAnimeList rejected the entry update',
          transient: true);
    }
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async {
    // MAL indexes anime and manga only. Answering a movie/TV query from
    // its anime catalogue would hand back confident nonsense, so decline.
    if (kind == MediaKind.movie || kind == MediaKind.tv) return const [];
    if (query.trim().isEmpty) return const [];
    // S64: search marker captured before the token await —
    // token is no longer read lazily past a swap.
    final generation = _loginGeneration;
    final token = await _validToken();
    if (token == null || generation != _loginGeneration) return const [];
    try {
      final res = await _dio.get<dynamic>(
        '$_api/${malSearchEntriesPath(kind, query)}',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (generation != _loginGeneration) return const [];
      // S95 jarum95: cast data/node membunuh SELURUH
      // search (catch []) — guard tipe per-baris.
      final list = (res.data is Map && res.data['data'] is List)
          ? res.data['data'] as List
          : null;
      if (list == null) return const [];
      final out = <TrackerSearchResult>[];
      for (final e in list) {
        final node = (e is Map && e['node'] is Map) ? e['node'] as Map : null;
        final id = trackerPositiveId(node?['id']);
        if (node == null || id == null) continue;
        // S92 jarum92: pic/total cast mentah membunuh SELURUH
        // hasil search (catch []) / memotong pecahan — guard
        // tipe + definisi kanonik, baris valid lain utuh.
        final pic =
            node['main_picture'] is Map ? node['main_picture'] as Map : null;
        final total = trackerPositiveIdText(node[malTotalField(kind)]);
        out.add(
          TrackerSearchResult(
            trackerName: displayName,
            id: EntityId('$id'),
            // S102 jarum102: title spasi-saja menutupi
            // fallback Unknown + spasi tepi mentah —
            // definisi entry kanonik S97.
            title: trackerEntryTitleText(node['title']) ?? 'Unknown',
            cover: ImageUrl.fromNullable(trackerHttpUrlText(pic?['medium']) ??
                trackerHttpUrlText(pic?['large'])),
            subtitle: _searchSubtitle(node),
            maxEpisodes: (total != null && total > 0) ? total : null,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String? _searchSubtitle(Map node) {
    // S92 jarum92: media_type/start_season/year cast mentah
    // pola sama — guard tipe, tahun kanonik positif saja.
    // S97 jarum97: media_type spasi jadi subtitle
    // kosong/' TV ' — trim dulu, kosong dibuang.
    final type = trackerEntryTitleText(node['media_type'])?.toUpperCase();
    final season =
        node['start_season'] is Map ? node['start_season'] as Map : null;
    final year = trackerPositiveIdText(season?['year']);
    final parts = [
      if (type != null && type.isNotEmpty) type,
      if (year != null) '$year',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  // ── Session export/import (TV relay) ────────────────────────────────────

  @override
  Map<String, dynamic>? exportSession() {
    if (!isConnected) return null;
    // S49: export only type-safe values (review48 jarum 4).
    String? str(String k) {
      final v = _box.get(k);
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final rawExpiry = _box.get('expiresAt');
    return {
      'accessToken': str('accessToken'),
      'refreshToken': str('refreshToken'),
      'expiresAt': rawExpiry is int &&
                rawExpiry > 0 &&
                rawExpiry <= 253402300799999
            ? rawExpiry
            : null,
      'viewerName': str('viewerName'),
      'viewerAvatar': cleanTrackerAvatarUrl(str('viewerAvatar')),
    };
  }

  @override
  Future<void> importSession(Map<String, dynamic> s) async {
    // S48: relay payload is untrusted shape — reject a malformed
    // token outright and drop mistyped fields instead of
    // poisoning the box (cast crash on every later read).
    final token = s['accessToken'];
    if (token is! String || token.trim().isEmpty) return;
    String? cleanStr(Object? v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;
    final clean = <String, dynamic>{
      'accessToken': token.trim(),
      'refreshToken': cleanStr(s['refreshToken']),
      // S49: NaN/Infinity toInt() throws (review48 jarum 3).
      // S50: absurd values (1e30) saturate toInt() to int64
      // max and would never refresh; drop anything outside
      // a plausible epoch-ms expiry (<= 9999-12-31).
      'expiresAt': s['expiresAt'] is num &&
              (s['expiresAt'] as num).isFinite &&
              (s['expiresAt'] as num) >= 1 &&
              (s['expiresAt'] as num) <= 253402300799999
          ? (s['expiresAt'] as num).toInt()
          : null,
      'viewerName': cleanStr(s['viewerName']),
      'viewerAvatar': cleanTrackerAvatarUrl(s['viewerAvatar']),
    };
    // S43: import is the newer action — it cancels a pending
    // connect, and a disconnect during the sequential puts
    // aborts it instead of resurrecting the imported session.
    final generation = ++_loginGeneration;
    _connecting = null;
    // S46: resolve only the pending captured synchronously.
    _resolvePendingFor(_pending, false);
    // S50: capture the previous session before the puts so
    // an aborted import can restore it (review49 jarum 2:
    // null entries in written deleted instead of restoring).
    final disconnectAtStart = _disconnectGeneration;
    final previous = <String, dynamic>{
      for (final k in clean.keys) k: _box.get(k),
    };
    final written = <String, dynamic>{};
    for (final k in const [
      'accessToken',
      'refreshToken',
      'expiresAt',
      'viewerName',
      'viewerAvatar',
    ]) {
      if (generation != _loginGeneration) break;
      await _box.put(k, clean[k]);
      written[k] = clean[k];
    }
    if (generation != _loginGeneration) {
      // S50: disconnect wins (delete what we wrote); a
      // superseding connect/import restores the previous
      // session for keys still holding our written value.
      // S51: recheck per iteration — a disconnect/supersede
      // arriving mid-restore must not let a later put resurrect
      // the old session (review50 jarum 1). A newer action owns
      // the box: stop restoring; disconnect deletes instead.
      final restoreGeneration = _loginGeneration;
      final restored = <String, dynamic>{};
      for (final e in written.entries) {
        final disconnected = _disconnectGeneration != disconnectAtStart;
        // S52: a supersede mid-restore must not break and leave
        // a stale pair (early keys restored to the old session,
        // stale keys still holding the aborted import). Delete
        // aborted-import residue still holding our written
        // value instead: the new owner writes its own keys, and
        // an empty key fails closed where a stale viewer paired
        // with a new token would leak the old identity.
        final superseded =
            !disconnected && _loginGeneration != restoreGeneration;
        if (_box.get(e.key) != e.value) continue;
        if (disconnected || superseded || previous[e.key] == null) {
          await _box.delete(e.key);
        } else {
          final genBeforePut = _loginGeneration;
          await _box.put(e.key, previous[e.key]);
          restored[e.key] = previous[e.key];
          // S53: undo our own restore when ANY generation
          // change landed while this put was in flight —
          // disconnect, supersede, or disconnect+reconnect
          // (review52 jarum 1a: the old condition missed the
          // combination, so a put landing after the reconnect
          // wrote could resurrect the previous session over
          // the new owner's). A legit same-value write inside
          // that exact window is indistinguishable from our
          // put and fails closed (logged out) rather than
          // resurrecting the old account.
          if (_loginGeneration != genBeforePut &&
              _box.get(e.key) == previous[e.key]) {
            await _box.delete(e.key);
          }
        }
      }
      // S53: sweep keys restored before a supersede or
      // disconnect was detected (review52 jarum 1b: the
      // one-pass loop never revisits early keys, leaving a
      // stale previous refresh/expires/viewer for the new
      // owner). Disconnect+reconnect is exempt: its legit
      // same-value session must survive (S52 pin); the
      // per-put undo above still guards that window.
      // S54: exempt only the exact reconnect generation
      // (disconnect+1). A supersede after the reconnect means
      // the last owner is not that reconnect, so early restored
      // keys are swept again (review53 jarum 1a). Recheck the
      // generation per key: a new owner landing mid-sweep owns
      // the box and must not lose same-value keys to our delete
      // (jarum 1c); its connect cleans residue itself.
      final disconnectReconnect =
          _disconnectGeneration != disconnectAtStart &&
              _loginGeneration == _disconnectGeneration + 1;
      if (_loginGeneration != restoreGeneration &&
          !disconnectReconnect) {
        final sweepGeneration = _loginGeneration;
        for (final e in restored.entries) {
          if (_loginGeneration != sweepGeneration) break;
          if (_box.get(e.key) == e.value) {
            await _box.delete(e.key);
          }
        }
      }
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

