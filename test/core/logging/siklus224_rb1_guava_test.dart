import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus224 device and fencing identity keys', () {
    test('map dump device_id eaten, neighbour survives', () {
      final out = LogRedaction.redact('{device_id: dev-123, eps: 12}');
      expect(out, contains('device_id: <redacted>'));
      expect(out, isNot(contains('dev-123')));
      expect(out, contains('eps: 12'));
    });

    test('JSON origin_device_id quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"origin_device_id": "dev-456", "eps": 12}',
      );
      expect(out, isNot(contains('dev-456')));
      expect(out, contains('"eps": 12'));
    });

    test('key= origin_device_id eaten, neighbour survives', () {
      final out = LogRedaction.redact('origin_device_id=dev-789 next=1');
      expect(out, isNot(contains('dev-789')));
      expect(out, contains('next=1'));
    });

    test('JSON fencing_token quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"fencing_token": "fence-abc", "eps": 12}',
      );
      expect(out, isNot(contains('fence-abc')));
      expect(out, contains('"eps": 12'));
    });

    test('map dump fencing_token eaten, neighbour survives', () {
      final out = LogRedaction.redact('{fencing_token: fence-def, eps: 12}');
      expect(out, isNot(contains('fence-def')));
      expect(out, contains('eps: 12'));
    });

    test('prose device_id without separator survives', () {
      const s = 'device_id is a storage key name';
      expect(LogRedaction.redact(s), s);
    });

    test('lease_id neighbour key survives', () {
      final out = LogRedaction.redact('{lease_id: lease-1, eps: 12}');
      expect(out, contains('lease-1'));
      expect(out, contains('eps: 12'));
    });
  });
}
