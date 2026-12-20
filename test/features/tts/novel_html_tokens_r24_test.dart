// R24 karakterisasi tokenizeNovelHtml (tts): tokenizer HTML
// novel sebelumnya hanya teruji tidak langsung lewat
// sentence_split. Dipin langsung: script/style dibuang
// termasuk tak tertutup, flag bold/italic per run, entitas
// bernama/numerik/hex, referensi rusak dibiarkan apa adanya
// (bukan crash), dan beda </p> vs <br>.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/tts/novel_html_tokens.dart';

List<(String, bool, bool)> _texts(String html) => [
  for (final t in tokenizeNovelHtml(html))
    if (!t.isBreak) (t.text, t.bold, t.italic),
];

void main() {
  test('script/style content never reaches tokens, even unclosed', () {
    expect(
      _texts(
        '<p>Before</p><script>alert("x")</script>'
        '<style>.a{color:red}</style>After',
      ),
      [('Before', false, false), ('After', false, false)],
    );
    expect(_texts('Keep<script>var x = "leak";'), [
      ('Keep', false, false),
    ]);
    expect(_texts('Keep<style>.x{}'), [('Keep', false, false)]);
  });

  test('bold/italic flags follow nesting and close tags', () {
    expect(
      _texts('plain <b>bold <i>both</i> bold</b> <em>ital</em> end'),
      [
        ('plain ', false, false),
        ('bold ', true, false),
        ('both', true, true),
        (' bold', true, false),
        (' ', false, false),
        ('ital', false, true),
        (' end', false, false),
      ],
    );
    expect(_texts('<strong>S</strong>'), [('S', true, false)]);
  });

  test('named, decimal and hex entities decode', () {
    expect(
      _texts('Fish &amp; Chips &lt;3 &quot;hi&quot; it&rsquo;s &#8212; &#x2014;'),
      [('Fish & Chips <3 "hi" it’s — —', false, false)],
    );
    expect(_texts('a&nbsp;b&hellip;'), [('a b…', false, false)]);
  });

  test('unknown or out-of-range references stay literal, no crash', () {
    expect(_texts('&unknown; &#99999999; &#x110000;'), [
      ('&unknown; &#99999999; &#x110000;', false, false),
    ]);
  });

  test('</p> is a paragraph break, <br> is a soft break', () {
    final tokens = tokenizeNovelHtml('One<br>Two</p>Three<br/>Four');
    expect(
      tokens.map((t) => t.isBreak ? (t.paragraphBreak ? 'P' : 'br') : t.text),
      ['One', 'br', 'Two', 'P', 'Three', 'br', 'Four'],
    );
  });

  test('unknown tags are stripped, their text is kept', () {
    expect(
      _texts('<div class="x"><span>Inner</span> tail</div>'),
      [('Inner tail', false, false)],
    );
    expect(tokenizeNovelHtml(''), isEmpty);
    expect(tokenizeNovelHtml('<p></p>'), hasLength(1),
        reason: 'hanya token break paragraf, tanpa teks kosong');
  });
}
