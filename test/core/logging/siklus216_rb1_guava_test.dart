import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin216 displayName box key', () {
    test('map dump displayName tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{displayName: NamaRahasiaKu, viewerId: 12345}',
      );
      expect(out, isNot(contains('NamaRahasiaKu')));
      expect(out, contains('displayName: <redacted>'));
      expect(out, contains('viewerId: <redacted>'));
    });

    test('JSON displayName tidak bocor', () {
      final out = LogRedaction.redact(
        '{"displayName": "Nama Global Rahasia", "state": "xyz"}',
      );
      expect(out, isNot(contains('Nama Global Rahasia')));
      expect(out, contains('"displayName": <redacted>'));
    });

    test('displayName multi kata dan displayName= tidak bocor', () {
      final out = LogRedaction.redact(
        'discord displayName: Nama Panjang Sekali eps=12 '
        'displayName=akunlain_77 selesai',
      );
      expect(out, isNot(contains('Nama Panjang Sekali')));
      expect(out, isNot(contains('akunlain_77')));
      expect(out, contains('eps=12'));
    });

    test('prosa displayName tanpa nilai persis selamat', () {
      expect(
        LogRedaction.redact('displayName rotation scheduled'),
        'displayName rotation scheduled',
      );
      expect(
        LogRedaction.redact('displayName field is required'),
        'displayName field is required',
      );
    });
  });
}
