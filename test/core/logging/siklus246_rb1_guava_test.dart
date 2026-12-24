import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus246 description/overview/album keys', () {
    test('description/overview map dumps eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{description: A secret plot summary here, id: 7, '
        'overview: A secret episode overview here, number: 3, '
        'actorId: user-9988, hostId: host-1}',
      );
      expect(out, isNot(contains('A secret plot summary here')));
      expect(out, isNot(contains('A secret episode overview here')));
      expect(out, contains('description: <redacted>'));
      expect(out, contains('overview: <redacted>'));
      expect(out, contains('id: 7'));
      expect(out, contains('number: 3'));
      expect(out, contains('actorId: user-9988'));
      expect(out, contains('hostId: host-1'));
    });

    test('album eaten, equals and quoted shapes', () {
      final out = LogRedaction.redact(
        '{album: Secret Album Name Here, durationMs: 42} '
        'description="A secret plot" id=7 '
        'overview=A secret episode overview number=3 '
        'album=Secret Album Name durationMs=42',
      );
      expect(out, isNot(contains('Secret Album Name')));
      expect(out, isNot(contains('A secret plot')));
      expect(out, isNot(contains('A secret episode overview')));
      expect(out, contains('album: <redacted>'));
      expect(out, contains('durationMs: 42'));
      expect(out, contains('id=7'));
      expect(out, contains('number=3'));
    });

    test('old pins and single-token values survive', () {
      expect(LogRedaction.redact('description=none'), 'description=none');
      expect(LogRedaction.redact('overview=none'), 'overview=none');
      expect(LogRedaction.redact('album=none'), 'album=none');
      expect(LogRedaction.redact('title=none'), 'title=none');
      expect(LogRedaction.redact('name: lobby'), 'name: lobby');
      expect(LogRedaction.redact('userId: 42'), 'userId: 42');
      expect(LogRedaction.redact('code=200'), 'code=200');
      expect(LogRedaction.redact('code=net'), 'code=net');
      expect(LogRedaction.redact('tags: [a]'), 'tags: [a]');
      final out = LogRedaction.redact(
        '{actorId: 123, userId: 42, hostId: 9}',
      );
      expect(out, contains('actorId: 123'));
      expect(out, contains('userId: 42'));
      expect(out, contains('hostId: 9'));
    });
  });
}
