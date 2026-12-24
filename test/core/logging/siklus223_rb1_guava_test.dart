import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus223 lease and profile RPC identity keys', () {
    test('map dump lease_profile_id eaten, neighbour survives', () {
      final out = LogRedaction.redact('{lease_profile_id: prof-456, eps: 12}');
      expect(out, contains('lease_profile_id: <redacted>'));
      expect(out, isNot(contains('prof-456')));
      expect(out, contains('eps: 12'));
    });

    test('JSON p_profile_id quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"p_profile_id": "prof-789", "eps": 12}',
      );
      expect(out, isNot(contains('prof-789')));
      expect(out, contains('"eps": 12'));
    });

    test('lease_profile_id= and p_profile_id= eaten, eps= survives', () {
      final out = LogRedaction.redact(
        'lease_profile_id=prof-456 p_profile_id=prof-789 eps=12',
      );
      expect(out, isNot(contains('prof-456')));
      expect(out, isNot(contains('prof-789')));
      expect(out, contains('eps=12'));
    });

    test('map dump p_pin eaten, neighbour survives', () {
      final out = LogRedaction.redact('{p_pin: 123456, eps: 12}');
      expect(out, contains('p_pin: <redacted>'));
      expect(out, isNot(contains('123456')));
      expect(out, contains('eps: 12'));
    });

    test('JSON p_new_pin and p_secret quoted eaten', () {
      final out = LogRedaction.redact(
        '{"p_new_pin": "654321", "p_secret": "s3cr3t-value", "eps": 12}',
      );
      expect(out, isNot(contains('654321')));
      expect(out, isNot(contains('s3cr3t-value')));
      expect(out, contains('"eps": 12'));
    });

    test('p_device_id and p_fencing_token eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{p_device_id: dev-123, p_fencing_token: fence-456, eps: 12}',
      );
      expect(out, isNot(contains('dev-123')));
      expect(out, isNot(contains('fence-456')));
      expect(out, contains('eps: 12'));
    });

    test('prose and lease_id survive, profile_id control closed', () {
      expect(
        LogRedaction.redact('lease_profile_id rotation scheduled'),
        'lease_profile_id rotation scheduled',
      );
      expect(
        LogRedaction.redact('{lease_id: lease-1, eps: 12}'),
        contains('lease_id: lease-1'),
      );
      expect(
        LogRedaction.redact('{profile_id: prof-111, eps: 12}'),
        contains('profile_id: <redacted>'),
      );
    });
  });
}
