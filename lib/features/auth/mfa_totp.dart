/// TOTP multi-factor authentication (Supabase Auth MFA) rules.
///
/// The server is the authority: enrollment, challenge and
/// verification all go through `auth.mfa` in the pinned
/// `supabase_flutter` SDK, and a session only reaches `aal2`
/// after the server accepts a code. This file holds the
/// client-side decisions that must stay fail-closed and
/// testable without a network:
///
/// - who may enroll or unenroll (never a Kids profile, never
///   incognito, never before the viewer identity has loaded);
/// - what a well-formed code looks like (exactly six digits;
///   the code itself is never logged or persisted anywhere);
/// - how server refusals are classified, including the honest
///   "TOTP is not enabled for this project" answer when the
///   owner has not turned MFA on in the Supabase dashboard yet.
///
/// The enrollment secret and its `otpauth://` URI exist only in
/// memory for the one enrollment screen that shows them; they
/// are never written to disk, logs, or analytics.
library;

import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthenticatorAssuranceLevels;

/// Viewer context the MFA gate reads live, the same inputs the
/// plugin/sync gates use: identity loaded for the current user,
/// active profile is Kids, incognito mode is on.
class MfaGateContext {
  const MfaGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
  });

  /// Fail-closed default: identity unknown, treated as Kids.
  /// Used whenever the real context cannot be read.
  static const MfaGateContext blocked = MfaGateContext(
    identityLoaded: false,
    isKids: true,
    incognito: true,
  );

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
}

/// Why enroll/unenroll is refused before any network call.
enum MfaGateBlock { identityNotLoaded, kidsProfile, incognito }

/// Kids first, then incognito, then unloaded identity — the
/// order the other gates use, so the message a Kids profile
/// sees never depends on load timing.
MfaGateBlock? evaluateMfaGate(MfaGateContext context) {
  if (context.isKids) return MfaGateBlock.kidsProfile;
  if (context.incognito) return MfaGateBlock.incognito;
  if (!context.identityLoaded) return MfaGateBlock.identityNotLoaded;
  return null;
}

/// Normalizes a typed code: spaces (the grouping authenticator
/// apps show, e.g. `123 456`) are removed. Anything else is
/// left for [isWellFormedTotpCode] to refuse.
String normalizeTotpCode(String raw) => raw.replaceAll(' ', '');

/// Exactly six digits. Shape only — Supabase decides whether
/// the code is right for the current time window.
bool isWellFormedTotpCode(String raw) =>
    RegExp(r'^\d{6}$').hasMatch(normalizeTotpCode(raw));

/// True when the session must complete an MFA challenge before
/// it counts as signed in: a verified factor exists
/// ([nextLevel] is `aal2`) but this session has only proved
/// the first factor ([currentLevel] is `aal1`, or unknown —
/// an unreadable level with a verified factor fails closed).
bool mfaChallengeRequired({
  required AuthenticatorAssuranceLevels? currentLevel,
  required AuthenticatorAssuranceLevels? nextLevel,
}) =>
    nextLevel == AuthenticatorAssuranceLevels.aal2 &&
    currentLevel != AuthenticatorAssuranceLevels.aal2;

/// Classification of a Supabase Auth MFA refusal, so the UI can
/// say what actually happened instead of echoing server text.
enum MfaServerError {
  /// Wrong or expired code (`mfa_verification_failed`,
  /// `mfa_challenge_expired`, ...). Counts toward the local
  /// attempt cooldown.
  invalidCode,

  /// HTTP 429 / rate-limit codes. The server limit is the real
  /// one; the client cooldown only mirrors it.
  rateLimited,

  /// TOTP enroll/verify is switched off for the project
  /// (`mfa_totp_enroll_not_enabled` and friends). Only the
  /// owner can turn it on, in the Supabase dashboard
  /// (Authentication > Multi-Factor Authentication); the app
  /// says so plainly instead of crashing or pretending.
  notEnabled,

  /// The session must reach `aal2` first
  /// (`insufficient_aal`), e.g. unenrolling a verified factor
  /// from a first-factor-only session.
  aal2Required,

