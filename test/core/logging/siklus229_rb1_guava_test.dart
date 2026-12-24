import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus229 camelCase session/lease identity keys', () {
    test('payload sessionId eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"sessionId":"sessSecret229value","kind":"voice"}',
      );
      expect(out, isNot(contains('sessSecret229value')));
      expect(out, contains('"kind":"voice"'));
    });

    test('map dump originDeviceId eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{originDeviceId: devSecret229, eps: 12}');
      expect(out, isNot(contains('devSecret229')));
      expect(out, contains('eps: 12'));
    });

    test('map dump leaseProfileId eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{leaseProfileId: profSecret229, eps: 12}');
      expect(out, isNot(contains('profSecret229')));
      expect(out, contains('eps: 12'));
    });

    test('map dump userKey eaten, neighbour survives', () {
      final out = LogRedaction.redact('{userKey: ukSecret229, eps: 12}');
      expect(out, isNot(contains('ukSecret229')));
      expect(out, contains('eps: 12'));
    });

    test('prose without separator survives', () {
      const s = 'the sessionId field and userKey value are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour origin/lease keys and userId survive', () {
      expect(
        LogRedaction.redact('{origin: umum, lease: aktif, eps: 12}'),
        contains('umum'),
      );
      expect(
        LogRedaction.redact('{"refreshToken":"segar456rahasia","userId":42}'),
        contains('"userId":42'),
      );
    });
  });
}
