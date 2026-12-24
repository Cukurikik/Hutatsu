/// Transactional email foundation (BE4).
///
/// Hutatsu sends auth mail today only through Supabase defaults
/// (audited: `signUp` / `resetPasswordForEmail` in the auth cubit,
/// no SMTP configuration, provider policy or template code in
/// `lib/`). BE4 is queued behind the owner gate for the SMTP
/// provider choice and credentials, so this file fixes the rules as
/// pure policy before any provider, secret or production setting
/// exists. It grants nothing by itself: no mail may be sent and no
/// Supabase SMTP setting may change until the owner registers a
/// provider here, and any such round must inherit these rules
/// fail-closed:
///
/// * No provider is approved by default. [EmailAuthPolicy] starts
///   with an empty registry, so every send plan is blocked until
///   the owner registers one. Resend is rejected by the owner and
///   Google mail hosts are banned outright; both are refused even
///   if registered. Credentials are referenced by secret name only,
///   never carried as plaintext in config, plans or logs.
/// * Sending uses a provider subdomain (no own domain): the sender
///   domain must be a strict subdomain of the provider sending
///   domain, with SPF, DKIM and DMARC attested, TLS mandatory and
///   only submission ports 587/465 allowed.
/// * Requests never enumerate accounts. The public answer is one
///   constant shape whether the account exists, is already
///   verified, or is rate-limited; the internal decision (send,
///   cooldown, caps) stays server-side. Cooldown and hourly caps
///   apply per normalized address and per network bucket.
/// * Action tokens are single-use, purpose- and address-bound, and
///   stored only as a SHA-256 hash. Reset tokens live at most one
///   hour, verification at most a day; a newer token supersedes
///   older ones. Redemption failures are one generic public error.
/// * Action links put the token in the URL fragment only (never
///   the query string, which lands in logs), over https or the
///   Hutatsu deep link, with redirects restricted to an allowlist.
/// * Templates use an allowlisted placeholder set, escape user
///   input for HTML, forbid header injection, tracking pixels and
///   external images, and always carry a plain-text alternative.
/// * Audit events carry a hash of the address, never the address
///   or token itself.
library;

/// Why an auth email would be sent.
enum EmailAuthPurpose {
  /// Confirm a new account address.
  verifyEmail,

  /// Reset a forgotten password.
  resetPassword,

  /// Confirm a changed address.
  emailChange,
}

/// Why a send plan may not run. [none] means it may.
enum EmailAuthBlock {
  none,

  /// No provider registered/approved by the owner yet.
  providerNotApproved,

  /// Provider config failed validation (host, port, TLS, domain,
  /// authentication records or credential reference).
  providerInvalid,

  /// Address failed validation (shape or header injection).
  addressInvalid,

  /// Purpose not enabled for this provider.
  purposeNotEnabled,
}

/// TLS mode for the SMTP submission connection.
enum SmtpTls {
  /// STARTTLS upgrade on port 587.
  startTls,

  /// Implicit TLS on port 465.
  implicit,

  /// Plaintext: never acceptable, exists so it can be refused.
  none,
}

/// One owner-registered SMTP provider. Holds a secret *reference*
/// (for example a Supabase/Vault secret name), never a password.
class SmtpProvider {
  const SmtpProvider({
    required this.id,
    required this.host,
    required this.port,
    required this.tls,
    required this.sendingDomain,
    required this.senderDomain,
    required this.senderLocalPart,
    required this.credentialRef,
    required this.spfAttested,
    required this.dkimAttested,
    required this.dmarcAttested,
    required this.purposes,
  });

  /// Stable provider id, e.g. `provider-a`.
  final String id;

  /// SMTP submission host.
  final String host;

  /// 587 (STARTTLS) or 465 (implicit TLS) only.
  final int port;

  final SmtpTls tls;

  /// Domain the provider authorizes sending from.
  final String sendingDomain;

  /// Actual sender domain: a strict subdomain of [sendingDomain].
  final String senderDomain;

  /// Local part of the From address, e.g. `no-reply`.
  final String senderLocalPart;

  /// Secret name holding the SMTP password. Never the password.
  final String credentialRef;

  final bool spfAttested;
  final bool dkimAttested;
  final bool dmarcAttested;

  /// Purposes this provider may send.
  final Set<EmailAuthPurpose> purposes;