  other,
}

MfaServerError classifyMfaServerError({
  String? code,
  String? message,
  String? statusCode,
}) {
  final normalizedCode = code?.toLowerCase() ?? '';
  final normalizedMessage = message?.toLowerCase() ?? '';
  if (normalizedCode.contains('not_enabled') ||
      normalizedMessage.contains('not enabled')) {
    return MfaServerError.notEnabled;
  }
  if (normalizedCode == 'insufficient_aal' ||
      normalizedMessage.contains('aal2')) {
    return MfaServerError.aal2Required;
  }
  if (statusCode == '429' ||
      normalizedCode == 'over_request_rate_limit' ||
      normalizedMessage.contains('rate limit') ||
      normalizedMessage.contains('too many')) {
    return MfaServerError.rateLimited;
  }
  if (normalizedCode.startsWith('mfa_') ||
      normalizedMessage.contains('invalid code') ||
      normalizedMessage.contains('verification failed')) {
    return MfaServerError.invalidCode;
  }
  return MfaServerError.other;
}

/// Why an MFA action did not happen. The UI maps each value to
/// localized copy; no server text and no code/secret ever
/// travels inside a failure.
enum MfaFailure {
  /// Kids profile, incognito, or identity not loaded yet.
  gateBlocked,

  /// No signed-in account with a live session.
  notSignedIn,

  /// A verified TOTP factor already exists.
  alreadyEnabled,

  /// No verified TOTP factor to act on.
  notEnabledOnAccount,

  /// Code was not six digits; nothing was sent.
  malformedCode,

  /// Server refused the code.
  invalidCode,

  /// Local attempt cooldown is running; nothing was sent.
  cooldown,

  /// Server rate limit.
  rateLimited,

  /// TOTP is off for the project (owner dashboard gate).
  notEnabledOnServer,

  /// Password re-authentication failed (disable flow).
  wrongPassword,

  /// Captcha is configured but no fresh token was supplied
  /// for the password re-authentication (disable flow).
  captchaRequired,

  /// Network/server failure with no honest narrower label.
  unavailable,
}

/// Outcome of an MFA action that returns no payload.
class MfaActionResult {
  const MfaActionResult.ok() : failure = null, gateBlock = null;
  const MfaActionResult.failed(this.failure, {this.gateBlock});

  final MfaFailure? failure;
  final MfaGateBlock? gateBlock;

  bool get ok => failure == null;
}

/// A fresh, unverified TOTP enrollment: show [uri] as a QR
/// code and [secret] for manual entry exactly once, then
/// verify a code before the factor counts as active.
/// Cancelling unenrolls the unverified factor.
///
/// [toString] deliberately omits the secret and URI so an
/// accidental log of this object cannot leak them.
class TotpEnrollmentInfo {
  const TotpEnrollmentInfo({
    required this.factorId,
    required this.secret,
    required this.uri,
  });

  final String factorId;
  final String secret;
  final String uri;

  @override
  String toString() => 'TotpEnrollmentInfo(factorId: $factorId)';
}

class MfaEnrollResult {
  const MfaEnrollResult.started(this.enrollment)
    : failure = null,
      gateBlock = null;
  const MfaEnrollResult.failed(this.failure, {this.gateBlock})
    : enrollment = null;

  final TotpEnrollmentInfo? enrollment;
  final MfaFailure? failure;
  final MfaGateBlock? gateBlock;

  bool get ok => enrollment != null;
}

/// Whether the account has a verified TOTP factor, as the
/// server last reported it.
class MfaStatus {
  const MfaStatus({required this.enabled, this.factorId, this.friendlyName});

  static const MfaStatus disabled = MfaStatus(enabled: false);

  final bool enabled;
  final String? factorId;
  final String? friendlyName;
}

class MfaStatusResult {
  const MfaStatusResult.loaded(this.status) : failure = null, gateBlock = null;
  const MfaStatusResult.failed(this.failure, {this.gateBlock}) : status = null;

  final MfaStatus? status;
  final MfaFailure? failure;
  final MfaGateBlock? gateBlock;

  bool get ok => status != null;
}
