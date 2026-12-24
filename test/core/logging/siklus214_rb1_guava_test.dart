import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin214 codeVerifier camelCase box key', () {
    test('map dump codeVerifier 64 char tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{codeVerifier: aB3dEf6hIjkLmN0pQrStUvWxYz1234567890abcdEFGH'
        'ijklMNOPqrstUVWX, user: budi}',
      );
      expect(
        out,
        isNot(contains(
            'aB3dEf6hIjkLmN0pQrStUvWxYz1234567890abcdEFGHijklMNOPqrstUVWX')),
      );
      expect(out, contains('codeVerifier: <redacted>'));
      expect(out, contains('user: budi'));
    });

    test('JSON codeVerifier 96 char tidak bocor', () {
      final out = LogRedaction.redact(
        '{"codeVerifier": "Zx9Yw8Vu7Ts6Rq5Po4Nm3Lk2Ji1Hg0FeDcBa9876543210'
        'zyxwvutsrqponmlkjihgfedcbaZYXWVUTSRQPONMLKJI", "state": "xyz"}',
      );
      expect(
        out,
        isNot(contains('Zx9Yw8Vu7Ts6Rq5Po4Nm3Lk2Ji1Hg0FeDcBa9876543210')),
      );
      expect(out, contains('"codeVerifier": "<redacted>"'));
    });

    test('bentuk tukar code_verifier dan codeVerifier= tetap teredaksi', () {
      final out = LogRedaction.redact(
        'grant code_verifier=verifierrahasia123 codeVerifier=verifierlain456',
      );
      expect(out, isNot(contains('verifierrahasia123')));
      expect(out, isNot(contains('verifierlain456')));
      expect(out, contains('code_verifier=<redacted>'));
      expect(out, contains('codeVerifier=<redacted>'));
    });

    test('prosa codeVerifier tanpa nilai dan state pendek persis selamat',
        () {
      expect(
        LogRedaction.redact('codeVerifier rotation scheduled'),
        'codeVerifier rotation scheduled',
      );
      expect(
        LogRedaction.redact(
          'callback https://app.example.com/cb#code=oauthcode123&state=xyz',
        ),
        contains('&state=xyz'),
      );
    });
  });
}
