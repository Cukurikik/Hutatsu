import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus232 token hash + device name keys', () {
    test('payload tokenHash eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"tokenHash":"abcdef0123456789hash232","ok":true}',
      );
      expect(out, isNot(contains('abcdef0123456789hash232')));
      expect(out, contains('"ok":true'));
    });

    test('map dump tokenHash eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{tokenHash: abcdef0123456789hash232, status: paired}',
      );
      expect(out, isNot(contains('abcdef0123456789hash232')));
      expect(out, contains('status: paired'));
    });

    test('payload deviceName eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"deviceName":"AndikaPhone232","mode":"cast"}',
      );
      expect(out, isNot(contains('AndikaPhone232')));
      expect(out, contains('"mode":"cast"'));
    });

    test('map dump deviceName eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{deviceName: AndikaPhone232, eps: 12}');
      expect(out, isNot(contains('AndikaPhone232')));
      expect(out, contains('eps: 12'));
    });

    test('prose without separator survives', () {
      const s = 'the tokenHash field and deviceName value are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour device/name keys and userId survive', () {
      expect(
        LogRedaction.redact('{device: tv, name: lobby, eps: 12}'),
        contains('device: tv'),
      );
      expect(
        LogRedaction.redact('{"token":"tok232secret","userId":42}'),
        contains('"userId":42'),
      );
    });
  });
}
