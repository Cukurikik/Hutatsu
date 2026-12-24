import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin206 title/query/search bentuk colon JSON map AY79 residual', () {
    test('JSON berkutip colon tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{"title":"Judul Dewasa Contoh","id":3}',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, contains('"id":3')); 
    });

    test('map Dart colon tanpa kutip multi-kata tidak bocor', () {
      final out = LogRedaction.redact(
        '{title: Judul Dewasa Contoh, id: 3}',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, contains('id: 3')); 
    });

    test('query JSON dan title colon berhenti sebelum tetangga', () {
      final out = LogRedaction.redact(
        '"query": "kata kunci pribadi", "page": 2 title: Judul Saya eps=12',
      );
      expect(out, isNot(contains('kata kunci')));
      expect(out, isNot(contains('Judul Saya')));
      expect(out, contains('"page": 2'));
      expect(out, contains('eps=12')); 
    });

    test('enum satu kata dan bentuk = lama tetap persis', () {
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
