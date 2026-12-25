import 'dart:async';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hive/hive.dart';

import '../async/latest_only.dart';
import '../platform/apple_tv.dart';
import '../privacy/incognito_mode.dart';
import 'discord_auth.dart';
import 'discord_config.dart';
import 'discord_gateway.dart';
import 'discord_sdk_gateway.dart';
import 'discord_presence.dart';
import 'discord_token_store.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S119 jarum119: external-assets payload -> `mp:` key,
/// fail-closed. The old raw casts threw on a wrong shape
/// and a blank/space path became a permanently cached
/// `mp:` key instead of falling back to the app logo.
String? discordExternalAssetKeyOrNull(Object? data) {
  if (data is! List || data.isEmpty) return null;
  final first = data.first;
  if (first is! Map) return null;
  final raw = first['external_asset_path'];
  if (raw is! String) return null;
  final path = raw.trim();
  if (path.isEmpty || path.contains(RegExp(r'\s'))) return null;
  return 'mp:$path';
}

/// jarum144: the discord box may already be open as a
/// typed box, or not open at all. A plain Hive.box call
/// then throws HiveError, aborting the S49 fail-closed
/// preference reads (defaults, never a cast throw) and
/// every write/delete. Only the untyped / Object
/// spellings can hold our mixed prefs; any other open
/// type (or closed) reads as the caller's default and
/// writes/deletes are zero-write, foreign box untouched.
class _DiscordBox {
  const _DiscordBox();

  // Siklus254: a shared box already open as Box<String> or
  // Box<bool> still reads its own typed values; a write of
  // the other type is rejected zero-write, box intact.
  dynamic get(dynamic key, {dynamic defaultValue}) {
    if (!Hive.isBoxOpen(DiscordRpc.boxName)) return defaultValue;
    for (final get in <dynamic Function()>[
      () => Hive.box<dynamic>(DiscordRpc.boxName).get(key),
      () => Hive.box<Object?>(DiscordRpc.boxName).get(key),
      () => Hive.box<Object>(DiscordRpc.boxName).get(key),
      () => Hive.box<String>(DiscordRpc.boxName).get(key),
      () => Hive.box<bool>(DiscordRpc.boxName).get(key),
    ]) {
      try {
        return get() ?? defaultValue;
      } catch (_) {}
    }
    return defaultValue;
  }

  Future<void> put(dynamic key, dynamic value) async {
    if (!Hive.isBoxOpen(DiscordRpc.boxName)) return;
    for (final put in <Future<void> Function()>[
      () => Hive.box<dynamic>(DiscordRpc.boxName).put(key, value),
      () => Hive.box<Object?>(DiscordRpc.boxName).put(key, value),
      () => Hive.box<Object>(DiscordRpc.boxName).put(key, value),
      if (value is String)
        () => Hive.box<String>(DiscordRpc.boxName).put(key, value),
      if (value is bool)
        () => Hive.box<bool>(DiscordRpc.boxName).put(key, value),
    ]) {
      try {
        await put();
        return;
      } catch (_) {}
    }
  }

  Future<void> delete(dynamic key) async {
    if (!Hive.isBoxOpen(DiscordRpc.boxName)) return;
    for (final delete in <Future<void> Function()>[
      () => Hive.box<dynamic>(DiscordRpc.boxName).delete(key),
      () => Hive.box<Object?>(DiscordRpc.boxName).delete(key),
      () => Hive.box<Object>(DiscordRpc.boxName).delete(key),
      () => Hive.box<String>(DiscordRpc.boxName).delete(key),
      () => Hive.box<bool>(DiscordRpc.boxName).delete(key),
    ]) {
      try {
        await delete();
        return;
      } catch (_) {}
    }
  }
}

/// Orchestrates Discord Rich Presence: holds the Gateway connection, the opt-in
/// toggle, and builds the "watching" / "browsing" presence. Stays connected
/// through Android `paused` (the video player routinely fires that). Clears on
/// player exit, disable, incognito, or process detach.
///
/// Login is OAuth2 + PKCE in the external browser (same pattern as the MAL
/// tracker): no client secret, short-lived access token with a stored refresh
/// token, profile from /users/@me. The old WebView token scraper is gone —
/// scraping a user token breaks whenever Discord renames a webpack chunk, and
/// user tokens are one ToS complaint away from a banned account.
/// Fail-closed view of the `discord` box (siklus208).
/// A closed box or one already open with a foreign value
/// type reads as the caller's default and writes are
/// zero-write, so damaged storage degrades to logged-out
/// defaults instead of throwing at every getter. A stored
/// value whose type disagrees with the caller's default is
/// corruption and also reads as the default; the next
/// explicit write overwrites it. Values are never logged.

class DiscordRpc {
  DiscordRpc(this._dio, {AppId? applicationId})
      : _applicationId = applicationId ?? DiscordConfig.applicationId;
  final Dio _dio;
  final AppId _applicationId;

