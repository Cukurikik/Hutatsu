import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin218 viewerId box key', () {
    test('map dump viewerId tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{viewerId: 987654321, eps=12}',
      );
      expect(out, isNot(contains('987654321')));
      expect(out, contains('viewerId: <redacted>'));
      expect(out, contains('eps=12'));
    });

    test('JSON viewerId tidak bocor', () {
      final out = LogRedaction.redact(
        '{"viewerId": 987654321, "state": "xyz"}',
      );
      expect(out, isNot(contains('987654321')));
      expect(out, contains('"viewerId": <redacted>'));
    });

    test('viewerId= tidak bocor', () {
      final out = LogRedaction.redact(
        'tracker viewerId=987654321 selesai',
      );
      expect(out, isNot(contains('987654321')));
      expect(out, contains('viewerId=<redacted>'));
    });

    test('prosa viewerId tanpa nilai persis selamat', () {
      expect(
        LogRedaction.redact('viewerId rotation scheduled'),
        'viewerId rotation scheduled',
      );
    });
  });
}
