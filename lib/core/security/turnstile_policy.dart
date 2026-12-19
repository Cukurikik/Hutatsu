import 'dart:convert';

import 'package:crypto/crypto.dart';

/// CF3 — Cloudflare Turnstile activation: PURE policy foundation.
///
/// Nothing here renders a widget, calls siteverify, holds a secret,
/// or changes sign-in. The gate is CLOSED and no configuration is
/// registered by default: until the owner creates the widget and
/// provisions the site key plus the server-side secret (owner gate)
/// and an activation round wires the widget and the Supabase auth
/// hook, every plan is "not required", so shipping this file
/// changes no behaviour and can never lock anyone out of login.
///
/// Rules baked in:
/// * Half-on is impossible. A closed gate (or no configuration at
///   all) means the challenge is simply not required, exactly as
///   today. But an OPEN gate with an invalid configuration is a
///   refusal, never a silent bypass: activation must be complete
///   and admissible before it may protect anything.
/// * The secret never reaches the client, by construction. The
///   configuration carries only the site key (public) and the NAME
///   of the server secret; there is no field a secret value could
///   be put in.
/// * Cloudflare test site keys (always-pass, always-fail, forced
///   interactive) are refused in production configuration. They
///   are admissible only in an explicitly flagged dev config,
///   which also is the only place localhost may be allowlisted.
/// * Hostnames are exact: no wildcards, no IP literals, no
///   uppercase, no trailing dot. A siteverify answer for any other
///   hostname, or for a different action than the one challenged,
///   is refused even when it says success.
/// * Tokens are single-use and short-lived (Cloudflare tokens live
///   five minutes). Replay is detected from the SHA-256 of the
///   token; the token itself is never stored or returned in a
///   decision. The challenge binding (cData) is a hash of the
///   action plus a session nonce — never an email, user id, or
///   any other identity.
/// * Verification failure fails closed for the protected action,
///   with no bypass flag anywhere in this policy. The only way
///   forward is a fresh token, bounded by an attempt limiter with
///   cooldown, so a broken widget cannot become an open door or
///   an infinite retry loop.

/// The only actions a challenge may protect. Closed on purpose:
/// adding an action is a deliberate policy change, not a string
/// a caller can invent.
enum TurnstileAction {
  signIn('sign-in'),
  signUp('sign-up'),
  passwordReset('password-reset'),
  emailResend('email-resend');

  const TurnstileAction(this.wireName);

  final String wireName;

  static TurnstileAction? fromWireName(String name) {
    for (final action in values) {
      if (action.wireName == name) return action;
    }
    return null;
  }
}

enum TurnstileRefusal {
  gateClosed,
  notConfigured,
  invalidSiteKey,
  testKeyInProduction,
  invalidHostname,
  invalidSecretName,
  invalidNonce,
  tokenMalformed,
  tokenExpired,
  tokenReplayed,
  hostnameMismatch,
  actionMismatch,
  verificationFailed,
  serverMisconfigured,
  attemptsExhausted,
}

/// Owner gate. Closed by default; only an activation round that
/// has provisioned the widget and secret may open it.
class TurnstileGate {
  const TurnstileGate({this.open = false});

  final bool open;
}

/// Public configuration. [secretName] is the name of the secret
/// as the server knows it (for example an environment variable
/// name); the secret value itself has nowhere to live here.
class TurnstileConfig {
  const TurnstileConfig({
    required this.siteKey,
    required this.hostnames,
    required this.secretName,
    this.devMode = false,
  });

  final String siteKey;
  final Set<String> hostnames;
  final String secretName;
  final bool devMode;
}

/// What the caller should do for one protected action.
class TurnstilePlan {
  const TurnstilePlan.notRequired()
    : required = false,
      siteKey = null,
      action = null,
      cData = null,
      refusal = null;

  const TurnstilePlan.required({
    required String this.siteKey,
    required TurnstileAction this.action,
    required String this.cData,
  }) : required = true,
       refusal = null;

  const TurnstilePlan.refused(TurnstileRefusal this.refusal)
    : required = false,
      siteKey = null,
      action = null,
      cData = null;

  final bool required;
  final String? siteKey;
  final TurnstileAction? action;

  /// Opaque challenge binding: a hash, never identity data.
  final String? cData;
  final TurnstileRefusal? refusal;

