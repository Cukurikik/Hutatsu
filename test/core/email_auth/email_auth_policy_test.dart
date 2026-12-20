import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/email_auth/email_auth_policy.dart';

SmtpProvider provider({
  String host = 'smtp.provider.example',
  int port = 587,
  SmtpTls tls = SmtpTls.startTls,
  String sendingDomain = 'provider.example',
  String senderDomain = 'mail.provider.example',
  String credentialRef = 'SMTP_PASSWORD',
  bool spf = true,
  bool dkim = true,
  bool dmarc = true,
  Set<EmailAuthPurpose> purposes = const <EmailAuthPurpose>{
    EmailAuthPurpose.verifyEmail,
    EmailAuthPurpose.resetPassword,
  },
}) =>
    SmtpProvider(
      id: 'provider-a',
      host: host,
      port: port,
      tls: tls,
      sendingDomain: sendingDomain,
      senderDomain: senderDomain,
      senderLocalPart: 'no-reply',
      credentialRef: credentialRef,
      spfAttested: spf,
      dkimAttested: dkim,
      dmarcAttested: dmarc,
      purposes: purposes,
    );

void main() {
  final now = DateTime.utc(2026, 12, 20, 5);

  group('provider registry (BE4 gate)', () {
    test('empty registry blocks every plan', () {
      final r = const EmailAuthPolicy().plan(
        rawAddress: 'user@example.com',
        purpose: EmailAuthPurpose.resetPassword,
        networkBucket: 'net1',
        accountApplicable: true,
        history: const <EmailSendRecord>[],
        now: now,
      );
      expect(r.block, EmailAuthBlock.providerNotApproved);
      expect(r.plan, isNull);
    });

    test('valid provider on provider subdomain passes', () {
      expect(validateSmtpProvider(provider()), isEmpty);
      expect(provider().fromAddress, 'no-reply@mail.provider.example');
    });

    test('Resend and Google hosts are refused even if registered', () {
      expect(
        validateSmtpProvider(provider(host: 'smtp.resend.com')),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(provider(host: 'smtp.gmail.com')),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(
          provider(
            sendingDomain: 'gmail.com',
            senderDomain: 'mail.gmail.com',
          ),
        ),
        isNotEmpty,
      );
    });

    test('plaintext, wrong port pairing and port 25 refused', () {
      expect(
        validateSmtpProvider(provider(tls: SmtpTls.none)),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(provider(port: 465)),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(
          provider(port: 25, tls: SmtpTls.startTls),
        ),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(
          provider(port: 465, tls: SmtpTls.implicit),
        ),
        isEmpty,
      );
    });

    test('sender must be strict subdomain of provider domain', () {
      expect(
        validateSmtpProvider(
          provider(senderDomain: 'provider.example'),
        ),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(
          provider(senderDomain: 'mail.other.example'),
        ),
        isNotEmpty,
      );
      expect(
        validateSmtpProvider(
          provider(senderDomain: 'evilprovider.example'),
        ),
        isNotEmpty,
      );
    });

    test('plaintext credential and missing auth records refused', () {
      expect(
        validateSmtpProvider(provider(credentialRef: 'hunter2!')),
        isNotEmpty,
      );
      expect(validateSmtpProvider(provider(spf: false)), isNotEmpty);
      expect(validateSmtpProvider(provider(dkim: false)), isNotEmpty);
      expect(validateSmtpProvider(provider(dmarc: false)), isNotEmpty);
    });
  });

  group('address normalization', () {
    test('trims and lowercases domain only', () {
      expect(
        normalizeEmailAddress('  User.Name+tag@Example.COM '),
        'User.Name+tag@example.com',
      );
    });

    test('header injection and malformed shapes refused', () {
      for (final bad in <String>[
        'a@b.com\r\nBcc: x@y.com',
        'a b@c.com',
        'a@@c.com',
        '@c.com',
        'a@',
        'a@c',
        '.a@c.com',
        'a..b@c.com',
        'a@c..com',
        '',
      ]) {
        expect(normalizeEmailAddress(bad), isNull, reason: bad);
      }
    });
  });

  group('anti-enumeration + rate limits', () {
    EmailAuthPolicy policy() =>
        EmailAuthPolicy(providers: <SmtpProvider>[provider()]);

    test('public response identical for unknown vs known account', () {
      final known = policy().plan(
        rawAddress: 'user@example.com',
        purpose: EmailAuthPurpose.resetPassword,
        networkBucket: 'net1',
        accountApplicable: true,
        history: const <EmailSendRecord>[],
        now: now,
      );
      final unknown = policy().plan(
        rawAddress: 'ghost@example.com',
        purpose: EmailAuthPurpose.resetPassword,
        networkBucket: 'net1',
        accountApplicable: false,
        history: const <EmailSendRecord>[],
        now: now,
      );
      expect(known.plan!.willSend, isTrue);
      expect(unknown.plan!.willSend, isFalse);
      expect(
        unknown.plan!.publicResponse,
        known.plan!.publicResponse,
      );
      expect(
        unknown.plan!.publicResponse.messageKey,
        'emailAuth.checkInboxIfRegistered',
      );
    });

    test('cooldown, address cap and network cap', () {
      EmailSendRecord rec(String addr, String net, int minsAgo) =>
          EmailSendRecord(
            addressKey: addr,
            networkBucket: net,
            purpose: EmailAuthPurpose.resetPassword,
            sentAt: now.subtract(Duration(minutes: minsAgo)),
          );
      const rate = EmailRatePolicy();
      expect(
        rate.decide(
          addressKey: 'u@example.com',
          networkBucket: 'n1',
          history: <EmailSendRecord>[
            EmailSendRecord(
              addressKey: 'u@example.com',
              networkBucket: 'n1',
              purpose: EmailAuthPurpose.resetPassword,
              sentAt: now.subtract(const Duration(seconds: 30)),
            ),
          ],
          now: now,
        ),
        EmailSendDecision.cooldown,
      );
      expect(
        rate.decide(
          addressKey: 'u@example.com',
          networkBucket: 'n1',
          history: List<EmailSendRecord>.generate(
            5,
            (i) => rec('u@example.com', 'n1', 10 + i),
          ),
          now: now,
        ),
        EmailSendDecision.addressCap,
      );
      expect(
        rate.decide(
          addressKey: 'u@example.com',
          networkBucket: 'n1',
          history: List<EmailSendRecord>.generate(
            20,
            (i) => rec('other$i@example.com', 'n1', 10 + i),
          ),
          now: now,
        ),
        EmailSendDecision.networkCap,
      );
      // Old history (>1h) does not count.
      expect(
        rate.decide(
          addressKey: 'u@example.com',
          networkBucket: 'n1',
          history: List<EmailSendRecord>.generate(
            20,
            (i) => rec('u@example.com', 'n1', 120 + i),
          ),
          now: now,
        ),
        EmailSendDecision.send,
      );
    });

    test('purpose not enabled vs invalid provider distinguished', () {
      final p = EmailAuthPolicy(
        providers: <SmtpProvider>[
          provider(
            purposes: const <EmailAuthPurpose>{
              EmailAuthPurpose.verifyEmail,
            },
          ),
        ],
      ).plan(
        rawAddress: 'user@example.com',
        purpose: EmailAuthPurpose.emailChange,
        networkBucket: 'n1',
        accountApplicable: true,
        history: const <EmailSendRecord>[],
        now: now,
      );
      expect(p.block, EmailAuthBlock.purposeNotEnabled);
      final bad = EmailAuthPolicy(
        providers: <SmtpProvider>[provider(host: 'smtp.resend.com')],
      ).plan(
        rawAddress: 'user@example.com',
        purpose: EmailAuthPurpose.verifyEmail,
        networkBucket: 'n1',
        accountApplicable: true,
        history: const <EmailSendRecord>[],
        now: now,
      );
      expect(bad.block, EmailAuthBlock.providerInvalid);
    });
  });

  group('action tokens', () {
    final hash = 'a' * 64;
    EmailActionToken token({
      EmailAuthPurpose purpose = EmailAuthPurpose.resetPassword,
      Duration life = const Duration(minutes: 30),
      DateTime? consumedAt,
      DateTime? supersededAt,
      String? tokenHash,
    }) =>
        EmailActionToken(
          tokenHash: tokenHash ?? hash,
          purpose: purpose,
          addressKey: 'u@example.com',
          issuedAt: now,
          expiresAt: now.add(life),
          consumedAt: consumedAt,
          supersededAt: supersededAt,
        );

    EmailRedemption redeem(
      EmailActionToken t, {
      String? presented,
      EmailAuthPurpose purpose = EmailAuthPurpose.resetPassword,
      String addressKey = 'u@example.com',
      DateTime? at,
    }) =>
        redeemEmailToken(
          token: t,
          presentedHash: presented ?? hash,
          purpose: purpose,
          addressKey: addressKey,
          now: at ?? now.add(const Duration(minutes: 5)),
        );

    test('valid token redeems; failures share one public error', () {
      expect(redeem(token()), EmailRedemption.ok);
      final failures = <EmailRedemption>[
        redeem(token(), presented: 'b' * 64),
        redeem(token(), purpose: EmailAuthPurpose.verifyEmail),
        redeem(token(), addressKey: 'other@example.com'),
        redeem(token(), at: now.add(const Duration(hours: 2))),
        redeem(token(consumedAt: now)),
        redeem(token(supersededAt: now)),
        redeem(token(tokenHash: 'plaintext-token')),
      ];
      for (final f in failures) {
        expect(f, isNot(EmailRedemption.ok));
        expect(f.publicMessageKey, 'emailAuth.linkInvalidOrExpired');
      }
    });

    test('lifetime caps: reset 1h, verify 24h', () {
      expect(
        token(life: const Duration(hours: 2)).wellFormed,
        isFalse,
      );
      expect(
        token(
          purpose: EmailAuthPurpose.verifyEmail,
          life: const Duration(hours: 24),
        ).wellFormed,
        isTrue,
      );
      expect(
        token(
          purpose: EmailAuthPurpose.verifyEmail,
          life: const Duration(hours: 25),
        ).wellFormed,
        isFalse,
      );
    });

    test('constant-time compare correctness', () {
      expect(constantTimeEquals('abc', 'abc'), isTrue);
      expect(constantTimeEquals('abc', 'abd'), isFalse);
      expect(constantTimeEquals('abc', 'abcd'), isFalse);
      expect(constantTimeEquals('', ''), isTrue);
    });
  });

  group('action links', () {
    test('token only in fragment, allowlisted redirect only', () {
      final link = buildEmailActionLink(
        redirectBase: 'hutatsu://auth/reset',
        token: 'tok123',
      );
      expect(link, 'hutatsu://auth/reset#token=tok123');
      expect(link!.contains('?'), isFalse);
      expect(
        buildEmailActionLink(
          redirectBase: 'https://evil.example/reset',
          token: 'tok123',
        ),
        isNull,
      );
      expect(
        buildEmailActionLink(
          redirectBase: 'hutatsu://auth/reset',
          token: 'a&b=c',
        ),
        isNull,
      );
    });
  });

  group('templates', () {
    const good = EmailTemplate(
      subject: 'Atur ulang kata sandi {{appName}}',
      htmlBody: '<p>Halo {{displayName}}</p>'
          '<a href="{{actionUrl}}">Atur ulang</a>'
          '<p>Berlaku {{expiryMinutes}} menit.</p>',
      textBody: 'Halo {{displayName}}, buka {{actionUrl}} '
          '(berlaku {{expiryMinutes}} menit).',
    );

    test('valid template renders with HTML escaping', () {
      final r = renderEmailTemplate(
        good,
        values: const <String, String>{
          'appName': 'Hutatsu',
          'displayName': '<script>alert(1)</script>',
          'actionUrl': 'hutatsu://auth/reset#token=x',
          'expiryMinutes': '60',
        },
      );
      expect(r, isNotNull);
      expect(r!.htmlBody.contains('<script>'), isFalse);
      expect(r.htmlBody.contains('&lt;script&gt;'), isTrue);
      expect(r.subject, 'Atur ulang kata sandi Hutatsu');
    });

    test('unknown placeholder, pixel, missing text refused', () {
      expect(
        validateEmailTemplate(
          const EmailTemplate(
            subject: 'Halo {{password}}',
            htmlBody: '{{actionUrl}}',
            textBody: '{{actionUrl}}',
          ),
        ),
        isNotEmpty,
      );
      expect(
        validateEmailTemplate(
          const EmailTemplate(
            subject: 'Halo',
            htmlBody: '{{actionUrl}}<img src="https://x.example/p.gif">',
            textBody: '{{actionUrl}}',
          ),
        ),
        isNotEmpty,
      );
      expect(
        validateEmailTemplate(
          const EmailTemplate(
            subject: 'Halo',
            htmlBody: '{{actionUrl}}',
            textBody: 'tanpa tautan',
          ),
        ),
        isNotEmpty,
      );
      expect(
        renderEmailTemplate(
          good,
          values: const <String, String>{'appName': 'Hutatsu'},
        ),
        isNull,
      );
    });

    test('subject CRLF injection stripped on render', () {
      final r = renderEmailTemplate(
        const EmailTemplate(
          subject: 'Halo {{displayName}}',
          htmlBody: '{{actionUrl}}',
          textBody: '{{actionUrl}}',
        ),
        values: const <String, String>{
          'displayName': 'Eve\r\nBcc: victim@example.com',
          'actionUrl': 'hutatsu://auth/reset#token=x',
        },
      );
      expect(r!.subject.contains('\r'), isFalse);
      expect(r.subject.contains('\n'), isFalse);
    });
  });

  group('audit event', () {
    test('carries hash only, no address or token fields', () {
      final e = EmailAuditEvent(
        addressHash: 'c' * 64,
        purpose: EmailAuthPurpose.resetPassword,
        providerId: 'provider-a',
        decision: EmailSendDecision.send,
        at: now,
      );
      expect(e.wellFormed, isTrue);
      final json = e.toJson();
      expect(json.keys, isNot(contains('email')));
      expect(json.keys, isNot(contains('token')));
      expect(json.toString().contains('@'), isFalse);
    });
  });
}
