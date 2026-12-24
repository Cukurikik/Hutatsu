import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus225 prefixed credential and device identity keys', () {
    test('map dump device_token eaten, neighbour survives', () {
      final out = LogRedaction.redact('{device_token: aabbcc112233, eps: 12}');
      expect(out, isNot(contains('aabbcc112233')));
      expect(out, contains('eps: 12'));
    });

    test('JSON grant_token quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"grant_token": "grantxyz789", "eps": 12}',
      );
      expect(out, isNot(contains('grantxyz789')));
      expect(out, contains('"eps": 12'));
    });

    test('map dump tv_secret eaten, neighbour survives', () {
      final out = LogRedaction.redact('{tv_secret: tvsec456, status: pending}');
      expect(out, isNot(contains('tvsec456')));
      expect(out, contains('status: pending'));
    });

    test('JSON device_name quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"device_name": "TV Ruang Keluarga", "status": "pending"}',
      );
      expect(out, isNot(contains('TV Ruang Keluarga')));
      expect(out, contains('"status": "pending"'));
    });

    test('map dump discord_user_token eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{discord_user_token: disc789, eps: 12}');
      expect(out, isNot(contains('disc789')));
      expect(out, contains('eps: 12'));
    });

    test('key= device_token eaten, neighbour survives', () {
      final out = LogRedaction.redact('device_token=deadbeefcafe eps=12');
      expect(out, isNot(contains('deadbeefcafe')));
      expect(out, contains('eps=12'));
    });

    test('prose device_token without separator survives', () {
      const s = 'device_token is a key name here';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour device and grant_type keys survive', () {
      expect(
        LogRedaction.redact('{device: LivingRoom, eps: 12}'),
        contains('LivingRoom'),
      );
      expect(
        LogRedaction.redact('{grant_type: refresh_token, eps: 12}'),
        contains('grant_type: refresh_token'),
      );
    });
  });
}
