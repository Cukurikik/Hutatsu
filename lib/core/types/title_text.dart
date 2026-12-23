/// Title text folding (swarm siklus 30 RB6: daun murni supaya
/// core/privacy dan merge metadata tidak mengimpor core/models
/// hanya untuk dua fungsi teks ini; media_item re-export supaya
/// importir lama tidak berubah).
library;

/// Accented letters folded to their plain form. Stripping non-alphanumerics
/// DELETES an accent rather than folding it, so "Pokémon" became `pokmon` and
/// could never equal a source's "Pokemon" (`pokemon`) — the same title, never
/// matching. Only the Latin-1 range that actually shows up in titles.
const Map<String, String> _foldedLetters = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ā': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ø': 'o',
  'ō': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ñ': 'n',
  'ç': 'c',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};

/// Fullwidth Latin letters/digits folded to plain ASCII (`Ｔｉｔｌｅ １２３`
/// reads as `Title 123`): a source spelling a title or genre in fullwidth
/// Latin is spelling the same words, not different ones. Only the
/// fullwidth Latin/digit blocks fold; kana, kanji and hangul pass through
/// untouched.
String foldFullwidthLatin(String s) => String.fromCharCodes(
      s.runes.map(
        (r) => switch (r) {
          >= 0xff21 && <= 0xff3a => r - 0xff21 + 0x61,
          >= 0xff41 && <= 0xff5a => r - 0xff41 + 0x61,
          >= 0xff10 && <= 0xff19 => r - 0xff10 + 0x30,
          _ => r,
        },
      ),
    );

/// Lowercase + strip non-letter/number characters, for tolerant title matching.
///
/// Three things happen before the strip, all for the same reason: the strip
/// DELETES what it doesn't understand, which silently turns a title into
/// something that can never equal the same title written slightly differently.
///
///  - `&` is spelled out, because sources write it both ways ("Above & Below"
///    vs "Above and Below"); dropping it gives `abovebelow` vs `aboveandbelow`.
///  - Accents are folded (see [_foldedLetters]); dropping them gives `pokmon`.
///  - Fullwidth Latin is folded (see [foldFullwidthLatin]); without it
///    `Ｔｉｔｌｅ` and `Title` are different identities.
String normalizeTitle(String s) {
  var out =
      foldFullwidthLatin(s).toLowerCase().replaceAll(RegExp(r'[&＆﹠]'), 'and');
  _foldedLetters.forEach((accented, plain) {
    if (out.contains(accented)) out = out.replaceAll(accented, plain);
  });
  return out.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');
}
