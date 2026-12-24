import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin211 kunci map camelCase accessToken/refreshToken AY79', () {
    test('accessToken map dump tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        "tracker save {accessToken: opak123rahasia, expiresIn: 3600, "
        "tokenType: Bearer}",
      );
      expect(out, isNot(contains('opak123rahasia')));
      expect(out, contains('accessToken: <redacted>'));
      expect(out, contains('expiresIn: 3600'));
      expect(out, contains('tokenType: Bearer'));
    });

    test('refreshToken JSON tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{"refreshToken":"segar456rahasia","userId":42}',
      );
      expect(out, isNot(contains('segar456rahasia')));
      expect(out, contains('refreshToken'));
      expect(out, contains('"userId":42'));
    });

    test('prosa token dan snake_case lama persis', () {
      expect(
        LogRedaction.redact('session expired, token refreshed ok'),
        'session expired, token refreshed ok',
      );
      final out = LogRedaction.redact('access_token=lama789rahasia page=2');
      expect(out, isNot(contains('lama789rahasia')));
      expect(out, contains('page=2'));
    });
  });
}
