import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus234 bare avatar URL value', () {
    test('payload avatar URL eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"avatar":"https://cdn.example/u234/avatar.png",'
        '"state":"watching"}',
      );
      expect(out, isNot(contains('u234/avatar.png')));
      expect(out, contains('"state":"watching"'));
    });

    test('map dump avatar URL eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{avatar: https://cdn.example/u234/avatar.png, eps: 12}',
      );
      expect(out, isNot(contains('u234/avatar.png')));
      expect(out, contains('eps: 12'));
    });

    test('payload avatar http URL eaten', () {
      final out = LogRedaction.redact(
        '{"avatar":"http://cdn.example/u234/avatar.png"}',
      );
      expect(out, isNot(contains('u234/avatar.png')));
    });

    test('non-URL avatar values survive per pin226/233', () {
      expect(
        LogRedaction.redact('{avatar: placeholder, eps: 12}'),
        contains('avatar: placeholder'),
      );
      expect(
        LogRedaction.redact('{avatar: lobby, eps: 12}'),
        contains('avatar: lobby'),
      );
    });

    test('prose without separator survives', () {
      const s = 'the avatar value is documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour keys and hostId/userId survive', () {
      expect(
        LogRedaction.redact('{host: tv, cover: lobby, eps: 12}'),
        contains('host: tv'),
      );
      expect(
        LogRedaction.redact('{"hostId":"uid234","userId":42}'),
        contains('"hostId":"uid234"'),
      );
    });
  });
}
