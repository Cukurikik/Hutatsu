import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';

import '../async/serial_queue.dart';
import '../environment.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../zmode/simkl_catalogue.dart';
import '../platform/apple_tv.dart';
import 'tracker.dart';
import 'tracker_avatar_url.dart';
import 'tracker_login_bridge.dart';
import 'simkl_playback_session.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// jarum147: the simkl box may already be open as a
/// typed box, or not open at all. A plain Hive.box call
/// then throws HiveError, aborting the S48 fail-closed
/// session reads (disconnected / defaults, never a cast
/// throw) and every write/delete. Only the untyped /
/// Object spellings can hold our mixed session values;
/// any other open type (or closed) reads as the caller's
/// default and writes/deletes are zero-write, foreign
/// box untouched.
class _SimklBox {
  const _SimklBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(SimklService.boxName)) return null;
    try {
      return Hive.box<dynamic>(SimklService.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(SimklService.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(SimklService.boxName);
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

/// Simkl tracker (movies + TV + anime). OAuth2 authorization-code with a client
/// secret; tokens don't expire. Every API call carries `Authorization: Bearer`
/// plus the `simkl-api-key` header. Anime is identified by its MAL id; status
/// goes to `/sync/add-to-list`, watched episodes to `/sync/history`.
class SimklService extends ChangeNotifier implements Tracker {
  SimklService(this._dio) {
    // app_links has no tvOS impl; TV connects trackers via phone QR pairing.
    if (isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _onLink(uri);
    }).catchError((_) {});
  }

  final Dio _dio;
  final SerialQueue _playbackQueue = SerialQueue();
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

  static const String boxName = 'simkl';
  static const String _api = 'https://api.simkl.com';

  /// S75: a viewer label is stored and shown verbatim, so
  /// control, bidi-override/isolate, zero-width/BOM/
  /// soft-hyphen characters and overlong labels fail
  /// closed to null instead of spoofing the profile label
  /// (fake line, reversed text; see Discord S73). ZWNJ/ZWJ
  /// (U+200C/U+200D) stay valid for script/emoji names.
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

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  _SimklBox get _box => const _SimklBox();

  @override
  String get displayName => 'Simkl';

  @override
  bool get supportsReading => false; // Simkl is video-only — no manga/novel API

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
        _cleanLabel(viewer) != null;
  }

  @override
  String? get viewerName => _cleanLabel(_box.get('viewerName'));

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

  Map<String, String> get _headers {
    final t = _box.get('accessToken');
    return {
      'Authorization': 'Bearer ${t is String ? t.trim() : ''}',
      'simkl-api-key': Environment.simklClientId,
      'Content-Type': 'application/json',
    };
  }

  // ── OAuth (authorization code + secret) ─────────────────────────────────────

  /// Base authorization URL for the owner-registered Simkl app
  /// (config shape only; connect() adds the per-attempt state).
  /// The redirect must stay byte-identical to the registered
  /// hutatsu://auth/simkl.
  static Uri get authorizeUri => Uri.parse(
        'https://simkl.com/oauth/authorize?response_type=code'
        '&client_id=${Environment.simklClientId}'
        '&redirect_uri=${Uri.encodeComponent(Environment.simklRedirectUri)}',
      );

  /// True only for the registered Simkl redirect hutatsu://auth/simkl.
  static bool isSimklRedirect(Uri uri) =>
      uri.scheme == Environment.simklRedirectScheme &&
      uri.host == Environment.simklRedirectHost &&
      uri.path == Environment.simklRedirectPath;

  @override
  Future<bool> connect() {
    // A second tap joins the login already in flight instead of
    // orphaning the first caller.
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<bool> _connectOnce() async {
    // S63 cache hygiene: the session-keyed cache cannot hit
    // cross-session, but the old library must not sit in
    // memory past a connect attempt either.
    invalidateListCache();
    final generation = ++_loginGeneration;
    // S41: Simkl's official API docs (api.simkl.org authorize,
    // updated 2026-12-21) state the state parameter is echoed
    // back to redirect_uri for CSRF protection and strongly
    // recommend it — verified provider behaviour, so it is now
    // sent and required on the callback. PKCE is documented
    // too but replaces client_secret; combining both is
    // unverified, so PKCE is deliberately not sent yet.
    final rng = Random.secure();
    final state = base64Url
        .encode(List<int>.generate(24, (_) => rng.nextInt(256)))
        .replaceAll('=', '');
    final url = trackerAuthorizeUri('https://simkl.com/oauth/authorize', {
      'response_type': 'code',
      'client_id': '${Environment.simklClientId}',
      'redirect_uri': '${Environment.simklRedirectUri}',
      'state': state,
    });
    // Pending BEFORE launching, so a redirect can never arrive at a
    // bridge that does not yet know a login is expected.
    // Persisted mark + state so a redirect that cold-starts the
    // app can still complete this login inside its window (the
    // MAL pattern); cleared on every outcome.
    final startedAt = DateTime.now().millisecondsSinceEpoch;
    await _box.put('state', state);
    // S44: never initiate the mark put for a cancelled attempt —
    // it could land after a reconnect's pair and overwrite it.
    if (generation != _loginGeneration) {
      await _clearConnectMarkerIf(state, startedAt);
      return false;
    }
    await _box.put('loginStartedAt', startedAt);
    if (generation != _loginGeneration) {
      // S42: disconnected while the marker was being written —
      // the puts can land after disconnect's deletes, so clear
      // this attempt's state/mark (only if still ours) instead
      // of leaving a live window for a forged callback.
      await _clearConnectMarkerIf(state, startedAt);
      return false;
    }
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
      if (generation == _loginGeneration) {
        await _box.delete('loginStartedAt');
        await _box.delete('state');
      } else {
        await _clearConnectMarkerIf(state, startedAt);
      }
      _resolvePendingFor(pending, false);
      return false;
    }
    try {
      return await pending.future.timeout(trackerLoginWindow);
    } catch (_) {
      // Timed out: a delayed redirect is ignored (no pending login), and an
      // exchange still in flight is cancelled so the reported failure
      // and the stored state cannot disagree.
      if (generation == _loginGeneration) {
        _loginGeneration++;
        await _box.delete('loginStartedAt');
        await _box.delete('state');
      }
      _resolvePendingFor(pending, false);
      return false;
    }
  }

  void _onLink(Uri uri) {
    if (uri.scheme != Environment.trackerRedirectScheme ||
        uri.host != Environment.simklRedirectHost) {
      return;
    }
    _handleRedirect(uri);
  }

  Future<void> _handleRedirect(Uri uri) async {
    final decision = evaluateTrackerRedirect(
      uri: uri,
      expectedScheme: Environment.trackerRedirectScheme,
      expectedHost: '${Environment.simklRedirectHost}',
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
    // S44: bind every resolve below to THIS attempt's pending —
    // a disconnect+reconnect during the exchange must not let
    // this handler resolve the new connect's completer.
    final pending = _pending;
    final generation = _loginGeneration;
    if (!decision.accepted) {
      if (decision.failsPendingLogin) {
        // S45: guard EVERY delete by generation (the MAL
        // _clearLoginSecrets pattern) — the first delete used
        // to be unguarded, so a handler resuming after a
        // disconnect+reconnect could erase the new attempt's
        // mark. A stale callback itself is already a state
        // mismatch and ignored above (pinned by S45 tests).
        if (generation == _loginGeneration) {
          await _box.delete('loginStartedAt');
        }
        if (generation == _loginGeneration) {
          await _box.delete('state');
        }
        _resolvePendingFor(pending, false);
      }
      return;
    }
    final code = decision.code!;
    _rememberConsumed(code);
    _exchangingGeneration = generation;
    if (generation == _loginGeneration) {
      await _box.delete('loginStartedAt'); // one-shot
    }
    if (generation == _loginGeneration) {
      await _box.delete('state');
    }
    try {
      final res = await _dio.post<dynamic>(
        '$_api/oauth/token',
        data: {
          'code': code,
          'client_id': Environment.simklClientId,
          'client_secret': Environment.simklClientSecret,
          'redirect_uri': Environment.simklRedirectUri,
          'grant_type': 'authorization_code',
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      // Disconnect (or a newer login) during the exchange wins: never
      // store a token for a login that was cancelled underneath us.
      if (generation != _loginGeneration) {
        _resolvePendingFor(pending, false);
        return;
      }
      // S52: padded/whitespace network token normalised at
      // the store boundary (see MAL _storeToken).
      final rawToken =
          (res.data is Map) ? res.data['access_token'] : null;
      final token = rawToken is String ? rawToken.trim() : null;
      if (token == null || token.isEmpty) {
        _resolvePendingFor(pending, false);
        return;
      }
      await _box.put('accessToken', token);
      // S42: disconnect during the token write / viewer fetch
      // wins — roll back exactly this attempt's token.
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token);
        _resolvePendingFor(pending, false);
        return;
      }
      // A new token must not inherit the previous account's identity if
      // the viewer fetch fails.
      // S56: recheck between deletes (review55 jarum 1 family).
      await _box.delete('viewerName');
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token);
        _resolvePendingFor(pending, false);
        return;
      }
      await _box.delete('viewerAvatar');
      await _fetchViewer(generation);
      if (generation != _loginGeneration) {
        await _rollbackStoredToken(token);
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

  /// Clear state/mark only if they are still this attempt's.
  /// Disconnect may have deleted the state before the mark
  /// put landed, so the mark is matched by its timestamp too;
  /// a newer attempt's state means its pair is left alone.
  Future<void> _clearConnectMarkerIf(String state, int startedAt) async {
    // S44: per-key value match — the mark may already belong
    // to a reconnect even when the state is still this attempt's.
    if (_box.get('state') == state) {
      await _box.delete('state');
    }
    // S46 pair guard (MAL pattern): a mark sharing this
    // attempt's millisecond belongs to the reconnect when its
    // (unique) state is present — never delete it.
    if (_box.get('loginStartedAt') == startedAt &&
        _box.get('state') == null) {
      await _box.delete('loginStartedAt');
    }
  }

  /// S42: undo this attempt's token store after a cancel —
  /// only the exact token it stored, never a newer session's.
  /// With no token stored, viewer keys are residue and go too.
  Future<void> _rollbackStoredToken(String token) async {
    invalidateListCache(); // S63: see _connectOnce hygiene
    final stored = _box.get('accessToken');
    if (stored != token && stored != null) return;
    // S56 audit: viewer keys only while this attempt's token
    // is still stored (see MAL rollback).
    final captured = <String, Object?>{
      for (final k in const ['viewerName', 'viewerAvatar']) k: _box.get(k),
    };
    if (stored == token && _box.get('accessToken') == token) {
      await _box.delete('accessToken');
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

  // S66: generation required (single caller already threads
  // it) — an omitted marker compiled silently before.
  Future<void> _fetchViewer(int generation) async {
    try {
      final res = await _dio.post<dynamic>(
        '$_api/users/settings',
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (generation != _loginGeneration) return;
      final rawUser = (res.data is Map) ? res.data['user'] : null;
      final user = rawUser is Map ? rawUser : null;
      // S53: mistyped viewer name is no viewer (see MAL).
      final viewer = user?['name'];
      if (user != null && viewer is String && _cleanLabel(viewer) == null) {
        // S55/S75: explicit whitespace or spoofing label
        // clears retained viewer.
        // S56: recheck generation + value-match before each
        // delete (review55 jarum 1; see MAL).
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
      } else if (user != null && _cleanLabel(viewer) != null) {
        final cleanViewer = _cleanLabel(viewer)!;
        await _box.put('viewerName', cleanViewer);
        if (generation != _loginGeneration) {
          if (_box.get('viewerName') == cleanViewer) {
            await _box.delete('viewerName');
          }
          return;
        }
        // S83: avatar https-host fail-closed.
        final av = cleanTrackerAvatarUrl(user['avatar']);
        if (av != null) {
          await _box.put('viewerAvatar', av);
          if (generation != _loginGeneration &&
              _box.get('viewerAvatar') == av) {
            await _box.delete('viewerAvatar');
          }
        } else {
          // S55: valid name + no usable avatar clears a
          // retained avatar (review54 jarum 3; see MAL).
          // S56: generation + value-match guard (see MAL).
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
    invalidateListCache(); // S62: cached library dies with the session
    // S44: a reconnect tap right after disconnect starts fresh
    // instead of joining the cancelled attempt.
    _connecting = null;
    // S46: capture pending + values synchronously, delete only
    // values still captured. The blind delete loop erased a
    // reconnect's state/mark pair when disconnect was not
    // awaited (proven red); Hive put/delete update the
    // in-memory keystore synchronously, so value-match here
    // is exact. Same-value session residue stays papan.
    final pending = _pending;
    final captured = <String, Object?>{
      for (final k in const [
        'accessToken',
        'viewerName',
        'viewerAvatar',
        'loginStartedAt',
        'state',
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

  // ── Writes (anime via MAL id, movies/series via TMDB id) ────────────────────

  /// Resolve which Simkl bucket + external ids to use. Anime (mal) and series
  /// go in `shows`, a pure movie in `movies`. Include EVERY id we have (mal +
  /// tmdb + imdb) so Simkl can match on whichever it knows — e.g. a MovieBox
  /// title that we promoted to anime by a season-specific mal Simkl lacks still
  /// resolves via its tmdb id. Null when there's no usable id at all.
  ({String bucket, Map<String, dynamic> ids})? _target(
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
  ) {
    final ids = <String, dynamic>{};
    if (malId != null) ids['mal'] = '$malId';
    if (tmdbId != null) ids['tmdb'] = '$tmdbId';
    if (imdbId != null && imdbId.isNotEmpty) ids['imdb'] = imdbId;
    if (ids.isEmpty) return null;
    final bucket = (malId != null || tmdbIsTv) ? 'shows' : 'movies';
    return (bucket: bucket, ids: ids);
  }

  // S66: generation required — the playback queue was the one
  // caller that omitted it (its own check-to-headers segment
  // is synchronous today, but a forgotten threading must be a
  // compile error, not a silent cross-session write).
  Future<bool> _post(String path, Map<String, dynamic> body,
      {required int generation}) async {
    // S63: generation marker for the write path — checked in
    // the same synchronous segment that reads the token into
    // the headers, so a same-value re-login between write
    // steps cannot let a later step land cross-session.
    if (generation != _loginGeneration) {
      return false;
    }
    try {
      final res = await _dio.post<dynamic>(
        '$_api$path',
        data: body,
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final ok = res.statusCode != null &&
          (res.statusCode! < 300 ||
              (path.startsWith('/scrobble/') && res.statusCode == 409));
      // A rejected sync used to be completely silent — the bool came back
      // false and every caller dropped it, so "Simkl isn't tracking me" had
      // nothing behind it in a shared log. Only the failures are logged;
      // a working scrobble stays quiet.
      if (!ok) {
        ErrorReporting.debug('POST $path → ${res.statusCode} ${res.data}', context: 'simkl');
      }
      return ok;
    } catch (e) {
      ErrorReporting.debug('POST $path failed: $e', context: 'simkl');
      return false;
    }
  }

  /// `{shows:[obj], movies:[]}` or `{movies:[obj], shows:[]}` for a target.
  Map<String, dynamic> _body(
    ({String bucket, Map<String, dynamic> ids}) t,
    Map<String, dynamic> obj,
  ) => {
    'movies': t.bucket == 'movies' ? [obj] : [],
    'shows': t.bucket == 'shows' ? [obj] : [],
  };

  Future<bool> _addToList(
    ({String bucket, Map<String, dynamic> ids})? t,
    String simklStatus, {
    required int generation,
  }) async {
    if (t == null) return false;
    return _post(
      '/sync/add-to-list',
      _body(t, {'ids': t.ids, 'to': simklStatus}),
      generation: generation,
    );
  }

  @visibleForTesting
  static Map<String, dynamic>? playbackBody({
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    int? episode,
    int? season,
    int? seasonEpisode,
  }) {
    final ids = <String, dynamic>{
      if (malId != null && malId > 0) 'mal': '$malId',
      if (tmdbId != null && tmdbId > 0) 'tmdb': '$tmdbId',
      if (imdbId?.isNotEmpty == true) 'imdb': imdbId,
    };
    if (ids.isEmpty) return null;
    final anime = ids.containsKey('mal');
    final movie = !anime && !tmdbIsTv;
    if (!movie && (episode == null || episode <= 0)) return null;
    if (!anime && tmdbIsTv && ids.containsKey('tmdb')) ids['type'] = 'tv';
    final seasoned =
        !anime &&
        season != null &&
        season > 0 &&
        seasonEpisode != null &&
        seasonEpisode > 0;
    return {
      if (movie)
        'movie': {'ids': ids}
      else if (anime)
        'anime': {'ids': ids}
      else
        'show': {'ids': ids},
      if (!movie)
        'episode': {
          if (seasoned) 'season': season,
          'number': seasoned ? seasonEpisode : episode,
        },
    };
  }

  SimklPlaybackSession? playbackSession({
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    int? episode,
    int? season,
    int? seasonEpisode,
    required bool Function() allowed,
  }) {
    if (!isConnected || !autoSync || !allowed()) return null;
    final body = playbackBody(
      malId: malId,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
      episode: episode,
      season: season,
      seasonEpisode: seasonEpisode,
    );
    if (body == null) return null;
    final token = _box.get('accessToken');
    final generation = _loginGeneration; // S63: queue marker
    return SimklPlaybackSession((action, progress) {
      // Simkl requires ordered requests; never delay the player for the network.
      unawaited(_playbackQueue.run(() async {
        if (!isConnected ||
            !autoSync ||
            !allowed() ||
            generation != _loginGeneration ||
            token != _box.get('accessToken')) {
          return;
        }
        await _post('/scrobble/$action', {...body, 'progress': progress},
            generation: generation);
        if (action != 'start') invalidateListCache();
      }));
    });
  }

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    // The library just changed, so the cached copy is a lie. Dropped
    // FIRST, so a throw further down still leaves it correct.
    invalidateListCache();
    if (kind == MediaKind.manga) return; // Simkl has no manga/novel API
    if (!isConnected || !autoSync) return;
    final generation = _loginGeneration; // S63: see _post
    // Movies are watched-once; "watching" is meaningless — wait for completion.
    final hasMovieId = tmdbId != null || (imdbId != null && imdbId.isNotEmpty);
    if (malId == null && !tmdbIsTv && hasMovieId) return;
    final ok = await _addToList(
        _target(malId, tmdbId, tmdbIsTv, imdbId), 'watching',
        generation: generation);
    if (!ok) {
      throw const TrackerWriteException('Simkl rejected markWatching',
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
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false, // no manga/novel API to disambiguate — ignored
  }) async {
    // The library just changed, so the cached copy is a lie. Dropped
    // FIRST, so a throw further down still leaves it correct.
    invalidateListCache();
    if (kind == MediaKind.manga) return; // Simkl has no manga/novel API
    if (!isConnected || !autoSync || episode <= 0) return;
    final t = _target(malId, tmdbId, tmdbIsTv, imdbId);
    if (t == null) return;
    final bool isMovie = t.bucket == 'movies';
    final obj = isMovie
        ? {'ids': t.ids} // a movie: mark the whole thing watched
        : {'ids': t.ids, ...watchedBody(episode, season, seasonEpisode, malId)};
    final ok = await _post('/sync/history', _body(t, obj),
        generation: _loginGeneration); // S63: capture at write entry
    // Logged either way, not just on failure. A scrobble happens once per
    // finished episode, so it's a line an hour at worst — and "Simkl says I'm
    // still on S3E2" is otherwise unanswerable: nothing recorded what we sent
    // or whether Simkl took it.
    ErrorReporting.debug(
      '[simkl] scrobble ${t.ids} '
      // What actually goes in the request, not what the source called it.
      // Printing the source's number here once read as "s3e19" for an episode
      // correctly sent as s3e3 — a log that disagrees with the request is
      // worse than none.
      '${obj.containsKey('seasons') ? 's${season}e1-$seasonEpisode' : 'e1-$episode'} '
      '${obj.containsKey('seasons') ? '(seasoned' : '(flat'}'
      // Only when the source called it something else, which is the case
      // worth being able to spot in a shared log.
      '${obj.containsKey('seasons') && seasonEpisode != episode ? ', source e$episode)' : ')'} '
      '→ ${ok ? 'ok' : 'rejected'}',
    );
    if (!ok) {
      throw const TrackerWriteException('Simkl rejected the scrobble',
          transient: true);
    }
  }

  /// The watched-episode half of a `/sync/history` show entry.
  ///
  /// Simkl keeps a series as ONE entry with seasons inside it, so an episode
  /// number alone can't say which season — S3E3 and S1E3 are both "3". That is
  /// why a multi-season series looked stuck: every episode landed against the
  /// same season no matter what was actually watched.
  ///
  /// The season is only sent when it can be trusted:
  ///
  /// - [season] must be non-null, i.e. the source genuinely reported one.
  ///   Callers pass `Episode.season`, never `seasonOf()` — the latter falls
  ///   back to parsing the episode TITLE, and a guess written into someone's
  ///   history is worse than the flat numbering it replaces.
  /// - [seasonEpisode] must be known — the episode's position INSIDE its
  ///   season. [episode] is whatever the source calls it, and sources disagree:
  ///   one numbers Reacher's season 3 as 17-24, another as 1-8. Sending 19 as
  ///   "season 3 episode 19" records an episode that season doesn't have, and
  ///   Simkl accepts it with a 2xx while storing nothing — which reads as
  ///   working right up until you look at the website.
  /// - [malId] must be null. A MAL id resolves to a season-specific anime
  ///   entry whose episodes start at 1, so "season 3" is meaningless there and
  ///   sending it would break the anime path, which is correct today.
  ///
  /// Anything else keeps the flat shape this has always sent.
  @visibleForTesting
  static Map<String, dynamic> watchedBody(
    int episode,
    int? season,
    int? seasonEpisode,
    MalId? malId,
  ) {
    if (season == null || season <= 0 || seasonEpisode == null ||
        seasonEpisode <= 0 || malId != null) {
      return {'episodes': _upTo(episode)};
    }
    return {
      'seasons': [
        {'number': season, 'episodes': _upTo(seasonEpisode)},
      ],
    };
  }

  /// Episodes 1..[n], which is how progress is expressed to Simkl.
  ///
  /// MAL and AniList keep a high-water mark: say "episode 8" and the list reads
  /// 8/220. Simkl instead counts the DISTINCT episodes it has been told about,
  /// so sending only the one just finished left an account that had watched
  /// eight episodes reading "Watching · 1". [setStatus] already worked around
  /// this; scrobbling never did, which is the other half of "Simkl tracking
  /// doesn't work".
  ///
  /// Re-sending the earlier ones every time is deliberate: it costs one request
  /// either way, Simkl ignores episodes it already has, and it self-heals a
  /// history with gaps — episodes watched before the account was connected, or
  /// on another device, or skipped.
  static List<Map<String, dynamic>> _upTo(int n) => [
    for (var i = 1; i <= n; i++) {'number': i},
  ];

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
    // The library just changed, so the cached copy is a lie. Dropped
    // FIRST, so a throw further down still leaves it correct.
    invalidateListCache();
    if (kind == MediaKind.manga) return; // Simkl has no manga/novel API
    if (!isConnected) return;
    final generation = _loginGeneration; // S63: see _post
    final ok = await _addToList(
        _target(malId, tmdbId, tmdbIsTv, imdbId), status.simkl,
        generation: generation);
    if (!ok) {
      throw const TrackerWriteException('Simkl rejected the status write',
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
    // The library just changed, so the cached copy is a lie. Dropped
    // FIRST, so a throw further down still leaves it correct.
    invalidateListCache();
    if (kind == MediaKind.manga) return; // Simkl has no manga/novel API
    if (!isConnected) return;
    // A pinned id wins over id resolution, exactly as in updateEntry — without
    // it a corrected match removes whatever the app originally guessed.
    final pinned = trackerPositiveIdText(pinnedId);
    final ({String bucket, Map<String, dynamic> ids})? t = pinned != null
        ? (bucket: 'shows', ids: <String, dynamic>{'simkl': '$pinned'})
        : _target(malId, tmdbId, tmdbIsTv, imdbId);
    if (t == null) return;
    final ok = await _post('/sync/history/remove', _body(t, {'ids': t.ids}),
        generation: _loginGeneration); // S63: capture at write entry
    if (!ok) {
      throw const TrackerWriteException('Simkl rejected the removal',
          transient: true);
    }
  }

  // ── Library read-back (for the My List tracker switcher) ────────────────────

  /// Expand a Simkl `poster` path (e.g. `12/12abcd0e1f2a3b4c`) into a full CDN
  /// url. Simkl serves posters from `simkl.in/posters/<path>_<size>.jpg`; `_m`
  /// is the medium thumbnail. Already-absolute urls pass through unchanged.
  static ImageUrl? _posterUrl(Object? rawPoster) {
    // S101 jarum101: poster spasi tepi kosong (pola
    // cover S100) — trim dulu, internal tetap ditolak.
    if (rawPoster is! String) return null;
    final poster = rawPoster.trim();
    if (poster.isEmpty) return null;
    // S95 jarum95: prefix 'http' menerima httpx:// dan
    // path '../' lolos ke URL simkl.in — hanya http(s)
    // berhost atau path poster relatif kanonik.
    final uri = Uri.tryParse(poster);
    if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        !poster.contains(RegExp(r'\s'))) {
      return ImageUrl(poster);
    }
    if (RegExp(r'^[A-Za-z0-9][A-Za-z0-9/_-]*$').hasMatch(poster) &&
        !poster.contains('..')) {
      return ImageUrl('https://simkl.in/posters/${poster}_m.jpg');
    }
    return null;
  }

  /// Map a Simkl list name to our [WatchStatus]. `notinteresting` collapses to
  /// dropped; unknown values yield null (the entry is skipped).
  // S99 jarum99: status ' Watching '/'COMPLETED' entri
  // dibuang senyap — definisi enum kanonik.
  static WatchStatus? _statusFromSimkl(Object? status) =>
      switch (trackerEnumText(status)) {
    'watching' => WatchStatus.watching,
    'plantowatch' => WatchStatus.planning,
    'completed' => WatchStatus.completed,
    'hold' => WatchStatus.paused,
    'dropped' || 'notinteresting' => WatchStatus.dropped,
    _ => null,
  };

  /// Simkl returns several numeric fields as STRINGS (e.g. `ids.mal:"16498"`),
  /// so a plain `as num?` cast THROWS and would blank the whole list. Parse
  /// defensively — accept num or numeric string, else null.
  // S93 jarum93: _asInt dihapus — id/progress/total kini
  // satu definisi kanonik tracker.dart, bukan tryParse
  // yang menerima negatif/pecahan/'+3'/'0x10'.
  // S94 jarum94: 'NaN'/'Infinity' lolos _asDouble dan
  // score<=0 false untuk NaN — hanya finite yang sah.
  // S100 jarum100: '8e0'/'+8' lolos tryParse longgar —
  // definisi desimal kanonik tracker.dart.
  static double? _asDouble(Object? v) => trackerFiniteDoubleText(v);

  /// The last parsed library, and when it landed.
  ///
  /// `/sync/all-items?extended=full` returns the WHOLE library — 1024 items
  /// for the account in the report this came from — and a shared log caught it
  /// running 37 times in two hours, three of those inside three seconds. Simkl
  /// enforces a daily request budget, which is how tracking quietly stops
  /// working halfway through a session.
  ///
  /// HomeCubit caches it too, but drops that on every `load(reset: true)` — a
  /// source switch, a retry, pull-to-refresh — none of which change what is on
  /// somebody's Simkl list. This survives those.
  ///
  /// Short on purpose, and every write below clears it outright, so adding,
  /// removing or rescoring an entry shows immediately rather than after a
  /// timer.
  List<TrackerListItem>? _listCache;
  DateTime? _listCacheAt;
  // S62: the cache is keyed to the session that fetched it —
  // generation + token. Disconnect/import also invalidate it
  // outright, so the old account's library is never served to
  // a new account inside the TTL with no request at all.
  int? _listCacheGeneration;
  String? _listCacheToken;
  static const Duration listCacheTtl = Duration(minutes: 5);

  /// Whether a library cached at [at] may still be served at [now]. Pulled
  /// out so the window is testable without a Dio, a Hive box and a login.
  @visibleForTesting
  static bool listCacheFresh(DateTime? at, DateTime now) =>
      at != null && now.difference(at) < listCacheTtl;

  /// Forget the cached library. Called by every write in this class, and
  /// available to a caller that genuinely wants fresh data.
  void invalidateListCache() {
    _listCache = null;
    _listCacheAt = null;
    _listCacheGeneration = null;
    _listCacheToken = null;
  }

  String? get _tokenValue {
    final t = _box.get('accessToken');
    return t is String && t.trim().isNotEmpty ? t.trim() : null;
  }

  /// Read the connected user's full Simkl library — anime, TV shows AND movies —
  /// as metadata stubs + status. Best-effort: `[]` when disconnected or on ANY
  /// error (never throws).
  @override
  Future<List<TrackerListItem>> fetchList() async {
    if (!isConnected) return const [];
    // S62: capture generation + token; the cache only hits for
    // the session that fetched it, and a swap mid-flight fails
    // closed instead of returning/caching the old library.
    final generation = _loginGeneration;
    final tokenUsed = _tokenValue;
    if (tokenUsed == null) return const [];
    bool stillCurrent() =>
        generation == _loginGeneration && _tokenValue == tokenUsed;
    final hit = _listCache;
    final at = _listCacheAt;
    if (hit != null &&
        _listCacheGeneration == generation &&
        _listCacheToken == tokenUsed &&
        listCacheFresh(at, DateTime.now())) {
      return hit;
    }
    try {
      // `/sync/all-items` (no type) returns every list: { anime, shows, movies }.
      final res = await _dio.get<dynamic>(
        '$_api/sync/all-items?extended=full',
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final data = res.data;
      if (data is! Map) {
        ErrorReporting.debug(
          '[simkl] fetchList: unexpected — status=${res.statusCode} '
          '${data.runtimeType}',
        );
        return const [];
      }

      final out = <TrackerListItem>[];
      // Parse one bucket. Anime is keyed by MAL id (type anime); shows/movies by
      // TMDB id (type movie — TV groups under "Movies & TV"). [isTv] lets the
      // edit sheet write shows back to Simkl's `shows` bucket, not `movies`.
      void parseBucket(
        Object? list, {
        required ProviderType type,
        required bool anime,
        required bool isTv,
      }) {
        if (list is! List) return;
        for (final e in list) {
          if (e is! Map) continue;
          final status = _statusFromSimkl(e['status']);
          if (status == null) continue;
          // Media nests under "show" (anime/shows) or "movie"; some variants
          // inline the fields on the entry itself.
          final media = (e['show'] is Map)
              ? e['show'] as Map
              : (e['movie'] is Map)
                  ? e['movie'] as Map
                  : e;

          final ids = (media['ids'] is Map) ? media['ids'] as Map : const {};
          // Simkl is inconsistent about this key: the sync endpoints answer
          // with `simkl`, /search/* with `simkl_id`. Accept either everywhere
          // rather than guess per endpoint.
          // S92 jarum92: id _asInt menerima pecahan dipotong/
          // -3/0/'+55'/'0x10' — definisi kanonik (string digit
          // ids.mal nyata tetap utuh); tanpa id valid apa pun
          // baris dibuang, bukan fallback out.length mengarang
          // identitas yang bertabrakan antar-refresh.
          // S97 jarum97: ids.simkl rusak tidak memblokir
          // simkl_id sah (?? hanya menangkap null).
          final simklId = trackerPositiveIdText(ids['simkl']) ??
              trackerPositiveIdText(ids['simkl_id']);
          final malId = anime ? trackerPositiveIdText(ids['mal']) : null;
          final tmdbId = anime ? null : trackerPositiveIdText(ids['tmdb']);
          if (simklId == null && malId == null && tmdbId == null) continue;
          // The user's own list is the best id map we get: these are the
          // titles they actually open, and every entry carries both ids. Free
          // here, saves a lookup later.
          if (tmdbId != null && simklId != null) {
            SimklCatalogue.rememberSimklId(TmdbId(tmdbId), simklId);
          }
          // S97 jarum97: title media kosong/spasi tidak
          // memblokir title entry sah.
          final title = trackerEntryTitleText(media['title']) ??
              trackerEntryTitleText(e['title']) ??
              'Unknown';

          final score = trackerScore10(_asDouble(e['user_rating']));

          // Simkl dates arrive as strings; last_watched_at is the meaningful
          // "updated", with the watchlist-added date as the fallback for
          // something planned but never watched.
          // S96 jarum96: last_watched num/Map tidak jadi
          // tanggal karangan / memblokir fallback added.
          out.add(TrackerListItem(
            updatedAt: trackerDateText(e['last_watched_at']) ??
                trackerDateText(e['added_to_watchlist_at']),
            item: MediaItem(
              id: EntityId('tracker:simkl:${simklId ?? malId ?? tmdbId}'),
              title: title,
              // S99 jarum99: poster media rusak tidak
              // memblokir poster entry sah.
              cover: ImageUrl.fromNullable(
                  _posterUrl(media['poster']) ?? _posterUrl(e['poster'])),
              url: WebUrl(''),
              type: type,
              sourceId: SourceId(''),
              malId: MalId.fromNullable(malId),
              tmdbId: TmdbId.fromNullable(tmdbId),
              tmdbIsTv: isTv,
            ),
            status: status,
            progress: trackerCountText(e['watched_episodes_count']),
            score: score,
            tmdbIsTv: isTv,
            // `extended=full` carries the total on both the entry and the
            // nested media; take whichever is present. No next-airing field
            // exists on this endpoint, so that stays null.
            // S97 jarum97: total entry rusak tidak
            // memblokir total media sah.
            totalEpisodes:
                trackerPositiveIdText(e['total_episodes_count']) ??
                    trackerPositiveIdText(media['total_episodes_count']),
          ));
        }
      }

      parseBucket(data['anime'],
          type: ProviderType.anime, anime: true, isTv: false);
      parseBucket(data['shows'],
          type: ProviderType.movie, anime: false, isTv: true);
      parseBucket(data['movies'],
          type: ProviderType.movie, anime: false, isTv: false);

      ErrorReporting.debug(
        '[simkl] fetchList: ${out.length} items '
        '(anime=${data['anime'] is List ? (data['anime'] as List).length : 0} '
        'shows=${data['shows'] is List ? (data['shows'] as List).length : 0} '
        'movies=${data['movies'] is List ? (data['movies'] as List).length : 0})',
      );
      if (!stillCurrent()) return const [];
      _listCache = out;
      _listCacheAt = DateTime.now();
      _listCacheGeneration = generation;
      _listCacheToken = tokenUsed;
      return out;
    } catch (e) {
      ErrorReporting.debug('fetchList failed: $e', context: 'simkl');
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
    bool novel = false, // no manga/novel API to disambiguate — ignored
  }) async {
    if (kind == MediaKind.manga) return null; // Simkl has no manga/novel API
    if (!isConnected) return null;
    // Simkl has no cheap single-item status read, so the library is filtered
    // instead — by MAL id (anime), a pinned Simkl id, or TMDB id (films and
    // series, which carry no MAL id).
    //
    // Movies and TV used to bail out here, which meant Apply really did write
    // to Simkl and the Tracking button then had nothing to re-read, so its
    // icon never changed and the sync looked like it had failed. The library
    // already carries `tmdbId` for both buckets (see parseBucket), so there is
    // nothing extra to fetch.
    final pinned = trackerPositiveIdText(pinnedId);
    if (malId == null && pinned == null && tmdbId == null) return null;
    // S62: generation + token capture — fetchList failing closed
    // covers a swap during its request, this covers a same-value
    // re-login landing while a cache-hit list is filtered.
    final generation = _loginGeneration;
    final tokenUsed = _tokenValue;
    if (tokenUsed == null) return null;
    final list = await fetchList();
    if (generation != _loginGeneration || _tokenValue != tokenUsed) {
      return null;
    }
    for (final it in list) {
      final matchesMal = malId != null && it.item.malId == malId;
      final matchesPinned =
          pinned != null && it.item.id == 'tracker:simkl:$pinned';
      // TMDB numbers a film and a series independently, so the same id is two
      // different titles depending on which. Matching the number alone would
      // hand back somebody else's entry — the kind has to agree too.
      final matchesTmdb = tmdbId != null &&
          it.item.tmdbId == tmdbId &&
          it.tmdbIsTv == tmdbIsTv;
      if (matchesMal || matchesPinned || matchesTmdb) {
        // Library ids are stored as `tracker:simkl:<id>`; the trailing id is
        // what simkl.com puts in a url. Anything else shape-wise → no link.
        const prefix = 'tracker:simkl:';
        final simklId = it.item.id.startsWith(prefix)
            ? it.item.id.substring(prefix.length)
            : null;
        return TrackerEntry(
          trackerName: displayName,
          onList: true,
          // simkl.com files these under three different paths; /anime/ for a
          // film would 404. Anime stays exactly as it was.
          url: WebUrl.fromNullable(simklId == null
              ? null
              : 'https://simkl.com/'
                    '${matchesMal || malId != null ? 'anime' : (it.tmdbIsTv ? 'tv' : 'movies')}'
                    '/$simklId'),
          title: it.item.title,
          status: it.status,
          score: it.score,
          progress: it.progress,
        );
      }
    }
    return null;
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
    // The library just changed, so the cached copy is a lie. Dropped
    // FIRST, so a throw further down still leaves it correct.
    invalidateListCache();
    if (kind == MediaKind.manga) return; // Simkl has no manga/novel API
    if (!isConnected) return;
    final pinned = trackerPositiveIdText(pinnedId);
    final ({String bucket, Map<String, dynamic> ids})? target = pinned != null
        ? (bucket: 'shows', ids: <String, dynamic>{'simkl': '$pinned'})
        : _target(malId, tmdbId, tmdbIsTv, imdbId);
    if (target == null) {
      throw const TrackerWriteException('Simkl entry not found',
          transient: false);
    }
    // S63: generation marker across the sequential steps — a
    // same-value re-login between steps stops the later ones.
    final generation = _loginGeneration;
    if (status != null) {
      final ok =
          await _addToList(target, status.simkl, generation: generation);
      if (!ok) {
        throw const TrackerWriteException('Simkl rejected the status write',
            transient: true);
      }
    }
    if (score != null) {
      final ok = await _post(
        '/sync/ratings',
        _body(target, {'ids': target.ids, 'rating': score.round().clamp(1, 10)}),
        generation: generation,
      );
      if (!ok) {
        throw const TrackerWriteException('Simkl rejected the rating write',
            transient: true);
      }
    }
    if (progress != null && progress > 0) {
      // Simkl counts distinct watched episodes, so mark 1..N to set progress N.
      final eps = [for (var n = 1; n <= progress; n++) <String, dynamic>{'number': n}];
      final ok = await _post(
          '/sync/history', _body(target, {'ids': target.ids, 'episodes': eps}),
          generation: generation);
      if (!ok) {
        throw const TrackerWriteException('Simkl rejected the progress write',
            transient: true);
      }
    }
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async {
    if (kind == MediaKind.manga) return const []; // Simkl has no manga/novel API
    if (query.trim().isEmpty) return const [];
    // Simkl keeps anime, movies and TV in SEPARATE catalogues. Searching
    // /search/anime for a movie is how "Change match" came back empty for
    // TMDB titles — the endpoint has to follow the kind.
    final path = switch (kind) {
      MediaKind.movie => 'movie',
      MediaKind.tv => 'tv',
      _ => 'anime',
    };
    final generation = _loginGeneration; // S64: search marker
    try {
      final res = await _dio.get<dynamic>(
        '$_api/search/$path?q=${Uri.encodeComponent(query)}&extended=full&limit=12',
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (generation != _loginGeneration) return const [];
      final list = res.data;
      if (list is! List) return const [];
      final out = <TrackerSearchResult>[];
      for (final e in list) {
        if (e is! Map) continue;
        final ids = (e['ids'] is Map) ? e['ids'] as Map : const {};
        // /search/* returns `simkl_id`, not `simkl` — reading only the latter
        // silently dropped EVERY search result, for anime as well as movies,
        // so "Change match" always said "No matches found".
        final simkl = trackerPositiveId(ids['simkl'] ?? ids['simkl_id']);
        if (simkl == null) continue;
        // S92 jarum92: total/year kanonik positif saja,
        // pecahan/negatif tidak dipotong/ditampilkan.
        final total = trackerPositiveIdText(e['total_episodes']) ??
            trackerPositiveIdText(e['episodes']);
        final year = trackerPositiveIdText(e['year']);
        out.add(TrackerSearchResult(
          trackerName: displayName,
          id: EntityId('$simkl'),
          // S102 jarum102: pola MAL search di atas.
          title: trackerEntryTitleText(e['title']) ?? 'Unknown',
          cover: ImageUrl.fromNullable(_posterUrl(e['poster'])),
          subtitle: year == null ? null : '$year',
          maxEpisodes: (total != null && total > 0) ? total : null,
        ));
      }
      return out;
    } catch (_) {
      return const [];
    }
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

    return {
      'accessToken': str('accessToken'),
      'viewerName': _cleanLabel(_box.get('viewerName')),
      'viewerAvatar': cleanTrackerAvatarUrl(str('viewerAvatar')),
    };
  }

  @override
  Future<void> importSession(Map<String, dynamic> s) async {
    // S48: relay payload is untrusted shape — reject a malformed
    // token outright and drop non-string viewer fields instead of
    // poisoning the box (cast crash on every later read).
    final token = s['accessToken'];
    if (token is! String || token.trim().isEmpty) return;
    final clean = <String, dynamic>{
      'accessToken': token.trim(),
      'viewerName': _cleanLabel(s['viewerName']),
      'viewerAvatar': cleanTrackerAvatarUrl(s['viewerAvatar']),
    };
    // S43: import cancels a pending connect; a disconnect
    // during the puts aborts it (no resurrection).
    final generation = ++_loginGeneration;
    _connecting = null;
    invalidateListCache(); // S62: never serve the previous account's list
    // S46: resolve only the pending captured synchronously.
    _resolvePendingFor(_pending, false);
    // S50: capture the previous session before the puts so
    // an aborted import can restore it (review49 jarum 2:
    // null entries in written deleted instead of restoring).
    final disconnectAtStart = _disconnectGeneration;
    final previous = <String, Object?>{
      for (final k in clean.keys) k: _box.get(k),
    };
    final written = <String, Object?>{};
    for (final k in const ['accessToken', 'viewerName', 'viewerAvatar']) {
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
      final restored = <String, Object?>{};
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

