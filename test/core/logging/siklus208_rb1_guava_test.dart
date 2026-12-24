import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin208 judul berkutip tanpa kunci + sinonim field AY79', () {
    test('matcher for/trying berkutip tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        'src1 search THREW for "kata kunci pribadi": boom '
        'src1 -> 3 results for "Judul Dewasa Contoh" '
        'src1 nothing for "Judul Dewasa", trying "Alias Rahasia"',
      );
      expect(out, isNot(contains('kata kunci')));
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('Alias Rahasia')));
      expect(out, contains('3 results'));
      expect(out, contains('boom'));
    });

    test('MATCHED panah dan REJECTED best was tidak bocor', () {
      final out = LogRedaction.redact(
        'src1 MATCHED "Judul Dewasa" -> "Judul Hasil Rahasia" '
        '[zmode] src1 REJECTED "Judul Dewasa" '
        '(best was: Judul Lain Rahasia)',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('Judul Hasil')));
      expect(out, isNot(contains('Judul Lain')));
      expect(out, contains('MATCHED'));
      expect(out, contains('REJECTED'));
    });

    test('sinonim field nyata show/episode/chapterTitle teredaksi', () {
      final out = LogRedaction.redact(
        '{showTitle: Judul Dewasa Contoh, episodeTitle: Episode Rahasia, '
        'chapterTitle: "Bab Rahasia", quality: hd, page: 2}',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('Episode Rahasia')));
      expect(out, isNot(contains('Bab Rahasia')));
      expect(out, contains('quality: hd'));
      expect(out, contains('page: 2'));
    });

    test('enum dan best was none tetap persis', () {
      expect(
        LogRedaction.redact(
          '[boot] title=none showTitle=none results=12 '
          '(best was: none)',
        ),
        '[boot] title=none showTitle=none results=12 '
        '(best was: none)',
      );
    });
  });
}