  bool get refused => refusal != null;
}

/// The fields of a siteverify answer this policy is willing to
/// look at. Anything else the endpoint returns is ignored.
class TurnstileSiteverify {
  const TurnstileSiteverify({
    required this.success,
    this.hostname,
    this.action,
    this.challengeTs,
    this.errorCodes = const [],
  });

  final bool success;
  final String? hostname;
  final String? action;
  final DateTime? challengeTs;
  final List<String> errorCodes;
}

/// Outcome of checking one token. Carries the token HASH so the
/// caller can record it against replay; never the token.
class TurnstileDecision {
  const TurnstileDecision.accepted(this.tokenHash) : refusal = null;

  const TurnstileDecision.refused(this.refusal) : tokenHash = null;

  final String? tokenHash;
  final TurnstileRefusal? refusal;

  bool get accepted => refusal == null;
}

/// Bounded retries after failed verification. A fresh token is
/// required per attempt (tokens are single-use); after
/// [maxAttempts] failures the caller must wait out the cooldown
/// instead of looping the widget.
class TurnstileAttemptLimiter {
  TurnstileAttemptLimiter({this.maxAttempts = 3});

  final int maxAttempts;
  int _failures = 0;
  DateTime? _cooldownUntil;

  static const cooldown = Duration(minutes: 5);

  bool canAttempt(DateTime now) {
    final until = _cooldownUntil;
    if (until != null) {
      if (now.isBefore(until)) return false;
      // Cooldown served: the budget is restored, otherwise a
      // locked-out user could never succeed again.
      _failures = 0;
      _cooldownUntil = null;
    }
    return _failures < maxAttempts;
  }

  /// Records one failed verification. Returns the refusal to
  /// surface when the budget is now exhausted, else null.
  TurnstileRefusal? recordFailure(DateTime now) {
    _failures++;
    if (_failures >= maxAttempts) {
      _cooldownUntil = now.add(cooldown);
      return TurnstileRefusal.attemptsExhausted;
    }
    return null;
  }

  void recordSuccess() {
    _failures = 0;
    _cooldownUntil = null;
  }

  DateTime? get cooldownUntil => _cooldownUntil;
}

class TurnstilePolicy {
  const TurnstilePolicy({this.gate = const TurnstileGate(), this.config});

  final TurnstileGate gate;
  final TurnstileConfig? config;

  /// Cloudflare tokens are valid for five minutes.
  static const tokenLifetime = Duration(minutes: 5);

  /// How far a challenge timestamp may sit in the future before
  /// it stops being clock skew and starts being a forgery.
  static const maxClockSkew = Duration(seconds: 60);

  static final _siteKeyPattern = RegExp(r'^0x4[A-Za-z0-9_-]{20,60}$');
  static final _testKeyPattern = RegExp(r'^[123]x0{10,}[A-Za-z0-9_-]*$');
  static final _secretNamePattern = RegExp(r'^[A-Z][A-Z0-9_]{2,63}$');
  static final _noncePattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');
  static final _tokenPattern = RegExp(r'^[A-Za-z0-9._-]{20,2048}$');
  static final _hostnamePattern = RegExp(
    r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?'
    r'(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
  );
  static final _ipv4Pattern = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
  static final _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  /// Why this configuration may not be activated, or null when it
  /// is admissible. Checked before the gate may open; a config
  /// that fails here must never half-activate.
  TurnstileRefusal? configRefusal() {
    final cfg = config;
    if (cfg == null) return TurnstileRefusal.notConfigured;
    if (_testKeyPattern.hasMatch(cfg.siteKey)) {
      if (!cfg.devMode) return TurnstileRefusal.testKeyInProduction;
    } else if (!_siteKeyPattern.hasMatch(cfg.siteKey)) {
      return TurnstileRefusal.invalidSiteKey;
    }
    if (!_secretNamePattern.hasMatch(cfg.secretName) ||
        cfg.secretName == cfg.siteKey) {
      return TurnstileRefusal.invalidSecretName;
    }
    if (cfg.hostnames.isEmpty) return TurnstileRefusal.invalidHostname;
    for (final host in cfg.hostnames) {
      if (!_hostnameAdmissible(host, devMode: cfg.devMode)) {
        return TurnstileRefusal.invalidHostname;
      }
    }
    return null;
  }

