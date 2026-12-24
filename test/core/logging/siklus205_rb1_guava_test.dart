import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin205 judul tanpa kutip multi-kata AY79 residual', () {
    test('title tanpa kutip di akhir baris tidak bocor', () {
      final out = LogRedaction.redact(
        '[tv-home] _play sourceId=abc url=https://x.example/v '
        'title=Judul Dewasa Contoh Sekali',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, contains('sourceId=abc'));
      expect(out, contains('title=<redacted>'));
    });

    test('title tanpa kutip berhenti sebelum kunci tetangga', () {
      final out = LogRedaction.redact(
        'detail title=Judul Saya eps=12 type=anime',
      );
      expect(out, isNot(contains('Judul Saya')));
      expect(out, contains('eps=12'));
      expect(out, contains('type=anime'));
    });

    test('search dan query tanpa kutip multi-kata tidak bocor', () {
      final out = LogRedaction.redact(
        'search=kata kunci pribadi results=3 query=halo dunia -> ok',
      );
      expect(out, isNot(contains('kata kunci')));
      expect(out, isNot(contains('halo dunia')));
      expect(out, contains('results=3'));
      expect(out, contains('-> ok'));
    });

    test('enum satu kata dan berkutip lama tetap persis', () {
      expect(
        LogRedaction.redact('[boot] title=none results=12 session expired'),
        '[boot] title=none results=12 session expired',
      );
      expect(
        LogRedaction.redact('title="Sudah Berkutip" eps=1'),
        'title=<redacted> eps=1',
      );
    });
  });
}
