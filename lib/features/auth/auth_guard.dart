/// Auth abuse guards (S2): Cloudflare Turnstile captcha wiring,
/// a client-side attempt limiter, and honest error classification
/// for Supabase Auth rate limits.
///
/// Nothing here is active until the owner configures it. The
/// Turnstile site key is public and is supplied at build time
/// (`--dart-define=TURNSTILE_SITE_KEY=...` together with
/// `--dart-define=TURNSTILE_HOSTNAME=...`, the hostname allowlisted
/// on the Turnstile widget); the matching secret key goes only
/// into the Supabase dashboard (Authentication > Bot and Abuse
/// Protection > Enable CAPTCHA protection, provider Cloudflare
/// Turnstile) and never into the app, the repo, or chat. Until
/// both defines are present and valid, email/password auth behaves
/// exactly as before and no captcha widget renders. A partial or
/// invalid configuration refuses password auth instead of silently
/// bypassing the guard (fail-closed): a typo'd define must never
/// look like protection while sending no token.
///
/// Verified against the official Supabase Auth captcha and rate
/// limit documentation and the pinned SDK (`supabase_flutter`
/// 2.16.0 / `gotrue` 2.26.0, whose `signInWithPassword`, `signUp`
/// and `resetPasswordForEmail` all accept `captchaToken`):
/// - With captcha protection enabled server-side, Supabase
///   verifies the token with Turnstile before handling sign-up,
///   password sign-in, and password recovery; a missing or
///   rejected token fails with code `captcha_failed`.
/// - A Turnstile token is single-use and valid for 300 seconds,
///   so every attempt needs a fresh token and the widget must be
///   reset after each attempt. This file never caches a token.
/// - Supabase Auth rate limits (Authentication > Rate Limits) are
///   enforced server-side per IP and return HTTP 429; the client
///   limiter below is only a UX backoff on top, never a security
///   boundary, and it keeps no persisted state.
library;

/// Build-time Turnstile configuration. Both values are public:
/// the site key identifies the widget and the hostname is the
/// domain allowlisted on it (Turnstile requires an allowed
/// hostname; the widget page is served under it in the WebView).
class TurnstileConfig {
  const TurnstileConfig({required this.siteKey, required this.hostname});

  /// The configuration compiled into this build. Empty defines
  /// (the default) mean captcha is not configured at all.
  static const TurnstileConfig fromEnvironment = TurnstileConfig(
    siteKey: String.fromEnvironment('TURNSTILE_SITE_KEY'),
    hostname: String.fromEnvironment('TURNSTILE_HOSTNAME'),
  );

  final String siteKey;
  final String hostname;

  static final RegExp _siteKeyPattern = RegExp(r'^[A-Za-z0-9_-]{8,128}$');
  static final RegExp _hostnamePattern = RegExp(
    r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
  );

  bool get _siteKeyValid => _siteKeyPattern.hasMatch(siteKey);
  bool get _hostnameValid =>
      hostname.length <= 253 && _hostnamePattern.hasMatch(hostname);

  /// Neither define supplied: captcha stays off, auth unchanged.
  bool get isUnconfigured => siteKey.isEmpty && hostname.isEmpty;

  /// Both defines present and well-formed: the widget may render
  /// and every password-auth attempt must carry a fresh token.
  bool get isConfigured =>
      siteKey.isNotEmpty && hostname.isNotEmpty && _siteKeyValid && _hostnameValid;

  /// Something was supplied but it is incomplete or malformed.
  /// Password auth refuses in this state rather than guessing
  /// whether the server expects a token.
  bool get isMisconfigured => !isUnconfigured && !isConfigured;
}

/// Outcome of the captcha gate for one auth attempt.
sealed class CaptchaGateResult {
  const CaptchaGateResult();
}

/// Captcha is not configured; proceed without a token, exactly
/// as before S2.
class CaptchaNotRequired extends CaptchaGateResult {
  const CaptchaNotRequired();
}

/// Captcha is configured and a well-formed fresh token is ready
/// to send with this attempt only.
class CaptchaTokenReady extends CaptchaGateResult {
  const CaptchaTokenReady(this.token);
  final String token;
}

/// The attempt must not reach the network: misconfiguration, or
/// captcha configured but no usable token (widget not completed,
/// expired, or malformed).
class CaptchaRefused extends CaptchaGateResult {
  const CaptchaRefused(this.reason);
  final CaptchaRefusal reason;
}

enum CaptchaRefusal { misconfigured, tokenMissing, tokenMalformed }

