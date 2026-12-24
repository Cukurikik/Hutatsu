import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus244 watch party roomCode', () {
    test('roomCode in sync event map eaten beside covered sessionId', () {
      final out = LogRedaction.redact(
        '{kind: play, roomCode: ABCD23, sessionId: sess-1, '
        'actorId: user-9988, hostId: host-1, seq: 3}',
      );
      expect(out, isNot(contains('ABCD23')));
      expect(out, contains('roomCode: <redacted>'));
      expect(out, contains('sessionId: <redacted>'));
      expect(out, contains('kind: play'));
      expect(out, contains('actorId: user-9988'));
      expect(out, contains('hostId: host-1'));
      expect(out, contains('seq: 3'));
    });

    test('roomCode equals and quoted shapes eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        'join roomCode=XYZ789 seq=3 mode=auto '
        '{"roomCode": "QWER45", "seq": 4}',
      );
      expect(out, isNot(contains('XYZ789')));
      expect(out, isNot(contains('QWER45')));
      expect(out, contains('roomCode=<redacted>'));
      expect(out, contains('seq=3'));
      expect(out, contains('mode=auto'));
    });

    test('old pins survive', () {
      const s = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12} '
          'boot code=200 code=net mode=auto';
      expect(LogRedaction.redact(s), s);
    });
  });
}
