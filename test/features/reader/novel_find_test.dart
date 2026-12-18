import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/reader/novel_find.dart';

void main() {
  group('novelPlainText', () {
    test('block tags become newlines, inline tags vanish', () {
      expect(
        novelPlainText('<p>Hello <b>brave</b> world.</p><p>Second.</p>'),
        'Hello brave world.\n\nSecond.',
      );
    });

    test('script and style bodies are dropped whole', () {
      expect(
        novelPlainText(
          '<style>.x{color:red}</style><p>Real</p>'
          '<script>var secret = 1;</script>',
        ),
        'Real',
      );
    });

    test('entities decode, including numeric', () {
      expect(
        novelPlainText('Fish &amp; chips &mdash; &#8220;yes&#x201D; &nbsp;ok'),
        'Fish & chips — “yes”  ok',
      );
    });

    test('invalid numeric entity becomes a space, never throws', () {
      expect(novelPlainText('a&#99999999;b'), 'a b');
    });
  });

  group('findInChapter', () {
    test('case-insensitive, offsets address the original text', () {
      const text = 'The Dragon slept. A dragon woke.';
      final matches = findInChapter(text, 'DRAGON');
      expect(matches.length, 2);
      expect(text.substring(matches[0].offset, matches[0].offset + 6),
          'Dragon');
      expect(text.substring(matches[1].offset, matches[1].offset + 6),
          'dragon');
      expect(matches[0].fraction, closeTo(4 / text.length, 0.001));
    });

    test('diacritic-folded query finds accented text and vice versa', () {
      const text = 'Le café était fermé. Un cafe ouvert.';
      expect(findInChapter(text, 'cafe').length, 2);
      expect(findInChapter(text, 'café').length, 2);
      expect(findInChapter('naïve façade', 'naive').length, 1);
    });

    test('short or blank queries match nothing', () {
      expect(findInChapter('hello world', 'h'), isEmpty);
      expect(findInChapter('hello world', '  '), isEmpty);
      expect(findInChapter('', 'hello'), isEmpty);
    });

    test('matches do not overlap', () {
      expect(findInChapter('aaaa', 'aa').length, 2);
    });

    test('results are capped', () {
      final text = 'ab ' * 500;
      expect(findInChapter(text, 'ab').length, novelFindMaxResults);
    });

    test('snippet carries context and ellipses when cut', () {
      final text = '${'x' * 100} needle ${'y' * 100}';
      final match = findInChapter(text, 'needle').single;
      expect(match.snippet, startsWith('…'));
      expect(match.snippet, endsWith('…'));
      expect(match.snippet, contains('needle'));
    });

    test('RTL text is searchable as-is', () {
      const text = 'ذهب الولد إلى السوق ثم عاد الولد';
      expect(findInChapter(text, 'الولد').length, 2);
    });
  });

  group('findInPages', () {
    test('matches carry their page index', () {
      final matches = findInPages(
        ['first page text', 'the dragon here', 'dragon again'],
        'dragon',
      );
      expect(matches.map((m) => m.pageIndex), [1, 2]);
      expect(matches.first.fraction, 0.5);
      expect(matches.last.fraction, 1.0);
    });

    test('global cap applies across pages', () {
      final pages = List.filled(10, 'ab ' * 100);
      expect(findInPages(pages, 'ab').length, novelFindMaxResults);
    });
  });

  group('foldForFind', () {
    test('is index-preserving for Latin text', () {
      const input = 'Café Über Ñandú Œuvre';
      expect(foldForFind(input).length, input.length);
      expect(foldForFind(input), 'cafe uber nandu ouvre');
    });
  });
}
