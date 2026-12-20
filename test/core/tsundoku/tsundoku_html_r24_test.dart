// R24 karakterisasi sanitizeTsundokuChapterHtml: sanitizer
// sebelumnya hanya teruji lewat provider + cap. Dipin
// langsung: blok aktif dibuang beserta isinya, handler on*
// dicabut, URL berbahaya quoted dicabut, style inline quoted
// dicabut, markup baca sah dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_html.dart';

void main() {
  test('active blocks are removed with their content', () {
    const html = '<p>Keep</p><script>alert(1)</script>'
        '<form action="https://evil.example"><input></form>'
        '<style>.x{}</style><p>Tail</p>';
    expect(sanitizeTsundokuChapterHtml(html), '<p>Keep</p><p>Tail</p>');
  });

  test('event handlers and quoted inline styles are stripped', () {
    const html = '<p onclick="steal()" style="display:none">Text</p>'
        "<img src='https://img.example/a.png' onerror='x()'>";
    final out = sanitizeTsundokuChapterHtml(html);
    expect(out, '<p>Text</p><img src=\'https://img.example/a.png\'>');
  });

  test('quoted dangerous URL schemes are removed, https kept', () {
    const html = '<a href="javascript:alert(1)">a</a>'
        "<a href=' vbscript:msgbox(1)'>b</a>"
        '<a href="https://example.com/ch/2">next</a>';
    final out = sanitizeTsundokuChapterHtml(html);
    expect(out, isNot(contains('javascript:')));
    expect(out, isNot(contains('vbscript:')));
    expect(out, contains('href="https://example.com/ch/2"'));
    expect(out, contains('>a</a>'));
  });

  test('ordinary reader markup passes through unchanged', () {
    const html = '<h2>Chapter 1</h2><p>It <em>was</em> <b>dark</b>.</p>'
        '<blockquote>Quote</blockquote>';
    expect(sanitizeTsundokuChapterHtml(html), html);
    expect(sanitizeTsundokuChapterHtml(''), '');
  });

  test('cap is exactly 4 MiB and oversize throws, at-cap passes', () {
    expect(kTsundokuChapterHtmlCap, 4 * 1024 * 1024);
    expect(
      sanitizeTsundokuChapterHtml('x' * kTsundokuChapterHtmlCap).length,
      kTsundokuChapterHtmlCap,
    );
    expect(
      () => sanitizeTsundokuChapterHtml('x' * (kTsundokuChapterHtmlCap + 1)),
      throwsFormatException,
    );
  });
}