  String get fromAddress => '$senderLocalPart@$senderDomain';
}

/// Hosts/domains that may never be registered: Resend (rejected by
/// the owner) and Google mail (banned project-wide).
const List<String> kBannedMailDomains = <String>[
  'resend.com',
  'resend.dev',
  'gmail.com',
  'googlemail.com',
  'google.com',
  'smtp.gmail.com',
  'smtp-relay.gmail.com',
];

final RegExp _domainRe = RegExp(
  r'^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
);
final RegExp _localRe = RegExp(r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64}$");
final RegExp _secretRefRe = RegExp(r'^[A-Z][A-Z0-9_]{2,63}$');
final RegExp _sha256HexRe = RegExp(r'^[0-9a-f]{64}$');

bool _isBannedDomain(String domain) {
  final d = domain.toLowerCase();
  return kBannedMailDomains.any((b) => d == b || d.endsWith('.$b'));
}

/// Validates a provider registration. Returns human-readable
/// problems; empty means the provider may be registered.
List<String> validateSmtpProvider(SmtpProvider p) {
  final problems = <String>[];
  if (p.id.trim().isEmpty) problems.add('id kosong');
  final host = p.host.trim().toLowerCase();
  if (!_domainRe.hasMatch(host)) problems.add('host tidak valid');
  if (_isBannedDomain(host)) problems.add('host terlarang');
  if (_isBannedDomain(p.sendingDomain) || _isBannedDomain(p.senderDomain)) {
    problems.add('domain pengirim terlarang');
  }
  if (!((p.port == 587 && p.tls == SmtpTls.startTls) ||
      (p.port == 465 && p.tls == SmtpTls.implicit))) {
    problems.add('port/TLS harus 587+STARTTLS atau 465+implicit');
  }
  if (!_domainRe.hasMatch(p.sendingDomain.toLowerCase()) ||
      !_domainRe.hasMatch(p.senderDomain.toLowerCase())) {
    problems.add('domain tidak valid');
  } else if (!p.senderDomain.toLowerCase().endsWith(
        '.${p.sendingDomain.toLowerCase()}',
      )) {
    problems.add('sender harus subdomain ketat domain penyedia');
  }
  if (!_localRe.hasMatch(p.senderLocalPart)) {
    problems.add('local part pengirim tidak valid');
  }
  if (!_secretRefRe.hasMatch(p.credentialRef)) {
    problems.add('credentialRef harus nama secret, bukan plaintext');
  }
  if (!p.spfAttested || !p.dkimAttested || !p.dmarcAttested) {
    problems.add('SPF/DKIM/DMARC wajib terattestasi');
  }
  if (p.purposes.isEmpty) problems.add('minimal satu tujuan');
  return problems;
}

/// Normalizes an address for identity/rate-limit purposes, or null
/// when invalid. Rejects header injection (CR/LF), whitespace,
/// multiple `@`, and oversized parts. The domain is lowercased;
/// the local part keeps its case but compares lowercased upstream.
String? normalizeEmailAddress(String raw) {
  final s = raw.trim();
  if (s.isEmpty || s.length > 254) return null;
  if (s.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) return null;
  final at = s.indexOf('@');
  if (at <= 0 || at != s.lastIndexOf('@')) return null;
  final local = s.substring(0, at);
  final domain = s.substring(at + 1).toLowerCase();
  if (!_localRe.hasMatch(local) ||
      local.startsWith('.') ||
      local.endsWith('.') ||
      local.contains('..')) {
    return null;
  }
  if (!_domainRe.hasMatch(domain)) return null;
  return '$local@$domain';
}

/// Rate-limit identity for an address: case-insensitive.
String emailRateKey(String normalized) => normalized.toLowerCase();

/// Internal send decision. Never shown to the requester as-is.
enum EmailSendDecision {
  /// Send now.
  send,

  /// Too soon after the previous send to this address.
  cooldown,

  /// Hourly cap for this address reached.
  addressCap,

  /// Hourly cap for this network bucket reached.
  networkCap,

  /// Account state means no mail is needed (unknown address,
  /// already verified). Still answered identically in public.
  notApplicable,
}

/// One previous send, for cooldown/cap accounting. Address is the
/// rate key (already normalized); no content is kept.
class EmailSendRecord {
  const EmailSendRecord({
    required this.addressKey,
    required this.networkBucket,
    required this.purpose,
    required this.sentAt,
  });

