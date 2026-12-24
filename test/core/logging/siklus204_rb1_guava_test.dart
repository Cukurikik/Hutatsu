import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin204 signed-URL AY79 residual', () {
    test('CloudFront Policy dan Key-Pair-Id tidak bocor', () {
      final out = LogRedaction.redact(
        'GET https://cdn.example.com/v.mp4?Policy=eyJhbGciOiJIUzI1NiJ9'
        '&Key-Pair-Id=K2JCJMDEHXQW5F&Signature=abc123&x=1',
      );
      expect(out, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(out, isNot(contains('K2JCJMDEHXQW5F')));
      expect(out, contains('Policy=<redacted>'));
      expect(out, contains('Key-Pair-Id=<redacted>'));
      expect(out, contains('&x=1'));
    });

    test('jsessionid path param tidak bocor', () {
      final out = LogRedaction.redact(
        'GET https://app.example.com/home;jsessionid=ABC123DEF456'
        '?next=/dash',
      );
      expect(out, isNot(contains('ABC123DEF456')));
      expect(out, contains(';jsessionid=<redacted>'));
      expect(out, contains('?next=/dash'));
    });

    test('fragment code OAuth tidak bocor', () {
      final out = LogRedaction.redact(
        'callback https://app.example.com/cb#code=oauthcode123&state=xyz',
      );
      expect(out, isNot(contains('oauthcode123')));
      expect(out, contains('#code=<redacted>'));
      expect(out, contains('&state=xyz'));
    });

    test('param biasa dan anchor biasa tetap persis', () {
      expect(
        LogRedaction.redact('GET https://x.example.com/?page=2&sort=asc'),
        'GET https://x.example.com/?page=2&sort=asc',
      );
      expect(
        LogRedaction.redact('see https://x.example.com/docs#section-2'),
        'see https://x.example.com/docs#section-2',
      );
    });
  });
}
