import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../environment.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../platform/apple_tv.dart';
import 'tracker.dart';
import 'tracker_avatar_url.dart';
import 'tracker_login_bridge.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// jarum145: the mangabaka box may already be open as a
/// typed box, or not open at all. A plain Hive.box call
/// then throws HiveError, aborting the S48 fail-closed
/// session reads (disconnected / defaults, never a cast
/// throw) and every write/delete. Only the untyped /
/// Object spellings can hold our mixed session values;
/// any other open type (or closed) reads as the caller's
/// default and writes/deletes are zero-write, foreign
/// box untouched.
class _MangaBakaBox {
  const _MangaBakaBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(MangaBakaService.boxName)) return null;
    try {
      return Hive.box<dynamic>(MangaBakaService.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(MangaBakaService.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(MangaBakaService.boxName);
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

/// MangaBaka tracker — **manga, manhwa, manhua AND novels**. No anime: the
/// site has /manga, /manhwa, /manhua and /novel sections and nothing else, and
/// the API's `type` field returns exactly those (plus `other`).
///
/// Novels need no separate [MediaKind]: this app files them under
/// `MediaKind.manga` with `novel: true`, the same way AniList does, so they
/// sync through the identical path. The flag matters at resolution — a series
/// that exists as both a light novel and a manga adaptation would otherwise
/// write a novel's progress onto the manga entry.
///
/// OAuth 2.0 authorization-code with **PKCE and no client secret**: an installed
/// app cannot keep one, since anything shipped in the APK can be extracted.
/// That differs from [SimklService], which posts a secret, so don't copy this
/// pattern back onto the others.
///
/// MangaBaka's published API docs describe only metadata and never mention
/// OAuth, tokens, or the `/v1/my/*` endpoints beyond a rate-limit table. The
/// authoritative source is the discovery document at
/// `https://mangabaka.org/.well-known/openid-configuration`, and `library.write`
/// is an official scope there — writing to a user's library is supported, not a
/// workaround.
class MangaBakaService extends ChangeNotifier implements Tracker {
  MangaBakaService(this._dio) {
    // app_links has no tvOS impl; TV connects trackers via phone QR pairing.
    if (isAppleTv) return;
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _onLink(uri);
    }).catchError((_) {});
  }

  final Dio _dio;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  Completer<bool>? _pending;
  Future<bool>? _connecting;
  DateTime? _pendingSince;

  /// S41: bumped by disconnect/timeout/a newer connect, so an
  /// exchange or viewer fetch still in flight for a cancelled
  /// attempt cannot resurrect the session afterwards (the
  /// Simkl/MAL generation guard; MangaBaka lacked it).
  int _loginGeneration = 0;
  // S50: see Simkl — disconnect marker for import rollback.
  int _disconnectGeneration = 0;

  /// The verifier for the consent currently in flight. Held in memory only —
  /// it is single-use and must not outlive the app, let alone reach disk.
  String? _verifier;

  /// AY11: the state nonce for the consent in flight. PKCE binds
  /// the code to this app's verifier; state binds the callback
  /// to this connect, so a forged hutatsu://mangabaka-auth link
  /// cannot consume the verifier or kill the pending connect.
  /// In memory only, like the verifier.
  String? _state;

  static const String boxName = 'mangabaka';

  /// S76: a viewer label is stored and shown verbatim, so
  /// control, bidi-override/isolate, zero-width/BOM/
  /// soft-hyphen characters and overlong labels fail
  /// closed to null instead of spoofing the profile label
  /// (fake line, reversed text; see Simkl S75). ZWNJ/ZWJ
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

  _MangaBakaBox get _box => const _MangaBakaBox();

  @override
  String get displayName => 'MangaBaka';

  /// The only tracker that is reading-ONLY. MangaBaka has no anime library at
  /// all, so every anime write here is a deliberate no-op rather than a write
  /// onto some wrong entry. Covers manga/manhwa/manhua and novels alike.
  @override
  bool get supportsReading => true;

  @override
  // S48: persisted values are read type-safely — a malformed relay
  // import, downgrade residue or corrupt box must fail closed
  // (disconnected / defaults), never throw a cast error on read.
  bool get isConnected {
    final token = _box.get('accessToken');
    return token is String && token.trim().isNotEmpty;
  }

  @override
  // S49/S50/S76: empty/whitespace/spoofing viewer is no viewer.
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

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  // ── PKCE ─────────────────────────────────────────────────────────────────

  static final Random _rng = Random.secure();

  /// RFC 7636 code verifier: 43–128 chars of unreserved characters. 32 random
  /// bytes base64url-encoded lands at 43, the minimum, which is plenty.
  static String newVerifier() {
    final bytes = List<int>.generate(32, (_) => _rng.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// S256 challenge — the only method MangaBaka advertises. Base64url of the
  /// SHA-256 of the verifier's ASCII bytes, unpadded.
  static String challengeFor(String verifier) =>
      base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');

  // ── connect / disconnect ─────────────────────────────────────────────────

  static String _newState() {
    final bytes = List<int>.generate(24, (_) => _rng.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  @override
  Future<bool> connect() {
    // A second tap joins the in-flight connect instead of
    // overwriting its verifier/state and orphaning the first
    // caller (the MAL/Simkl guard).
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
    final verifier = newVerifier();
    final state = _newState();
    _verifier = verifier;
    _state = state;
    final url = trackerAuthorizeUri(
      '${Environment.mangabakaAuthorizeUrl}',
      {
        'response_type': 'code',
        'client_id': '${Environment.mangabakaClientId}',
        'redirect_uri': '${Environment.mangabakaRedirectUri}',
        'scope': Environment.mangabakaScopes,
        'state': state,
        'code_challenge': challengeFor(verifier),
        'code_challenge_method': 'S256',
      },
    );
    final pending = Completer<bool>();
    _pending = pending;
    _pendingSince = DateTime.now();
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok) {
      if (generation == _loginGeneration) _clearConnectAttempt();
      return false;
    }
    try {
      return await pending.future.timeout(trackerLoginWindow);
    } catch (_) {
      // Timeout cancels the attempt even if its exchange is
      // already in flight: reported failure and stored state
      // must not disagree (false-but-adopted).
      if (generation == _loginGeneration) {
        _loginGeneration++;
        _clearConnectAttempt();
      }
      return false;
    }
  }

  void _clearConnectAttempt() {
    _pending = null;
    _pendingSince = null;
    _verifier = null;
    _state = null;
  }

  void _onLink(Uri uri) {
    if (uri.scheme != Environment.trackerRedirectScheme ||
        uri.host != Environment.mangabakaRedirectHost ||
        uri.userInfo.isNotEmpty) {
      return;
    }
    _handleRedirect(uri);
  }

  Future<void> _handleRedirect(Uri uri) async {
    // AY11: only the callback answering THIS connect — inside
    // its window, echoing its state, from the advertised issuer
    // when one is present (discovery: iss parameter supported)
    // — may spend the verifier. Everything else is ignored
    // without disturbing the pending connect, so a forged probe
    // can neither exchange nor DoS the real flow.
    // S44: bind every resolve below to THIS attempt's pending.
    final pending = _pending;
    final since = _pendingSince;
    if (pending == null || since == null) return;
    if (DateTime.now().isAfter(since.add(trackerLoginWindow))) {
      _clearConnectAttempt();
      return;
    }
    if ((uri.queryParametersAll['state']?.length ?? 0) > 1 ||
        (uri.queryParametersAll['iss']?.length ?? 0) > 1) {
      return; // duplicated parameter: malformed probe
    }
    if (!trackerStateMatches(_state, uri.queryParameters['state'])) {
      return;
    }
    // RFC 9207: discovery advertises
    // authorization_response_iss_parameter_supported=true, so
    // the issuer MUST include iss and a response without it
    // MUST be rejected, not merely checked when present.
    if (uri.queryParameters['iss'] != 'https://mangabaka.org/auth') {
      return;
    }
    final error = uri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      _verifier = null;
      _state = null;
      _pendingSince = null;
      _resolvePendingFor(pending, false);
      return;
    }
    final codeValues = uri.queryParametersAll['code'] ?? const <String>[];
    final code = uri.queryParameters['code'];
    final verifier = _verifier;
    if (code == null ||
        code.isEmpty ||
        codeValues.length > 1 ||
        verifier == null) {
      return; // malformed probe: pending connect untouched
    }
    // One-shot: verifier and state die before the exchange.
    _verifier = null;
    _state = null;
    _pendingSince = null;
    final generation = _loginGeneration;
    try {
      final res = await _dio.post<dynamic>(
        Environment.mangabakaTokenUrl,
        data: {
          'grant_type': 'authorization_code',
          'code': code,
          'client_id': Environment.mangabakaClientId,
          'redirect_uri': Environment.mangabakaRedirectUri,
          // No client_secret: this is a public client. The discovery document
          // does not advertise `none` as a token-endpoint auth method, which
          // looks like an omission rather than a rule — if the exchange ever
          // fails with `invalid_client`, that is the thing to question first.
          'code_verifier': verifier,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // Disconnect/timeout/newer connect during the exchange
      // wins: never store a token for a cancelled attempt.
      if (generation != _loginGeneration) return;
      final stored = await _storeTokens(res.data, generation);
      final expiresAt = stored?.expiresAt;
      if (generation != _loginGeneration) {
        await _rollbackStoredTokens(res.data,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return;
      }
      // S53: a failed exchange (no usable token) must not
      // touch the still-valid old session's viewer label or
      // fill it from the failed attempt's id_token/userinfo
      // (review52 jarum 2; MAL/BetaSeries return first too).
      if (expiresAt == null) {
        _resolvePendingFor(pending, false);
        return;
      }
      // S52: a new token must not inherit the previous
      // account's viewer if the profile fetches fail (the
      // MAL/Simkl connect pattern; stale-pair family).
      // S56: recheck between deletes (review55 jarum 1 family).
      await _box.delete('viewerName');
      if (generation != _loginGeneration) {
        await _rollbackStoredTokens(res.data,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return;
      }
      await _box.delete('viewerAvatar');
      await _nameFromIdToken(res.data, generation);
      await _fetchUserInfo(generation);
      if (generation != _loginGeneration) {
        await _rollbackStoredTokens(res.data,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return;
      }
      await _fetchViewer(generation);
      if (generation != _loginGeneration) {
        await _rollbackStoredTokens(res.data,
            expiresAt: expiresAt,
            refreshLanded: stored?.refreshLanded ?? false,
            expiresLanded: stored?.expiresLanded ?? false);
        return;
      }
      notifyListeners();
      _resolvePendingFor(pending, true);
    } catch (_) {
      _resolvePendingFor(pending, false);
    }
  }

  /// Writes an access/refresh pair, returning false when the response carried
  /// no usable access token. [expires_in] is stored as an absolute deadline so
  /// a refresh can be decided without re-deriving it on every call.
  /// Returns the expiresAt written (0 when the response carried
  /// none; S43 value-match rollback), null when no usable token.
  /// S55: refreshLanded/expiresLanded say which residue writes
  /// actually landed before a cancel aborted the store, so the
  /// rollback never deletes a new owner's same-valued refresh
  /// or no-expiry 0 that this attempt never wrote (review54
  /// jarum 1).
  Future<({int expiresAt, bool refreshLanded, bool expiresLanded})?>
      _storeTokens(Object? data, int generation) async {
    if (data is! Map) return null;
    // S52: padded/whitespace network token normalised at the
    // store boundary (see MAL _storeToken).
    final rawToken = data['access_token'];
    final token = rawToken is String ? rawToken.trim() : null;
    if (token == null || token.isEmpty) return null;
    await _box.put('accessToken', token);
    // S54: a cancel landing during the access put aborts the
    // residue writes — deleting refresh/expires now could
    // erase the new owner's values, and value-match rollback
    // cannot restore an absence (review53 jarum 2). The caller
    // rolls back this attempt's access token by value.
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: false, expiresLanded: false);
    }
    // S53: absent/whitespace/mistyped refresh or expiry must
    // clear the previous account's values, never pair them
    // with the new token (review52 jarum 3; MAL writes null).
    final refresh = data['refresh_token'];
    if (refresh is String && refresh.trim().isNotEmpty) {
      await _box.put('refreshToken', refresh.trim());
    } else {
      await _box.delete('refreshToken');
    }
    if (generation != _loginGeneration) {
      return (expiresAt: 0, refreshLanded: true, expiresLanded: false);
    }
    // S54: bounded num expires_in (review53 jarum 3): a JSON
    // double (3600.0) counts like MAL/discord; negative or
    // absurd values are no expiry, never an overflowed or
    // past deadline. Cap 10 years, far above any real token.
    final rawExpiresIn = data['expires_in'];
    final expiresIn = rawExpiresIn is num &&
            rawExpiresIn.isFinite &&
            rawExpiresIn >= 1 &&
            rawExpiresIn <= 315576000
        ? rawExpiresIn.toInt()
        : null;
    if (expiresIn != null && expiresIn > 0) {
      final expiresAt =
          DateTime.now().millisecondsSinceEpoch + expiresIn * 1000;
      await _box.put('expiresAt', expiresAt);
      return (
        expiresAt: expiresAt,
        refreshLanded: true,
        expiresLanded: true
      );
    }
    await _box.delete('expiresAt');
    return (expiresAt: 0, refreshLanded: true, expiresLanded: true);
  }

  /// The signed-in user's display name, taken from the OIDC `id_token`.
  ///
  /// `/v1/my/profile` has no avatar field and returns null names unless the
  /// user set one on the website, so the `name` claim is the only reliable
  /// source. Read locally — no signature check, because this is only a label:
  /// the token was just received over TLS from the token endpoint, and nothing
  /// is authorised on the strength of it.
  /// S41: undo a token store that landed after its attempt was
  /// cancelled — but only the exact token this attempt stored,
  /// never a newer connect's session.
  Future<void> _rollbackStoredTokens(Object? data,
      {int? expiresAt,
      bool refreshLanded = false,
      bool expiresLanded = false}) async {
    final rawToken = (data is Map) ? data['access_token'] : null;
    final token = rawToken is String ? rawToken.trim() : rawToken;
    final stored = _box.get('accessToken');
    if (stored != null && stored != token) {
      // S43: newer session owns the access token; remove only
      // this attempt's refresh/expires values if they landed.
      final rawRefresh = (data is Map) ? data['refresh_token'] : null;
      final refresh =
          rawRefresh is String ? rawRefresh.trim() : rawRefresh;
      if (refreshLanded &&
          refresh is String &&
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
    // S57: never blind (review56 jarum 1; S42 residue, see
    // MAL). Token keys are value-matched / landed-flagged;
    // viewer keys only while this attempt's token is still
    // stored, value-matched against a synchronous capture —
    // with the token already gone they may be a new owner's.
    // S57 decision (review56 jarum 3): a same-valued landed
    // refresh/viewer is indistinguishable without a per-key
    // generation marker; deleting it is fail-closed
    // (reconnect re-authenticates), marker stays on the board.
    final captured = <String, Object?>{
      for (final k in const ['viewerName', 'viewerAvatar']) k: _box.get(k),
    };
    if (stored == token && _box.get('accessToken') == token) {
      await _box.delete('accessToken');
    }
    final rawRefresh = (data is Map) ? data['refresh_token'] : null;
    final refresh = rawRefresh is String ? rawRefresh.trim() : rawRefresh;
    if (refreshLanded &&
        refresh is String &&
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
    notifyListeners();
  }

  /// S42: write a viewer key for [generation]; if the attempt
  /// was cancelled while the write was in flight and the value
  /// is still this attempt's, remove it again instead of
  /// leaving viewer residue without a token.
  Future<void> _putViewer(String key, String value, int generation) async {
    if (generation != _loginGeneration) return;
    await _box.put(key, value);
    if (generation != _loginGeneration && _box.get(key) == value) {
      await _box.delete(key);
    }
  }

  Future<void> _nameFromIdToken(Object? tokenBody, int generation) async {
    if (tokenBody is! Map || tokenBody['id_token'] is! String) return;
    try {
      final parts = (tokenBody['id_token'] as String).split('.');
      if (parts.length != 3) return;
      final pad = '=' * ((4 - parts[1].length % 4) % 4);
      final claims = jsonDecode(utf8.decode(base64Url.decode(parts[1] + pad)));
      if (claims is! Map) return;
      // S55 audit: first String-valid claim wins, trimmed — a
      // whitespace name must not block preferred_username or
      // overwrite a real viewer label with spaces.
      final name = _cleanLabel(claims['name']) ??
          _cleanLabel(claims['preferred_username']);
      if (name != null) {
        await _putViewer('viewerName', name, generation);
      }
    } catch (_) {
      // A malformed token must not fail the connect — the name is cosmetic.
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

  /// The OIDC userinfo endpoint — the only place MangaBaka exposes an avatar.
  ///
  /// The discovery document lists `picture` (and `name`, `given_name`,
  /// `family_name`) under `claims_supported` and publishes
  /// `userinfo_endpoint`, but `/v1/my/profile` carries none of them and the
  /// id_token only carried `name`. Checking those two and concluding "this API
  /// has no avatar" was wrong — it was in the standard place all along.
  Future<void> _fetchUserInfo(int generation) async {
    // S58: capture the retained avatar synchronously — the
    // whitespace-picture clear below may only erase THIS value,
    // never one landing mid-fetch without a generation bump
    // (retention/import; review57 jarum 2).
    final avatarAtStart = _box.get('viewerAvatar');
    try {
      final res = await _dio.get<dynamic>(
        'https://mangabaka.org/auth/oauth2/userinfo',
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final d = res.data;
      if (d is! Map || generation != _loginGeneration) return;
      // S54: first String-valid name wins; whitespace/padded
      // values are trimmed or rejected (review53 jarum 4 family).
      final name = _cleanLabel(d['name']) ??
          _cleanLabel(d['preferred_username']) ??
          _cleanLabel(d['given_name']);
      if (name != null) {
        await _putViewer('viewerName', name, generation);
      }
      // S83: avatar https-host fail-closed; picture String
      // non-https eksplisit ikut jalur clear di bawah.
      final pic = cleanTrackerAvatarUrl(d['picture']);
      if (pic != null) {
        await _putViewer('viewerAvatar', pic, generation);
      } else if (d['picture'] is String &&
          generation == _loginGeneration &&
          avatarAtStart != null &&
          _box.get('viewerAvatar') == avatarAtStart) {
        // S55: an explicit whitespace picture is no avatar —
        // clear a retained one instead of pairing it with the
        // new name (review54 jarum 3). Absent/mistyped stays
        // supplementary and retains. S58: value-matched against
        // the entry capture (review57 jarum 2). S59 decision
        // (review58 jarum 2): capture-null + avatar landed
        // mid-fetch retains the landed avatar beside the new
        // name — fail-safe retention, never erase a possible
        // new-owner avatar; pinned S59.
        await _box.delete('viewerAvatar');
      }
    } catch (_) {
      // Cosmetic: a failure here must not fail the connect.
    }
  }

  Future<void> _fetchViewer(int generation) async {
    try {
      final res = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/my/profile',
        options: Options(
          headers: _headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final d = res.data;
      final user = (d is Map && d['data'] is Map) ? d['data'] as Map : d;
      if (user is! Map || generation != _loginGeneration) return;
      // `/v1/my/profile` returns nickname and preferred_username, both null
      // unless the user set one, and NO avatar field at all — MangaBaka simply
      // does not expose one, so the row shows initials. The display name comes
      // from the id_token instead (see [_nameFromIdToken]); only overwrite it
      // here if the profile actually carries something.
      for (final k in const ['nickname', 'preferred_username', 'username']) {
        final v = user[k];
        // S55 audit: whitespace nickname is no name — it must
        // not overwrite the userinfo name or block the fallback.
        final clean = _cleanLabel(v);
        if (clean != null) {
          await _putViewer('viewerName', clean, generation);
          break;
        }
      }
      // Last resort so the Connections row is never blank. The avatar and the
      // real name come from [_fetchUserInfo]; this only covers an account that
      // has set neither.
      if ((viewerName ?? '').isEmpty) {
        await _putViewer('viewerName', 'MangaBaka account', generation);
      }
    } catch (_) {}
  }

  @override
  Future<void> disconnect() async {
    // A connect still in flight dies with the disconnect: its
    // callback/exchange must not log the user back in afterwards.
    _disconnectGeneration = ++_loginGeneration;
    _connecting = null; // S44: reconnect starts fresh, never joins cancelled
    _verifier = null;
    _state = null;
    _pendingSince = null;
    // S46: capture pending + values synchronously, delete only
    // values still captured (S45 AniList pattern) — an
    // unawaited disconnect must not erase a reconnect's
    // freshly stored session keys.
    final pending = _pending;
    final captured = <String, Object?>{
      for (final k in const [
        'accessToken',
        'refreshToken',
        'expiresAt',
        'viewerName',
        'viewerAvatar',
      ])
        k: _box.get(k),
    };
    _resolvePendingFor(pending, false);
    final rawToken = captured['accessToken'];
    final token = rawToken is String ? rawToken.trim() : null;
    for (final e in captured.entries) {
      if (e.value != null && _box.get(e.key) == e.value) {
        await _box.delete(e.key);
      }
    }
    notifyListeners();
    // Best-effort: tell MangaBaka to drop it too, so the app disappears from
    // the user's "Connected applications" list instead of lingering.
    if (token != null && token.isNotEmpty) {
      try {
        await _dio.post<dynamic>(
          Environment.mangabakaRevokeUrl,
          data: {'token': token, 'client_id': Environment.mangabakaClientId},
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
      } catch (_) {}
    }
  }

  Map<String, String> get _headers => _headersFor(_box.get('accessToken'));

  /// S58: headers for a token captured at a public entry point,
  /// never re-read after an await (review57 jarum 1).
  Map<String, String> _headersFor(Object? token) {
    return {
      'Authorization': 'Bearer ${token is String ? token.trim() : ''}',
      'Accept': 'application/json',
    };
  }

  /// S58: true while the box still holds the captured token. A
  /// reconnect/disconnect landing mid-flight aborts the pending
  /// read/write fail-closed instead of running it cross-account.
  // S60 (review59 jarum 2): non-null like BetaSeries S59 — every
  // caller captures at its public entry and returns fail-closed
  // on a null capture, so a forgotten threading is a compile
  // error, never a silent pass or an empty-Bearer request.
  bool _tokenStillCurrent(Object tokenUsed) =>
      _box.get('accessToken') == tokenUsed;

  // ── status mapping ───────────────────────────────────────────────────────

  /// MangaBaka's status strings ↔ [WatchStatus], in ONE place and both ways.
  ///
  /// All five spellings are confirmed against MangaBaka's published library
  /// states (`completed`, `considering`, `dropped`, `paused`, `plan_to_read`,
  /// `reading`, `rereading`). `statusFrom` still falls back rather than
  /// throwing, so an unknown state reads as planning instead of crashing.
  @visibleForTesting
  static const Map<WatchStatus, String> statusOut = {
    WatchStatus.planning: 'plan_to_read',
    WatchStatus.watching: 'reading',
    WatchStatus.completed: 'completed',
    WatchStatus.paused: 'paused',
    WatchStatus.dropped: 'dropped',
  };

  @visibleForTesting
  static WatchStatus statusFrom(Object? raw) {
    // S99 jarum99: bukan-String tidak di-stringify jadi
    // status sah — definisi enum kanonik.
    final v = trackerEnumText(raw);
    return switch (v) {
      // `reading` and `plan_to_read` are confirmed from the live API (a row's
      // `state`, and the profile's `library_default_state`). The rest follow
      // the same snake_case shape; each spelling has an alias so a near-miss
      // still lands on the right status.
      'reading' || 'watching' || 'current' => WatchStatus.watching,
      'completed' || 'finished' || 'read' => WatchStatus.completed,
      'paused' || 'on_hold' || 'on-hold' => WatchStatus.paused,
      'dropped' => WatchStatus.dropped,
      // Anything unrecognised reads as "plan to read" rather than throwing:
      // an unknown status must never take down a whole library fetch.
      _ => WatchStatus.planning,
    };
  }

  // ── reads ────────────────────────────────────────────────────────────────

  @override
  Future<List<TrackerListItem>> fetchList() async {
    if (!isConnected) return const [];
    // S63: generation alongside the S60 token-value guard — a
    // same-value re-login mid-flight passed the value check.
    final generation = _loginGeneration;
    final tokenUsed = _box.get('accessToken');
    // S60: same capture-null fail-closed shape as the S59
    // writers — never send a request without a token.
    if (tokenUsed == null) return const [];
    try {
      final res = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/my/library',
        options: Options(
          headers: _headersFor(tokenUsed),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (res.statusCode == 401) {
        await _onUnauthorized(tokenUsed, generation: generation);
        return const [];
      }
      // S60 audit: swapped mid-flight — the old account's list
      // must not render under the new owner (fetchEntry and
      // _patch already abort this way). S63: generation too.
      if (generation != _loginGeneration ||
          !_tokenStillCurrent(tokenUsed)) {
        return const [];
      }
      final d = res.data;
      final rows = (d is Map && d['data'] is List) ? d['data'] as List : null;
      if (rows == null) return const [];
      return [for (final r in rows) ?_itemFrom(r)];
    } catch (_) {
      return const [];
    }
  }

  /// One library row → [TrackerListItem]. Null for a row this build cannot
  /// read, so one odd entry costs that entry rather than the whole list.
  /// Field names are from the LIVE API, not from a schema — MangaBaka
  /// publishes none. A row looks like:
  ///
  ///   state=reading | progress_chapter=12 | progress_volume=2 | rating=80
  ///   id=2300879 | series_id=725 | Series={...} | start_date=... | note=...
  ///
  /// Note `Series` is capitalised and the status field is `state`; guessing
  /// the conventional spellings (`series`, `status`, `progress`, `score`) made
  /// every row fail to map, so the library rendered empty.
  TrackerListItem? _itemFrom(Object? raw) {
    if (raw is! Map) return null;
    final series = raw['Series'] is Map
        ? raw['Series'] as Map
        : (raw['series'] is Map ? raw['series'] as Map : null);
    if (series == null) return null;
    // S94 jarum94: series id stringify '+55'/-3/12.5
    // jadi EntityId karangan — satu definisi kanonik.
    final id = trackerPositiveIdText(series['id'] ?? raw['series_id']);
    if (id == null) return null;
    // S99 jarum99: title spasi lolos isEmpty — trim dulu.
    final title = trackerEntryTitleText(series['title']);
    if (title == null) return null;
    return TrackerListItem(
      item: MediaItem(
        // Shaped like the AniList rows on purpose: a `tracker:` id, no url and
        // no sourceId, and the cross-ids filled in. Carrying MangaBaka's own
        // url/sourceId instead left the app with no id to resolve, so opening
        // an entry fell back to searching by title.
        id: EntityId('tracker:mangabaka:manga:$id'),
        title: title,
        url: WebUrl(''),
        sourceId: SourceId(''),
        // MangaBaka's own `type`: manga | manhwa | manhua | novel | other.
        // Only novel is a different ProviderType here; the three comic kinds
        // are all manga as far as this app is concerned.
        // S99 jarum99: type ' novel '/'Novel' definisi enum.
        type: trackerEnumText(series['type']) == 'novel'
            ? ProviderType.novel
            : ProviderType.manga,
        cover: ImageUrl(_coverUrl(series['cover'])),
        // Free, and the whole reason tapping can now land on the right title:
        // MangaBaka aggregates the other sites' ids for every series.
        malId: MalId.fromNullable(_sourceId(series, 'my_anime_list')),
        anilistId: AnilistId.fromNullable(_sourceId(series, 'anilist')),
      ),
      status: statusFrom(raw['state']),
      // S94 jarum94: round negatif/pecahan lolos.
      progress: trackerCountText(raw['progress_chapter']),
      // S100: pin S95 utuh — rating string rusak score
      // null (API num), hanya cover spasi yang diperbaiki.
      score: (raw['rating'] is num && (raw['rating'] as num).isFinite)
          ? ratingIn(raw['rating'] as num)
          : null,
      totalEpisodes: trackerPositiveIdText(series['total_chapters']),
      // S97 jarum97: start_date num tidak di-stringify
      // jadi tanggal karangan — definisi S96 yang sama.
      updatedAt: trackerDateText(raw['start_date']),
    );
  }

  /// Poster URL from MangaBaka's nested cover object:
  ///
  ///   cover: { raw: {url, width, height}, x150: {x1,x2}, x250: …, x350: … }
  ///
  /// Prefer a CDN-resized variant — `raw` is the full scan (1800x2700, ~850KB
  /// for One Punch Man), which is wasteful for a list row.
  static ImageUrl _coverUrl(Object? cover) {
    // S95 jarum95 + S96: cover bukan-url / x1 kosong
    // tidak memblokir fallback x2 — satu definisi
    // trackerHttpUrlText, bukan salinan lokal.
    if (cover is String) return ImageUrl(trackerHttpUrlText(cover) ?? '');
    if (cover is! Map) return ImageUrl('');
    for (final k in const ['x350', 'x250', 'x150']) {
      final v = cover[k];
      if (v is Map) {
        for (final u in [v['x1'], v['x2']]) {
          // S100 jarum100: x1 spasi tepi hasil trim
          // kanonik yang dipakai, bukan string mentah.
          final url = trackerHttpUrlText(u);
          if (url != null) return ImageUrl(url);
        }
      }
    }
    final raw = cover['raw'];
    if (raw is Map) {
      final url = trackerHttpUrlText(raw['url']);
      if (url != null) return ImageUrl(url);
    }
    return ImageUrl('');
  }

  /// Another site's id for this series, from MangaBaka's `source` block —
  /// `my_anime_list`, `anilist`, `kitsu`, `manga_updates`, `anime_planet`,
  /// `shikimori`. This is what makes a MangaBaka row resolvable to the same
  /// title everywhere else in the app.
  static SourceNumericId? _sourceId(Map series, String key) {
    final src = series['source'];
    if (src is! Map) return null;
    final entry = src[key];
    if (entry is! Map) return null;
    final id = entry['id'];
    // S93 jarum93: tryParse stringify menerima '+55'/
    // '0x10'/-3/12.5 jadi cross-id salah — satu definisi
    // kanonik, string digit sah tetap diterima.
    return SourceNumericId.fromNullable(trackerPositiveIdText(id));
  }

  /// A 401 means the token died (revoked, or a refresh we have not implemented
  /// yet). Drop it so the UI offers Connect again rather than failing silently
  /// on every call from here on.
  Future<void> _onUnauthorized(Object tokenUsed,
      {required int generation}) async {
    // S57 audit: only the token the 401 actually answered may
    // be dropped — a reconnect landing during the request must
    // not lose its new token to the old token's 401.
    // S66: generation required beside the value — a same-value
    // re-login during the request passed value equality and
    // the old session's 401 dropped the new session's token.
    if (generation == _loginGeneration &&
        _box.get('accessToken') == tokenUsed) {
      await _box.delete('accessToken');
      notifyListeners();
    }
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
    if (!isConnected || kind != MediaKind.manga) return null;
    final tokenUsed = _box.get('accessToken');
    // S60: capture-null fail-closed, same shape as fetchList.
    if (tokenUsed == null) return null;
    // S62: generation marker beside the value guard (same-value
    // re-login mid-flight passes value comparison).
    final generation = _loginGeneration;
    final id = await _seriesIdFor(
      malId: malId,
      title: title,
      pinnedId: pinnedId,
      novel: novel,
    );
    if (id == null) return null;
    // S58: token swapped during resolution — abort, never read
    // the new account's entry for the old account's sheet.
    // S66: generation too — a same-value re-login during the
    // search passed the value check and the library GET below
    // read the new account before the later generation check.
    if (generation != _loginGeneration ||
        !_tokenStillCurrent(tokenUsed)) {
      return null;
    }
    try {
      final res = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/my/library/$id',
        options: Options(
          headers: _headersFor(tokenUsed),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // 404 here is not an error: it means "not in the library yet", which the
      // sheet renders as an empty entry rather than a failure.
      if (!_tokenStillCurrent(tokenUsed)) return null;
      final row = (res.data is Map && res.data['data'] is Map)
          ? res.data['data'] as Map
          : null;
      if (row == null) return null;
      // The LIST route (`/v1/my/library`) embeds the series under `Series`,
      // capital S. This single-entry route does NOT embed it at all —
      // confirmed on device, its keys are: note, read_link, rating, state,
      // priority, is_private, number_of_rereads, progress_chapter,
      // progress_volume, start_date, finish_date, id, series_id, user_id,
      // Entries. So the title, chapter count and link have to be fetched
      // separately. It read as a blank "Matched:" line rather than an error,
      // which is why it went unnoticed.
      final series = row['Series'] is Map
          ? row['Series'] as Map
          : await _series(EntityNumericId(id));
      // S61: swap during the public-catalogue _series fetch —
      // the old account's entry must not render under the new
      // owner (the library-response check above is not enough).
      // S62: generation too (same-value re-login).
      if (generation != _loginGeneration ||
          !_tokenStillCurrent(tokenUsed)) {
        return null;
      }
      // S102 jarum102: seriesTitle spasi-saja bukan
      // kosong (debug-log + judul spasi) — kanonik S97.
      final seriesTitle = trackerEntryTitleText(series?['title']) ?? '';
      if (seriesTitle.isEmpty) {
        ErrorReporting.debug('entry $id still has no title; keys=${row.keys.toList()}', context: 'mb');
      }
      return TrackerEntry(
        trackerName: displayName,
        onList: true,
        title: seriesTitle,
        status: statusFrom(row['state']),
        progress: trackerCountText(row['progress_chapter']),
        score: (row['rating'] is num && (row['rating'] as num).isFinite)
            ? ratingIn(row['rating'] as num)
            : null,
        chapters: trackerPositiveIdText(series?['total_chapters']),
        // S96 jarum96: canonical_url javascript:/data:/
        // bukan-url jadi '' — satu definisi http(s).
        // S97 jarum97: canonical rusak tidak memblokir
        // read_link sah; keduanya definisi http(s) S96.
        url: WebUrl(trackerHttpUrlText(series?['canonical_url']) ??
            trackerHttpUrlText(row['read_link']) ??
            ''),
      );
    } catch (_) {
      return null;
    }
  }

  /// A series by id, from the PUBLIC catalogue route.
  ///
  /// Needed because `/v1/my/library/{id}` returns the entry alone — progress,
  /// state, rating — and names the series only by `series_id`. Cached for the
  /// session: the sync sheet reopens on the same handful of titles, and this
  /// is a plain catalogue read that cannot go stale in a way that matters.
  final Map<int, Map<dynamic, dynamic>> _seriesCache = {};

  Future<Map<dynamic, dynamic>?> _series(EntityNumericId id) async {
    final hit = _seriesCache[id];
    if (hit != null) return hit;
    try {
      final r = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/series/$id',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final d = (r.data is Map && r.data['data'] is Map)
          ? r.data['data'] as Map
          : null;
      if (d != null) _seriesCache[id] = d;
      return d;
    } catch (_) {
      return null;
    }
  }

  // ── resolution ───────────────────────────────────────────────────────────

  /// MangaBaka rates 0-100; this app's sheet is 0-10 ("$_score / 10").
  ///
  /// Confirmed on the live API — series 725 (ONE-PUNCH MAN) reads
  /// `rating: 86.62`, not 8.66 — and the published API client declares the
  /// library field as `minValue: 0, maxValue: 100`. An earlier comment here
  /// claimed the scales matched, so a 7 was written as 7/100 and a site score
  /// of 86 read back as "86 / 10".
  ///
  /// Both directions go through these two, deliberately: fixing one half alone
  /// is worse than the bug — write-only puts 86/10 on screen, read-only lands
  /// every new score at 0.8/10.
  static int ratingOut(double appScore) => appScore.isFinite
      ? (appScore * 10).round().clamp(0, 100)
      : 0;

  // S95 jarum95: NaN clamp jadi 10 karangan — finite
  // saja; pin clamp 9999->10 / 0->0 utuh.
  static double ratingIn(num mangabakaRating) => mangabakaRating.isFinite
      ? (mangabakaRating / 10).clamp(0, 10).toDouble()
      : 0;

  /// The MangaBaka series id for a title, or null when it cannot be resolved.
  ///
  /// [pinnedId] first: the user fixed this match by hand, and ignoring it is
  /// how a delete lands on the wrong entry. Then the MAL id, matched against
  /// the `source` block MangaBaka publishes for every series — exact, no
  /// string comparison. Title search is the last resort.
  ///
  /// There is no lookup-by-external-id endpoint (`/series/lookup`,
  /// `?my_anime_list=` and friends all 404 or reject the key), so the MAL path
  /// searches by title and then verifies the id. Verified, not assumed.
  Future<int?> _seriesIdFor({
    MalId? malId,
    String? title,
    EntityId? pinnedId,
    bool novel = false,
  }) async {
    // S92 jarum92: pinned/server id kanonik positif saja —
    // tryParse stringify menerima '-3'/'+55'/'0x10'/0 jadi
    // baca/tulis entri salah; rusak = tidak resolve.
    final pinned = trackerPositiveIdText(pinnedId);
    if (pinned != null) return pinned;
    final q = (title ?? '').trim();
    if (q.isEmpty) return null;
    try {
      final res = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/series/search',
        queryParameters: {'q': q},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final rows = (res.data is Map && res.data['data'] is List)
          ? res.data['data'] as List
          : const [];
      if (rows.isEmpty) return null;
      if (malId != null) {
        for (final r in rows) {
          if (r is Map && _sourceId(r, 'my_anime_list') == SourceNumericId(malId)) {
            return trackerPositiveIdText(r['id']);
          }
        }
        // A malId was given and nothing carried it: better no write than a
        // write onto a same-named different series.
        return null;
      }
      // No malId to verify against, so the `type` is the only thing keeping a
      // light novel apart from its own manga adaptation — plenty of series
      // exist as both, and writing a novel's progress onto the manga entry is
      // exactly the kind of silent wrong-entry write worth avoiding.
      final wanted = novel ? 'novel' : null;
      if (wanted != null) {
        for (final r in rows) {
          // S101 jarum101: type ' Novel ' jatuh entri manga.
          if (r is Map && trackerEnumText(r['type']) == wanted) {
            return trackerPositiveIdText(r['id']);
          }
        }
      }
      final first = rows.first;
      if (first is! Map) return null;
      return trackerPositiveIdText(first['id']);
    } catch (_) {
      return null;
    }
  }

  /// One PATCH against `/v1/my/library/{seriesId}`, adding the series first
  /// if it is not on the list yet.
  ///
  /// The route is keyed by SERIES id, not by the library entry's own `id` —
  /// confirmed on device: the entry id returns
  /// `404 User do not have the requested series in their library`.
  ///
  /// PATCH only edits an entry that already exists, so a title the user has
  /// never added answers 404. The add is `POST /v1/my/library/batch` with a
  /// **bare JSON array** of rows — confirmed on a real account:
  /// `{"entries": [...]}` answers `400 expected array, received object`,
  /// the array answers 200. It creates and patches in the one request, so
  /// there is no second PATCH after it.
  Future<bool> _patch(SeriesId seriesId, Map<String, dynamic> body,
      {required Object tokenUsed, required int generation}) async {
    if (body.isEmpty) return true;
    if (!isConnected) return false;
    // S58: callers capture at their public entry (before the
    // resolution await); a swap since then aborts fail-closed.
    // S59: tokenUsed required, never recaptured here
    // (review58 jarum 1) — forgetting to thread it is a
    // compile error, not a silent cross-account write.
    // S66: generation required beside the value (same shape).
    if (generation != _loginGeneration ||
        !_tokenStillCurrent(tokenUsed)) {
      return false;
    }
    try {
      final r = await _dio.patch<dynamic>(
        '${Environment.mangabakaApi}/v1/my/library/$seriesId',
        data: body,
        options: Options(
          headers: _headersFor(tokenUsed),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (r.statusCode == 401) {
        await _onUnauthorized(tokenUsed, generation: generation);
      }
      if (r.statusCode != 404) {
        return (r.statusCode ?? 999) < 300;
      }
      // S58: reconnect between PATCH 404 and POST batch must not
      // write the old entry with the new owner's token.
      // S66: generation too — a same-value re-login during the
      // PATCH await passed the value check and the batch add
      // landed the old entry under the new session.
      if (generation != _loginGeneration ||
          !_tokenStillCurrent(tokenUsed)) {
        return false;
      }
      final add = await _dio.post<dynamic>(
        '${Environment.mangabakaApi}/v1/my/library/batch',
        data: [
          {'series_id': seriesId, ...body},
        ],
        options: Options(
          headers: _headersFor(tokenUsed),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (add.statusCode == 401) {
        await _onUnauthorized(tokenUsed, generation: generation);
      }
      ErrorReporting.debug('add $seriesId -> ${add.statusCode}', context: 'mb');
      return (add.statusCode ?? 999) < 300;
    } catch (_) {
      return false;
    }
  }

  /// Reading-only: MangaBaka has no anime library, so an anime write here
  /// would have nowhere to land. Gated in one place rather than in each write.
  bool _canWrite(MediaKind kind) =>
      isConnected && kind == MediaKind.manga;

  // ── writes ───────────────────────────────────────────────────────────────

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (!_canWrite(kind)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final tokenUsed = _box.get('accessToken');
    if (tokenUsed == null) return;
    final id = await _seriesIdFor(malId: malId, title: title);
    if (id == null) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'MangaBaka write aborted: account changed',
          transient: true);
    }
    final ok = await _patch(
        SeriesId(id), {'state': statusOut[WatchStatus.watching] ?? 'reading'},
        tokenUsed: tokenUsed, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MangaBaka rejected markWatching',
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
    if (!_canWrite(kind)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final tokenUsed = _box.get('accessToken');
    if (tokenUsed == null) return;
    final id = await _seriesIdFor(malId: malId, title: title, novel: novel);
    if (id == null) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'MangaBaka write aborted: account changed',
          transient: true);
    }
    // `episode` is the chapter number for a reading kind — see the interface.
    final ok = await _patch(SeriesId(id), {
      'progress_chapter': episode,
      'state': statusOut[WatchStatus.watching] ?? 'reading',
    }, tokenUsed: tokenUsed, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MangaBaka rejected the scrobble',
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
    if (!_canWrite(kind)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final tokenUsed = _box.get('accessToken');
    if (tokenUsed == null) return;
    final id = await _seriesIdFor(malId: malId, title: title);
    if (id == null) return;
    if (generation != _loginGeneration) {
      throw const TrackerWriteException(
          'MangaBaka write aborted: account changed',
          transient: true);
    }
    final ok = await _patch(SeriesId(id), {'state': statusOut[status] ?? 'reading'},
        tokenUsed: tokenUsed, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MangaBaka rejected the status write',
          transient: true);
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
    if (!_canWrite(kind)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final tokenUsed = _box.get('accessToken');
    if (tokenUsed == null) return;
    final id = await _seriesIdFor(malId: malId, title: title, pinnedId: pinnedId);
    if (id == null) {
      throw const TrackerWriteException('MangaBaka entry not found',
          transient: false);
    }
    // S63: same-value re-login during resolution stops the
    // write (the _patch token check is value-only).
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      throw const TrackerWriteException(
          'MangaBaka update aborted: account changed',
          transient: true);
    }
    // A null field is left unchanged (the interface says so), so only send
    // what actually changed.
    final ok = await _patch(SeriesId(id), {
      if (status != null) 'state': statusOut[status] ?? 'reading',
      'progress_chapter': ?progress,
      if (score != null) 'rating': ratingOut(score),
    }, tokenUsed: tokenUsed, generation: generation);
    if (!ok) {
      throw const TrackerWriteException('MangaBaka rejected the entry update',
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
    if (!_canWrite(kind)) return;
    final generation = _loginGeneration; // S63: write-path marker
    final tokenUsed = _box.get('accessToken');
    if (tokenUsed == null) return;
    final id = await _seriesIdFor(malId: malId, title: title, pinnedId: pinnedId);
    if (id == null) return;
    // S58: never delete from the new account (review57 jarum 1).
    // S63: generation too (same-value re-login).
    if (generation != _loginGeneration || !_tokenStillCurrent(tokenUsed)) {
      throw const TrackerWriteException(
          'MangaBaka removal aborted: account changed',
          transient: true);
    }
    final res = await _dio.delete<dynamic>(
      '${Environment.mangabakaApi}/v1/my/library/$id',
      options: Options(
        headers: _headersFor(tokenUsed),
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    if (res.statusCode == 401) {
      await _onUnauthorized(tokenUsed, generation: generation);
    }
    if ((res.statusCode ?? 999) >= 300) {
      throw TrackerWriteException(
          'MangaBaka rejected the removal (${res.statusCode})',
          transient: true);
    }
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async {
    // Search is the one read that needs no token — /v1/series/search is public.
    if (query.trim().isEmpty) return const [];
    final generation = _loginGeneration; // S64: search marker
    try {
      final res = await _dio.get<dynamic>(
        '${Environment.mangabakaApi}/v1/series/search',
        queryParameters: {'q': query.trim()},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (generation != _loginGeneration) return const [];
      final d = res.data;
      final rows = (d is Map && d['data'] is List) ? d['data'] as List : null;
      if (rows == null) return const [];
      // S90 jarum90: id search hanya num integral positif —
      // stringify mentah membuat EntityId '12.5'/'-3'/'55'.
      // S102 jarum102: title spasi-saja lolos isNotEmpty
      // mentah + spasi tepi mentah — definisi entry
      // kanonik S97, baris tanpa judul dibuang (pola '').
      // S109 jarum109: inline truncate() throw pada id
      // non-finite (JSON 1e999 = Infinity) -> catch ->
      // seluruh search []; pakai definisi trackerPositiveId
      // S91/S108 (non-finite jadi null, baris dibuang).
      return [
        for (final r in rows)
          if (r is Map && trackerEntryTitleText(r['title']) != null)
            if (trackerPositiveId(r['id']) case final id?)
              TrackerSearchResult(
                trackerName: 'MangaBaka',
                id: EntityId('$id'),
                title: trackerEntryTitleText(r['title'])!,
                cover: _coverUrl(r['cover']).isEmpty
                    ? null
                    : _coverUrl(r['cover']),
              ),
      ];
    } catch (_) {
      return const [];
    }
  }

  // ── session relay (TV) ───────────────────────────────────────────────────

  @override
  Map<String, dynamic>? exportSession() {
    final rawToken = _box.get('accessToken');
    final token = rawToken is String ? rawToken.trim() : null;
    if (token == null || token.trim().isEmpty) return null;
    // S49: export only type-safe values, never raw box residue
    // (review48 jarum 4).
    String? str(String k) {
      final v = _box.get(k);
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final rawExpiry = _box.get('expiresAt');
    return {
      'accessToken': token.trim(),
      'refreshToken': str('refreshToken'),
      'expiresAt': rawExpiry is int &&
                rawExpiry > 0 &&
                rawExpiry <= 253402300799999
            ? rawExpiry
            : null,
      'viewerName': _cleanLabel(_box.get('viewerName')),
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
    final clean = <String, Object?>{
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
      'viewerName': _cleanLabel(s['viewerName']),
      'viewerAvatar': cleanTrackerAvatarUrl(s['viewerAvatar']),
    };
    // S43: import cancels a pending connect; a disconnect
    // during the puts aborts it (no resurrection).
    final generation = ++_loginGeneration;
    _connecting = null;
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
    for (final k in const [
      'accessToken',
      'refreshToken',
      'expiresAt',
      'viewerName',
      'viewerAvatar',
    ]) {
      if (generation != _loginGeneration) break;
      // S49: write nulls too (like MAL/Simkl/BetaSeries) — skipping
      // them left the previous account's refresh/viewer/expiry
      // paired with the new token (review48 jarum 1, stale pair).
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
}

