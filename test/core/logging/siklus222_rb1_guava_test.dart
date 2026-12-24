import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus222 viewer profile sync identity keys', () {
    test('map dump photo_url eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{photo_url: https://cdn.example/uid-123/photo.png, eps: 12}',
      );
      expect(out, contains('photo_url: <redacted>'));
      expect(out, isNot(contains('uid-123')));
      expect(out, contains('eps: 12'));
    });

    test('JSON cover_url quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"cover_url": "https://cdn.example/uid-123/cover.png", "eps": 12}',
      );
      expect(out, isNot(contains('uid-123')));
      expect(out, contains('"eps": 12'));
    });

    test('photo_url= eaten, eps= neighbour survives', () {
      final out = LogRedaction.redact(
        'photo_url=https://cdn.example/uid-123/photo.png eps=12',
      );
      expect(out, contains('photo_url=<redacted>'));
      expect(out, isNot(contains('uid-123')));
      expect(out, contains('eps=12'));
    });

    test('map dump bio multiword eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{bio: halo saya Andika dari Tokyo, eps: 12}',
      );
      expect(out, contains('bio: <redacted>'));
      expect(out, isNot(contains('Andika')));
      expect(out, contains('eps: 12'));
    });

    test('JSON bio quoted eaten', () {
      final out = LogRedaction.redact(
        '{"bio": "halo saya Andika", "eps": 12}',
      );
      expect(out, isNot(contains('Andika')));
      expect(out, contains('"eps": 12'));
    });

    test('user_key and profile_id eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{user_key: uid-123, profile_id: prof-456, eps: 12}',
      );
      expect(out, isNot(contains('uid-123')));
      expect(out, isNot(contains('prof-456')));
      expect(out, contains('eps: 12'));
    });

    test('prose and large_cover_url content cover survive', () {
      expect(
        LogRedaction.redact('photo_url rotation scheduled'),
        'photo_url rotation scheduled',
      );
      expect(
        LogRedaction.redact(
          '{large_cover_url: https://cdn.example/content-cover.jpg, eps: 12}',
        ),
        contains('large_cover_url: https://cdn.example/content-cover.jpg'),
      );
    });
  });
}