  bool get _configured => DiscordConfig.configuredFor(_applicationId);

  static const String boxName = 'discord';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  _DiscordBox get _box => const _DiscordBox();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  Completer<bool>? _pendingAuth;
  bool _handlingRedirect = false;

  /// S42: generation guard (the tracker-login pattern).
  /// Logout/timeout/newer connect bumps it, so an exchange,
  /// profile fetch or token refresh still in flight cannot
  /// resurrect a session the user just logged out of.
  int _loginGeneration = 0;

  /// Last OAuth failure, human-readable for the settings screen to show.
  /// Null means "no error info" (e.g. the browser never came back).
  String? lastAuthError;

  DiscordGateway? _gateway;
  String? _accessToken;
  bool _enabled = false;
  bool _foreground = true;
  DiscordActivity? _current;
  final _latestPresence = LatestOnly();
  final Map<String, String> _assetCache = {}; // posterUrl -> "mp:..." key
  Timer? _clearTimer;
  Timer? _presenceSendTimer;

  /// F1 async/dispose: [start] registers a global incognito listener;
  /// without these guards every extra [start] stacked another one and
  /// nothing could ever release the listener, link subscription or
  /// timers. [dispose] is the single release point.
  bool _started = false;
  bool _disposed = false;

  /// In-flight [_connect], so concurrent callers (start + incognito
  /// flip + setEnabled) share one gateway instead of each creating
  /// one and leaking all but the last.
  Future<void>? _connecting;

  /// Android pauses (and sometimes disposes) the player when the native
  /// surface attaches. Immediate clear would wipe Watching; a short delay
  /// lets the next [setWatching] cancel it.
  static const Duration playerExitClearDelay = Duration(seconds: 2);

  bool get enabled => _enabled;
  bool get loggedIn =>
      (_accessToken ?? '').trim().isNotEmpty;

  // S49: persisted values are read type-safely — poisoned /
  // downgrade residue fails closed to defaults, never a cast
  // throw on read (same class as tracker S48/S49).
  String _strPref(String key, String fallback) {
    final v = _box.get(key);
    // S50: whitespace-only residue is no value (review49 jarum 1).
    return v is String && v.trim().isNotEmpty ? v.trim() : fallback;
  }

  bool _boolPref(String key, bool fallback) {
    final v = _box.get(key);
    return v is bool ? v : fallback;
  }

  String? _strOrNull(String key) {
    final v = _box.get(key);
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  /// Account profile from /users/@me (username, display name, avatar).
  String get username => _strPref('username', '');
  String get displayName => _strPref('displayName', '');
  ImageUrl get avatarUrl => ImageUrl(_strPref('avatarUrl', ''));

  /// Opt-in + credentials. Sending is not gated on Android `paused` — the
  /// player leaves Flutter paused for the whole episode.
  bool get _allowed =>
      _enabled && loggedIn && _configured && !IncognitoMode.on;

  bool get _canRun => _allowed;

  String get _skipReason {
    if (!_configured) return 'app id not configured';
    if (!loggedIn) return 'not logged in';
    if (!_enabled) return 'rich presence toggle off';
    if (IncognitoMode.on) return 'incognito';
    return 'ok';
  }

  /// Load persisted state + connect if everything's ready. Call at startup.
  /// Also retires any WebView-scraped user token left in secure storage: the
  /// OAuth session (Hive box) is the only credential now, and a leftover raw
  /// token must never silently keep self-botting.
  Future<void> start() async {
    if (_disposed) return;
    _enabled = _boolPref('enabled', false);
    _accessToken = _strOrNull('accessToken');
    await DiscordTokenStore.clear();
    if (_disposed) return;
    // Incognito pauses presence: flipping it on drops the connection, off resumes.
    if (!_started) {
      _started = true;
      IncognitoMode.notifier.addListener(_onIncognitoChanged);
    }
    ErrorReporting.debug(
      '[discord] start enabled=$_enabled loggedIn=$loggedIn '
      'configured=$_configured incognito=${IncognitoMode.on} '
      'foreground=$_foreground → $_skipReason',
    );
    if (_canRun) unawaited(_connect());
  }

  /// Release everything this instance owns: the global incognito
  /// listener, the app-links subscription, both timers, any pending
  /// OAuth wait and the gateway. Idempotent; [start] after dispose
  /// is a no-op. The app-lifetime singleton normally never calls
  /// this, but tests and a future DI reset must be able to.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _loginGeneration++;
    if (_started) {
      _started = false;
      IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    }
    await _linkSub?.cancel();
    _linkSub = null;
    _clearTimer?.cancel();
    _clearTimer = null;
    _presenceSendTimer?.cancel();
    _presenceSendTimer = null;
    final pending = _pendingAuth;
    _pendingAuth = null;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    await _disconnect();
  }

