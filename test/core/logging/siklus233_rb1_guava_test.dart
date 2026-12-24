import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus233 host name + host avatar keys', () {
    test('payload hostName eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"hostName":"AndikaHost233","mode":"lobby"}',
      );
      expect(out, isNot(contains('AndikaHost233')));
      expect(out, contains('"mode":"lobby"'));
    });

    test('map dump hostName eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{hostName: AndikaHost233, eps: 12}');
      expect(out, isNot(contains('AndikaHost233')));
      expect(out, contains('eps: 12'));
    });

    test('payload hostAvatar eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"hostAvatar":"https://cdn.example/u233/avatar.png",'
        '"mode":"lobby"}',
      );
      expect(out, isNot(contains('u233/avatar.png')));
      expect(out, contains('"mode":"lobby"'));
    });

    test('map dump hostAvatar eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{hostAvatar: https://cdn.example/u233/avatar.png, eps: 12}',
      );
      expect(out, isNot(contains('u233/avatar.png')));
      expect(out, contains('eps: 12'));
    });

    test('prose without separator survives', () {
      const s = 'the hostName field and hostAvatar value are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour host/avatar keys and hostId/userId survive', () {
      expect(
        LogRedaction.redact('{host: tv, avatar: lobby, eps: 12}'),
        contains('host: tv'),
      );
      expect(
        LogRedaction.redact('{"hostId":"uid233","userId":42}'),
        contains('"hostId":"uid233"'),
      );
    });
  });
}
