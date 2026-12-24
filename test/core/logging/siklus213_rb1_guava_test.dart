import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin213 state OAuth nonce panjang + oauthState', () {
    test('state nonce 32 char URL authorize tidak bocor, tetangga selamat',
        () {
      final out = LogRedaction.redact(
        'authorize https://discord.com/oauth2/authorize?response_type=code'
        '&state=aB3dEf6hIjkLmN0pQrStUvWxYz123456'
        '&code_challenge=chal456rahasia',
      );
      expect(out, isNot(contains('aB3dEf6hIjkLmN0pQrStUvWxYz123456')));
      expect(out, contains('state=<redacted>'));
      expect(out, contains('response_type=code'));
      expect(out, contains('code_challenge=<redacted>'));
    });

    test('state nonce fragment callback tidak bocor', () {
      final out = LogRedaction.redact(
        'callback https://app.example.com/cb#code=oauthcode123'
        '&state=Zx9Yw8Vu7Ts6Rq5Po4Nm3Lk2Ji1Hg0Fe',
      );
      expect(out, isNot(contains('Zx9Yw8Vu7Ts6Rq5Po4Nm3Lk2Ji1Hg0Fe')));
      expect(out, contains('&state=<redacted>'));
    });

    test('oauthState map dump tidak bocor', () {
      final out = LogRedaction.redact(
        '{oauthState: aB3dEf6hIjkLmN0pQrStUvWxYz123456, user: budi}',
      );
      expect(out, isNot(contains('aB3dEf6hIjkLmN0pQrStUvWxYz123456')));
      expect(out, contains('oauthState: <redacted>'));
    });

    test('state pendek dan prosa state persis selamat', () {
      expect(
        LogRedaction.redact(
          'callback https://app.example.com/cb#code=oauthcode123&state=xyz',
        ),
        contains('&state=xyz'),
      );
      expect(
        LogRedaction.redact('state of the art, watching state: watching'),
        'state of the art, watching state: watching',
      );
    });
  });
}