  final String addressKey;
  final String networkBucket;
  final EmailAuthPurpose purpose;
  final DateTime sentAt;
}

/// Cooldown/cap policy. Defaults: 60 s between sends to one
/// address, 5/hour/address, 20/hour/network bucket.
class EmailRatePolicy {
  const EmailRatePolicy({
    this.cooldown = const Duration(seconds: 60),
    this.maxPerAddressPerHour = 5,
    this.maxPerNetworkPerHour = 20,
  });

  final Duration cooldown;
  final int maxPerAddressPerHour;
  final int maxPerNetworkPerHour;

  EmailSendDecision decide({
    required String addressKey,
    required String networkBucket,
    required List<EmailSendRecord> history,
    required DateTime now,
  }) {
    final hourAgo = now.subtract(const Duration(hours: 1));
    var addressCount = 0;
    var networkCount = 0;
    DateTime? lastToAddress;
    for (final r in history) {
      if (r.sentAt.isAfter(now)) continue;
      if (r.addressKey == addressKey) {
        if (lastToAddress == null || r.sentAt.isAfter(lastToAddress)) {
          lastToAddress = r.sentAt;
        }
        if (r.sentAt.isAfter(hourAgo)) addressCount++;
      }
      if (r.networkBucket == networkBucket && r.sentAt.isAfter(hourAgo)) {
        networkCount++;
      }
    }
    if (lastToAddress != null &&
        now.difference(lastToAddress) < cooldown) {
      return EmailSendDecision.cooldown;
    }
    if (addressCount >= maxPerAddressPerHour) {
      return EmailSendDecision.addressCap;
    }
    if (networkCount >= maxPerNetworkPerHour) {
      return EmailSendDecision.networkCap;
    }
    return EmailSendDecision.send;
  }
}

/// The one public answer to any send request. Constant by design:
/// it must not reveal whether the account exists, is verified, or
/// was rate-limited.
class EmailPublicResponse {
  const EmailPublicResponse._();

  static const EmailPublicResponse accepted = EmailPublicResponse._();

  /// Localization key; the UI shows the same copy for every case.
  String get messageKey => 'emailAuth.checkInboxIfRegistered';

  @override
  bool operator ==(Object other) => other is EmailPublicResponse;

  @override
  int get hashCode => 0xBE4;
}

/// Maximum token lifetime per purpose.
Duration maxTokenLifetime(EmailAuthPurpose purpose) => switch (purpose) {
      EmailAuthPurpose.resetPassword => const Duration(hours: 1),
      EmailAuthPurpose.verifyEmail => const Duration(hours: 24),
      EmailAuthPurpose.emailChange => const Duration(hours: 24),
    };

/// A stored action token: hash only, bound to purpose and address.
class EmailActionToken {
  const EmailActionToken({
    required this.tokenHash,
    required this.purpose,
    required this.addressKey,
    required this.issuedAt,
    required this.expiresAt,
    this.consumedAt,
    this.supersededAt,
  });

  /// SHA-256 hex of the token. Plaintext is never stored.
  final String tokenHash;
  final EmailAuthPurpose purpose;
  final String addressKey;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final DateTime? consumedAt;
  final DateTime? supersededAt;

  bool get wellFormed =>
      _sha256HexRe.hasMatch(tokenHash) &&
      expiresAt.isAfter(issuedAt) &&
      expiresAt.difference(issuedAt) <= maxTokenLifetime(purpose);
}

/// Internal redemption outcome. Publicly every failure is the same
/// generic error ([EmailRedemption.publicMessageKey]).
enum EmailRedemption {
  ok,
  malformed,
  purposeMismatch,
  addressMismatch,
  expired,
  alreadyUsed,
  superseded;

  String get publicMessageKey => this == EmailRedemption.ok
      ? 'emailAuth.linkAccepted'
      : 'emailAuth.linkInvalidOrExpired';
}