  void _onIncognitoChanged() {
    if (_disposed) return;
    ErrorReporting.debug('incognito=${IncognitoMode.on}', context: 'discord');
    if (_canRun) {
      unawaited(_connect());
    } else {
      unawaited(_disconnect());
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _box.put('enabled', value);
    ErrorReporting.debug('setEnabled $value', context: 'discord');
    if (_canRun) {
      unawaited(_connect());
    } else {
      if (!value) _current = null;
      unawaited(_disconnect());
    }
  }

  // ── OAuth login ─────────────────────────────────────────────────────────
  // Browser flow (external application, never a WebView): the
  // discord-<appId>:/authorize/callback redirect comes back through the
  // manifest intent-filter into [_onLink], like the tracker OAuth logins.

  void _ensureLinkListener() {
    if (_disposed || _linkSub != null || isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks
        .getInitialLink()
        .then((u) {
          if (u != null) _onLink(u);
        })
        .catchError((_) {});
  }

  String _random(int len) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Launch that never throws: some resolvers raise instead of returning
  /// false when nothing handles the URL.
  Future<bool> _tryLaunch(Uri url, LaunchMode mode) async {
    try {
      return await launchUrl(url, mode: mode);
    } catch (e) {
      ErrorReporting.debug('launch ($mode) threw: $e', context: 'discord');
      return false;
    }
  }

  /// Browser OAuth login. True when the session (tokens + profile) is stored.
  /// On false, [lastAuthError] says why (redirect mismatch, denied, timeout).
  /// Unconfigured (no Application ID in the build): returns false
  /// immediately, without launching anything or sending client_id=0.
  Future<bool> connect() async {
    if (!_configured) {
      lastAuthError =
          'A Discord Application ID must be set in the build first.';
      return false;
    }
    final active = _pendingAuth;
    if (active != null) return active.future;
    final generation = ++_loginGeneration;
    final pending = Completer<bool>();
    _pendingAuth = pending;
    lastAuthError = null;
    try {
      _ensureLinkListener();
      final verifier = _random(64);
      final state = _random(32);
      await _box.put('codeVerifier', verifier);
      await _box.put('oauthState', state);
      if (generation != _loginGeneration) {
        // Logged out while the verifier/state were being
        // written: clear only this attempt's pair, never launch.
        // S43: per-key value match, never an OR delete-all.
        if (_box.get('codeVerifier') == verifier) {
          await _box.delete('codeVerifier');
        }
        if (_box.get('oauthState') == state) {
          await _box.delete('oauthState');
        }
        return false;
      }
      final url = DiscordAuth.authorizeUri(
        applicationId: _applicationId,
        state: state,
        challenge: DiscordAuth.codeChallenge(verifier),
      );
      // Discord's Android app handles its action URI, not the web OAuth path.
      var opened = false;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        opened = await _tryLaunch(
          DiscordAuth.nativeAuthorizeUri(url),
          LaunchMode.externalApplication,
        ).timeout(const Duration(seconds: 10), onTimeout: () => false);
      }
      opened =
          opened ||
          await _tryLaunch(
            url,
            LaunchMode.externalApplication,
          ).timeout(const Duration(seconds: 10), onTimeout: () => false);
      if (generation != _loginGeneration) return false;
      if (!opened) {
        lastAuthError = 'Could not open Discord or the browser.';
        return false;
      }
      // The redirect can arrive before launchUrl finishes; retain this future.
      return await pending.future.timeout(const Duration(minutes: 3));
    } on TimeoutException {
      // Timeout cancels the attempt even mid-exchange.
      if (generation == _loginGeneration) _loginGeneration++;
      lastAuthError = 'Discord login timed out. Please try connecting again.';
      return false;
    } catch (_) {
      lastAuthError ??= 'Could not start Discord login. Please try again.';
      return false;
    } finally {
      if (identical(_pendingAuth, pending)) {
        await _box.delete('codeVerifier');
        await _box.delete('oauthState');
        _pendingAuth = null;
      }
      if (!pending.isCompleted) pending.complete(false);
    }
  }

  void _onLink(Uri uri) {
    if (!DiscordAuth.isCallback(uri, _applicationId)) return;
    unawaited(_handleRedirect(uri));
  }

  Future<void> _handleRedirect(Uri uri) async {
    // Ignore unrelated/stale links without cancelling the current login.
    final state = uri.queryParameters['state'];
    final saved = _strOrNull('oauthState');
    if (_handlingRedirect || state == null || saved == null || state != saved) {
      return;
    }
    _handlingRedirect = true;
    final generation = _loginGeneration;
    final pending = _pendingAuth;
    var ok = false;
    try {
      final error = uri.queryParameters['error'];
      if (error != null) {
        throw StateError(uri.queryParameters['error_description'] ?? error);
      }
      final code = uri.queryParameters['code'];
      if (code == null || code.isEmpty) {
        throw StateError('No authorization code received.');
      }
      final verifier = _strOrNull('codeVerifier');
      if (verifier == null || verifier.isEmpty) {
        throw StateError('Login expired. Please try again.');
      }
      ok = await _exchangeCode(code, verifier, generation);
      if (!ok) {
        lastAuthError ??= 'Discord could not complete login. Please try again.';
      }
    } catch (e) {
      lastAuthError = '$e'.replaceFirst('Bad state: ', '');
    } finally {
      _handlingRedirect = false;
      if (pending != null && !pending.isCompleted) pending.complete(ok);
    }
  }

  Future<bool> _exchangeCode(
      String code, String verifier, int generation) async {
    if (!_configured) {
      lastAuthError =
          'A Discord Application ID must be set in the build first.';
      return false;
    }
    try {
      final res = await _dio.post<dynamic>(
        DiscordAuth.tokenEndpoint,
        data: {
          'client_id': _applicationId,
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': DiscordAuth.redirectUri(_applicationId),
          'code_verifier': verifier,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final d = res.data;
      if (d is! Map || d['access_token'] == null) {
        final error = d is Map ? d['error'] : null;
        lastAuthError = error == 'invalid_client'
            ? 'Discord app setup is incomplete. Enable Public Client in its OAuth2 settings.'
            : 'Discord could not complete login (HTTP ${res.statusCode}${error == null ? '' : ': $error'}).';
        return false;
      }
      // Logout/timeout/newer connect during the exchange wins.
      if (generation != _loginGeneration) return false;
      final token = _cleanToken(d['access_token']);
      final stored = await _storeSession(d, generation);
      final expiresAt = stored?.expiresAt;
      if (expiresAt == null) {
        lastAuthError = 'Discord could not complete login.';
        return false;
      }
      if (generation != _loginGeneration) {
        await _rollbackStoredSession(token ?? '',
            refresh: _cleanToken(d['refresh_token']),
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return false;
      }
      await _fetchAccount(generation);
      if (generation != _loginGeneration) {
        await _rollbackStoredSession(token ?? '',
            refresh: _cleanToken(d['refresh_token']),
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return false;
      }
      _accessToken = _strOrNull('accessToken');
      ErrorReporting.debug('oauth login stored', context: 'discord');
      if (_canRun) unawaited(_connect());
      return true;
    } catch (e) {
      ErrorReporting.debug('code exchange failed: $e', context: 'discord');
      return false;
    }
  }

  /// S42: undo this attempt's session store after a cancel —
  /// only the exact access token it stored, never a newer
  /// session's. With no token stored, profile keys are
  /// residue of the cancelled attempt and go too.
  Future<void> _rollbackStoredSession(
    String token, {
    String? refresh,
    int? expiresAt,
    bool refreshLanded = false,
    bool expiresLanded = false,
  }) async {
    final stored = _box.get('accessToken');
    if (stored != token && stored != null) {
      // S43: newer session owns the access token; remove only
      // this attempt's refresh/expires values if they landed.
      // S55: only values this attempt provably wrote may be
      // rolled back, and expiresAt 0 (abort sentinel / a new
      // owner's no-expiry) is never deleted (review54 jarum 1).
      if (refreshLanded &&
          refresh != null &&
          refresh.isNotEmpty &&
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
    // S56 audit: profile keys only while this attempt's token
    // is still stored; token keys value-matched/landed-flagged
    // (see MAL rollback).
    final captured = <String, Object?>{
      for (final k in const ['username', 'displayName', 'avatarUrl'])
        k: _box.get(k),
    };
    if (stored == token && _box.get('accessToken') == token) {
      await _box.delete('accessToken');
    }
    if (refreshLanded &&
        refresh != null &&
        refresh.isNotEmpty &&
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
    if (_accessToken == token) _accessToken = null;
  }

  /// Stores the session; returns the expiresAt written (S43),
  /// or null when the response carried no usable token (S52:
  /// padded normalised, whitespace-only never overwrites a
  /// stored session).
  /// S53: only a real String token counts; a mistyped
  /// access/refresh token (number/bool from a broken
  /// response) is no token, never stringified into one
  /// (review52 jarum 4; the four trackers require String).
  static String? _cleanToken(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  /// S73: a profile label (username / global_name) is stored
  /// and shown verbatim, so control, bidi-override/isolate,
  /// zero-width/BOM/soft-hyphen characters and overlong
  /// labels fail closed to null instead of spoofing the
  /// profile label (fake line, reversed text). ZWNJ/ZWJ
  /// (U+200C/U+200D) stay valid for script/emoji names.
  static String? _cleanLabel(dynamic v) {
    final s = _cleanToken(v);
    if (s == null || s.runes.length > 64) return null;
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

  /// S55: refreshLanded/expiresLanded mark which residue
  /// writes landed before a cancel aborted the store.
  Future<({int expiresAt, bool refreshLanded, bool expiresLanded})?>
      _storeSession(Map<Object?, Object?> d, int generation) async {
    final token = _cleanToken(d['access_token']);
    if (token == null) return null;
    await _box.put('accessToken', token);
    // S54: cancel during the access put aborts residue writes
    // so a new owner's refresh/expires survive (review53
    // jarum 2); caller rolls back by value.
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: false, expiresLanded: false);
    }
    // S53: absent/whitespace/mistyped refresh clears the
    // previous account's refresh instead of pairing it with
    // the new token (review52 jarum 3).
    final refresh = _cleanToken(d['refresh_token']);
    if (refresh != null) {
      await _box.put('refreshToken', refresh);
    } else {
      await _box.delete('refreshToken');
    }
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: true, expiresLanded: false);
    }
    // S54: bounded expires_in (review53 jarum 3): negative or
    // absurd values write 0, never an overflowed deadline.
    final rawExpiresIn = d['expires_in'];
    final expiresIn = rawExpiresIn is num &&
            rawExpiresIn.isFinite &&
            rawExpiresIn >= 1 &&
            rawExpiresIn <= 315576000
        ? rawExpiresIn.toInt()
        : 0;
    final expiresAt = expiresIn > 0
        ? DateTime.now().millisecondsSinceEpoch + expiresIn * 1000
        : 0;
    await _box.put('expiresAt', expiresAt);
    return (expiresAt: expiresAt, refreshLanded: true, expiresLanded: true);
  }

  /// A valid access token, refreshing first when it expires within 60s. This
  /// is what makes login survive: Discord access tokens live ~7 days, and the
  /// user never sees a re-login unless the refresh token itself dies.
  Future<String?> getValidAccessToken() async {
    var token = _accessToken ?? _strOrNull('accessToken');
    if (token == null || token.isEmpty) return null;
    final rawExp = _box.get('expiresAt');
    // S51: absurd expiry (int64-max residue) is expired, never
    // valid forever; mistyped stays unknown (0, S49 pin).
    final exp = rawExp is int
        ? (rawExp <= 253402300799999 ? rawExp : -1)
        : 0;
    if (exp == 0 || DateTime.now().millisecondsSinceEpoch < exp - 60000) {
      _accessToken = token;
      return token;
    }
    return _refreshNow();
  }

  /// Force a refresh (gateway invalid-session, or expiry). Null when the
  /// session is dead — the caller logs out and the settings show login again.
  Future<String?> _refreshNow() async {
    if (!_configured) return null;
    final generation = _loginGeneration;
    final refresh = _strOrNull('refreshToken');
    if (refresh == null || refresh.isEmpty) return null;
    try {
      final res = await _dio.post<dynamic>(
        DiscordAuth.tokenEndpoint,
        data: {
          'client_id': _applicationId,
          'grant_type': 'refresh_token',
          'refresh_token': refresh,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final d = res.data;
      if (d is! Map || d['access_token'] == null) return null;
      // S42: logout/newer login during the refresh wins — a
      // delayed refresh must not resurrect the dropped session.
      if (generation != _loginGeneration ||
          _strOrNull('refreshToken') != refresh) {
        return null;
      }
      final stored = await _storeSession(d, generation);
      final expiresAt = stored?.expiresAt;
      if (expiresAt == null) return null;
      if (generation != _loginGeneration) {
        await _rollbackStoredSession(_cleanToken(d['access_token']) ?? '',
            refresh: _cleanToken(d['refresh_token']),
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return null;
      }
      _accessToken = _strOrNull('accessToken');
      ErrorReporting.debug('token refreshed', context: 'discord');
      return _accessToken;
    } catch (e) {
      ErrorReporting.debug('refresh failed: $e', context: 'discord');
      return null;
    }
  }

  Future<void> _fetchAccount([int? generation]) async {
    // S57: snapshot like _fetchViewer (review56 jarum 2) — a
    // caller without a generation still stops at logout/login
    // instead of putting a profile across the boundary.
    generation ??= _loginGeneration;
    final token = _strOrNull('accessToken');
    if (token == null || token.isEmpty) return;
    try {
      final res = await _dio.get<dynamic>(
        DiscordAuth.meEndpoint,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final d = res.data;
      if (d is! Map) return;
      if (generation != _loginGeneration) return;
      // S53: mistyped profile fields are empty, never
      // stringified into a label (jarum 4 family); a numeric
      // snowflake id still stringifies.
      // S54: id is String (trimmed) or int only — a double
      // snowflake stringifies in scientific notation / loses
      // precision, and an empty id must form no avatar URL
      // (review53 jarum 4).
      final rawId = d['id'];
      // S55: a snowflake id is digits only (String) or a
      // positive int — a non-digit/negative id must form no
      // bogus avatar URL (review54 jarum 3).
      // S56: canonical form only — "0"/"000"/leading-zero and
      // >20-digit strings are rejected like int 0 (review55
      // jarum 2); a real snowflake never has a leading zero.
      final trimmedId = rawId is String ? rawId.trim() : null;
      final id = trimmedId != null &&
              trimmedId.isNotEmpty &&
              trimmedId.length <= 20 &&
              trimmedId.codeUnits.first != 0x30 &&
              trimmedId.codeUnits.every((c) => c >= 0x30 && c <= 0x39)
          ? trimmedId
          : (rawId is int && rawId > 0 ? '$rawId' : '');
      final username = _cleanLabel(d['username']) ?? '';
      final display =
          _cleanLabel(d['global_name']) ?? username;
      await _box.put('username', username);
      if (generation != _loginGeneration) {
        if (_box.get('username') == username) {
          await _box.delete('username');
        }
        return;
      }
      // S56 audit: recheck before each profile put and
      // value-match the cleanup deletes — a generation change
      // between puts must not overwrite/delete a new owner's
      // profile (review55 jarum 1 family).
      final avatarUrl = id.isEmpty
          ? ''
          : DiscordAuth.avatarUrl(
                UserId(id),
                _cleanToken(d['avatar']),
              ) ??
              '';
      await _box.put('displayName', display);
      if (generation != _loginGeneration) {
        if (_box.get('username') == username) {
          await _box.delete('username');
        }
        if (_box.get('displayName') == display) {
          await _box.delete('displayName');
        }
        return;
      }
      await _box.put('avatarUrl', avatarUrl);
      if (generation != _loginGeneration) {
        if (_box.get('username') == username) {
          await _box.delete('username');
        }
        if (_box.get('displayName') == display) {
          await _box.delete('displayName');
        }
        if (_box.get('avatarUrl') == avatarUrl) {
          await _box.delete('avatarUrl');
        }
      }
    } catch (e) {
      ErrorReporting.debug('profile fetch failed: $e', context: 'discord');
    }
  }

  /// Log out: drop the session + tokens and disconnect. The account is
  /// untouched — reconnecting is one browser tap.
  Future<void> logout() async {
    // A login/refresh still in flight dies with the logout:
    // its exchange must not log the user back in afterwards.
    _loginGeneration++;
    final pending = _pendingAuth;
    _pendingAuth = null;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    await setEnabled(false);
    for (final k in const [
      'accessToken',
      'refreshToken',
      'expiresAt',
      'username',
      'displayName',
      'avatarUrl',
      'codeVerifier',
      'oauthState',
    ]) {
      await _box.delete(k);
    }
    _accessToken = null;
    _current = null;
    ErrorReporting.debug('logged out', context: 'discord');
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────
  void onForeground() {
    _foreground = true;
    ErrorReporting.debug('foreground', context: 'discord');
    if (_canRun) unawaited(_connect());
  }

  /// Flutter `paused` — keep the gateway. Native video surfaces trigger this
  /// for the entire playback session; clearing here made Watching vanish.
  void onPaused() {
    ErrorReporting.debug('lifecycle paused — keeping gateway + presence', context: 'discord');
  }

  /// Process is going away — flush an empty activity so the profile drops.
  void onDetached() {
    _foreground = false;
    ErrorReporting.debug('detached — clearing presence + disconnect', context: 'discord');
    unawaited(_disconnect());
  }

  // ── Presence ──────────────────────────────────────────────────────────────
  // Defaults keep the existing watching and browsing text.

  String get nameSrc => _strPref('nameSrc', 'title');
  String get detailsSrc => _strPref('detailsSrc', 'episode');
  String get stateSrc => _strPref('stateSrc', 'app');
  static const presenceStatuses = {'online', 'idle', 'dnd', 'invisible'};

  String get presenceStatus {
    final value = _strPref('presenceStatus', 'online');
    return presenceStatuses.contains(value) ? value : 'online';
  }

  String get largeImageSrc => _strPref('largeImage', 'poster');
  String get smallImageSrc => _strPref('smallImage', 'logo');
  bool get showPresenceButton => _boolPref('showButton', true);
  String get presenceButtonLabel => _strPref('buttonLabel', '');
  bool get showWhenPaused => _boolPref('showPaused', true);
  bool get browsingShowsTitle => _boolPref('browsingTitle', true);

  Future<void> setPresencePref(String key, Object value) async {
    if (key == 'presenceStatus' && !presenceStatuses.contains(value)) {
      throw ArgumentError.value(value, key, 'Unknown Discord status');
    }
    await _box.put(key, value);
    if (key == 'presenceStatus' && _canRun) _queuePresenceSend();
  }

  Future<void> setWatching({
    required String title,
    String? episodeLabel,
    ImageUrl? posterUrl,
    Duration position = Duration.zero,
    Duration duration = Duration.zero,
    bool playing = true,
    // https open link for the "Open in Hutatsu" button (ShareLink.watchUrl).
    // Null omits the button — same payload as before.
    WebUrl? openUrl,
  }) async {
    if (!_allowed) {
      return;
    }
    if (!playing && !showWhenPaused) {
      clear();
      return;
    }
    _cancelScheduledClear();
    final revision = _latestPresence.next();
    final ts = discordPlaybackTimestamps(
      position: position,
      duration: duration,
      playing: playing,
    );
    final large = await _resolveLarge(posterUrl);
    final logo = await _appLogoKey();
    if (!_latestPresence.isCurrent(revision) || !_allowed) return;
    final details = (episodeLabel == null && detailsSrc == 'episode')
        ? null
        : discordSourceLine(
            detailsSrc,
            title: title,
            episode: episodeLabel,
            appText: DiscordConfig.appName,
          );
    var buttonLabel = presenceButtonLabel;
    if (buttonLabel.isEmpty) buttonLabel = 'Open in Hutatsu';
    _current = DiscordActivity(
      name: discordSourceLine(
        nameSrc,
        title: title,
        episode: episodeLabel,
        appText: DiscordConfig.appName,
      ),
      type: 3, // Watching
      details: details,
      state: discordSourceLine(
        stateSrc,
        title: title,
        episode: episodeLabel,
        appText: 'on ${DiscordConfig.appName}',
      ),
      largeImage: ImageUrl.fromNullable(large),
      largeText: title,
      smallImage: ImageUrl.fromNullable(smallImageSrc == 'logo' && large != null ? logo : null),
      smallText: 'Watching on ${DiscordConfig.appName}',
      startMs: ts.startMs,
      endMs: ts.endMs,
      buttons: showPresenceButton && openUrl != null
          ? [(label: buttonLabel, url: openUrl)]
          : const [],
    );
    ErrorReporting.debug(
      '[discord] setWatching "$title" ${episodeLabel ?? ''} '
      'playing=$playing pos=${position.inSeconds}s dur=${duration.inSeconds}s '
      'bar=${ts.startMs != null && ts.endMs != null}'
      '${duration <= Duration.zero ? " (end=null until duration known)" : ""} '
      'openUrl=${openUrl != null} '
      'gateway=${_gateway != null} readySend=$_canRun',
    );
    if (_canRun) {
      _queuePresenceSend();
    } else {
      ErrorReporting.debug('setWatching held, not sent ($_skipReason)', context: 'discord');
    }
  }

  Future<void> setBrowsing({String? title, ImageUrl? posterUrl}) async {
    if (!_allowed) {
      ErrorReporting.debug('setBrowsing skipped ($_skipReason)', context: 'discord');
      return;
    }
    _cancelScheduledClear();
    final revision = _latestPresence.next();
    final large = await _resolveLarge(posterUrl);
    final logo = await _appLogoKey();
    if (!_latestPresence.isCurrent(revision) || !_allowed) return;
    _current = DiscordActivity(
      name: DiscordConfig.appName,
      type: 0, // Playing → "Playing Hutatsu"
      details: (browsingShowsTitle && title != null)
          ? 'Looking at $title'
          : 'Browsing',
      largeImage: ImageUrl.fromNullable(large),
      largeText: title ?? DiscordConfig.appName,
      smallImage: ImageUrl.fromNullable(smallImageSrc == 'logo' && large != null ? logo : null),
    );
    ErrorReporting.debug(
      '[discord] setBrowsing ${title ?? "(app)"} image=${_current!.largeImage} '
      'gateway=${_gateway != null} send=$_canRun',
    );
    if (_canRun) {
      _queuePresenceSend();
    } else {
      ErrorReporting.debug('setBrowsing held, not sent ($_skipReason)', context: 'discord');
    }
  }

  /// Discord drops status updates that arrive too close together. A Watching
  /// line with no duration (end=null) followed ~1s later by the real bar would
  /// leave the profile stuck without a progress bar.
  void _queuePresenceSend() {
    if (_disposed) return;
    _presenceSendTimer?.cancel();
    _presenceSendTimer = Timer(const Duration(milliseconds: 400), () {
      if (_canRun) _gateway?.setPresence(_current, status: presenceStatus);
    });
  }

  /// Drop the current activity. [delay] is for player teardown: Android
  /// disposes the player on `paused`, then immediately rebuilds it — a new
  /// [setWatching] cancels the timer so Watching survives. A real exit
  /// (no follow-up presence) still clears after the delay.
  void clear({Duration delay = Duration.zero}) {
    if (_disposed) return;
    _latestPresence.invalidate();
    _clearTimer?.cancel();
    if (delay <= Duration.zero) {
      _applyClear();
      return;
    }
    ErrorReporting.debug('clear scheduled in ${delay.inMilliseconds}ms', context: 'discord');
    _clearTimer = Timer(delay, _applyClear);
  }

  void _cancelScheduledClear() {
    if (_clearTimer == null) return;
    ErrorReporting.debug('clear cancelled (new presence)', context: 'discord');
    _clearTimer!.cancel();
    _clearTimer = null;
  }

  void _applyClear() {
    _clearTimer = null;
    _presenceSendTimer?.cancel();
    _presenceSendTimer = null;
    ErrorReporting.debug('clear presence gateway=${_gateway != null}', context: 'discord');
    _current = null;
    _gateway?.setPresence(null, status: presenceStatus);
  }

  // ── Internals ───────────────────────────────────────────────────────────
  Future<void> _connect() {
    if (_disposed) return Future<void>.value();
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<void> _connectOnce() async {
    if (_gateway != null) {
      ErrorReporting.debug(
        'already connected — re-push current=${_current?.name}', context: 'discord',
      );
      _presenceSendTimer?.cancel();
      _gateway!.setPresence(_current, status: presenceStatus);
      return;
    }
    final token = await getValidAccessToken();
    // Disposed, disabled or incognito flipped while the token was in
    // flight: the matching _disconnect already ran against a null
    // gateway, so connecting now would leak a live presence.
    if (_disposed || !_canRun) return;
    if (token == null || token.isEmpty) {
      ErrorReporting.debug('connect skipped (no valid token)', context: 'discord');
      return;
    }
    ErrorReporting.debug('connecting gateway', context: 'discord');
    _gateway =
        (supportsNativeDiscordPresence
              ? DiscordSdkGateway(token, onAuthFailure: _onAuthFailure, applicationId: _applicationId)
              : DiscordGateway('Bearer $token', onAuthFailure: _onAuthFailure, applicationId: _applicationId))
          ..connect();
    _gateway!.setPresence(_current, status: presenceStatus);
  }

  /// Gateway rejected the session (op 9): refresh once and resume on the same
  /// socket; a dead refresh token means logout and the settings show login.
  Future<void> _onAuthFailure() async {
    ErrorReporting.debug('session rejected — refreshing', context: 'discord');
    final token = await _refreshNow();
    if (token == null || token.isEmpty) {
      ErrorReporting.debug('refresh dead — logging out', context: 'discord');
      await logout();
      return;
    }
    _gateway?.updateToken('Bearer $token');
  }

  Future<void> _disconnect() async {
    _latestPresence.invalidate();
    // Timers first: they can be armed while no gateway exists (a
    // scheduled clear after a failed connect), and the old early
    // return left them running against a disconnected instance.
    _cancelScheduledClear();
    _presenceSendTimer?.cancel();
    _presenceSendTimer = null;
    final g = _gateway;
    _gateway = null;
    if (g == null) return;
    ErrorReporting.debug('disconnect (flush clear first)', context: 'discord');
    await g.clearThenClose();
  }

  /// Large image per the user's choice: the poster via external-assets, the
  /// app logo, or nothing. Unconfigured values fall back to the old behavior
  /// (poster, else logo) so an update never blanks existing presence.
  Future<String?> _resolveLarge(ImageUrl? posterUrl) async {
    final src = largeImageSrc;
    if (src == 'off') return null;
    if (src == 'logo' || posterUrl == null) return _appLogoKey();
    return await _externalAsset(WebUrl(posterUrl)) ?? await _appLogoKey();
  }

  /// App logo as a Discord-displayable image key (proxied URL, not the
  /// named `logo` portal asset — that one isn't uploaded, so Discord shows ?).
  Future<String> _appLogoKey() async {
    final key = await _externalAsset(WebUrl(DiscordConfig.appLogoUrl));
    return key ?? DiscordConfig.appLogoUrl;
  }

  /// Convert a poster URL into a Discord-displayable `mp:external/...` key via
  /// the external-assets API (so the real cover shows). Cached per URL.
  Future<String?> _externalAsset(WebUrl url) async {
    // The native SDK resolves artwork URLs itself.
    if (supportsNativeDiscordPresence) return url;
    final cached = _assetCache[url];
    if (cached != null) return cached;
    final token = await getValidAccessToken();
    if (token == null || token.isEmpty || !_configured) {
      return null;
    }
    try {
      final r = await _dio.post<dynamic>(
        '${DiscordConfig.api}/applications/$_applicationId/external-assets',
        data: {
          'urls': [url],
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final key = discordExternalAssetKeyOrNull(r.data);
      if (key == null) return null;
      _assetCache[url] = key;
      return key;
    } catch (e) {
      ErrorReporting.debug('external asset failed: $e', context: 'discord');
      return null; // fall back to the app logo
    }
  }
}
