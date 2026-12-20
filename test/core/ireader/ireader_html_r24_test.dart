// R24 karakterisasi sanitizeIReaderChapterHtml +
// IReaderSourceInfo.withNsfw: sanitizer sebelumnya hanya
// teruji lewat provider + cap. Dipin langsung: blok aktif
// dibuang beserta isinya, handler on* dan URL berbahaya
// (quoted maupun unquoted) dicabut, style inline dicabut,
// markup baca sah dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ireader/ireader_html.dart';
import 'package:hutatsu/core/ireader/ireader_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('active blocks are removed with their content', () {
    const html = '<p>Keep</p><script>alert(1)</script>'
        '<iframe src="https://evil.example"></iframe>'
        '<style>.x{}</style><svg><a>hit</a></svg><p>Tail</p>';
    expect(sanitizeIReaderChapterHtml(html), '<p>Keep</p><p>Tail</p>');
  });

  test('event handlers and inline styles are stripped, text kept', () {
    const html = '<p onclick="steal()" style="display:none">Text</p>'
        "<img src='https://img.example/a.png' onerror='x()'>";
    final out = sanitizeIReaderChapterHtml(html);
    expect(out, '<p>Text</p><img src=\'https://img.example/a.png\'>');
  });

  test('dangerous URL schemes are removed quoted and unquoted', () {
    const html = '<a href="javascript:alert(1)">a</a>'
        '<a href=javascript:alert(2)>b</a>'
        "<a href=' data:text/html;base64,AAAA'>c</a>"
        '<a href="https://example.com/ch/2">next</a>';
    final out = sanitizeIReaderChapterHtml(html);
    expect(out, isNot(contains('javascript:')));
    expect(out, isNot(contains('data:text')));
    expect(out, contains('href="https://example.com/ch/2"'));
    expect(out, contains('>a</a>'));
  });

  test('ordinary reader markup passes through unchanged', () {
    const html = '<h2>Chapter 1</h2><p>It <em>was</em> <b>dark</b>.</p>'
        '<blockquote>Quote</blockquote>';
    expect(sanitizeIReaderChapterHtml(html), html);
    expect(sanitizeIReaderChapterHtml(''), '');
  });

  test('withNsfw copies every field, changing only the flag', () {
    const info = IReaderSourceInfo(
      id: EntityNumericId(7),
      name: 'Novel Source',
      lang: 'id',
      baseUrl: BaseUrl('https://example.com'),
      pkg: 'com.example.novel',
      nsfw: false,
      headers: {'Referer': 'https://example.com/'},
      version: '1.2.3',
      versionCode: 45,
    );
    final flagged = info.withNsfw(true);
    expect(flagged.nsfw, isTrue);
    expect(flagged.id, info.id);
    expect(flagged.name, info.name);
    expect(flagged.lang, info.lang);
    expect(flagged.baseUrl, info.baseUrl);
    expect(flagged.pkg, info.pkg);
    expect(flagged.headers, info.headers);
    expect(flagged.version, info.version);
    expect(flagged.versionCode, info.versionCode);
    expect(info.nsfw, isFalse, reason: 'asli tidak berubah');
  });
}
