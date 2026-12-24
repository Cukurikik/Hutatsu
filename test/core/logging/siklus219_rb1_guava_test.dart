import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin219 avatarPath/avatar_path identity key', () {
    test('map dump avatarPath tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{avatarPath: uid-abc-123/1700000000.jpg, eps=12}',
      );
      expect(out, isNot(contains('uid-abc-123')));
      expect(out, contains('avatarPath: <redacted>'));
      expect(out, contains('eps=12'));
    });

    test('JSON avatar_path tidak bocor', () {
      final out = LogRedaction.redact(
        '{"avatar_path": "uid-abc-123/1700000000.jpg", "state": "xyz"}',
      );
      expect(out, isNot(contains('uid-abc-123')));
      expect(out, contains('"avatar_path": <redacted>'));
    });

    test('avatarPath= tidak bocor', () {
      final out = LogRedaction.redact(
        'auth avatarPath=uid-abc-123/1700000000.jpg selesai',
      );
      expect(out, isNot(contains('uid-abc-123')));
      expect(out, contains('avatarPath=<redacted>'));
    });

    test('prosa avatarPath tanpa nilai persis selamat', () {
      expect(
        LogRedaction.redact('avatarPath rotation scheduled'),
        'avatarPath rotation scheduled',
      );
    });
  });
}
