import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthException, FactorStatus, FactorType,
        GoTrueClientSignInProvider, LaunchMode, SignOutScope,
        UserAttributes;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase
    show AuthState;

import '../../core/security/logout_wipe.dart';
import '../../core/supabase/auth_route.dart';
import '../../core/privacy/session_wipe.dart';
import '../../core/supabase/auth_user.dart';
import '../../core/supabase/supabase_service.dart';
import 'auth_callback.dart';
import 'auth_guard.dart';
import 'login_providers.dart';
import 'mfa_totp.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'auth_state.dart';
export 'auth_state.dart';

/// Owns Supabase email/password auth and the account profile. Other features react
/// to [isLoggedIn] via BlocBuilder/BlocListener.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(
    this._sb, {
    EnabledLoginProvidersLoader? providerLoader,
    LoginProvidersFetch? providerResultLoader,
    TurnstileConfig turnstileConfig = TurnstileConfig.fromEnvironment,
    AuthAttemptLimiter? attemptLimiter,
    MfaGateContext Function()? mfaGateContext,
    AuthAttemptLimiter? mfaAttemptLimiter,
    bool Function(String accountId)? isAccountTombstoned,
    SessionWipe? sessionWipe,
    Stream<Uri>? authCallbackLinks,
    Future<Uri?> Function()? initialAuthCallbackLink,
    Future<void> Function(Uri uri)? exchangeAuthCallback,
    Duration authCallbackFallbackDelay = const Duration(seconds: 3),
  }) : _providerLoader = providerLoader,
       _providerResultLoader = providerResultLoader,
       _sessionWipe = sessionWipe,
       _isAccountTombstoned = isAccountTombstoned,
       _turnstileConfig = turnstileConfig,
       _attemptLimiter = attemptLimiter ?? AuthAttemptLimiter(),
       _mfaGateContext = mfaGateContext,
       _mfaAttemptLimiter = mfaAttemptLimiter ?? AuthAttemptLimiter(),
       _exchangeAuthCallback = exchangeAuthCallback,
       _authCallbackFallbackDelay = authCallbackFallbackDelay,
       super(const AuthState()) {
    _listenForProviderSignIn();
    _listenForAuthCallback(authCallbackLinks, initialAuthCallbackLink);
  }

  final SupabaseService _sb;
  final EnabledLoginProvidersLoader? _providerLoader;
  final LoginProvidersFetch? _providerResultLoader;

  /// S2 abuse guards. Captcha is inert until the owner supplies
  /// the Turnstile defines at build time and enables captcha in
  /// the Supabase dashboard; the limiter is an in-memory UX
  /// backoff only (server rate limits stay authoritative).
  final TurnstileConfig _turnstileConfig;
  final AuthAttemptLimiter _attemptLimiter;

  /// Live viewer context for the MFA enroll/unenroll gate
  /// (Kids / incognito / identity loaded). Null — a cubit
  /// built without the production wiring — fails closed:
  /// enrollment stays blocked rather than guessing.
  final MfaGateContext Function()? _mfaGateContext;

  /// Local tombstone check for a deleted account. When it
  /// fires, the identity is never adopted (and its profile row
  /// never re-seeded): a stale session or queued sync must not
  /// resurrect a deleted account on this device.
  final bool Function(String accountId)? _isAccountTombstoned;

  /// In-memory cooldown for TOTP code attempts, separate from
  /// the password limiter. UX backoff only; Supabase enforces
  /// the real limits server-side. Nothing is persisted and no
  /// code is ever stored or logged.
  final AuthAttemptLimiter _mfaAttemptLimiter;

  /// Whether the auth screens must render the Turnstile widget
  /// and hand a fresh token to every password attempt.
  bool get captchaConfigured => _turnstileConfig.isConfigured;

  TurnstileConfig get turnstileConfig => _turnstileConfig;

  /// Gate shared by every password attempt: client cooldown
  /// first, then captcha. Returns the token to send (null when
  /// captcha is unconfigured), or throws [_AuthGuardRefusal]
  /// before any network call when the attempt must not proceed.
  String? _guardPasswordAttempt(String? captchaToken) {
    if (_attemptLimiter.isCoolingDown) {
      throw const _AuthGuardRefusal(
        'Too many attempts. Please try again later.',
      );
    }
    return switch (evaluateCaptchaGate(_turnstileConfig, captchaToken)) {
      CaptchaNotRequired() => null,
      CaptchaTokenReady(:final token) => token,
      CaptchaRefused(:final reason) => throw _AuthGuardRefusal(
        reason == CaptchaRefusal.misconfigured
            ? 'Sign-in verification is not configured correctly'
            : 'Please complete the verification below',
      ),
    };
  }

  StreamSubscription<supabase.AuthState>? _authChanges;
  bool _adoptingProviderSession = false;

  /// Fallback exchange for the provider callback link, injected
  /// in tests. Production exchanges through the Supabase client.
  final Future<void> Function(Uri uri)? _exchangeAuthCallback;
  final Duration _authCallbackFallbackDelay;
  StreamSubscription<Uri>? _authCallbackSub;
  final Set<String> _handledAuthCallbacks = {};

  /// Watches the raw deep-link stream for the provider callback.
  /// supabase_flutter's own observer stays primary; this watcher
  /// exists so a callback that observer drops or fails is not
  /// silent (see handleAuthCallbackUri).
  void _listenForAuthCallback(
    Stream<Uri>? links,
    Future<Uri?> Function()? initialLink,
  ) {
    if (links != null) {
      _authCallbackSub = links.listen(
        (uri) => unawaited(handleAuthCallbackUri(uri)),
        onError: (_) {},
      );
    }
    if (initialLink != null) {
      unawaited(() async {
        try {
          final uri = await initialLink();
          if (uri != null) await handleAuthCallbackUri(uri);
        } catch (_) {}
      }());
    }
  }

  /// Handles one `hutatsu://auth-callback` link.
  ///
  /// Error callbacks surface a visible sign-in error and close
  /// the pending-provider window. Session callbacks give
  /// supabase_flutter's observer a short head start; if no
  /// session has landed by then, the code/token is exchanged
  /// here directly, so a dropped observer can no longer strand
  /// the user signed-out with no explanation. Each distinct
  /// callback is handled once (initial link + stream can both
  /// deliver it).
  Future<void> handleAuthCallbackUri(Uri uri) async {
    if (!isAuthCallbackUri(uri)) return;
    if (!_handledAuthCallbacks.add(uri.toString())) return;
    _listenForProviderSignIn();
    final error = authCallbackError(uri);
    if (error != null) {
      _clearPendingProvider();
      if (!isClosed) {
        emit(state.copyWith(
          busy: false,
          error: () => 'Provider sign-in failed ($error)',
        ));
      }
      return;
    }
    if (!authCallbackHasSessionPayload(uri)) return;
    await Future<void>.delayed(_authCallbackFallbackDelay);
    if (isClosed) return;
    try {
      if (_sb.client.auth.currentSession != null) return;
    } catch (_) {
      return;
    }
    try {
      final exchange = _exchangeAuthCallback;
      if (exchange != null) {
        await exchange(uri);
      } else {
        await _sb.client.auth.getSessionFromUrl(uri);
      }
    } catch (_) {
      _clearPendingProvider();
      if (!isClosed && !state.isLoggedIn) {
        emit(state.copyWith(
          busy: false,
          error: () => 'Provider sign-in failed',
        ));
      }
    }
  }

  /// Until when a `signedIn` event is one this app asked for
  /// (password flow, TV pairing). Provider sign-in uses the
  /// persisted [_pendingProviderKey] instead, because the
  /// browser round-trip can outlive the process.
  DateTime? _signInExpectedUntil;

  /// Identity the in-memory window was opened for (AY2): a
  /// password flow knows the email (and, for reconnect /
  /// disableTotp, the uid) before it starts, so a signedIn
  /// for anyone else inside the window is a forged callback,
  /// not this flow landing. Null for TV pairing, whose
  /// identity is only known once verifyOTP returns; that
  /// window is cancelled explicitly when pairing fails.
  String? _signInExpectedEmail;
  String? _signInExpectedUserId;
  static const String _pendingProviderKey = 'pending_provider_until';

  /// S41: which provider the pending window was launched for.
  /// Adoption is bound to it via app_metadata.providers, so a
  /// forged callback carrying another provider's (or an
  /// email/password) session is purged instead of adopted.
  static const String _pendingProviderIdKey = 'pending_provider_id';

  /// Marks the next sign-in as expected for [window]. Callers
  /// that establish a session outside this cubit (TV pairing's
  /// verifyOTP) must call this first, or the session is treated
  /// as unsolicited and purged by [_listenForProviderSignIn].
  void expectSignIn([
    Duration window = const Duration(minutes: 2),
    String? email,
    String? userId,
  ]) {
    final until = DateTime.now().add(window);
    final currentUntil = _signInExpectedUntil;
    if (currentUntil == null || until.isAfter(currentUntil)) {
      _signInExpectedUntil = until;
    }
    // S41 narrow-only: a bound flow's identity replaces any
    // previous binding, but an unbound call (TV pairing)
    // must not erase a live binding and widen the window to
    // any identity. Unbound only stays unbound when nothing
    // was bound.
    if (email != null || userId != null) {
      _signInExpectedEmail = email?.trim().toLowerCase();
      _signInExpectedUserId = userId;
    }
  }

  bool get _memorySignInExpected {
    final until = _signInExpectedUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  bool get _providerSignInExpected {
    final pending = _cache.get(_pendingProviderKey);
    return pending is int &&
        DateTime.now().millisecondsSinceEpoch < pending;
  }

  bool get _signInExpected =>
      _memorySignInExpected || _providerSignInExpected;

  /// Whether a signedIn identity is the one the in-memory
  /// window was opened for. Unbound (TV pairing) matches any;
  /// a bound email/uid must match exactly, fail-closed.
  bool _expectedIdentityMatches(String uid, String? email) {
    final expectedUserId = _signInExpectedUserId;
    if (expectedUserId != null && expectedUserId != uid) return false;
    final expectedEmail = _signInExpectedEmail;
    if (expectedEmail != null &&
        expectedEmail != email?.trim().toLowerCase()) {
      return false;
    }
    return true;
  }

  /// Closes only the in-memory window (AY2): every failed or
  /// refused flow that opened it must call this, so a forged
  /// deep-link session afterwards is purged instead of
  /// adopted. A persisted provider expectation is a different
  /// flow the user really launched and is left untouched.
  void cancelSignInExpectation() {
    _signInExpectedUntil = null;
    _signInExpectedEmail = null;
    _signInExpectedUserId = null;
  }

  void _clearPendingProvider() {
    try {
      _cache.delete(_pendingProviderKey);
      _cache.delete(_pendingProviderIdKey);
    } catch (_) {}
  }

  /// S41: whether a session arriving inside the pending
  /// provider window actually came from the launched provider.
  /// Supabase app_metadata.providers lists every provider the
  /// account can sign in with (provider = the first), so a
  /// linked account still matches. A legacy pending window
  /// with no recorded provider keeps the old behaviour.
  bool _pendingProviderMatches(Map<String, Object?> appMetadata) {
    final expected = _cache.get(_pendingProviderIdKey);
    if (expected is! String || expected.isEmpty) return true;
    if (appMetadata['provider'] == expected) return true;
    final providers = appMetadata['providers'];
    return providers is List && providers.contains(expected);
  }

  void _clearSignInExpectation() {
    cancelSignInExpectation();
    _clearPendingProvider();
  }
  List<LoginProvider>? _enabledProviders;
  Object? _providersFailure;
  Future<List<LoginProvider>>? _enabledProvidersInFlight;

  /// Adopts a session that arrives outside [login] — a provider
  /// sign-in returning through `hutatsu://auth-callback`, where
  /// supabase_flutter exchanges the PKCE code and stores the
  /// session but nothing else tells this cubit. Only `signedIn`
  /// is adopted: a `signedOut` event (dead refresh token, remote
  /// revocation) must never emit unauthenticated here, because
  /// that fires the local-library clear; it flags
  /// [AuthState.needsReconnect] on the cached user instead. Subscribing
  /// is retried from [restore] and [loginWithProvider] because at
  /// construction the Supabase singleton may not exist yet (boot
  /// init failure), and the background retry re-runs [restore].
  void _listenForProviderSignIn() {
    if (_authChanges != null) return;
    try {
      _authChanges = _sb.client.auth.onAuthStateChange.listen((change) {
        if (change.event == AuthChangeEvent.signedOut) {
          // The session died outside this cubit: revoked from
          // another device, dead refresh token, or our own
          // sign-out paths (which emit their final state right
          // after). Never emit unauthenticated here — that
          // fires the local-library clear. Keep the cached
          // identity, drop any pending challenge (its session
          // is gone), and flag reconnect so the UI honestly
          // says this device is signed out until the user
          // signs in again (AY15).
          if (!isClosed &&
              state.isLoggedIn &&
              (!state.needsReconnect || state.mfaChallengeRequired)) {
            emit(
              state.copyWith(
                busy: false,
                needsReconnect: true,
                mfaPendingFactorId: () => null,
              ),
            );
          }
          return;
        }
        if (change.event != AuthChangeEvent.signedIn) return;
        final uid = change.session?.user.id;
        if (uid == null) return;
        // Unsolicited session: supabase_flutter adopts any
        // hutatsu:// link carrying session parameters, so a
        // forged link could otherwise fixate the app into an
        // attacker's account. Only sessions this app asked for
        // (password flow, TV pairing, a launched provider
        // sign-in) or the already-signed-in identity are kept;
        // anything else is purged before it is ever adopted.
        if (!_signInExpected && state.user?.id != uid) {
          unawaited(_purgeUnsolicitedSession());
          return;
        }
        // AY2: inside a bound password window (and with no
        // provider launch outstanding) a signedIn for another
        // identity is a forged callback racing the real flow
        // — including while that flow is busy, where the old
        // code cleared the window and kept the session. Purge
        // it and keep the window: the real flow may still
        // land, and its failure paths close the window.
        if (_memorySignInExpected &&
            !_providerSignInExpected &&
            !_expectedIdentityMatches(uid, change.session?.user.email)) {
          unawaited(_purgeUnsolicitedSession());
          return;
        }
        // S41: inside a provider-pending window (and no memory
        // window of our own password/TV flow), only the
        // launched provider's session may be adopted. Purge
        // anything else and keep the window: the real
        // callback may still land.
        if (_providerSignInExpected &&
            !_memorySignInExpected &&
            !_pendingProviderMatches(
                change.session?.user.appMetadata ?? const {})) {
          unawaited(_purgeUnsolicitedSession());
          return;
        }
        _clearSignInExpectation();
        // A password flow in flight emits authenticated itself;
        // adopting here too would only duplicate the profile load.
        if (state.busy) return;
        // Password login/reconnect emit through their own flow;
        // re-adopting the same identity would only churn profile
        // and sync work. A different id is a real account switch.
        if (state.isLoggedIn &&
            state.user?.id == uid &&
            !state.needsReconnect) {
          return;
        }
        if (_adoptingProviderSession) return;
        _adoptingProviderSession = true;
        unawaited(
          _emitFromCurrentUser().whenComplete(
            () => _adoptingProviderSession = false,
          ),
        );
      }, onError: (_) {});
    } catch (_) {
      // Supabase not initialized yet; retried on restore/login.
    }
  }

  Future<void> _purgeUnsolicitedSession() async {
    try {
      // Local only: purging a forged session must never revoke
      // the account's sessions on other devices.
      await _sb.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    // A cached account just lost its live session to the purge;
    // surface reconnect instead of silently breaking sync. The
    // cached user and local library stay untouched.
    if (!isClosed && state.isLoggedIn) {
      emit(state.copyWith(needsReconnect: true));
    }
  }

  /// Providers the Supabase project reports enabled, registry
  /// order. Only a successful settings load is cached for the
  /// launch: a failed load stays retryable, so one transient
  /// network failure cannot hide every provider button (and make
  /// [loginWithProvider] refuse) until the app restarts. The
  /// production loader is the honest-failure fetch, never the
  /// fail-closed-to-empty one whose empty list used to be cached
  /// as a successful "no providers".
  Future<List<LoginProvider>> enabledLoginProviders() {
    final cached = _enabledProviders;
    if (cached != null) return Future.value(cached);
    return _enabledProvidersInFlight ??= () async {
      try {
        final result = await _fetchLoginProviders();
        if (result.failed) {
          _providersFailure = result.failure;
          return const <LoginProvider>[];
        }
        _enabledProviders = result.providers;
        _providersFailure = null;
        return result.providers;
      } catch (e) {
        _providersFailure = e;
        return const <LoginProvider>[];
      } finally {
        _enabledProvidersInFlight = null;
      }
    }();
  }

  /// Enabled providers with load failure kept distinct from
  /// none-enabled, for the provider section's retry state.
  Future<LoginProvidersResult> loginProvidersResult() async {
    final providers = await enabledLoginProviders();
    return LoginProvidersResult(
      providers: providers,
      failure: _enabledProviders != null ? null : _providersFailure,
    );
  }

  Future<LoginProvidersResult> _fetchLoginProviders() async {
    final resultLoader = _providerResultLoader;
    if (resultLoader != null) return resultLoader();
    final loader = _providerLoader;
    if (loader != null) {
      return LoginProvidersResult(providers: await loader());
    }
    return fetchLoginProviders(
      base: Uri.parse('${AuthRoute.active.url}'),
      anonKey: AuthRoute.active.anonKey,
      timeout: const Duration(seconds: 5),
    );
  }

  /// Starts a provider sign-in in the external browser. Returns
  /// true when the browser was launched; the session itself
  /// arrives later through the auth-callback deep link and is
  /// adopted by [_listenForProviderSignIn]. Re-checks the enabled
  /// list here so no caller can launch a provider the owner has
  /// not configured in Supabase, whatever the UI rendered.
  Future<bool> loginWithProvider(LoginProvider provider) async {
    if (state.busy) return false;
    _listenForProviderSignIn();
    final providersResult = await loginProvidersResult();
    if (!providersResult.providers.contains(provider)) {
      emit(
        state.copyWith(
          busy: false,
          error: () => providersResult.failed
              ? 'Could not load sign-in options. '
                    'Check your connection and try again.'
              : 'Provider sign-in is not available',
        ),
      );
      return false;
    }
    emit(state.copyWith(busy: true, error: () => null));
    try {
      _cache.put(
        _pendingProviderKey,
        DateTime.now()
            .add(const Duration(minutes: 10))
            .millisecondsSinceEpoch,
      );
      _cache.put(_pendingProviderIdKey, provider.id);
    } catch (_) {}
    try {
      final launched = await _sb.client.auth.signInWithOAuth(
        provider.oauthProvider,
        redirectTo: loginProviderRedirectTo,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      // Launch is not completion: clear busy so cancelling in the
      // browser cannot wedge the form; the signedIn adoption
      // emits authenticated when the callback lands.
      if (!launched) {
        // AY2: a launch that never happened must not leave
        // the 10-minute adoption window open behind it.
        _clearPendingProvider();
      }
      emit(state.copyWith(
        busy: false,
        error: launched ? () => null : () => 'Provider sign-in failed',
      ));
      return launched;
    } catch (_) {
      _clearPendingProvider();
      emit(state.copyWith(
        busy: false,
        error: () => 'Provider sign-in failed',
      ));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _authCallbackSub?.cancel();
    await _authChanges?.cancel();
    return super.close();
  }

  /// Credential wipes for linked external accounts (trackers, chat),
  /// run at logout so the next account on this device cannot inherit
  /// the previous account's identities (A2 threat model, T-LOGOUT).
  /// Null in tests/fixtures that do not exercise logout wiping.
  final SessionWipe? _sessionWipe;

  /// True when the Supabase client holds a session with a VALID (non-expired)
  /// token — i.e. one that can actually write to the cloud. Note a session can
  /// linger with a `currentUser` set but an EXPIRED access token that no longer
  /// refreshes (dead refresh token): that "zombie" state 401s every write, so
  /// checking `currentUser != null` alone is not enough — we check expiry too.
  /// [AuthState.isLoggedIn] can be true (from cache) while this is false — the
  /// "reconnect" state. Check this before a cloud sync.
  bool get hasLiveSession {
    try {
      final s = _sb.client.auth.currentSession;
      return s != null && !s.isExpired;
    } catch (_) {
      // Supabase init failed/timed out at boot and the user
      // continued local-only: no client means no live session,
      // never a throw into sync/UI callers.
      return false;
    }
  }

  /// Force a fresh, SERVER-VERIFIED session token. This is the only RELIABLE
  /// signal that we can write to the cloud: a lingering session can report
  /// `currentUser != null` and even `!isExpired`, yet still 401 every request
  /// (a stale/rotated token). Actually calling `refreshSession()` proves it.
  /// - success → true (usable session; clears [AuthState.needsReconnect]).
  /// - dead refresh token (AuthException) → false (caller prompts for password).
  /// - network error → keep whatever we have ([hasLiveSession]) so being offline
  ///   doesn't nag for a password.
  Future<bool> ensureFreshSession() async {
    if (!_sb.isClientReady || _sb.client.auth.currentSession == null) {
      return false; // not initialized yet, or nothing to refresh
    }
    try {
      final res = await _sb.client.auth.refreshSession();
      final ok = res.session != null;
      if (ok && _pendingTotpFactorId() != null) {
        // Live but first-factor only: the account has a
        // verified TOTP factor this session has not proved.
        // Not usable for cloud writes until the challenge
        // succeeds — report not-fresh so callers prompt for
        // the code instead of writing at aal1.
        _emitMfaPending();
        return false;
      }
      if (ok && state.needsReconnect) {
        emit(state.copyWith(needsReconnect: false));
      }
      return ok;
    } on AuthException catch (_) {
      return false;
    } catch (_) {
      return hasLiveSession;
    }
  }

  bool _revalidating = false;
  DateTime? _lastRevalidate;

  /// How long to wait before re-testing a session that just failed the test.
  /// Only ever reached when the banner is already up, so this is a cap on the
  /// genuinely-dead-token case, not a delay anyone waits on.
  static const Duration revalidateCooloff = Duration(seconds: 60);

  /// Re-test a session we only ASSUMED was dead.
  ///
  /// [_validate] cannot tell "your session expired" from "there was no network
  /// for a second" — both fail identically — so a moment offline raises
  /// [AuthState.needsReconnect], and it then sat there until the next launch
  /// because `restore()` only runs at startup. Call this when the app returns
  /// to the foreground, and on an explicit pull-to-refresh ([force]).
  ///
  /// **Costs nothing in the normal case**: it returns before touching the
  /// network unless the banner is actually showing. [ensureFreshSession] does
  /// the rest — it clears the flag itself on success, and already treats a
  /// network error as "keep what we have" rather than nagging for a password.
  Future<void> revalidateIfFlagged({bool force = false}) async {
    if (!state.needsReconnect || _revalidating) return;
    final last = _lastRevalidate;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < revalidateCooloff) {
      // A token that really is dead would otherwise re-test on every single
      // resume. An explicit refresh ([force]) is the user asking, so it skips
      // this — waiting a minute after tapping refresh would look broken.
      return;
    }
    _revalidating = true;
    _lastRevalidate = DateTime.now();
    try {
      await ensureFreshSession();
    } finally {
      _revalidating = false;
    }
  }

  /// Hive box that caches the signed-in user (opened in [initDependencies]).
  static const String cacheBoxName = 'auth_cache';
  static const String _userKey = 'user';

  _AuthCacheBox get _cache => const _AuthCacheBox();

  /// The last-known user from the local cache, or null. Never throws.
  AuthUser? _readCachedUser() {
    try {
      final raw = _cache.get(_userKey);
      if (raw is String && raw.isNotEmpty) {
        return AuthUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      /* malformed cache → treat as none */
    }
    return null;
  }

  void _writeCachedUser(AuthUser u) {
    try {
      _cache.put(_userKey, jsonEncode(u.toJson()));
    } catch (_) {
      /* best-effort */
    }
  }

  void _clearCachedUser() {
    try {
      _cache.delete(_userKey);
    } catch (_) {}
  }

  /// Avatar URLs Storage has definitively refused, and the ones already
  /// checked. Session-scoped: a fresh launch asks again.
  ///
  /// Every screen that shows the avatar builds its OWN image provider, and a
  /// 4xx is never cached by any of them — so a profile pointing at a legacy
  /// path that no longer exists is re-requested on every rebuild, forever. One
  /// shared report had the same refused URL fetched 450 times in a single
  /// session; across reports it was 909 of them, drowning everything else in
  /// the log. Remembering the refusal in ONE place fixes every screen at once.
  static final Set<String> _deadAvatars = {};
  static final Set<String> _checkedAvatars = {};

  String? _avatarFromUser(AuthUser u) {
    final path = u.avatarPath;
    if (path == null || path.isEmpty || !_sb.isClientReady) return null;
    final url = _sb.avatarUrl(path);
    if (_deadAvatars.contains(url)) return null;
    unawaited(_verifyAvatar(WebUrl(url)));
    return url;
  }

  /// Asks once whether [url] actually exists, and drops it if the answer is a
  /// definitive no.
  ///
  /// Only a 4xx counts. A timeout or a dead network says nothing about the
  /// file — treating those as gone would hide a perfectly good avatar from
  /// anyone who opened the app on a bad connection.
  Future<void> _verifyAvatar(WebUrl url) async {
    if (!_checkedAvatars.add(url)) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.headUrl(Uri.parse(url));
      final res = await req.close();
      await res.drain<void>();
      if (res.statusCode >= 400 && res.statusCode < 500) {
        _deadAvatars.add(url);
        if (!isClosed && state.avatarUrl == ImageUrl(url)) {
          emit(state.copyWith(avatarUrl: () => null));
        }
      }
    } catch (_) {
      // Offline, or the host refused a HEAD. Says nothing about the file, so
      // the URL is left alone and the image widget still tries it normally.
      // Deliberately NOT removed from _checkedAvatars: _avatarFromUser runs on
      // every state build, so re-arming here would fire a fresh HEAD each time
      // — the very loop this is meant to stop. One attempt per launch.
    } finally {
      client.close(force: true);
    }
  }

  /// Load the `profiles` row for [uid], or null if missing/offline.
  Future<Map<String, dynamic>?> _loadProfile(String uid) async {
    try {
      return await _sb.client
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  /// Restore a persisted session on boot. Silent — no busy/error UI.
  ///
  /// Optimistic: if a cached user exists we emit it IMMEDIATELY (so the
  /// logged-in UI shows on boot with no network wait — no context.l10n.signIn flash) and
  /// validate against Supabase in the background. Only when there is no cache
  /// (first run / signed out) do we await the network check.
  Future<void> restore() async {
    _listenForProviderSignIn();
    final cached = _readCachedUser();
    if (cached != null &&
        (_isAccountTombstoned?.call(cached.id.value) ?? false)) {
      // Deleted account: never emit the cached identity, even
      // optimistically on boot.
      await _refuseTombstoned(cached.id.value);
      return;
    }
    if (cached != null) {
      // A stored session that still owes a TOTP code (enrolled
      // on another device after this session was minted) must
      // not silently count as fully signed in: keep the cached
      // identity visible so the local library is untouched,
      // but flag reconnect + the pending challenge. The
      // background validate re-checks against fresh factors.
      // Supabase may not be initialized yet (boot init timed out
      // and the user continued local-only): the cached identity
      // still shows, flagged for reconnect, and the background
      // init retry re-runs restore() once the client exists.
      // Dereferencing the client here used to throw, which the
      // boot caller swallowed — the user looked logged out.
      final clientReady = _sb.isClientReady;
      final pendingFactor =
          clientReady && _sb.client.auth.currentUser?.id == cached.id.value
          ? _pendingTotpFactorId()
          : null;
      emit(
        state.copyWith(
          status: AuthStatus.authenticated,
          user: () => cached,
          avatarUrl: () => _avatarFromUser(cached),
          needsReconnect: pendingFactor != null || !clientReady,
          mfaPendingFactorId: () => pendingFactor,
        ),
      );
      unawaited(_validate(hadCache: true)); // refresh, don't block boot
      return;
    }
    if (!_sb.isClientReady) {
      // No cache and no client yet: stay unknown rather than
      // emitting unauthenticated (which fires the logout wipe)
      // for what may just be a slow/failed boot init. The
      // background retry re-runs restore() when init lands.
      return;
    }
    await _validate(hadCache: false);
  }

  /// Confirm the Supabase session while preserving cached access when offline.
  Future<void> _validate({required bool hadCache}) async {
    try {
      // Auto-heal: FORCE a fresh token. The stored session can look fine
      // (currentUser set, not clock-expired) yet be unusable — only an actual
      // refresh proves it. Succeeds silently when the refresh token is alive
      // (sync just works); a dead token drops through to the reconnect flag.
      if (await ensureFreshSession()) {
        final authUser = _sb.client.auth.currentUser!;
        if (state.user?.id != authUser.id && !_signInExpected) {
          // Cold-start adoption guard: a live session for an
          // identity other than the cached one, with no sign-in
          // this app asked for
          // (a provider launch persists its expectation, so the
          // legitimate callback still passes) arrived through an
          // unsolicited auth-callback link that launched the app
          // before the warm signedIn listener existed. Purge it
          // locally like the warm path instead of adopting an
          // attacker's account.
          await _purgeUnsolicitedSession();
          if (!hadCache) {
            _clearCachedUser();
            emit(
              state.copyWith(
                status: AuthStatus.unauthenticated,
                user: () => null,
              ),
            );
          }
          // With a cached identity the purge already flagged
          // needsReconnect and the cached user + local library
          // stay untouched.
          return;
        }
        _clearSignInExpectation();
        if (await _refuseTombstoned(authUser.id)) return;
        final profile = await _loadProfile(authUser.id);
        final u = AuthUser.fromSupabase(authUser, profile);
        _writeCachedUser(u);
        emit(
          state.copyWith(
            status: AuthStatus.authenticated,
            user: () => u,
            avatarUrl: () => _avatarFromUser(u),
            needsReconnect: false,
          ),
        );
        return;
      }

      if (state.mfaChallengeRequired) {
        // Session is live but owes a TOTP code; the pending
        // state ensureFreshSession emitted already says so.
        // Never fall through to unauthenticated here — that
        // would wipe the local library over an unfinished
        // challenge and lose the pending factor.
        return;
      }
      if (hadCache) {
        // Keep the user logged-in from cache, but flag that the session is dead
        // so cloud sync isn't silently broken. CRITICAL: never clear the cache
        // or emit unauthenticated here — that fires clearLocal() and would wipe a
        // local library that was never backed up to the cloud.
        emit(state.copyWith(needsReconnect: true));
      } else {
        _clearCachedUser();
        emit(
          state.copyWith(status: AuthStatus.unauthenticated, user: () => null),
        );
      }
    } catch (_) {
      // A network blip shouldn't sign a cached user out (keep them logged in);
      // only give up when there was nothing cached to begin with. If we couldn't
      // confirm a usable session, flag reconnect so sync isn't silently dead.
      if (!hadCache) {
        emit(
          state.copyWith(status: AuthStatus.unauthenticated, user: () => null),
        );
      } else if (!hasLiveSession) {
        emit(state.copyWith(needsReconnect: true));
      }
    }
  }

  Future<bool> login(
    String email,
    String password, {
    String? captchaToken,
  }) async {
    expectSignIn(const Duration(minutes: 2), email);
    emit(state.copyWith(busy: true, error: () => null));
    try {
      final token = _guardPasswordAttempt(captchaToken);
      await _sb.client.auth.signInWithPassword(
        email: email,
        password: password,
        captchaToken: token,
      );
      _attemptLimiter.recordSuccess();
      final ok = await _emitFromCurrentUser();
      // Spent either way (adopted, MFA-pending, tombstoned):
      // the window must not outlive this flow (AY2).
      cancelSignInExpectation();
      return ok;
    } on _AuthGuardRefusal catch (e) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => e.message));
      return false;
    } on AuthException catch (e) {
      cancelSignInExpectation();
      _attemptLimiter.recordFailure();
      emit(
        state.copyWith(busy: false, error: () => _loginError(e)),
      );
      return false;
    } catch (_) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => 'Authentication failed'));
      return false;
    }
  }

  /// A Supabase session was established outside the normal login flow — e.g. the
  /// TV signed itself in via device pairing (`verifyOtp`). Adopt it and emit
  /// authenticated, exactly like a password login would.
  Future<bool> adoptCurrentSession() => _emitFromCurrentUser();

  /// Re-establish a live session for the ALREADY-signed-in user by re-entering
  /// their password. Unlike [logout] + [login], this never signs out and never
  /// clears the local library — it just mints a fresh session for the same
  /// account, then clears [AuthState.needsReconnect]. Used when the session
  /// lapsed but the cached user is intact. Returns true on success.
  Future<bool> reconnect(String password, {String? captchaToken}) async {
    final email = state.user?.email;
    if (email == null || email.isEmpty) return false;
    expectSignIn(const Duration(minutes: 2), email, state.user?.id.value);
    emit(state.copyWith(busy: true, error: () => null));
    try {
      final token = _guardPasswordAttempt(captchaToken);
      await _sb.client.auth.signInWithPassword(
        email: email,
        password: password,
        captchaToken: token,
      );
      _attemptLimiter.recordSuccess();
      final ok = await _emitFromCurrentUser();
      cancelSignInExpectation();
      if (ok) emit(state.copyWith(needsReconnect: false));
      return ok;
    } on _AuthGuardRefusal catch (e) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => e.message));
      return false;
    } on AuthException catch (e) {
      cancelSignInExpectation();
      _attemptLimiter.recordFailure();
      emit(state.copyWith(busy: false, error: () => _reconnectError(e)));
      return false;
    } catch (_) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => 'Could not reconnect'));
      return false;
    }
  }

  /// Deleted-account tombstone refusal, shared by every path
  /// that would adopt an identity (sign-in, restore, validate):
  /// drop the session locally, clear the cache, land
  /// unauthenticated — never re-seed a profile for it.
  Future<bool> _refuseTombstoned(String accountId) async {
    if (!(_isAccountTombstoned?.call(accountId) ?? false)) return false;
    try {
      await _sb.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    _clearCachedUser();
    emit(const AuthState(status: AuthStatus.unauthenticated));
    return true;
  }

  Future<bool> _emitFromCurrentUser() async {
    final authUser = _sb.client.auth.currentUser;
    if (authUser == null) {
      emit(state.copyWith(busy: false, error: () => 'Authentication failed'));
      return false;
    }
    if (await _refuseTombstoned(authUser.id)) return false;
    if (_pendingTotpFactorId() != null) {
      // Password / provider / pairing sign-in proved only the
      // first factor. Do not adopt the identity yet: the UI
      // collects the TOTP code, verifyMfaChallenge re-enters
      // here at aal2, and cancelling signs the session out.
      _emitMfaPending();
      return false;
    }
    var profile = await _loadProfile(authUser.id);
    if (profile == null) {
      // First provider sign-in (or a profile row that never got
      // created): seed it from the provider metadata so the
      // account has a display name everywhere. Best-effort — a
      // refused upsert must not fail a valid sign-in.
      final seedName = AuthUser.fromSupabase(authUser, null).name;
      try {
        await _sb.client.from('profiles').upsert({
          'id': authUser.id,
          'display_name': seedName,
        });
        profile = {'display_name': seedName};
      } catch (_) {}
    }
    final u = AuthUser.fromSupabase(authUser, profile);
    _writeCachedUser(u);
    emit(
      state.copyWith(
        status: AuthStatus.authenticated,
        user: () => u,
        avatarUrl: () => _avatarFromUser(u),
        busy: false,
        needsReconnect: false,
        mfaPendingFactorId: () => null,
      ),
    );
    return true;
  }

  Future<bool> signUp(
    String name,
    String email,
    String password, {
    String? captchaToken,
  }) async {
    expectSignIn(const Duration(minutes: 2), email);
    emit(state.copyWith(busy: true, error: () => null));
    try {
      final token = _guardPasswordAttempt(captchaToken);
      await _sb.client.auth.signUp(
        email: email,
        password: password,
        data: {'name': name},
        captchaToken: token,
      );
      _attemptLimiter.recordSuccess();
      final authUser = _sb.client.auth.currentUser;
      if (authUser == null) {
        // Account created but no session: email confirmation is on for
        // this project. That is not a failure — say what to do next.
        // No session is coming from this flow, so its adoption
        // window closes here (AY2).
        cancelSignInExpectation();
        emit(
          state.copyWith(
            busy: false,
            error: () =>
                'Check your email to confirm your account, then sign in.',
          ),
        );
        return false;
      }
      await _sb.client.from('profiles').upsert({
        'id': authUser.id,
        'display_name': name,
      });
      final u = AuthUser.fromSupabase(authUser, {'display_name': name});
      _writeCachedUser(u);
      cancelSignInExpectation();
      emit(
        state.copyWith(
          status: AuthStatus.authenticated,
          user: () => u,
          avatarUrl: () => _avatarFromUser(u),
          busy: false,
          mfaPendingFactorId: () => null,
        ),
      );
      return true;
    } on _AuthGuardRefusal catch (e) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => e.message));
      return false;
    } on AuthException catch (e) {
      cancelSignInExpectation();
      _attemptLimiter.recordFailure();
      emit(state.copyWith(busy: false, error: () => _signUpError(e)));
      return false;
    } catch (_) {
      cancelSignInExpectation();
      emit(state.copyWith(busy: false, error: () => 'Something went wrong'));
      return false;
    }
  }

  /// Send a password-recovery email via Supabase. Does NOT touch auth state —
  /// it works while signed out. Returns null on success, or an error message.
  Future<String?> sendRecovery(String email, {String? captchaToken}) async {
    try {
      final token = _guardPasswordAttempt(captchaToken);
      await _sb.client.auth.resetPasswordForEmail(
        email,
        captchaToken: token,
      );
      _attemptLimiter.recordSuccess();
      return null;
    } on _AuthGuardRefusal catch (e) {
      return e.message;
    } on AuthException catch (e) {
      _attemptLimiter.recordFailure();
      return switch (classifyAuthGuardError(
        code: e.code,
        message: e.message,
        statusCode: e.statusCode,
      )) {
        AuthGuardError.captchaFailed =>
          'Please complete the verification below',
        AuthGuardError.rateLimited =>
          'Too many reset emails. Please try again later.',
        AuthGuardError.other => e.message,
      };
    } catch (_) {
      return 'Could not send the reset email';
    }
  }

  /// Result of the most recent [logout] session wipe (A2): a
  /// failed server sign-out is named here instead of swallowed,
  /// while local clearing still proceeds fail-closed.
  LogoutWipeReport? lastLogoutReport;

  Future<void> logout() async {
    lastLogoutReport = await const LogoutWipeRunner().run([
      WipeStep(
        name: 'server_session',
        category: WipeCategory.session,
        run: () async {
          // Explicit local scope: a plain log out ends only this
          // device's session. Ending other devices is the separate,
          // confirmed revoke action below.
          await _sb.client.auth.signOut(scope: SignOutScope.local);
        },
      ),
      WipeStep(
        name: 'linked_credentials',
        category: WipeCategory.session,
        run: () async => _sessionWipe?.run(),
      ),
      WipeStep(
        name: 'cached_identity',
        category: WipeCategory.session,
        run: () async => _clearCachedUser(),
      ),
    ]);
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  /// Revokes sessions on other devices (lost TV/phone) while
  /// keeping this device signed in, via Supabase's `others`
  /// scope. Supabase offers no client API to list sessions or
  /// revoke one named device, so this ends every other session;
  /// their refresh tokens die immediately, while an access token
  /// already issued stays valid until it expires.
  ///
  /// Fail-closed and honest: without a live session nothing is
  /// sent, and a failed request returns false with local state
  /// untouched instead of claiming the devices were signed out.
  Future<bool> revokeOtherSessions() =>
      _revokeSessions(SessionRevokeScope.others);

  /// Revokes every session including this device's (`global`
  /// scope) and signs out locally. Same fail-closed contract as
  /// [revokeOtherSessions]: on failure the user stays signed in
  /// here and the caller must not claim success.
  Future<bool> revokeAllSessions() =>
      _revokeSessions(SessionRevokeScope.global);

  Future<bool> _revokeSessions(SessionRevokeScope scope) async {
    // A TOTP-pending aal1 session must not revoke anything:
    // revocation is an account action that needs the full
    // (aal2) session, exactly like sync and pairing (AY15).
    if (!state.hasUsableSession || !hasLiveSession || state.busy) {
      return false;
    }
    emit(state.copyWith(busy: true, error: () => null));
    try {
      await _sb.client.auth.signOut(
        scope: switch (scope) {
          SessionRevokeScope.others => SignOutScope.others,
          SessionRevokeScope.global => SignOutScope.global,
        },
      );
    } catch (_) {
      emit(state.copyWith(busy: false));
      return false;
    }
    if (scope == SessionRevokeScope.global) {
      _clearCachedUser();
      emit(const AuthState(status: AuthStatus.unauthenticated));
    } else {
      emit(state.copyWith(busy: false));
    }
    return true;
  }


  // ── TOTP multi-factor authentication ────────────────────────────────
  // Enrollment, challenge and unenroll go through Supabase
  // Auth MFA (`auth.mfa`); the server promotes the session to
  // aal2 only after it accepts a code. Codes and the
  // enrollment secret are never logged or persisted. When
  // TOTP is switched off for the project the server refuses
  // with a `*_not_enabled` code and every entry point reports
  // that honestly (owner dashboard gate) instead of crashing.

  /// The verified TOTP factor this session still has to prove,
  /// or null when no challenge is owed (no session, no verified
  /// factor, or already aal2). Reads the session JWT level and
  /// the factor list the server last sent with the user.
  String? _pendingTotpFactorId() {
    try {
      final auth = _sb.client.auth;
      final level = auth.mfa.getAuthenticatorAssuranceLevel();
      if (!mfaChallengeRequired(
        currentLevel: level.currentLevel,
        nextLevel: level.nextLevel,
      )) {
        return null;
      }
      for (final factor in auth.currentUser?.factors ?? const []) {
        if (factor.factorType == FactorType.totp &&
            factor.status == FactorStatus.verified) {
          return factor.id;
        }
      }
      // A verified factor exists (nextLevel aal2) but it is not
      // a TOTP factor this app can challenge. Fail closed with
      // a sentinel no real factor id can equal, so sign-in is
      // refused instead of waved through at aal1; the UI tells
      // the user this sign-in method is not supported here and
      // cancelling signs out.
      return '';
    } catch (_) {
      // Unreadable session state must not wave a sign-in
      // through, but it also must not lock out accounts with
      // no MFA over a parse hiccup: only fail closed when the
      // user record itself lists a verified factor.
      try {
        final hasVerified =
            _sb.client.auth.currentUser?.factors?.any(
              (f) => f.status == FactorStatus.verified,
            ) ??
            false;
        return hasVerified ? '' : null;
      } catch (_) {
        return null;
      }
    }
  }

  /// Emits the pending-challenge state for the current
  /// session. Same identity already visible (reconnect /
  /// restore): keep it, flag reconnect. Fresh sign-in: adopt
  /// no identity yet (status unknown — neither signed in nor
  /// the unauthenticated wipe path) until the code succeeds.
  void _emitMfaPending() {
    final factorId = _pendingTotpFactorId();
    if (factorId == null) return;
    final uid = _sb.client.auth.currentUser?.id;
    if (state.isLoggedIn && uid != null && state.user?.id.value == uid) {
      emit(
        state.copyWith(
          busy: false,
          needsReconnect: true,
          mfaPendingFactorId: () => factorId,
        ),
      );
    } else {
      emit(
        AuthState(
          status: AuthStatus.unknown,
          mfaPendingFactorId: factorId,
        ),
      );
    }
  }

  /// [hasLiveSession] that cannot throw when Supabase failed
  /// to initialize at boot (the account tile reads MFA status
  /// on build; an uninitialized client must read as no live
  /// session, never crash the screen).
  bool get _hasLiveSessionSafe {
    try {
      return hasLiveSession;
    } catch (_) {
      return false;
    }
  }

  MfaGateBlock? _mfaGateBlock() {
    final loader = _mfaGateContext;
    if (loader == null) return MfaGateBlock.identityNotLoaded;
    try {
      return evaluateMfaGate(loader());
    } catch (_) {
      return MfaGateBlock.identityNotLoaded;
    }
  }

  /// Gate shared by enroll/unenroll: incognito and unloaded
  /// identity never reach the network (no age gate), and neither
  /// does a signed-out or session-less account. A session
  /// that itself owes a challenge cannot manage factors.
  MfaActionResult? _mfaManageRefusal() {
    final block = _mfaGateBlock();
    if (block != null) {
      return MfaActionResult.failed(MfaFailure.gateBlocked, gateBlock: block);
    }
    if (!state.isLoggedIn ||
        !_hasLiveSessionSafe ||
        state.mfaChallengeRequired) {
      return const MfaActionResult.failed(MfaFailure.notSignedIn);
    }
    return null;
  }

  MfaFailure _mfaFailureFor(AuthException e) =>
      switch (classifyMfaServerError(
        code: e.code,
        message: e.message,
        statusCode: e.statusCode,
      )) {
        MfaServerError.invalidCode => MfaFailure.invalidCode,
        MfaServerError.rateLimited => MfaFailure.rateLimited,
        MfaServerError.notEnabled => MfaFailure.notEnabledOnServer,
        MfaServerError.aal2Required => MfaFailure.unavailable,
        MfaServerError.other => MfaFailure.unavailable,
      };

  /// Current TOTP status from the server (refreshes the
  /// session so the factor list is fresh). Read-only: the
  /// Kids/incognito gate applies to changing factors, but the
  /// account screen hides the entry there anyway; a status
  /// read still needs a live signed-in session.
  Future<MfaStatusResult> mfaStatus() async {
    if (!state.isLoggedIn || !_hasLiveSessionSafe) {
      return const MfaStatusResult.failed(MfaFailure.notSignedIn);
    }
    try {
      final factors = await _sb.client.auth.mfa.listFactors();
      for (final factor in factors.totp) {
        return MfaStatusResult.loaded(
          MfaStatus(
            enabled: true,
            factorId: factor.id,
            friendlyName: factor.friendlyName,
          ),
        );
      }
      return const MfaStatusResult.loaded(MfaStatus.disabled);
    } on AuthException catch (e) {
      return MfaStatusResult.failed(_mfaFailureFor(e));
    } catch (_) {
      return const MfaStatusResult.failed(MfaFailure.unavailable);
    }
  }

  /// Starts TOTP enrollment. Returns the one-time secret/URI
  /// for the QR screen; the factor is unverified and inactive
  /// until [verifyTotpEnroll] succeeds. Leftover unverified
  /// TOTP factors from abandoned enrollments are removed
  /// first so they cannot pile up or shadow the new one.
  Future<MfaEnrollResult> startTotpEnroll() async {
    final refusal = _mfaManageRefusal();
    if (refusal != null) {
      return MfaEnrollResult.failed(
        refusal.failure!,
        gateBlock: refusal.gateBlock,
      );
    }
    try {
      final factors = await _sb.client.auth.mfa.listFactors();
      if (factors.totp.isNotEmpty) {
        return const MfaEnrollResult.failed(MfaFailure.alreadyEnabled);
      }
      for (final factor in factors.all) {
        if (factor.factorType == FactorType.totp &&
            factor.status == FactorStatus.unverified) {
          await _sb.client.auth.mfa.unenroll(factor.id);
        }
      }
      final enrolled = await _sb.client.auth.mfa.enroll(
        factorType: FactorType.totp,
        issuer: 'Hutatsu',
        friendlyName: 'Hutatsu',
      );
      final totp = enrolled.totp;
      if (totp == null ||
          totp.secret.isEmpty ||
          !totp.uri.startsWith('otpauth://')) {
        // Malformed enrollment: remove the half-created factor
        // rather than showing a QR that cannot work.
        try {
          await _sb.client.auth.mfa.unenroll(enrolled.id);
        } catch (_) {}
        return const MfaEnrollResult.failed(MfaFailure.unavailable);
      }
      return MfaEnrollResult.started(
        TotpEnrollmentInfo(
          factorId: enrolled.id,
          secret: totp.secret,
          uri: totp.uri,
        ),
      );
    } on AuthException catch (e) {
      return MfaEnrollResult.failed(_mfaFailureFor(e));
    } catch (_) {
      return const MfaEnrollResult.failed(MfaFailure.unavailable);
    }
  }

  /// Verifies the first code for a fresh enrollment. Only a
  /// server-accepted code activates the factor (and promotes
  /// this session to aal2; Supabase signs other sessions out
  /// at that point, which the UI copy states).
  Future<MfaActionResult> verifyTotpEnroll(
    String factorId,
    String code,
  ) async {
    final refusal = _mfaManageRefusal();
    if (refusal != null) return refusal;
    return _challengeAndVerify(factorId, code);
  }

  /// Cancels an unfinished enrollment by unenrolling the
  /// unverified factor. A verified factor is never removed
  /// here — that is [disableTotp], with password + code.
  Future<MfaActionResult> cancelTotpEnroll(String factorId) async {
    final refusal = _mfaManageRefusal();
    if (refusal != null) return refusal;
    try {
      final factors = await _sb.client.auth.mfa.listFactors();
      for (final factor in factors.all) {
        if (factor.id == factorId &&
            factor.status == FactorStatus.verified) {
          return const MfaActionResult.failed(MfaFailure.alreadyEnabled);
        }
      }
      await _sb.client.auth.mfa.unenroll(factorId);
      return const MfaActionResult.ok();
    } on AuthException catch (e) {
      return MfaActionResult.failed(_mfaFailureFor(e));
    } catch (_) {
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
  }

  /// Disables TOTP: password re-authentication, then a valid
  /// code, then unenroll. The re-auth drops the session to
  /// aal1, so the code step is what re-proves the factor
  /// before the server allows removing it; if the code fails
  /// the session stays in the pending-challenge state and the
  /// user must complete or cancel that challenge — it is
  /// never silently left signed in at aal1. Provider-only
  /// accounts have no password to re-authenticate with and
  /// get an honest wrong-password refusal.
  Future<MfaActionResult> disableTotp({
    required String password,
    required String code,
    String? captchaToken,
  }) async {
    final refusal = _mfaManageRefusal();
    if (refusal != null) return refusal;
    if (!isWellFormedTotpCode(code)) {
      return const MfaActionResult.failed(MfaFailure.malformedCode);
    }
    if (_mfaAttemptLimiter.isCoolingDown) {
      return const MfaActionResult.failed(MfaFailure.cooldown);
    }
    final email = state.user?.email;
    if (email == null || email.isEmpty || password.isEmpty) {
      return const MfaActionResult.failed(MfaFailure.wrongPassword);
    }
    final String factorId;
    try {
      final factors = await _sb.client.auth.mfa.listFactors();
      if (factors.totp.isEmpty) {
        return const MfaActionResult.failed(
          MfaFailure.notEnabledOnAccount,
        );
      }
      factorId = factors.totp.first.id;
    } on AuthException catch (e) {
      return MfaActionResult.failed(_mfaFailureFor(e));
    } catch (_) {
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
    if (_attemptLimiter.isCoolingDown) {
      return const MfaActionResult.failed(MfaFailure.cooldown);
    }
    expectSignIn(const Duration(minutes: 2), email, state.user?.id.value);
    try {
      final token = _guardPasswordAttempt(captchaToken);
      await _sb.client.auth.signInWithPassword(
        email: email,
        password: password,
        captchaToken: token,
      );
      _attemptLimiter.recordSuccess();
      // Own aal1 session landed; the challenge verify needs
      // no adoption window (AY2).
      cancelSignInExpectation();
    } on _AuthGuardRefusal catch (_) {
      cancelSignInExpectation();
      // Cooldown was checked above, so this refusal is the
      // captcha gate (missing/malformed token or config).
      return const MfaActionResult.failed(MfaFailure.captchaRequired);
    } on AuthException catch (_) {
      cancelSignInExpectation();
      _attemptLimiter.recordFailure();
      return const MfaActionResult.failed(MfaFailure.wrongPassword);
    } catch (_) {
      cancelSignInExpectation();
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
    // Session is aal1 now and owes the challenge; publish
    // that before verifying so a failure (or the app being
    // killed here) cannot leave a silent aal1 session.
    _emitMfaPending();
    final verified = await _challengeAndVerify(factorId, code);
    if (!verified.ok) return verified;
    try {
      await _sb.client.auth.mfa.unenroll(factorId);
    } on AuthException catch (e) {
      // Code proved, factor still there: session is aal2 and
      // signed in; report the failure honestly.
      await _emitFromCurrentUser();
      return MfaActionResult.failed(_mfaFailureFor(e));
    } catch (_) {
      await _emitFromCurrentUser();
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
    await _emitFromCurrentUser();
    return const MfaActionResult.ok();
  }

  /// Completes the pending sign-in challenge with a code.
  /// Success adopts the identity at aal2; failure keeps the
  /// challenge pending (and counts toward the cooldown).
  Future<MfaActionResult> verifyMfaChallenge(String code) async {
    final factorId = state.mfaPendingFactorId;
    if (factorId == null) {
      return const MfaActionResult.failed(MfaFailure.notSignedIn);
    }
    if (factorId.isEmpty) {
      // Verified factor this app cannot challenge (not TOTP).
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
    final result = await _challengeAndVerify(factorId, code);
    if (!result.ok) return result;
    final adopted = await _emitFromCurrentUser();
    return adopted
        ? const MfaActionResult.ok()
        : const MfaActionResult.failed(MfaFailure.unavailable);
  }

  /// Cancels the pending challenge: the aal1 session is
  /// signed out locally, fail-closed. A fresh sign-in adopts
  /// nothing and lands unauthenticated; a reconnect of the
  /// cached identity keeps the cached user (and library) with
  /// the reconnect flag, exactly like a purged session.
  Future<void> cancelMfaChallenge() async {
    if (!state.mfaChallengeRequired) return;
    final wasLoggedIn = state.isLoggedIn;
    try {
      await _sb.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    if (wasLoggedIn) {
      emit(
        state.copyWith(
          busy: false,
          needsReconnect: true,
          mfaPendingFactorId: () => null,
        ),
      );
    } else {
      _clearCachedUser();
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  /// Shared code check with shape validation and the local
  /// attempt cooldown. The code goes to Supabase and nowhere
  /// else: not logged, not stored, not put in state.
  Future<MfaActionResult> _challengeAndVerify(
    String factorId,
    String code,
  ) async {
    if (!isWellFormedTotpCode(code)) {
      return const MfaActionResult.failed(MfaFailure.malformedCode);
    }
    if (_mfaAttemptLimiter.isCoolingDown) {
      return const MfaActionResult.failed(MfaFailure.cooldown);
    }
    try {
      await _sb.client.auth.mfa.challengeAndVerify(
        factorId: factorId,
        code: normalizeTotpCode(code),
      );
      _mfaAttemptLimiter.recordSuccess();
      return const MfaActionResult.ok();
    } on AuthException catch (e) {
      _mfaAttemptLimiter.recordFailure();
      return MfaActionResult.failed(_mfaFailureFor(e));
    } catch (_) {
      _mfaAttemptLimiter.recordFailure();
      return const MfaActionResult.failed(MfaFailure.unavailable);
    }
  }

  /// Local state after the account itself was deleted server-side
  /// (B16): the session is dead, so sign-out is best-effort, the
  /// cached user must go (a cached restore would resurrect a
  /// deleted account in the UI), and identity listeners see the
  /// unauthenticated transition exactly like a logout.
  Future<void> markAccountDeleted() async {
    try {
      await _sb.client.auth.signOut();
    } catch (_) {
      /* session already gone with the account */
    }
    // Wipe linked-account credentials even when signOut failed (offline):
    // the local identity boundary must not depend on the network.
    // SessionWipe.run never throws and wipes only credentials, never
    // the local library.
    await _sessionWipe?.run();
    _clearCachedUser();
    if (!isClosed) {
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  Future<bool> updateName(String name) async {
    try {
      final uid = _sb.currentUserId();
      if (uid == null) return false;
      await _sb.client.from('profiles').upsert({
        'id': uid,
        'display_name': name,
      });
      await _sb.client.auth.updateUser(UserAttributes(data: {'name': name}));
      final current = state.user;
      if (current == null) return false;
      final u = AuthUser(
        id: current.id,
        name: name,
        email: current.email,
        avatarPath: current.avatarPath,
      );
      _writeCachedUser(u);
      emit(state.copyWith(user: () => u));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Upload a new profile picture from [path], store its object path in the
  /// profile row.
  Future<bool> updateAvatar(String path) async {
    emit(state.copyWith(busy: true, error: () => null));
    try {
      final uid = _sb.currentUserId();
      if (uid == null) {
        emit(state.copyWith(busy: false, error: () => "Couldn't update photo"));
        return false;
      }
      // Remember the current avatar so we can delete it once the new one is
      // safely uploaded — otherwise every change orphans a file in the bucket
      // forever, which is what actually fills the storage quota.
      final oldPath = state.user?.avatarPath;
      final ext = path.contains('.') ? path.split('.').last : 'jpg';
      // ponytail: timestamp+hashCode is unique enough for one account's
      // avatar folder; a real uuid dep would be overkill for this.
      final name = '${DateTime.now().microsecondsSinceEpoch}${path.hashCode}';
      final objectPath = '$uid/$name.$ext';
      await _sb.client.storage.from('avatars').upload(objectPath, File(path));
      await _sb.client.from('profiles').upsert({
        'id': uid,
        'avatar_path': objectPath,
      });

      final current = state.user;
      final u = current == null
          ? null
          : AuthUser(
              id: current.id,
              name: current.name,
              email: current.email,
              avatarPath: objectPath,
            );
      if (u != null) _writeCachedUser(u);
      emit(
        state.copyWith(
          user: () => u,
          avatarUrl: () => _sb.avatarUrl(objectPath),
          busy: false,
        ),
      );
      // Best-effort cleanup of the previous picture (never blocks success).
      if (oldPath != null && oldPath.isNotEmpty && oldPath != objectPath) {
        try {
          await _sb.client.storage.from('avatars').remove([oldPath]);
        } catch (_) {
          /* already gone / offline — harmless */
        }
      }
      return true;
    } catch (_) {
      emit(state.copyWith(busy: false, error: () => "Couldn't update photo"));
      return false;
    }
  }

  // ── Auth error mapping (R61) ────────────────────────────────────────────
  // Distinguish the cases a user can act on; never echo the email, password
  // or token back. Codes come from GoTrue's error_code, with message
  // fallbacks for the legacy error format.
  static bool _isEmailNotConfirmed(AuthException e) =>
      e.code == 'email_not_confirmed' ||
      e.message.contains('Email not confirmed');

  static bool _isInvalidCredentials(AuthException e) =>
      e.code == 'invalid_credentials' ||
      e.message.contains('Invalid login credentials');

  static bool _isRateLimited(AuthException e) =>
      e.code == 'over_request_rate_limit' ||
      e.code == 'over_email_send_rate_limit' ||
      e.message.toLowerCase().contains('rate limit');

  static bool _isCaptchaFailed(AuthException e) =>
      classifyAuthGuardError(
        code: e.code,
        message: e.message,
        statusCode: e.statusCode,
      ) ==
      AuthGuardError.captchaFailed;

  static String _loginError(AuthException e) {
    if (_isCaptchaFailed(e)) {
      return 'Please complete the verification below';
    }
    if (_isEmailNotConfirmed(e)) {
      return 'Please confirm your email first, then sign in.';
    }
    if (_isRateLimited(e)) {
      return 'Too many attempts. Please try again later.';
    }
    return 'Invalid email or password';
  }

  static String _reconnectError(AuthException e) {
    if (_isCaptchaFailed(e)) {
      return 'Please complete the verification below';
    }
    if (_isEmailNotConfirmed(e)) {
      return 'Please confirm your email first, then sign in.';
    }
    if (_isInvalidCredentials(e)) {
      // Accounts from the previous backend were not migrated (R61): the
      // honest next step may be creating the account again. Wording stays
      // true for a plain wrong password too.
      return 'Could not sign in. If this is your first time on the new '
          'server, create your account again.';
    }
    if (_isRateLimited(e)) {
      return 'Too many attempts. Please try again later.';
    }
    return e.message;
  }

  static String _signUpError(AuthException e) {
    if (_isCaptchaFailed(e)) {
      return 'Please complete the verification below';
    }
    if (e.code == 'user_already_exists' ||
        e.message.contains('already registered')) {
      return 'An account with this email may already exist. '
          'Try signing in.';
    }
    if (e.code == 'weak_password') {
      return 'Choose a stronger password.';
    }
    if (_isRateLimited(e)) {
      return 'Too many attempts. Please try again later.';
    }
    return e.message;
  }
}

/// A password attempt refused locally by the S2 guards (client
/// cooldown or captcha gate) before any network call.
class _AuthGuardRefusal implements Exception {
  const _AuthGuardRefusal(this.message);
  final String message;
}

// Siklus152: box auth_cache yang terbuka tipe
// asing/tertutup fail-closed (sesi unsolicited tetap
// dipurge, pending provider tidak diharapkan), bukan
// throw HiveError mentah dari Hive.box polos yang
// mengabort keputusan purge/adopt. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
class _AuthCacheBox {
  const _AuthCacheBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(AuthCubit.cacheBoxName)) return null;
    try {
      return Hive.box<dynamic>(AuthCubit.cacheBoxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(AuthCubit.cacheBoxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(AuthCubit.cacheBoxName);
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
