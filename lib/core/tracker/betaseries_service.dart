import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';

import '../environment.dart';
import '../hive/safe_box.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../platform/apple_tv.dart';
import 'tracker.dart';
import 'tracker_avatar_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Exchanges an OAuth authorization [code] for a BetaSeries access token.
///
/// The exchange needs the app secret, which must never ship in the client,
/// so production wiring routes this through the `betaseries-oauth` Supabase
/// Edge Function (the secret lives only in that function's server env).
/// Returns null on any failure. Implementations must never log the code or
/// the returned token.
typedef BetaSeriesCodeExchange = Future<String?> Function(String code);

/// jarum146: the betaseries box may already be open as a
/// typed box, or not open at all. A plain Hive.box call
/// then throws HiveError, aborting the S48 fail-closed
/// session reads (disconnected / defaults, never a cast
/// throw) and every write/delete. Only the untyped /
/// Object spellings can hold our mixed session values;
/// any other open type (or closed) reads as the caller's
/// default and writes/deletes are zero-write, foreign
/// box untouched.
class _BetaSeriesBox {
  const _BetaSeriesBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(BetaSeriesService.boxName)) return null;
    try {
      return Hive.box<dynamic>(BetaSeriesService.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(BetaSeriesService.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(BetaSeriesService.boxName);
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

  Iterable<dynamic> get keys => _raw?.keys ?? const <dynamic>[];

  Future<void> deleteAll(Iterable<dynamic> keys) async {
    await _raw?.deleteAll(keys);
  }
}

/// BetaSeries tracker (shows + movies).
///
/// OAuth is the authorization-code flow: the browser opens
/// `https://www.betaseries.com/authorize` with the public API key as
/// `client_id`, BetaSeries redirects back to `hutatsu://auth/betaseries`
/// with a `code`, and the code is swapped for a token server-side (see
/// [BetaSeriesCodeExchange]). The API key itself is a build input
/// (`--dart-define=BETASERIES_API_KEY=...`); with no key injected the
/// tracker is honestly unconfigured and every operation fails closed.
///
/// Tokens are stored per Hutatsu account + viewer profile (the [scopeKey]
/// seam), so switching profile never leaks one profile's BetaSeries login
/// into another. In incognito the token is session-only (memory, never
/// persisted, never relayed). A Kids profile, or a profile identity that
/// has not loaded yet, fails closed for connect and for every read/write.
class BetaSeriesService extends ChangeNotifier implements Tracker {
  BetaSeriesService(
    this._dio, {
    BetaSeriesCodeExchange? exchangeCode,
    String? apiKey,
    bool Function()? identityLoaded,
    bool Function()? isKids,
    bool Function()? incognito,
    String Function()? scopeKey,
    bool listenForLinks = true,
  })  : _exchangeCode = exchangeCode,
        _apiKey = apiKey ?? Environment.betaSeriesApiKey,
        _identityLoaded = identityLoaded ?? (() => true),
        _isKids = isKids ?? (() => false),
        _incognito = incognito ?? (() => false),
        _scopeKey = scopeKey ?? (() => 'default') {
    // app_links has no tvOS impl; TV connects trackers via phone QR pairing.
    if (!listenForLinks || isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _onLink(uri);
        })
        .catchError((_) {});
  }

  final Dio _dio;
  final BetaSeriesCodeExchange? _exchangeCode;
  final String _apiKey;
  final bool Function() _identityLoaded;
  final bool Function() _isKids;
  final bool Function() _incognito;
  final String Function() _scopeKey;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  Completer<bool>? _pending;
  Future<bool>? _connecting;

  /// S44: generation whose callback was claimed synchronously
  /// (one-shot) — a duplicate during the exchange is refused
  /// without touching the pending connect.
  int? _callbackGeneration;

  /// S42: generation guard (the MAL/Simkl/MangaBaka pattern).
  /// Disconnect/timeout/newer connect bumps it, so an exchange
  /// or viewer fetch still in flight cannot resurrect a
  /// session the user just cancelled.
  int _loginGeneration = 0;

  /// S68: capture-at-intent accessor for the public writers
  /// whose generation is required (markEpisodeWatched /
  /// markMovieWatched) — a caller that decided to write under
  /// this session passes this value, so a swap before the
  /// call fails at the door instead of recapturing silently.
  int get loginGeneration => _loginGeneration;
  // S50: see Simkl — disconnect marker for import rollback.
  int _disconnectGeneration = 0;

  static const String boxName = 'betaseries';
  static const String _api = 'https://api.betaseries.com';
  static const String redirectUri = Environment.betaSeriesRedirectUri;

  /// How long a started connect stays valid for the browser round-trip.
  /// Persisted (outside incognito) so a callback that cold-starts the app
  /// still completes, while a stray/old callback link is ignored.
  static const Duration _connectWindow = Duration(minutes: 10);

  // Incognito session-only state. Never written to Hive, never exported.
  String? _sessionToken;
  String? _sessionViewerName;
  String? _sessionViewerAvatar;
  String? _sessionScope;
  Object? _sessionConnectStartedAt;
  String? _sessionConnectState;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  _BetaSeriesBox get _box => const _BetaSeriesBox();

  /// S77: a viewer label is stored and shown verbatim, so
  /// control, bidi-override/isolate, zero-width/BOM/
  /// soft-hyphen characters and overlong labels fail
  /// closed to null instead of spoofing the profile label
  /// (fake line, reversed text; see MangaBaka S76).
  /// ZWNJ/ZWJ (U+200C/U+200D) stay valid for script/emoji
  /// names.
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

  /// True only when a build-time API key was injected. The settings UI
  /// surfaces the unconfigured state instead of offering a dead connect.
  bool get isConfigured => _apiKey.trim().isNotEmpty;

  /// Identity gate: loaded identity and not a Kids profile. Fail-closed.
  bool get _gateOpen => _identityLoaded() && !_isKids();

  /// Opaque per account+profile storage prefix. The raw scope (account id +
  /// profile id) is hashed so Hive keys stay short and carry no identity.
  String get _scopePrefix {
    final digest = sha256.convert(utf8.encode(_scopeKey())).toString();
    return 's:${digest.substring(0, 32)}:';
  }

  String _key(String name) => '$_scopePrefix$name';

  // S67: async session flows capture the scope prefix at entry
  // and thread it — _key() recomputes from the live profile, so
  // a profile switch mid-await (which bumps no generation)
  // wrote profile A's token/viewer into profile B's scope.
  String _scopedKey(String scope, String name) => '$scope$name';

  bool get _sessionActive =>
      _incognito() &&
      _sessionToken != null &&
      _sessionScope == _scopePrefix;

  // S48: persisted values are read type-safely — a malformed relay
  // import, downgrade residue or corrupt box must fail closed
  // (disconnected / defaults), never throw a cast error on read.
  String? get _token {
    // S52: a whitespace-only session token is no token (null,
    // like the persisted read), never ''.
    if (_sessionActive) {
      final session = _sessionToken?.trim();
      return session != null && session.isNotEmpty ? session : null;
    }
    if (_incognito()) return null;
    final v = _box.get(_key('accessToken'));
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  @override
  String get displayName => 'BetaSeries';

  @override
  bool get supportsReading => false; // shows + movies only, no manga list

  @override
  bool get isConnected =>
      isConfigured &&
      (_token?.trim().isNotEmpty ?? false) &&
      viewerName != null;

  @override
  String? get viewerName {
    // S49/S50/S77: empty/whitespace/spoofing viewer is no viewer.
    if (_sessionActive) return _cleanLabel(_sessionViewerName);
    if (_incognito()) return null;
    return _cleanLabel(_box.get(_key('viewerName')));
  }

  @override
  ImageUrl? get viewerAvatar {
    if (_sessionActive) {
      final session = _sessionViewerAvatar;
      return ImageUrl.fromNullable(cleanTrackerAvatarUrl(session));
    }
    if (_incognito()) return ImageUrl.fromNullable(null);
    final v = _box.get(_key('viewerAvatar'));
    return ImageUrl.fromNullable(cleanTrackerAvatarUrl(v));
  }

  @override
  bool get autoSync {
    final v = _box.get(_key('autoSync'));
    return v is bool ? v : true;
  }

  @override
  set autoSync(bool value) {
    _box.put(_key('autoSync'), value);
    notifyListeners();
  }

  // ── OAuth ─────────────────────────────────────────────────────────────────

  /// The authorize URL the browser opens. Pure + exposed for tests.
  ///
  /// [state] is the per-connect CSRF nonce (see [connect]): BetaSeries
  /// echoes it on the redirect and [handleCallback] refuses any callback
  /// whose state does not match the one this connect started with, so a
  /// stray or injected `hutatsu://auth/betaseries?code=...` link cannot
  /// complete a login the user did not start in this window.
  static Uri authorizeUrl(String apiKey, {String? state}) => Uri.https(
        'www.betaseries.com',
        '/authorize',
        {
          'client_id': apiKey,
          'redirect_uri': redirectUri,
          if (state != null && state.isNotEmpty) 'state': state,
        },
      );

  /// S47: the connect mark is a per-attempt identity
  /// (`<startedAtMs>.<nonce>`), not a bare millisecond
  /// timestamp (AniList S46 pattern). Two attempts started in
  /// the same millisecond used to share one mark value, and a
  /// stale value-matched cleanup resuming between the
  /// reconnect's marker/state puts could erase the reconnect's
  /// mark. Bare-int marks persisted by older builds still
  /// parse (cold-start window unchanged).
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

  static String _randomState() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(32, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// The `code` from a `hutatsu://auth/betaseries?code=...` callback, or
  /// null when [uri] is not that callback or carries no code. Pure.
  static String? callbackCode(Uri uri) {
    if (uri.scheme != 'hutatsu' ||
        uri.host != 'auth' ||
        uri.path != '/betaseries') {
      return null;
    }
    final code = uri.queryParameters['code'];
    return (code == null || code.isEmpty) ? null : code;
  }

  @override
  Future<bool> connect() {
    // S44: a second tap joins the login already in flight
    // (the MAL/Simkl guard) instead of overwriting its
    // marker/state/pending pair.
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<bool> _connectOnce() async {
    if (!isConfigured || !_gateOpen || _exchangeCode == null) return false;
    final generation = ++_loginGeneration;
    final scope = _scopePrefix; // S67: see _scopedKey
    final mark = _newConnectMark();
    final state = _randomState();
    if (_incognito()) {
      _sessionConnectStartedAt = mark;
      _sessionConnectState = state;
      _sessionScope = scope;
    } else {
      // S47: state BEFORE the mark (Simkl/MAL order). Writing
      // the mark first left a window where a stale cleanup
      // resuming between the two puts saw this attempt's mark
      // with no state present and could erase it, so the real
      // callback then looked unsolicited and timed out.
      await _box.put(_scopedKey(scope, 'connectState'), state);
      // S44: never initiate the mark put for a cancelled
      // attempt — it could land after a reconnect's pair.
      if (generation != _loginGeneration) {
        await _clearConnectMarkerIf(state, mark, scope);
        return false;
      }
      await _box.put(_scopedKey(scope, 'connectStartedAt'), mark);
    }
    if (generation != _loginGeneration || scope != _scopePrefix) {
      // Disconnected (or profile switched) while the marker was
      // being written: do not leave a live marker/state behind,
      // and never launch under the new profile.
      await _clearConnectMarkerIf(state, mark, scope);
      return false;
    }
    final pending = Completer<bool>();
    _pending = pending;
    final ok = await launchUrl(
      authorizeUrl(_apiKey, state: state),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) {
      if (generation == _loginGeneration) {
        if (identical(_pending, pending)) _pending = null;
        await _clearConnectMarkerIf(state, mark, scope);
      } else {
        await _clearConnectMarkerIf(state, mark, scope);
      }
      return false;
    }
    try {
      return await pending.future.timeout(const Duration(minutes: 3));
    } catch (_) {
      // Timeout cancels the attempt even mid-exchange.
      if (generation == _loginGeneration) {
        _loginGeneration++;
        if (identical(_pending, pending)) _pending = null;
        await _clearConnectMarkerIf(state, mark, scope);
      }
      return false;
    }
  }

  void _onLink(Uri uri) {
    // S46: provider-error callbacks carry no code; forward them
    // too or a declined consent waits out the connect timeout.
    // handleCallback validates target + state before failing.
    final error = uri.queryParameters['error'];
    if (callbackCode(uri) == null &&
        (error == null || error.isEmpty)) {
      return;
    }
    handleCallback(uri);
  }

  bool get _connectInFlight {
    final started = _connectMarkStartedAt(_incognito()
        ? _sessionConnectStartedAt
        : _box.get(_key('connectStartedAt')));
    if (started == null) return false;
    final age = DateTime.now().millisecondsSinceEpoch - started;
    return age >= 0 && age <= _connectWindow.inMilliseconds;
  }

  /// Clear the marker only if it is still this attempt's (a
  /// newer connect's marker must survive a stale cleanup).
  Future<void> _clearConnectMarkerIf(
      String state, Object? startedAt, String scope) async {
    // S44: per-key value match — the other half of the pair
    // may already belong to a reconnect.
    if (_incognito()) {
      if (_sessionConnectState == state) _sessionConnectState = null;
      // S46 pair guard: a startedAt that happens to share this
      // attempt's millisecond belongs to the reconnect when its
      // (unique) state is present — never delete it (MAL pattern).
      if (_sessionConnectStartedAt == startedAt &&
          _sessionConnectState == null) {
        _sessionConnectStartedAt = null;
      }
      return;
    }
    if (_box.get(_scopedKey(scope, 'connectState')) == state) {
      await _box.delete(_scopedKey(scope, 'connectState'));
    }
    if (_box.get(_scopedKey(scope, 'connectStartedAt')) == startedAt &&
        _box.get(_scopedKey(scope, 'connectState')) == null) {
      await _box.delete(_scopedKey(scope, 'connectStartedAt'));
    }
  }

  /// S42: undo this attempt's token store after a cancel —
  /// only the exact token it stored, never a newer session's.
  /// With no token stored, viewer keys are residue of the
  /// cancelled attempt and go too.
  Future<void> _rollbackStoredToken(String token, String scope) async {
    if (_incognito()) {
      // S57: session viewer only dies with this attempt's own
      // session token; with the token already gone it may be a
      // new owner's and is retained (review56 jarum 1; MAL S56).
      // S58: a same-valued new-owner session token is covered by
      // the S57 fail-closed decision below (indistinguishable
      // without a per-key generation marker; pinned S58).
      if (_sessionToken == token) {
        _sessionToken = null;
        _sessionViewerName = null;
        _sessionViewerAvatar = null;
      }
      return;
    }
    final stored = _box.get(_scopedKey(scope, 'accessToken'));
    if (stored != token && stored != null) return;
    // S57: viewer keys only while this attempt's token is still
    // stored, value-matched against a synchronous capture —
    // never blind (review56 jarum 1; S42 residue, see MAL).
    // S57 decision (review56 jarum 3): a new owner value exactly
    // equal to the capture is indistinguishable without a
    // per-key generation marker; deleting it is fail-closed
    // (viewer label only, reconnect refetches), marker = board.
    final captured = <String, Object?>{
      for (final k in const ['viewerName', 'viewerAvatar'])
        k: _box.get(_scopedKey(scope, k)),
    };
    if (stored == token &&
        _box.get(_scopedKey(scope, 'accessToken')) == token) {
      await _box.delete(_scopedKey(scope, 'accessToken'));
    }
    if (stored == token) {
      for (final e in captured.entries) {
        if (e.value != null &&
            _box.get(_scopedKey(scope, e.key)) == e.value) {
          await _box.delete(_scopedKey(scope, e.key));
        }
      }
    }
    notifyListeners();
  }

  /// Complete a connect from the OAuth callback. Ignored (false) when no
  /// connect was started inside the window, when the gate is closed, when
  /// the echoed `state` does not match this connect's nonce, or when the
  /// exchange fails. Never logs the code or the token.
  Future<bool> handleCallback(Uri uri) async {
    // S44: one-shot claim is synchronous per generation; a
    // duplicate arriving during the exchange is refused here
    // instead of resolving the pending connect below.
    if (_callbackGeneration == _loginGeneration) return false;
    if (uri.scheme != 'hutatsu' ||
        uri.host != 'auth' ||
        uri.path != '/betaseries' ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    final pending = _pending;
    final code = callbackCode(uri);
    final providerError = uri.queryParameters['error'];
    // S45: a probe (no code, gate closed, no connect in flight,
    // wrong/missing state — including a stale callback from a
    // previous attempt arriving after a reconnect) is ignored
    // WITHOUT resolving the pending connect or consuming the
    // marker. This is the bridge rule MAL/Simkl/MangaBaka
    // already follow (ignoredStateMismatch): the state is a
    // 32-char random nonce a probe cannot guess, so consuming
    // the marker on mismatch only let any app/page that can
    // fire the scheme DoS the legitimate flow.
    if (!isConfigured || !_gateOpen) return false;
    // S46: no code AND no provider error is a probe (S45); an
    // error is judged below, after the state check, so a forged
    // error cannot kill the real flow (bridge order).
    if (code == null &&
        (providerError == null || providerError.isEmpty)) {
      return false;
    }
    if (!_connectInFlight || _exchangeCode == null) return false;
    // CSRF nonce: only the callback BetaSeries produced for THIS connect
    // carries the matching state. (No PKCE here: this is a
    // confidential-client exchange whose secret lives only in the
    // betaseries-oauth Edge Function; the code alone is useless
    // without that secret, and the redirect URI is pinned
    // server-side.)
    final scope = _scopePrefix; // S67: see _scopedKey
    final rawState =
        _incognito() ? null : _box.get(_scopedKey(scope, 'connectState'));
    final expectedState =
        _incognito() ? _sessionConnectState : (rawState is String ? rawState : null);
    final stateOk = expectedState != null &&
        expectedState.isNotEmpty &&
        uri.queryParameters['state'] == expectedState;
    if (!stateOk) return false;
    // One shot: the started-connect marker is consumed on the
    // accepted callback, so the same link can never be replayed.
    // Value-matched clear: a disconnect+reconnect during the
    // delete awaits must not lose its new marker pair.
    final startedAt = _incognito()
        ? _sessionConnectStartedAt
        : _box.get(_scopedKey(scope, 'connectStartedAt'));
    final generation = _loginGeneration;
    _callbackGeneration = generation;
    await _clearConnectMarkerIf(expectedState, startedAt, scope);
    if (code == null) {
      // S46: provider error answering THIS connect (state exact):
      // fail promptly instead of waiting out the 3-minute timeout
      // (bridge rejectedProviderError). Marker already spent.
      _resolvePendingFor(pending, false);
      return false;
    }
    try {
      // S52: padded/whitespace exchange token normalised at
      // the store boundary (see MAL _storeToken).
      final rawToken = await _exchangeCode(code);
      final token = rawToken?.trim();
      if (token == null || token.isEmpty) {
        _resolvePendingFor(pending, false);
        return false;
      }
      // Disconnect/timeout/newer connect during the exchange
      // wins: never store a token for a cancelled attempt.
      // S67: a profile switch during the exchange also wins —
      // this connect belongs to the captured scope, and storing
      // under the live scope planted A's token in B.
      if (generation != _loginGeneration || scope != _scopePrefix) {
        _resolvePendingFor(pending, false);
        return false;
      }
      await _storeToken(token, scope);
      if (generation != _loginGeneration || scope != _scopePrefix) {
        await _rollbackStoredToken(token, scope);
        _resolvePendingFor(pending, false);
        return false;
      }
      // S52: a new token must not inherit the previous
      // account's viewer if the fetch fails (MAL/Simkl pattern).
      if (_incognito()) {
        _sessionViewerName = null;
        _sessionViewerAvatar = null;
      } else {
        // S56: recheck between deletes (review55 jarum 1 family).
        await _box.delete(_scopedKey(scope, 'viewerName'));
        if (generation != _loginGeneration || scope != _scopePrefix) {
          await _rollbackStoredToken(token, scope);
          _resolvePendingFor(pending, false);
          return false;
        }
        await _box.delete(_scopedKey(scope, 'viewerAvatar'));
      }
      await _fetchViewer(generation, scope);
      if (generation != _loginGeneration || scope != _scopePrefix) {
        await _rollbackStoredToken(token, scope);
        _resolvePendingFor(pending, false);
        return false;
      }
      notifyListeners();
      final ok = viewerName != null;
      _resolvePendingFor(pending, ok);
      return ok;
    } catch (_) {
      _resolvePendingFor(pending, false);
      return false;
    }
  }

  /// S44: resolve only [pending] itself; clear the slot only
  /// when it still holds that same completer.
  void _resolvePendingFor(Completer<bool>? pending, bool ok) {
    if (pending == null) return;
    if (identical(_pending, pending)) _pending = null;
    if (!pending.isCompleted) pending.complete(ok);
  }

  Future<void> _storeToken(String token, String scope) async {
    final clean = token.trim();
    if (_incognito()) {
      _sessionToken = clean;
      _sessionScope = scope;
      return;
    }
    await _box.put(_scopedKey(scope, 'accessToken'), clean);
  }

  @override
  Future<void> disconnect() async {
    // A connect still in flight dies with the disconnect.
    _disconnectGeneration = ++_loginGeneration;
    _connecting = null; // S44: reconnect starts fresh, never joins cancelled
    // S46: resolve only the pending captured synchronously.
    _resolvePendingFor(_pending, false);
    _sessionToken = null;
    _sessionViewerName = null;
    _sessionViewerAvatar = null;
    _sessionScope = null;
    _sessionConnectStartedAt = null;
    _sessionConnectState = null;
    // Purge this scope's persisted session (and its title-resolution
    // cache) — other profiles' logins are untouched.
    final prefix = _scopePrefix;
    final keys = _box.keys
        .whereType<String>()
        .where((k) => k.startsWith(prefix))
        .toList();
    await _box.deleteAll(keys);
    notifyListeners();
  }

  // ── API plumbing ──────────────────────────────────────────────────────────

  /// Headers every BetaSeries request carries. Pure + exposed for tests.
  /// The token rides in a header, never in the URL (URLs get logged).
  static Map<String, String> apiHeaders(String apiKey, String? token) => {
        'X-BetaSeries-Key': apiKey,
        'X-BetaSeries-Version': '3.0',
        'User-Agent': 'Hutatsu',
        // S52: whitespace-only carries no Authorization; a
        // padded token rides trimmed.
        if (token != null && token.trim().isNotEmpty)
          'Authorization': 'Bearer ${token.trim()}',
      };

  bool get _canRead => isConfigured && _gateOpen && isConnected;
  bool get _canWrite => _canRead;
  bool get _canAutoWrite => _canWrite && autoSync;

  /// S58: [tokenUsed] captured at a public entry point; when it
  /// no longer matches the current token (reconnect/disconnect
  /// mid-flight) the request aborts fail-closed instead of
  /// running cross-account (review57 jarum 1 family). S59:
  /// tokenUsed is required non-null everywhere internal
  /// (review58 jarum 1) — a caller forgetting to thread it is a
  /// compile error, never a silent re-read of the current
  /// token. Single-request callers capture synchronously at
  /// entry and fail closed when there is no token.
  bool _tokenStillCurrent(String tokenUsed) => _token == tokenUsed;

  // S64: generation threaded beside the token value — a
  // same-value re-login mid-step passes value comparison, so
  // every internal request rechecks the captured generation
  // in its first synchronous segment (review63 jarum64).
  Future<dynamic> _get(String path, Map<String, dynamic>? query,
      String tokenUsed,
      {required int generation}) async {
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      return null;
    }
    final res = await _dio.get<dynamic>(
      '$_api$path',
      queryParameters: query,
      options: Options(
        headers: apiHeaders(_apiKey, tokenUsed),
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    return res.data;
  }

  Future<bool> _post(String path, Map<String, dynamic> data,
      {required String tokenUsed, required int generation}) async {
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      return false;
    }
    try {
      final res = await _dio.post<dynamic>(
        '$_api$path',
        data: data,
        options: Options(
          headers: apiHeaders(_apiKey, tokenUsed),
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      return res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _delete(String path, Map<String, dynamic> data,
      {required String tokenUsed, required int generation}) async {
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      return false;
    }
    try {
      final res = await _dio.delete<dynamic>(
        '$_api$path',
        data: data,
        options: Options(
          headers: apiHeaders(_apiKey, tokenUsed),
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      return res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  /// Member info for the connected account (`GET /members/infos`).
  // S66: generation required (single caller already threads
  // it) — an omitted marker compiled silently before.
  Future<void> _fetchViewer(int generation, String scope) async {
    // S59: capture synchronously; no token, no request.
    final tokenUsed = _token;
    if (tokenUsed == null) return;
    try {
      final d = await _get('/members/infos', null, tokenUsed,
          generation: generation);
      final member = d is Map ? d['member'] : null;
      if (member is! Map) return;
      // S67: profile switch mid-fetch — the viewer belongs to
      // the captured scope; never write it under the live one.
      if (generation != _loginGeneration || scope != _scopePrefix) return;
      // S53: mistyped viewer name/avatar is no viewer,
      // never stringified or cast-crashed (see MAL).
      // S54: first String-valid name wins — a mistyped or
      // whitespace login must not block a valid name/username
      // fallback; avatar is trimmed or rejected (review53
      // jarum 4).
      // S77: name fields fail closed on spoofing labels.
      // S83: avatar https-host fail-closed (cleanTrackerAvatarUrl).
      final name = _cleanLabel(member['login']) ??
          _cleanLabel(member['name']) ??
          _cleanLabel(member['username']);
      if (name == null) {
        // S55/S77: an explicit whitespace or spoofing name
        // field is no viewer — clear a retained pair;
        // absent/mistyped retains (broken response, not an
        // identity statement).
        final explicitBadLabel = [
          member['login'],
          member['name'],
          member['username'],
        ].any((v) => v is String && _cleanLabel(v) == null);
        if (explicitBadLabel) {
          // S56 decision (review55 jarum 3): one explicit
          // whitespace field among absent/mistyped siblings
          // still clears the pair; purely absent/mistyped
          // retains. Recheck + value-match per delete.
          if (generation != _loginGeneration) return;
          if (_incognito()) {
            _sessionViewerName = null;
            _sessionViewerAvatar = null;
          } else {
            final retainedName = _box.get(_scopedKey(scope, 'viewerName'));
            final retainedAvatar = _box.get(_scopedKey(scope, 'viewerAvatar'));
            if (retainedName != null &&
                _box.get(_scopedKey(scope, 'viewerName')) == retainedName) {
              await _box.delete(_scopedKey(scope, 'viewerName'));
            }
            if (generation != _loginGeneration) return;
            if (retainedAvatar != null &&
                _box.get(_scopedKey(scope, 'viewerAvatar')) == retainedAvatar) {
              await _box.delete(_scopedKey(scope, 'viewerAvatar'));
            }
          }
        }
        return;
      }
      final avatar = member['avatar'];
      final avatarUrl = avatar is Map
          ? cleanTrackerAvatarUrl(avatar['url'])
          : cleanTrackerAvatarUrl(avatar);
      if (_incognito()) {
        if (generation != _loginGeneration) return;
        _sessionViewerName = name;
        _sessionViewerAvatar = avatarUrl;
      } else {
        await _box.put(_scopedKey(scope, 'viewerName'), name);
        if (generation != _loginGeneration) {
          // Cancel landed during the write: remove this
          // attempt's viewer keys if they are still ours.
          if (_box.get(_scopedKey(scope, 'viewerName')) == name) {
            await _box.delete(_scopedKey(scope, 'viewerName'));
          }
          return;
        }
        if (avatarUrl != null) {
          await _box.put(_scopedKey(scope, 'viewerAvatar'), avatarUrl);
          if (generation != _loginGeneration &&
              _box.get(_scopedKey(scope, 'viewerAvatar')) == avatarUrl) {
            await _box.delete(_scopedKey(scope, 'viewerAvatar'));
          }
        } else {
          // S55: valid name + no usable avatar clears a
          // retained avatar (review54 jarum 3; see MAL).
          // Incognito already sets the session avatar null.
          // S56: generation + value-match guard (see MAL).
          final retainedAvatar = _box.get(_scopedKey(scope, 'viewerAvatar'));
          if (generation != _loginGeneration) return;
          if (retainedAvatar != null &&
              _box.get(_scopedKey(scope, 'viewerAvatar')) == retainedAvatar) {
            await _box.delete(_scopedKey(scope, 'viewerAvatar'));
          }
        }
      }
    } catch (_) {}
  }

  // ── Resolution (title / imdb / tmdb → BetaSeries id) ─────────────────────

  String _normTitle(String title) => title.trim().toLowerCase();

  Future<int?> _resolveShowId(
      {String? title,
      ImdbId? imdbId,
      required String tokenUsed,
      required int generation}) async {
    // S66: a stale generation resolves nothing — the cache-hit
    // path below returned an id with no generation check and
    // only the caller's post guard failed closed, misreported
    // as a rejected write.
    if (generation != _loginGeneration) return null;
    if (imdbId != null && imdbId.value.isNotEmpty) {
      try {
        final d = await _get(
            '/shows/display', {'imdb_id': imdbId.value}, tokenUsed,
            generation: generation);
        final show = d is Map ? d['show'] : null;
        final id = show is Map ? trackerPositiveId(show['id']) : null;
        if (id != null) return id;
      } catch (_) {}
    }
    if (title == null || title.trim().isEmpty) return null;
    final cacheKey = _key('show:${_normTitle(title)}');
    // S94 jarum94: cached resolve negatif/nol tidak dipakai.
    final cached = trackerPositiveId(_box.get(cacheKey));
    if (cached != null) {
      return generation == _loginGeneration ? cached : null;
    }
    final results = await _searchShows(title,
        tokenUsed: tokenUsed, generation: generation);
    if (results.isEmpty) return null;
    final id = results.first.id;
    // S64: no cache write under a swapped session.
    if (!_incognito() && generation == _loginGeneration) {
      await _box.put(cacheKey, id);
    }
    return id;
  }

  Future<int?> _resolveMovieId({
    String? title,
    TmdbId? tmdbId,
    ImdbId? imdbId,
    required String tokenUsed,
    required int generation,
  }) async {
    if (generation != _loginGeneration) return null; // S66: see show
    final query = <String, dynamic>{
      if (tmdbId != null) 'tmdb_id': tmdbId.value,
      if (tmdbId == null && imdbId != null && imdbId.value.isNotEmpty)
        'imdb_id': imdbId.value,
    };
    if (query.isNotEmpty) {
      try {
        final d = await _get('/movies/movie', query, tokenUsed,
            generation: generation);
        final movie = d is Map ? d['movie'] : null;
        final id = movie is Map ? trackerPositiveId(movie['id']) : null;
        if (id != null) return id;
      } catch (_) {}
    }
    if (title == null || title.trim().isEmpty) return null;
    final cacheKey = _key('movie:${_normTitle(title)}');
    // S94 jarum94: cached resolve negatif/nol tidak dipakai.
    final cached = trackerPositiveId(_box.get(cacheKey));
    if (cached != null) {
      return generation == _loginGeneration ? cached : null;
    }
    final results = await _searchMovies(title,
        tokenUsed: tokenUsed, generation: generation);
    if (results.isEmpty) return null;
    final id = results.first.id;
    if (!_incognito() && generation == _loginGeneration) {
      await _box.put(cacheKey, id);
    }
    return id;
  }

  Future<List<({int id, String title, String? cover})>> _searchShows(
    String title, {
    required String tokenUsed,
    required int generation,
  }) async {
    try {
      final d = await _get('/shows/search', {
        'title': title,
        'summary': 'true',
      }, tokenUsed, generation: generation);
      return _parseSearch(d, 'shows');
    } catch (_) {
      return const [];
    }
  }

  Future<List<({int id, String title, String? cover})>> _searchMovies(
    String title, {
    required String tokenUsed,
    required int generation,
  }) async {
    try {
      final d = await _get('/movies/search', {'title': title}, tokenUsed,
          generation: generation);
      return _parseSearch(d, 'movies');
    } catch (_) {
      return const [];
    }
  }

  static List<({int id, String title, String? cover})> _parseSearch(
    dynamic d,
    String listKey,
  ) {
    if (d is! Map) return const [];
    final list = d[listKey];
    if (list is! List) return const [];
    final out = <({int id, String title, String? cover})>[];
    for (final e in list) {
      if (e is! Map) continue;
      final id = trackerPositiveId(e['id']);
      if (id == null) continue;
      final images = e['images'];
      // S94 jarum94: poster cast String? membunuh
      // SELURUH search (catch []) — guard tipe per-baris.
      // S96 jarum96: poster bukan-url tidak memblokir
      // fallback show — satu definisi http(s) berhost.
      final cover = images is Map
          ? (trackerHttpUrlText(images['poster']) ??
              trackerHttpUrlText(images['show']))
          : null;
      // S100 jarum100: search title mentah spasi — trim
      // kanonik, kosong tetap baris judul kosong.
      out.add((
        id: id,
        title: trackerEntryTitleText(e['title']) ?? '',
        cover: cover
      ));
    }
    return out;
  }

  // ── Tracker writes ────────────────────────────────────────────────────────

  bool _isMovie(MediaKind kind) => kind == MediaKind.movie;

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!_canAutoWrite || kind == MediaKind.manga) return;
    final generation = _loginGeneration; // S64: writer marker
    final tokenUsed = _token;
    if (tokenUsed == null) return;
    if (_isMovie(kind)) {
      final id = await _resolveMovieId(
        title: title,
        tmdbId: tmdbId,
        imdbId: imdbId,
        tokenUsed: tokenUsed,
        generation: generation,
      );
      if (id != null &&
          !await _post('/movies/movie', {'id': id, 'state': 0},
              tokenUsed: tokenUsed, generation: generation)) {
        throw const TrackerWriteException('BetaSeries rejected markWatching',
            transient: true);
      }
      return;
    }
    final id = await _resolveShowId(
        title: title,
        imdbId: imdbId,
        tokenUsed: tokenUsed,
        generation: generation);
    if (id != null &&
        !await _post('/shows/show', {'id': id},
            tokenUsed: tokenUsed, generation: generation)) {
      throw const TrackerWriteException('BetaSeries rejected markWatching',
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
    bool novel = false,
  }) async {
    if (!_canAutoWrite || kind == MediaKind.manga) return;
    final generation = _loginGeneration; // S64: writer marker
    if (_isMovie(kind)) {
      final ok = await markMovieWatched(
          title: title,
          tmdbId: tmdbId,
          imdbId: imdbId,
          generation: generation);
      if (!ok) {
        throw const TrackerWriteException('BetaSeries rejected the scrobble',
            transient: true);
      }
      return;
    }
    final ok = await markEpisodeWatched(
      title: title,
      imdbId: imdbId,
      season: season ?? 1,
      episode: seasonEpisode ?? episode,
      generation: generation,
    );
    if (!ok) {
      throw const TrackerWriteException('BetaSeries rejected the scrobble',
          transient: true);
    }
  }

  /// Mark one episode watched: resolve the show, find the episode id for
  /// ([season], [episode]) via `GET /shows/episodes`, then
  /// `POST /episodes/watched` with that id (only that episode — no bulk).
  Future<bool> markEpisodeWatched({
    String? title,
    ImdbId? imdbId,
    int? showId,
    required int season,
    required int episode,
    required int generation,
  }) async {
    if (!_canWrite) return false;
    // S66/S68: a stale captured generation fails at the door,
    // before the new session's token is captured. Required —
    // a public caller cannot forget the capture silently.
    if (generation != _loginGeneration) {
      return false;
    }
    final tokenUsed = _token;
    if (tokenUsed == null) return false;
    final sid = showId ??
        await _resolveShowId(
            title: title,
            imdbId: imdbId,
            tokenUsed: tokenUsed,
            generation: generation);
    if (sid == null) return false;
    try {
      final d = await _get('/shows/episodes', {
        'id': sid,
        'season': season,
        'episode': episode,
      }, tokenUsed, generation: generation);
      final episodes = d is Map ? d['episodes'] : null;
      if (episodes is! List || episodes.isEmpty) return false;
      final first = episodes.first;
      final episodeId =
          first is Map ? trackerPositiveId(first['id']) : null;
      if (episodeId == null) return false;
      return _post('/episodes/watched', {'id': episodeId},
          tokenUsed: tokenUsed, generation: generation);
    } catch (_) {
      return false;
    }
  }

  /// Mark a movie watched: `POST /movies/movie` with `state: 1`
  /// (0 = to watch, 1 = watched, 2 = do not want to watch).
  Future<bool> markMovieWatched({
    String? title,
    TmdbId? tmdbId,
    ImdbId? imdbId,
    int? movieId,
    required int generation,
  }) async {
    if (!_canWrite) return false;
    if (generation != _loginGeneration) {
      return false; // S66/S68: see markEpisodeWatched
    }
    final tokenUsed = _token;
    if (tokenUsed == null) return false;
    final id = movieId ??
        await _resolveMovieId(
            title: title,
            tmdbId: tmdbId,
            imdbId: imdbId,
            tokenUsed: tokenUsed,
            generation: generation);
    if (id == null) return false;
    return _post('/movies/movie', {'id': id, 'state': 1},
        tokenUsed: tokenUsed, generation: generation);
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
    int? generation,
  }) async {
    if (!_canWrite || kind == MediaKind.manga) return;
    // S66: stale explicit generation is an account change,
    // not an entry-not-found / rejected write.
    if (generation != null && generation != _loginGeneration) {
      throw const TrackerWriteException(
          'BetaSeries write aborted: account changed',
          transient: true);
    }
    generation ??= _loginGeneration; // S64: writer marker
    final tokenUsed = _token;
    if (tokenUsed == null) return;
    if (_isMovie(kind)) {
      final id = await _resolveMovieId(
        title: title,
        tmdbId: tmdbId,
        imdbId: imdbId,
        tokenUsed: tokenUsed,
        generation: generation,
      );
      if (id == null) {
        throw const TrackerWriteException('BetaSeries entry not found',
            transient: false);
      }
      final state = switch (status) {
        WatchStatus.completed => 1,
        WatchStatus.dropped => 2,
        _ => 0,
      };
      if (!await _post('/movies/movie', {'id': id, 'state': state},
          tokenUsed: tokenUsed, generation: generation)) {
        throw const TrackerWriteException(
            'BetaSeries rejected the status write',
            transient: true);
      }
      return;
    }
    final id = await _resolveShowId(
        title: title,
        imdbId: imdbId,
        tokenUsed: tokenUsed,
        generation: generation);
    if (id == null) {
      throw const TrackerWriteException('BetaSeries entry not found',
          transient: false);
    }
    final ok = switch (status) {
      WatchStatus.planning ||
      WatchStatus.watching => await _post('/shows/show', {'id': id},
          tokenUsed: tokenUsed, generation: generation),
      // Bulk-watch the whole show.
      WatchStatus.completed => await _post('/shows/watch', {'id': id},
          tokenUsed: tokenUsed, generation: generation),
      WatchStatus.paused ||
      WatchStatus.dropped => await _post('/shows/archive', {'id': id},
          tokenUsed: tokenUsed, generation: generation),
    };
    if (!ok) {
      throw const TrackerWriteException('BetaSeries rejected the status write',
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
    if (!_canWrite || kind == MediaKind.manga) return;
    final generation = _loginGeneration; // S63: see updateEntry
    final tokenUsed = _token;
    if (tokenUsed == null) return;
    final pinned = pinnedId == null ? null : trackerPositiveIdText(pinnedId.value);
    if (_isMovie(kind)) {
      final id = pinned ??
          await _resolveMovieId(
              title: title,
              tmdbId: tmdbId,
              imdbId: imdbId,
              tokenUsed: tokenUsed,
              generation: generation);
      if (id != null &&
          (generation != _loginGeneration ||
              !await _delete('/movies/movie', {'id': id},
                  tokenUsed: tokenUsed, generation: generation))) {
        throw const TrackerWriteException('BetaSeries rejected the removal',
            transient: true);
      }
      return;
    }
    final id = pinned ??
        await _resolveShowId(
            title: title,
            imdbId: imdbId,
            tokenUsed: tokenUsed,
            generation: generation);
    if (id != null &&
        (generation != _loginGeneration ||
            !await _delete('/shows/show', {'id': id},
                tokenUsed: tokenUsed, generation: generation))) {
      throw const TrackerWriteException('BetaSeries rejected the removal',
          transient: true);
    }
  }

  // ── Tracker reads ─────────────────────────────────────────────────────────

  @override
  Future<List<TrackerListItem>> fetchList() async {
    if (!_canRead) return const [];
    // S63: generation alongside the S60 token-value guard — a
    // same-value re-login mid-flight passed the value check.
    final generation = _loginGeneration;
    final tokenUsed = _token;
    if (tokenUsed == null) return const [];
    final out = <TrackerListItem>[];
    try {
      final d = await _get('/shows/member', {'summary': 'true'}, tokenUsed,
          generation: generation);
      final shows = d is Map ? d['shows'] : null;
      if (shows is List) {
        for (final e in shows) {
          if (e is! Map) continue;
          final id = trackerPositiveId(e['id']);
          if (id == null) continue;
          final user = e['user'];
          // S100 jarum100: archived 1/'true' tetap watching
          // — definisi bool kanonik.
          final archived =
              user is Map && trackerBoolText(user['archived']) == true;
          final images = e['images'];
          out.add(
            TrackerListItem(
              item: MediaItem(
                id: EntityId('tracker:betaseries:$id'),
                // S99 jarum99: title list trim (entry S97).
                title: trackerEntryTitleText(e['title']) ?? '',
                // S97 jarum97: poster list rusak tidak
                // memblokir fallback show (pola search S96).
                cover: ImageUrl.fromNullable(images is Map
                    ? (trackerHttpUrlText(images['poster']) ??
                        trackerHttpUrlText(images['show']))
                    : null),
                type: ProviderType.anime,
                url: WebUrl(''),
                sourceId: SourceId(''),
              ),
              status: archived ? WatchStatus.dropped : WatchStatus.watching,
            ),
          );
        }
      }
    } catch (_) {}
    // S60 audit: swapped mid-flight — never return the old
    // account's shows under the new owner, and do not even
    // start the movie reads for a stale capture.
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      return const [];
    }
    for (final state in const [0, 1]) {
      try {
        final d = await _get('/movies/member', {
          'state': state,
          'summary': 'true',
        }, tokenUsed, generation: generation);
        final movies = d is Map ? d['movies'] : null;
        if (movies is! List) continue;
        for (final e in movies) {
          if (e is! Map) continue;
          final id = trackerPositiveId(e['id']);
          if (id == null) continue;
          final images = e['images'];
          out.add(
            TrackerListItem(
              item: MediaItem(
                id: EntityId('tracker:betaseries:movie:$id'),
                // S99 jarum99: title list trim (entry S97).
                title: trackerEntryTitleText(e['title']) ?? '',
                cover: ImageUrl.fromNullable(images is Map
                    ? (trackerHttpUrlText(images['poster']) ??
                        trackerHttpUrlText(images['show']))
                    : null),
                type: ProviderType.movie,
                url: WebUrl(''),
                sourceId: SourceId(''),
              ),
              status: state == 1
                  ? WatchStatus.completed
                  : WatchStatus.planning,
            ),
          );
        }
      } catch (_) {}
    }
    // S60: same stale-capture guard for the movie reads above.
    // S63: generation too (same-value re-login).
    return generation == _loginGeneration && _tokenStillCurrent(tokenUsed)
        ? out
        : const [];
  }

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
    if (!_canRead || kind == MediaKind.manga) return null;
    final tokenUsed = _token;
    if (tokenUsed == null) return null;
    // S62: generation marker beside the value guard — a
    // disconnect + re-import of the identical token mid-flight
    // passes value comparison, generation fails closed.
    final generation = _loginGeneration;
    final pinned = pinnedId == null ? null : trackerPositiveIdText(pinnedId.value);
    try {
      if (_isMovie(kind)) {
        final id = pinned ??
            await _resolveMovieId(
                title: title,
                tmdbId: tmdbId,
                imdbId: imdbId,
                tokenUsed: tokenUsed,
                generation: generation);
        if (id == null) return null;
        final d = await _get('/movies/movie', {
          'id': id,
          'summary': 'true',
          'includes': 'user',
        }, tokenUsed, generation: generation);
        final movie = d is Map ? d['movie'] : null;
        if (movie is! Map) return null;
        // S61: swap mid-flight — the old account's entry must
        // not render under the new owner (fetchList S60 shape).
        // S62: generation too (same-value re-login).
        if (generation != _loginGeneration ||
            !_tokenStillCurrent(tokenUsed)) {
          return null;
        }
        final user = movie['user'];
        final state = user is Map ? trackerCountText(user['state']) : null;
        return TrackerEntry(
          trackerName: displayName,
          onList: user is Map,
          title: trackerEntryTitleText(movie['title']),
          status: switch (state) {
            1 => WatchStatus.completed,
            2 => WatchStatus.dropped,
            0 => WatchStatus.planning,
            _ => null,
          },
        );
      }
      final id = pinned ??
          await _resolveShowId(
              title: title,
              imdbId: imdbId,
              tokenUsed: tokenUsed,
              generation: generation);
      if (id == null) return null;
      final d = await _get('/shows/display', {
        'id': id,
        'summary': 'true',
        'includes': 'user',
      }, tokenUsed, generation: generation);
      final show = d is Map ? d['show'] : null;
      if (show is! Map) return null;
      // S61: see the movie branch above. S62: generation too.
      if (generation != _loginGeneration ||
          !_tokenStillCurrent(tokenUsed)) {
        return null;
      }
      final user = show['user'];
      final archived =
          user is Map && trackerBoolText(user['archived']) == true;
      return TrackerEntry(
        trackerName: displayName,
        onList: user is Map,
        title: trackerEntryTitleText(show['title']),
        status: user is Map
            ? (archived ? WatchStatus.dropped : WatchStatus.watching)
            : null,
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
    if (!_canWrite || kind == MediaKind.manga) return;
    // S58: steps below capture their own token at entry; this
    // capture stops later steps after a mid-update account swap.
    // S59 INVARIANT (review58 jarum 3): each currency check and
    // the invocation of the next step form ONE synchronous
    // segment — no await between _tokenStillCurrent(tokenUsed)
    // and calling the step (which captures its own token
    // synchronously at entry), so a swap cannot land in the
    // gap. Inserting an await there reopens the cross-account
    // window; pinned by the S59 inter-step swap test.
    // S60 (review59 jarum 3): the FIRST step is inside the same
    // invariant — capture, currency check and invoking
    // setStatus form one synchronous segment, and the check is
    // written out so an await inserted between capture and the
    // first step cannot silently reopen the window.
    final generation = _loginGeneration; // S63: inter-step marker
    final tokenUsed = _token;
    if (tokenUsed == null) return;
    if (status != null && _tokenStillCurrent(tokenUsed)) {
      await setStatus(
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        status: status,
        kind: kind,
        generation: generation,
      );
    }
    if (progress != null &&
        progress > 0 &&
        !_isMovie(kind) &&
        generation == _loginGeneration &&
        _tokenStillCurrent(tokenUsed)) {
      final ok = await markEpisodeWatched(
        title: title,
        imdbId: imdbId,
        season: 1,
        episode: progress,
        generation: generation,
      );
      if (!ok) {
        throw const TrackerWriteException(
            'BetaSeries rejected the progress write',
            transient: true);
      }
    }
    if (score != null &&
        score > 0 &&
        _isMovie(kind) &&
        generation == _loginGeneration &&
        _tokenStillCurrent(tokenUsed)) {
      // Movie rating is 1–5 on BetaSeries; our score is 0–10.
      final id = await _resolveMovieId(
        title: title,
        tmdbId: tmdbId,
        imdbId: imdbId,
        tokenUsed: tokenUsed,
        generation: generation,
      );
      if (id == null) {
        throw const TrackerWriteException('BetaSeries entry not found',
            transient: false);
      }
      if (generation != _loginGeneration ||
          !await _post('/movies/note', {
            'id': id,
            'note': (score / 2).round().clamp(1, 5),
          }, tokenUsed: tokenUsed, generation: generation)) {
        throw const TrackerWriteException(
            'BetaSeries rejected the rating write',
            transient: true);
      }
    }
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!_canRead || kind == MediaKind.manga || query.trim().isEmpty) {
      return const [];
    }
    final generation = _loginGeneration; // S64: search marker
    final tokenUsed = _token;
    if (tokenUsed == null) return const [];
    final results = kind == MediaKind.movie
        ? await _searchMovies(query,
            tokenUsed: tokenUsed, generation: generation)
        : await _searchShows(query,
            tokenUsed: tokenUsed, generation: generation);
    if (generation != _loginGeneration) return const [];
    return [
      for (final r in results)
        TrackerSearchResult(
          trackerName: displayName,
          id: EntityId('${r.id}'),
          title: r.title,
          cover: ImageUrl.fromNullable(r.cover),
        ),
    ];
  }

  // ── TV relay session ──────────────────────────────────────────────────────

  @override
  Map<String, dynamic>? exportSession() {
    // An incognito session token is session-only by definition; relaying it
    // to another device would persist it there.
    if (_incognito() || !isConnected) return null;
    // S49: export only type-safe values (review48 jarum 4).
    String? str(String k) {
      final v = _box.get(_key(k));
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return {
      'accessToken': str('accessToken'),
      'viewerName': _cleanLabel(str('viewerName')),
      'viewerAvatar': cleanTrackerAvatarUrl(str('viewerAvatar')),
    };
  }

  @override
  Future<void> importSession(Map<String, dynamic> s) async {
    if (!isConfigured || !_gateOpen) return;
    // S48: relay payload is untrusted shape — reject a malformed
    // token outright and drop non-string viewer fields instead of
    // throwing a cast or poisoning the box.
    final rawToken = s['accessToken'];
    final token = rawToken is String ? rawToken.trim() : null;
    if (token == null || token.trim().isEmpty) return;
    final cleanViewerName = _cleanLabel(s['viewerName']);
    final cleanViewerAvatar = cleanTrackerAvatarUrl(s['viewerAvatar']);
    // S43: import cancels a pending connect; a disconnect
    // during the puts aborts it (no resurrection).
    final generation = ++_loginGeneration;
    final scope = _scopePrefix; // S67: see _scopedKey
    _connecting = null;
    // S46: resolve only the pending captured synchronously.
    _resolvePendingFor(_pending, false);
    if (_incognito()) {
      _sessionToken = token;
      _sessionScope = scope;
      _sessionViewerName = cleanViewerName;
      _sessionViewerAvatar = cleanViewerAvatar;
    } else {
      // S50: previous session for abort rollback (see Simkl).
      final disconnectAtStart = _disconnectGeneration;
      final previous = <String, Object?>{
        for (final k in const ['accessToken', 'viewerName', 'viewerAvatar'])
          k: _box.get(_scopedKey(scope, k)),
      };
      final written = <String, Object?>{};
      for (final k in const ['accessToken', 'viewerName', 'viewerAvatar']) {
        // S67: profile switch mid-import aborts into the same
        // rollback as a supersede, scoped to the captured keys.
        if (generation != _loginGeneration || scope != _scopePrefix) break;
        final v = k == 'accessToken'
            ? token
            : (k == 'viewerName' ? cleanViewerName : cleanViewerAvatar);
        await _box.put(_scopedKey(scope, k), v);
        written[k] = v;
      }
      if (generation != _loginGeneration || scope != _scopePrefix) {
        // S51: recheck per iteration (see Simkl restore).
        final restoreGeneration = _loginGeneration;
        final restored = <String, Object?>{};
        for (final e in written.entries) {
          final disconnected = _disconnectGeneration != disconnectAtStart;
          // S52: supersede mid-restore deletes aborted-import
          // residue instead of breaking into a stale pair, and
          // the put-in-flight undo is generation-aware so a
          // disconnect+reconnect of the same account survives
          // (see Simkl restore).
          final superseded =
              !disconnected && _loginGeneration != restoreGeneration;
          if (_box.get(_scopedKey(scope, e.key)) != e.value) continue;
          if (disconnected || superseded || previous[e.key] == null) {
            await _box.delete(_scopedKey(scope, e.key));
          } else {
            final genBeforePut = _loginGeneration;
            await _box.put(_scopedKey(scope, e.key), previous[e.key]);
            restored[e.key] = previous[e.key];
            // S53: undo on ANY generation change during the
            // put, incl. disconnect+reconnect (see Simkl).
            if (_loginGeneration != genBeforePut &&
                _box.get(_scopedKey(scope, e.key)) == previous[e.key]) {
              await _box.delete(_scopedKey(scope, e.key));
            }
          }
        }
        // S53: sweep early restored keys on supersede /
        // disconnect-last, exempting disconnect+reconnect
        // (see Simkl restore).
        // S54: exact reconnect generation only + per-key
        // recheck (see MangaBaka sweep, review53 jarum 1).
        final disconnectReconnect =
            _disconnectGeneration != disconnectAtStart &&
                _loginGeneration == _disconnectGeneration + 1;
        if (_loginGeneration != restoreGeneration &&
            !disconnectReconnect) {
          final sweepGeneration = _loginGeneration;
          for (final e in restored.entries) {
            if (_loginGeneration != sweepGeneration) break;
            if (_box.get(_scopedKey(scope, e.key)) == e.value) {
              await _box.delete(_scopedKey(scope, e.key));
            }
          }
        }
        return;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }
}

