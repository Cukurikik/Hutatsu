import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus231 companion pairing credential keys', () {
    test('payload qr eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"qr":"abcdef0123456789secret231","ok":true}',
      );
      expect(out, isNot(contains('abcdef0123456789secret231')));
      expect(out, contains('"ok":true'));
    });

    test('map dump pin eaten, neighbour survives', () {
      final out = LogRedaction.redact('{pin: 123456, status: paired}');
      expect(out, isNot(contains('123456')));
      expect(out, contains('status: paired'));
    });

    test('payload clientId eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"clientId":"clientSecret231value","mode":"qr"}',
      );
      expect(out, isNot(contains('clientSecret231value')));
      expect(out, contains('"mode":"qr"'));
    });

    test('map dump receiverId eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{receiverId: receiverSecret231, eps: 12}');
      expect(out, isNot(contains('receiverSecret231')));
      expect(out, contains('eps: 12'));
    });

    test('prose without separator survives', () {
      const s = 'the qr field and pin value and clientId are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour mode/status keys and userId survive', () {
      expect(
        LogRedaction.redact('{mode: qr, status: paired, eps: 12}'),
        contains('mode: qr'),
      );
      expect(
        LogRedaction.redact('{"token":"tok231secret","userId":42}'),
        contains('"userId":42'),
      );
    });
  });
}
