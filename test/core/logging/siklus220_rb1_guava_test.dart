import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus220 display_name/full_name/user_name/preferred_username', () {
    test('map dump display_name eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{display_name: Andika Saputra, eps: 12}',
      );
      expect(out, contains('display_name: <redacted>'));
      expect(out, isNot(contains('Andika')));
      expect(out, contains('eps: 12'));
    });

    test('JSON full_name quoted eaten', () {
      final out = LogRedaction.redact(
        '{"full_name": "Andika Saputra", "eps": 12}',
      );
      expect(out, isNot(contains('Andika')));
      expect(out, contains('"eps": 12'));
    });

    test('user_name= eaten, eps= neighbour survives', () {
      final out = LogRedaction.redact('user_name=andika_s eps=12');
      expect(out, contains('user_name=<redacted>'));
      expect(out, isNot(contains('andika_s')));
      expect(out, contains('eps=12'));
    });

    test('JSON preferred_username eaten', () {
      final out = LogRedaction.redact('{"preferred_username": "andika.s"}');
      expect(out, isNot(contains('andika.s')));
    });

    test('prose without separator survives', () {
      expect(
        LogRedaction.redact('display_name rotation scheduled'),
        'display_name rotation scheduled',
      );
    });
  });
}