/// Redeems [presentedHash] against the stored [token] record.
EmailRedemption redeemEmailToken({
  required EmailActionToken token,
  required String presentedHash,
  required EmailAuthPurpose purpose,
  required String addressKey,
  required DateTime now,
}) {
  if (!token.wellFormed || !_sha256HexRe.hasMatch(presentedHash)) {
    return EmailRedemption.malformed;
  }
  // S124 jarum124: token belum terbit (now < issuedAt,
  // jam miring/catatan masa depan) fail-closed — jendela
  // redeem hanya [issuedAt, expiresAt).
  if (now.isBefore(token.issuedAt)) return EmailRedemption.malformed;
  if (!constantTimeEquals(token.tokenHash, presentedHash)) {
    return EmailRedemption.malformed;
  }
  if (token.purpose != purpose) return EmailRedemption.purposeMismatch;
  if (token.addressKey != addressKey) {
    return EmailRedemption.addressMismatch;
  }
  if (token.consumedAt != null) return EmailRedemption.alreadyUsed;
  if (token.supersededAt != null) return EmailRedemption.superseded;
  if (!now.isBefore(token.expiresAt)) return EmailRedemption.expired;
  return EmailRedemption.ok;
}

/// Length-safe constant-time string comparison for hashes.
bool constantTimeEquals(String a, String b) {
  var diff = a.length ^ b.length;
  final n = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final ca = i < a.length ? a.codeUnitAt(i) : 0;
    final cb = i < b.length ? b.codeUnitAt(i) : 0;
    diff |= ca ^ cb;
  }
  return diff == 0;
}

/// Redirect targets an action link may point at. Anything else is
/// an open redirect and refused.
const List<String> kAllowedActionRedirects = <String>[
  'hutatsu://auth/verify',
  'hutatsu://auth/reset',
  'hutatsu://auth/email-change',
];

/// Builds an action link with the token in the fragment only, or
/// null when the redirect is not allowlisted or the token shape is
/// wrong. Query strings are refused so tokens never land in logs.
String? buildEmailActionLink({
  required String redirectBase,
  required String token,
}) {
  if (!kAllowedActionRedirects.contains(redirectBase)) return null;
  if (token.isEmpty ||
      token.length > 512 ||
      token.contains(RegExp(r'[\s#?&]'))) {
    return null;
  }
  return '$redirectBase#token=${Uri.encodeComponent(token)}';
}

/// Placeholders a template may use. Anything else is refused so a
/// template can never leak account data by accident.
const Set<String> kAllowedTemplatePlaceholders = <String>{
  'appName',
  'displayName',
  'actionUrl',
  'expiryMinutes',
};

/// One email template (subject + HTML + plain text).
class EmailTemplate {
  const EmailTemplate({
    required this.subject,
    required this.htmlBody,
    required this.textBody,
  });

  final String subject;
  final String htmlBody;
  final String textBody;
}

final RegExp _placeholderRe = RegExp(r'\{\{([A-Za-z]+)\}\}');

/// Validates a template: allowlisted placeholders only, no header
/// injection in the subject, no tracking pixels/external images,
/// plain-text alternative present and carrying the action link.
List<String> validateEmailTemplate(EmailTemplate t) {
  final problems = <String>[];
  if (t.subject.contains(RegExp(r'[\r\n]'))) {
    problems.add('subject mengandung CR/LF');
  }
  if (t.subject.trim().isEmpty) problems.add('subject kosong');
  if (t.textBody.trim().isEmpty) problems.add('alternatif teks wajib');
  if (!t.textBody.contains('{{actionUrl}}') ||
      !t.htmlBody.contains('{{actionUrl}}')) {
    problems.add('actionUrl wajib di HTML dan teks');
  }
  for (final body in <String>[t.subject, t.htmlBody, t.textBody]) {
    for (final m in _placeholderRe.allMatches(body)) {
      if (!kAllowedTemplatePlaceholders.contains(m.group(1))) {
        problems.add('placeholder tidak diizinkan: ${m.group(1)}');
      }
    }
  }
  final html = t.htmlBody.toLowerCase();
  if (html.contains('<img') || html.contains('background:url')) {
    problems.add('gambar eksternal/piksel pelacak dilarang');
  }
  if (html.contains('<script') || html.contains('javascript:')) {
    problems.add('skrip dilarang');
  }
  return problems;
}

