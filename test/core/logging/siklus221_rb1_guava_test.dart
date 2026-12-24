import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus221 given_name/nickname/picture', () {
    test('map dump given_name eaten, neighbour survives', () {
      final out = LogRedaction.redact('{given_name: Andika, eps: 12}');
      expect(out, contains('given_name: <redacted>'));
      expect(out, isNot(contains('Andika')));
      expect(out, contains('eps: 12'));
    });

    test('JSON nickname quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"nickname": "andika_s", "eps": 12}',
      );
      expect(out, isNot(contains('andika_s')));
      expect(out, contains('"eps": 12'));
    });

    test('picture= avatar eaten, eps= neighbour survives', () {
      final out = LogRedaction.redact(
        'picture=https://cdn.example/uid-123/avatar.png eps=12',
      );
      expect(out, contains('picture=<redacted>'));
      expect(out, isNot(contains('uid-123')));
      expect(out, contains('eps=12'));
    });

    test('JSON picture quoted eaten', () {
      final out = LogRedaction.redact(
        '{"picture": "https://cdn.example/uid-123/avatar.png"}',
      );
      expect(out, isNot(contains('uid-123')));
    });

    test('prose without separator and main_picture cover survive', () {
      expect(
        LogRedaction.redact('nickname rotation scheduled'),
        'nickname rotation scheduled',
      );
      expect(
        LogRedaction.redact(
          '{main_picture: https://cdn.example/cover.jpg, eps: 12}',
        ),
        contains('main_picture: https://cdn.example/cover.jpg'),
      );
    });
  });
}
