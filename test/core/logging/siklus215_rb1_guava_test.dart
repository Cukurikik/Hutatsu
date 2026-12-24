import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin215 viewerName/username box key', () {
    test('map dump viewerName tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{viewerName: NamaRahasiaKu, viewerId: 12345}',
      );
      expect(out, isNot(contains('NamaRahasiaKu')));
      expect(out, contains('viewerName: <redacted>'));
      expect(out, contains('viewerId: <redacted>'));
    });

    test('JSON username tidak bocor', () {
      final out = LogRedaction.redact(
        '{"username": "akun.rahasia_99", "state": "xyz"}',
      );
      expect(out, isNot(contains('akun.rahasia_99')));
      expect(out, contains('"username": <redacted>'));
    });

    test('viewerName multi kata dan username= tidak bocor', () {
      final out = LogRedaction.redact(
        'tracker viewerName: Nama Panjang Sekali eps=12 '
        'username=akunlain_77 selesai',
      );
      expect(out, isNot(contains('Nama Panjang Sekali')));
      expect(out, isNot(contains('akunlain_77')));
      expect(out, contains('eps=12'));
    });

    test('prosa viewerName/username tanpa nilai persis selamat', () {
      expect(
        LogRedaction.redact('viewerName rotation scheduled'),
        'viewerName rotation scheduled',
      );
      expect(
        LogRedaction.redact('username field is required'),
        'username field is required',
      );
    });
  });
}