String _escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// Renders a validated template. User-supplied values are escaped
/// in HTML and stripped of CR/LF in the subject. Returns null when
/// the template is invalid or a required value is missing.
EmailTemplate? renderEmailTemplate(
  EmailTemplate t, {
  required Map<String, String> values,
}) {
  if (validateEmailTemplate(t).isNotEmpty) return null;
  for (final name in kAllowedTemplatePlaceholders) {
    final used = t.subject.contains('{{$name}}') ||
        t.htmlBody.contains('{{$name}}') ||
        t.textBody.contains('{{$name}}');
    if (used && (values[name] ?? '').isEmpty) return null;
  }
  String fill(String body, {required bool html, required bool subject}) {
    return body.replaceAllMapped(_placeholderRe, (m) {
      var v = values[m.group(1)] ?? '';
      if (subject) v = v.replaceAll(RegExp(r'[\r\n]+'), ' ');
      if (html && m.group(1) != 'actionUrl') v = _escapeHtml(v);
      return v;
    });
  }

  return EmailTemplate(
    subject: fill(t.subject, html: false, subject: true),
    htmlBody: fill(t.htmlBody, html: true, subject: false),
    textBody: fill(t.textBody, html: false, subject: false),
  );
}

/// Audit event shape: hashed address, no token, no content.
class EmailAuditEvent {
  const EmailAuditEvent({
    required this.addressHash,
    required this.purpose,
    required this.providerId,
    required this.decision,
    required this.at,
  });

  /// SHA-256 hex of the rate key.
  final String addressHash;
  final EmailAuthPurpose purpose;
  final String providerId;
  final EmailSendDecision decision;
  final DateTime at;

  bool get wellFormed => _sha256HexRe.hasMatch(addressHash);

  Map<String, Object?> toJson() => <String, Object?>{
        'addressHash': addressHash,
        'purpose': purpose.name,
        'providerId': providerId,
        'decision': decision.name,
        'at': at.toUtc().toIso8601String(),
      };
}

/// A concrete send plan, produced only when a valid owner-approved
/// provider covers the purpose. Carries the credential reference,
/// never a password; executing it is a later, gated round.
class EmailSendPlan {
  const EmailSendPlan({
    required this.provider,
    required this.purpose,
    required this.toAddress,
    required this.decision,
    required this.publicResponse,
  });

  final SmtpProvider provider;
  final EmailAuthPurpose purpose;
  final String toAddress;
  final EmailSendDecision decision;
  final EmailPublicResponse publicResponse;

  bool get willSend => decision == EmailSendDecision.send;
}

/// Registry + policy entry point. Empty by default: blocked.
class EmailAuthPolicy {
  const EmailAuthPolicy({
    this.providers = const <SmtpProvider>[],
    this.ratePolicy = const EmailRatePolicy(),
  });

  final List<SmtpProvider> providers;
  final EmailRatePolicy ratePolicy;

  /// Plans a send. [accountApplicable] is the server-side truth
  /// (account exists and needs this mail); it only affects the
  /// internal decision, never the public response. Returns the
  /// block reason instead of a plan when policy forbids sending.
  ({EmailAuthBlock block, EmailSendPlan? plan}) plan({
    required String rawAddress,
    required EmailAuthPurpose purpose,
    required String networkBucket,
    required bool accountApplicable,
    required List<EmailSendRecord> history,
    required DateTime now,
  }) {
    if (providers.isEmpty) {
      return (block: EmailAuthBlock.providerNotApproved, plan: null);
    }
    final address = normalizeEmailAddress(rawAddress);
    if (address == null) {
      return (block: EmailAuthBlock.addressInvalid, plan: null);
    }
    SmtpProvider? chosen;
    for (final p in providers) {
      if (validateSmtpProvider(p).isNotEmpty) continue;
      if (!p.purposes.contains(purpose)) continue;
      chosen = p;
      break;
    }
    if (chosen == null) {
      final anyValid = providers.any(
        (p) => validateSmtpProvider(p).isEmpty,
      );
      return (
        block: anyValid
            ? EmailAuthBlock.purposeNotEnabled
            : EmailAuthBlock.providerInvalid,
        plan: null,
      );
    }
    final decision = !accountApplicable
        ? EmailSendDecision.notApplicable
        : ratePolicy.decide(
            addressKey: emailRateKey(address),
            networkBucket: networkBucket,
            history: history,
            now: now,
          );
    return (
      block: EmailAuthBlock.none,
      plan: EmailSendPlan(
        provider: chosen,
        purpose: purpose,
        toAddress: address,
        decision: decision,
        publicResponse: EmailPublicResponse.accepted,
      ),
    );
  }
}
