/// Credential + privacy redaction for every log sink (talker round).
///
/// `talker_flutter` 5.3.0 was audited and deliberately NOT adopted: Hutatsu
/// already has a capped ring-buffer log with file export/share
/// (AppLogger), a single error facade, Crashlytics reporting and an
/// allowlist-only breadcrumb module, so Talker's history screen and route
/// observer would duplicate those sinks while storing raw, unredacted
/// messages in memory and on screen. What was actually missing was
/// redaction depth: the old rule covered emails, `standard_` keys, JWTs
/// and a short keyword list, but leaked `Authorization: Basic ...`
/// credentials (only the scheme word was eaten), `access_token=` /
/// `client_secret=` pairs (the underscore defeats a `\btoken\b` match),
/// whole `Cookie:` headers, URL userinfo, signed-URL query parameters
/// and keyed `title="..."` values.
///
/// This module is the single redaction rule. AppLogger.redact delegates
/// here, so the log file, the share/upload egress and Crashlytics all
/// inherit it. It is pure Dart with no state except the privacy mode the
/// logger owns; nothing here adds a credential, a network call or a
/// dependency.
library;

/// Who the log is currently allowed to describe.
///
/// [kids] and [incognito] are fail-closed: a log line keeps only its
/// static `[tag]` prefix (if any) and the body is dropped, so a title,
/// a search query or a source URL from a Kids or incognito session can
/// never reach the log file, the share sheet, the log-intake upload or
/// Crashlytics. [normal] keeps the existing behaviour, with credential
/// and keyed-title redaction still applied.
enum LogPrivacyMode { normal, kids, incognito }

abstract final class LogRedaction {
  /// Placeholder that replaces a dropped private log body.
  static const String privatePlaceholder = '<private>';

  static final RegExp _email =
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final RegExp _standardKey = RegExp(r'\bstandard_[A-Fa-f0-9]{16,}\b');
  static final RegExp _jwt =
      RegExp(r'\bey[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{4,}');
  static final RegExp _knownTokenPrefix = RegExp(
    r'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|'
    r'sk-[A-Za-z0-9_-]{16,}|sbp_[A-Za-z0-9]{16,})',
  );

  /// `https://user:password@host` — the whole userinfo goes.
  static final RegExp _urlUserinfo =
      RegExp(r'\b(https?://)[^/@\s]+@', caseSensitive: false);

  /// A cookie header is one line and every pair in it is a credential,
  /// whatever the cookie is named (`cf_clearance`, `PHPSESSID`, ...).
  static final RegExp _cookieHeader =
      RegExp(r'\b(set-cookie|cookie)(\s*:\s*)[^\n]*', caseSensitive: false);

  /// `Authorization: Basic <base64>` / `Bearer <token>` / bare token.
  /// The scheme word and the credential are one secret; eating only the
  /// first word (the old rule) left the credential in the log.
  static final RegExp _authorization = RegExp(
    r'\b(authorization)(\s*[:=]\s*)'
    r'(?:(?:basic|bearer|token|digest)\s+)?[^\s"\x27,;}\]]+',
    caseSensitive: false,
  );

  /// Key/value secrets in headers, JSON, form bodies and log lines.
  /// Longer key names come first so `access_token` wins over `token`.
  /// The bare value stops at `&`, quotes and JSON punctuation so a
  /// neighbouring field survives.
  static final RegExp _keyValueSecret = RegExp(
    r'\b(access_token|refresh_token|id_token|client_secret|api[_-]?key|'
    r'x-api-key|set-cookie|cookie|password|passwd|secret|session|bearer|'
    r'token|auth)'
    r'(["\x27]?\s*[:=]\s*["\x27]?)'
    r'("[^"]*"|\x27[^\x27]*\x27|[^\s&"\x27,;}\]]+)',
    caseSensitive: false,
  );

  /// Space-separated secrets (`token abc123xyz`, `Bearer <token>`).
  /// The value must look like a credential (length + a digit or
  /// punctuation) so prose like "session expired" or "Bearer and"
  /// survives untouched.
  static final RegExp _spaceSecret = RegExp(
    r'\b(bearer|token|password|passwd|secret|session|api[_-]?key)'
    r'(\s+)(?=[A-Za-z0-9._~-]*[0-9._~-])[A-Za-z0-9._~-]{6,}={0,2}',
    caseSensitive: false,
  );

  /// Sensitive URL query parameters, including the generic names that
  /// are only safe to treat as secrets inside a query string (`key=`,
  /// `sig=`, OAuth `code=`). Neighbouring parameters survive.
  static final RegExp _querySecret = RegExp(
    r'([?&])(access_token|refresh_token|id_token|client_secret|api[_-]?key|'
    r'apikey|token|secret|x-amz-signature|x-goog-signature|signature|sig|'
    r'awsaccesskeyid|auth|code|password|session|key)'
    r'=[^&\s"\x27]*',
    caseSensitive: false,
  );

  /// Keyed content titles / search text. Redaction cannot tell an adult
  /// title from a normal one, so a quoted `title="..."` (the shape the
  /// tracker and matcher logs use) never reaches a sink. Bare enum-like
  /// values (`title=none`) are left alone.
  static final RegExp _keyedTitle = RegExp(
    r'\b(title|query|search)(\s*=\s*)("[^"]*"|\x27[^\x27]*\x27)',
    caseSensitive: false,
  );

  static final RegExp _staticTag =
      RegExp(r'^\[([A-Za-z0-9][A-Za-z0-9 _/-]{0,39})\]');

  /// Strip secrets so a shared log never leaks a session/token/key/email
  /// or a keyed content title. Order matters: whole-header and URL
  /// shapes first, then generic key/value pairs.
  static String redact(String s) {
    var out = s;
    // Userinfo first: the email rule would otherwise eat
    // `password@host` out of `https://user:password@host` and leave
    // the username behind.
    out = out.replaceAllMapped(
      _urlUserinfo,
      (m) => '${m[1]}<redacted>@',
    );
    out = out.replaceAll(_email, '<email>');
    out = out.replaceAll(_standardKey, '<key>');
    out = out.replaceAll(_jwt, '<jwt>');
    out = out.replaceAll(_knownTokenPrefix, '<token>');
    out = out.replaceAllMapped(
      _cookieHeader,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _authorization,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _querySecret,
      (m) => '${m[1]}${m[2]}=<redacted>',
    );
    out = out.replaceAllMapped(
      _keyValueSecret,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _spaceSecret,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedTitle,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    return out;
  }

  /// Apply the privacy gate to one log message.
  ///
  /// In [LogPrivacyMode.kids] / [LogPrivacyMode.incognito] the body is
  /// dropped entirely; only a static `[tag]` prefix survives so the
  /// trail still shows which subsystem spoke. Anything that does not
  /// look like a static tag is treated as body and dropped with it.
  static String applyPrivacy(String message, LogPrivacyMode mode) {
    if (mode == LogPrivacyMode.normal) return redact(message);
    final tag = _staticTag.firstMatch(message.trimLeft())?[1];
    return tag == null ? privatePlaceholder : '[$tag] $privatePlaceholder';
  }
}