  bool _hostnameAdmissible(String host, {required bool devMode}) {
    if (host == 'localhost') return devMode;
    if (host.contains('*') || host.contains(':')) return false;
    if (_ipv4Pattern.hasMatch(host)) return false;
    if (!_hostnamePattern.hasMatch(host)) return false;
    final tld = host.split('.').last;
    return tld.length >= 2 && !RegExp(r'^\d+$').hasMatch(tld);
  }

  /// The plan for one protected action. Inactive (gate closed or
  /// nothing configured) means not required — behaviour exactly
  /// as today. Open but inadmissible means refused: activation
  /// mistakes fail closed instead of silently dropping the
  /// challenge.
  TurnstilePlan plan({
    required TurnstileAction action,
    required String sessionNonce,
  }) {
    if (!gate.open || config == null) {
      return const TurnstilePlan.notRequired();
    }
    final refusal = configRefusal();
    if (refusal != null) return TurnstilePlan.refused(refusal);
    if (!_noncePattern.hasMatch(sessionNonce)) {
      return const TurnstilePlan.refused(TurnstileRefusal.invalidNonce);
    }
    final cData = sha256
        .convert(utf8.encode('${action.wireName}|$sessionNonce'))
        .toString()
        .substring(0, 32);
    return TurnstilePlan.required(
      siteKey: config!.siteKey,
      action: action,
      cData: cData,
    );
  }

  /// A siteverify retry after a network failure must reuse the
  /// same idempotency key, so only well-formed UUIDs are
  /// admissible as one.
  bool idempotencyKeyAdmissible(String key) => _uuidPattern.hasMatch(key);

  String tokenHash(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  /// Checks one token plus its siteverify answer. Every doubt
  /// refuses: malformed or replayed token, stale or future
  /// challenge timestamp, hostname or action mismatch, and any
  /// error code — mapped so the caller can tell a replay from a
  /// server misconfiguration without seeing the token.
  TurnstileDecision verify({
    required String token,
    required TurnstileAction expectedAction,
    required TurnstileSiteverify answer,
    required DateTime now,
    required Set<String> seenTokenHashes,
  }) {
    if (!gate.open) {
      return const TurnstileDecision.refused(TurnstileRefusal.gateClosed);
    }
    final refusal = configRefusal();
    if (refusal != null) return TurnstileDecision.refused(refusal);
    if (!_tokenPattern.hasMatch(token)) {
      return const TurnstileDecision.refused(
        TurnstileRefusal.tokenMalformed,
      );
    }
    final hash = tokenHash(token);
    if (seenTokenHashes.contains(hash)) {
      return const TurnstileDecision.refused(TurnstileRefusal.tokenReplayed);
    }
    if (!answer.success) {
      return TurnstileDecision.refused(_mapErrorCodes(answer.errorCodes));
    }
    final host = answer.hostname;
    if (host == null || !config!.hostnames.contains(host)) {
      return const TurnstileDecision.refused(
        TurnstileRefusal.hostnameMismatch,
      );
    }
    if (answer.action != expectedAction.wireName) {
      return const TurnstileDecision.refused(
        TurnstileRefusal.actionMismatch,
      );
    }
    final ts = answer.challengeTs;
    if (ts == null) {
      return const TurnstileDecision.refused(
        TurnstileRefusal.verificationFailed,
      );
    }
    if (ts.isAfter(now.add(maxClockSkew))) {
      return const TurnstileDecision.refused(
        TurnstileRefusal.verificationFailed,
      );
    }
    if (now.difference(ts) > tokenLifetime) {
      return const TurnstileDecision.refused(TurnstileRefusal.tokenExpired);
    }
    return TurnstileDecision.accepted(hash);
  }

  TurnstileRefusal _mapErrorCodes(List<String> codes) {
    for (final code in codes) {
      switch (code) {
        case 'timeout-or-duplicate':
          return TurnstileRefusal.tokenReplayed;
        case 'missing-input-secret':
        case 'invalid-input-secret':
          return TurnstileRefusal.serverMisconfigured;
        case 'missing-input-response':
        case 'invalid-input-response':
          return TurnstileRefusal.tokenMalformed;
      }
    }
    return TurnstileRefusal.verificationFailed;
  }
}
