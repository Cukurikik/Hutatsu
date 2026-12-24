import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus228 camelCase identity/credential keys', () {
    test('map dump profileId eaten, neighbour survives', () {
      final out = LogRedaction.redact('{profileId: profSecret228, eps: 12}');
      expect(out, isNot(contains('profSecret228')));
      expect(out, contains('eps: 12'));
    });

    test('map dump deviceId eaten, neighbour survives', () {
      final out = LogRedaction.redact('{deviceId: devSecret228, eps: 12}');
      expect(out, isNot(contains('devSecret228')));
      expect(out, contains('eps: 12'));
    });

    test('payload tvSecret eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"action":"poll","tvSecret":"tvSecret228value"}',
      );
      expect(out, isNot(contains('tvSecret228value')));
      expect(out, contains('"action":"poll"'));
    });

    test('lease toString fencingToken eaten', () {
      final out = LogRedaction.redact(
        'ProfileSyncLease(fencingToken: 987654, expiresAt: soon)',
      );
      expect(out, isNot(contains('987654')));
      expect(out, contains('expiresAt: soon'));
    });

    test('prose without separator survives', () {
      const s = 'the tvSecret field and profileId value are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour profile/device keys and userId survive', () {
      expect(
        LogRedaction.redact('{profile: umum, device: tv, eps: 12}'),
        contains('umum'),
      );
      expect(
        LogRedaction.redact('{"refreshToken":"segar456rahasia","userId":42}'),
        contains('"userId":42'),
      );
    });
  });
}