/// Decides whether one password-auth attempt may proceed.
///
/// [token] is the token the widget produced for THIS attempt; the
/// caller must reset the widget afterwards whatever happens,
/// because Turnstile tokens are single-use. A token supplied
/// while captcha is unconfigured is dropped, never sent: the
/// unconfigured path sends the same null token the SDK sent
/// before S2.
CaptchaGateResult evaluateCaptchaGate(TurnstileConfig config, String? token) {
  if (config.isUnconfigured) return const CaptchaNotRequired();
  if (config.isMisconfigured) {
    return const CaptchaRefused(CaptchaRefusal.misconfigured);
  }
  if (token == null || token.isEmpty) {
    return const CaptchaRefused(CaptchaRefusal.tokenMissing);
  }
  if (!isWellFormedCaptchaToken(token)) {
    return const CaptchaRefused(CaptchaRefusal.tokenMalformed);
  }
  return CaptchaTokenReady(token);
}

/// Shape check only; Supabase + Turnstile remain the authority.
/// Bounds keep a hostile or broken widget page from handing the
/// auth request an unbounded or whitespace-laden value.
bool isWellFormedCaptchaToken(String token) =>
    token.length >= 10 &&
    token.length <= 4096 &&
    !token.contains(RegExp(r'\s'));

/// Navigation allowlist for the Turnstile WebView (the one place
/// JavaScript runs unrestricted, with a bridge channel attached).
/// Only the initial blank page and Cloudflare's challenge origin
/// over HTTPS may load; `data:`, plain HTTP, other hosts, userinfo
/// tricks and non-default ports are refused, so no other page can
/// ever reach the `HutatsuTurnstile` bridge.
bool turnstileNavigationAllowed(String url) {
  if (url == 'about:blank') return true;
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  return uri.scheme == 'https' &&
      uri.host == 'challenges.cloudflare.com' &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443);
}

/// In-memory backoff after repeated failed password attempts.
///
/// UX only: Supabase Auth enforces the real per-IP rate limits
/// server-side. State lives in memory for this process only —
/// nothing is persisted, so Kids profiles and incognito sessions
/// neither leak attempt history nor inherit a cooldown, and a
/// restart clears it. A success resets the counter.
class AuthAttemptLimiter {
  AuthAttemptLimiter({
    this.failureThreshold = 5,
    this.baseCooldown = const Duration(seconds: 30),
    this.maxCooldown = const Duration(minutes: 5),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int failureThreshold;
  final Duration baseCooldown;
  final Duration maxCooldown;
  final DateTime Function() _clock;

  int _consecutiveFailures = 0;
  DateTime? _cooldownUntil;

  /// Remaining cooldown, or [Duration.zero] when an attempt may
  /// proceed now.
  Duration get cooldownRemaining {
    final until = _cooldownUntil;
    if (until == null) return Duration.zero;
    final remaining = until.difference(_clock());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool get isCoolingDown => cooldownRemaining > Duration.zero;

  void recordFailure() {
    _consecutiveFailures++;
    if (_consecutiveFailures < failureThreshold) return;
    final doublings = _consecutiveFailures - failureThreshold;
    var cooldown = baseCooldown * (1 << doublings.clamp(0, 10));
    if (cooldown > maxCooldown) cooldown = maxCooldown;
    _cooldownUntil = _clock().add(cooldown);
  }

  void recordSuccess() {
    _consecutiveFailures = 0;
    _cooldownUntil = null;
  }
}

/// Guard-relevant classification of a Supabase Auth failure, so
/// the UI can say "complete the verification" or "too many
/// attempts" instead of echoing raw server text.
enum AuthGuardError { captchaFailed, rateLimited, other }

AuthGuardError classifyAuthGuardError({
  String? code,
  String? message,
  String? statusCode,
}) {
  final normalizedCode = code?.toLowerCase() ?? '';
  final normalizedMessage = message?.toLowerCase() ?? '';
  if (normalizedCode == 'captcha_failed' ||
      normalizedMessage.contains('captcha')) {
    return AuthGuardError.captchaFailed;
  }
  if (statusCode == '429' ||
      normalizedCode == 'over_request_rate_limit' ||
      normalizedCode == 'over_email_send_rate_limit' ||
      normalizedMessage.contains('rate limit') ||
      normalizedMessage.contains('too many')) {
    return AuthGuardError.rateLimited;
  }
  return AuthGuardError.other;
}

/// Which sessions a revoke action ends.
///
/// Supabase Auth exposes exactly these scopes to a signed-in
/// client (`signOut(scope: ...)`); there is no client API to list
/// a user's sessions or revoke one named device, so the app
/// offers these two honest actions instead of a fake device list.
/// Revoking ends the other sessions' refresh tokens; an access
/// token already issued stays valid until it expires (Supabase
/// cannot revoke a JWT before its `exp`), which the UI copy and
/// SUPABASE-S2.md state plainly.
enum SessionRevokeScope {
  /// Every session except this device's — the lost-TV case.
  others,

  /// Every session including this device's.
  global,
}
