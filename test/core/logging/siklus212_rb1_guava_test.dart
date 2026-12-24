import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin212 pasangan PKCE code_verifier/code_challenge', () {
    test('code_verifier form body tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        'token exchange code_verifier=verif123rahasia&grant_type=authorization_code',
      );
      expect(out, isNot(contains('verif123rahasia')));
      expect(out, contains('code_verifier=<redacted>'));
      expect(out, contains('grant_type=authorization_code'));
    });

    test('code_challenge URL authorize tidak bocor, method selamat', () {
      final out = LogRedaction.redact(
        'authorize https://discord.com/oauth2/authorize?response_type=code'
        '&state=nonce789&code_challenge=chal456rahasia'
        '&code_challenge_method=S256',
      );
      expect(out, isNot(contains('chal456rahasia')));
      expect(out, contains('code_challenge=<redacted>'));
      expect(out, contains('code_challenge_method=S256'));
      expect(out, contains('response_type=code'));
    });

    test('code_verifier map dump dan prosa code persis', () {
      final out = LogRedaction.redact(
        '{code_verifier: dump123rahasia, code_challenge: plain456rahasia}',
      );
      expect(out, isNot(contains('dump123rahasia')));
      expect(out, isNot(contains('plain456rahasia')));
      expect(
        LogRedaction.redact('verification code sent, challenge accepted'),
        'verification code sent, challenge accepted',
      );
    });
  });
}
