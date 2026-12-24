import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin207 searchQuery subtitle name details AY79 residual', () {
    test('baris presence discord name berkutip details multi-kata', () {
      final out = LogRedaction.redact(
        '[discord] sending presence type=3 '
        'name="Judul Dewasa Contoh" details=Episode 12 Spesial '
        'start=123 end=456',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('Episode 12 Spesial')));
      expect(out, contains('type=3'));
      expect(out, contains('start=123'));
      expect(out, contains('end=456'));
    });

    test('name JSON colon dan searchQuery = multi-kata tidak bocor', () {
      final out = LogRedaction.redact(
        '{"name":"Judul Dewasa Contoh","id":3} '
        'searchQuery=kata kunci pribadi page=2',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('kata kunci')));
      expect(out, contains('"id":3'));
      expect(out, contains('page=2'));
    });

    test('subtitle berkutip tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        'subtitle="Teks Subtitle Pribadi" lang=id',
      );
      expect(out, isNot(contains('Teks Subtitle')));
      expect(out, contains('lang=id'));
    });

    test('enum satu kata kunci baru dan lama tetap persis', () {
      expect(
        LogRedaction.redact(
          '[boot] title=none name=none details=none results=12',
        ),
        '[boot] title=none name=none details=none results=12',
      );
    });
  });
}
