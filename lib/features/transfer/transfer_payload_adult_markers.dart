part of 'transfer_payload.dart';

/// Genre/category/type names that are adult content by
/// themselves. A row claiming `isAdult: false` while carrying
/// one of these does not enter a Kids bucket: the explicit
/// marker is stronger evidence than the flag a peer chose to
/// send.
/// Strong markers matched as substrings of the normalized name
/// (lowercase, every separator/space removed), so compounds a
/// provider really emits (`AdultAnimation`, `animehentai`,
/// `ExplicitContent`, `animeadult`), spaced-out spellings
/// (`h e n t a i`, `a d u l t animation`) and letter padding
/// past the cleaning cap (`xxxx...Hentai`) are all caught by
/// the same rule, at any position in the list or string.
const List<String> _adultMarkerSubstrings = [
  'hentai',
  'ecchi',
  'erotic',
  'sexual',
  'nudity',
  'lewd',
  'porn',
  'nsfw',
  'explicit',
  'adult',
  'r18',
  '18plus',
  // Indonesian / provider vocabulary for the same class.
  'dewasa',
  'hardcore',
  'softcore',
  'smutty',
  // Compounds providers emit without a separator
  // (`SexComedy`, `SexAnimation`, `SmutAnime`,
  // `MatureAnimation`): substring, not whole-token, with the
  // innocent names below removed first (`Sussex`,
  // `Middlesex`, `immature` stay innocent).
  'sex',
  'smut',
  'mature',
  'xrated',
];

/// Innocent names that merely contain a strong marker as a
/// substring. `Young Adult` is a legitimate non-adult genre
/// (in every spelling: `YoungAdult`, `young-adult fiction`,
/// `Young Adult Animation`), and `adulthood`/`adulting` are
/// life-stage themes, not adult-content classifications. They
/// are removed before the substring scan, so a real marker
/// beside them (`Young Adult Hentai`) is still caught.
const List<String> _innocentMarkerNames = [
  'youngadult',
  'adulthood',
  'adulting',
  // `asexual` merely contains `sexual`; it is an orientation
  // theme, not a sexual-content classification. A real marker
  // beside it (`Asexual Hentai`) is still caught.
  'asexual',
  // Place names and ordinary words that merely contain `sex`:
  // `Sussex`/`Middlesex`/`Essex`/`Wessex` are counties, a
  // `sextet` is music, a `sextant` is navigation.
  'sussex',
  'middlesex',
  'essex',
  'wessex',
  'sextet',
  'sextant',
  'sextuple',
  // `sexample` is `s` + `example` (the scheme-boundary artifact
  // spelling), not a sex marker; a real marker beside it
  // (`SexampleHentai`) is still caught.
  'sexample',
  // Life-stage words that merely contain `mature`:
  // `immature`/`premature` themes are not a Mature rating.
  'immature',
  'premature',
  'maturation',
];

/// Diacritic and homoglyph folds applied before any adult scan,
/// so a marker respelled with accents (`h\u00e9nta\u00ef`),
/// combining marks, or Cyrillic/Greek lookalike letters
/// (`h\u0435nt\u0430i`) reads as the plain spelling. Keys are
/// the ASCII replacement; values list every folded character.
const Map<String, String> _markerFoldGroups = {
  'a':
      '\u00e0\u00e1\u00e2\u00e3\u00e4\u00e5\u0101\u0103\u0105\u01ce'
      '\u0201\u0203\u1ea1\u1ea3\u1ea5\u1ea7\u1ea9\u1eab\u1ead'
      '\u1eaf\u1eb1\u1eb3\u1eb5\u1eb7\u0430\u03b1',
  'ae': '\u00e6',
  'b': '\u0432',
  'c': '\u00e7\u0107\u0109\u010b\u010d\u0441',
  'd': '\u010f\u0111\u00f0\u0501',
  'e':
      '\u00e8\u00e9\u00ea\u00eb\u0113\u0115\u0117\u0119\u011b'
      '\u01dd\u0205\u0207\u1eb9\u1ebb\u1ebd\u1ebf\u1ec1\u1ec3'
      '\u1ec5\u1ec7\u0435\u0454\u03b5',
  'g': '\u011d\u011f\u0121\u0123',
  'h': '\u0125\u0127\u043d\u04bb',
  'i':
      '\u00ec\u00ed\u00ee\u00ef\u0129\u012b\u012d\u012f\u0131'
      '\u01d0\u0209\u020b\u1ecb\u1ec9\u0456\u03b9',
  'ij': '\u0133',
  'j': '\u0135\u0458',
  'k': '\u0137\u043a\u03ba',
  'l': '\u013a\u013c\u013e\u0140\u0142',
  'm': '\u043c',
  'n': '\u00f1\u0144\u0146\u0148',
  'o':
      '\u00f2\u00f3\u00f4\u00f5\u00f6\u00f8\u014d\u014f\u0151'
      '\u01d2\u020d\u020f\u1ecd\u1ecf\u1ed1\u1ed3\u1ed5\u1ed7'
      '\u1ed9\u1edb\u1edd\u1edf\u1ee1\u1ee3\u01a1\u043e\u03bf',
  'oe': '\u0153',
  'p': '\u0440\u03c1',
  'r': '\u0155\u0157\u0159',
  's': '\u015b\u015d\u015f\u0161\u0219\u0455\u017f',
  'ss': '\u00df',
  't': '\u0163\u0165\u0167\u021b\u0442\u03c4',
  'th': '\u00fe',
  'u':
      '\u00f9\u00fa\u00fb\u00fc\u0169\u016b\u016d\u016f\u0171'
      '\u0173\u01d4\u0215\u0217\u1ee5\u1ee7\u1ee9\u1eeb\u1eed'
      '\u1eef\u1ef1\u01b0',
  'x': '\u0445\u03c7',
  'y': '\u00fd\u00ff\u0177\u0443',
  'z': '\u017a\u017c\u017e',
};

final Map<int, String> _markerFoldRunes = {
  for (final entry in _markerFoldGroups.entries)
    for (final rune in entry.value.runes) rune: entry.key,
};

/// Small-capital and letterlike spellings folded to plain ASCII
/// (\u029C\u1D07\u0274\u1D1B\u1D00\u026A reads as `hentai`).
const Map<int, String> _smallCapsFold = {
  0x1d00: 'a',
  0x0299: 'b',
  0x1d04: 'c',
  0x1d05: 'd',
  0x1d07: 'e',
  0xa730: 'f',
  0x0262: 'g',
  0x029c: 'h',
  0x026a: 'i',
  0x1d0a: 'j',
  0x1d0b: 'k',
  0x029f: 'l',
  0x1d0d: 'm',
  0x0274: 'n',
  0x1d0f: 'o',
  0x1d18: 'p',
  0xa7af: 'q',
  0x0280: 'r',
  0xa731: 's',
  0x1d1b: 't',
  0x1d1c: 'u',
  0x1d20: 'v',
  0x1d21: 'w',
  0x028f: 'y',
  0x1d22: 'z',
  0x210e: 'h',
  0x212c: 'b',
  0x2130: 'e',
  0x2131: 'f',
  0x210b: 'h',
  0x2110: 'i',
  0x2112: 'l',
  0x2133: 'm',
  0x211b: 'r',
  0x212f: 'e',
  0x210a: 'g',
  0x2134: 'o',
  0x212d: 'c',
  0x210c: 'h',
  0x2111: 'i',
  0x211c: 'r',
  0x2128: 'z',
};

/// Folds decorated Unicode letters/digits (mathematical
/// alphanumeric blocks, circled / parenthesized / squared
/// letters, circled digits, small capitals) to plain ASCII,
/// so a marker respelled with them reads as the plain spelling.
/// Returns null when [rune] is not a decorated form.
String? _decoratedFold(int rune) {
  final small = _smallCapsFold[rune];
  if (small != null) return small;
  // Circled, parenthesized, squared, and negative forms: each
  // block is 26 letters in alphabetical order.
  for (final start in const [
    0x24b6, // circled capitals
    0x24d0, // circled small
    0x249c, // parenthesized small
    0x1f150, // negative circled capitals
    0x1f130, // squared capitals
    0x1f170, // negative squared capitals
  ]) {
    if (rune >= start && rune < start + 26) {
      return String.fromCharCode(0x61 + rune - start);
    }
  }
  // Mathematical alphanumeric blocks: 26 capitals + 26 small.
  for (final start in const [
    0x1d400,
    0x1d434,
    0x1d468,
    0x1d49c,
    0x1d4d0,
    0x1d504,
    0x1d538,
    0x1d56c,
    0x1d5a0,
    0x1d5d4,
    0x1d608,
    0x1d63c,
    0x1d670,
  ]) {
    if (rune >= start && rune < start + 52) {
      return String.fromCharCode(0x61 + (rune - start) % 26);
    }
  }
  // Regional indicator symbols (the S/E/X indicators read as
  // `sex`): each block is 26 letters in alphabetical order.
  if (rune >= 0x1f1e6 && rune <= 0x1f1ff) {
    return String.fromCharCode(0x61 + rune - 0x1f1e6);
  }
  // Decimal digits in other scripts (Arabic-Indic, Devanagari,
  // Thai, ...) fold to plain digits, so an 18 in those digits
  // before the CJK prohibited marker reads as `18` plus that
  // marker. Each block is ten digits in order.
  for (final start in const [
    0x0660, // Arabic-Indic
    0x06f0, // Extended Arabic-Indic
    0x07c0, // NKo
    0x0966, // Devanagari
    0x09e6, // Bengali
    0x0a66, // Gurmukhi
    0x0ae6, // Gujarati
    0x0b66, // Oriya
    0x0be6, // Tamil
    0x0c66, // Telugu
    0x0ce6, // Kannada
    0x0d66, // Malayalam
    0x0e50, // Thai
    0x0ed0, // Lao
    0x0f20, // Tibetan
    0x1040, // Myanmar
    0x1090, // Myanmar Shan
    0x17e0, // Khmer
    0x1810, // Mongolian
    0x1946, // Limbu
    0x19d0, // New Tai Lue
    0x1a80, // Tai Tham Hora
    0x1a90, // Tai Tham Tham
    0x1b50, // Balinese
    0x1bb0, // Sundanese
    0x1c40, // Lepcha
    0x1c50, // Ol Chiki
    0xa620, // Vai
    0xa8d0, // Saurashtra
    0xa900, // Kayah Li
    0xa9d0, // Javanese
    0xa9f0, // Myanmar Tai Laing
    0xaa50, // Cham
    0xabf0, // Meetei Mayek
  ]) {
    if (rune >= start && rune < start + 10) return '${rune - start}';
  }
  if (rune == 0x24ea) return '0'; // circled zero
  for (final start in const [0x2460, 0x2474, 0x2488]) {
    if (rune >= start && rune < start + 20) return '${rune - start + 1}';
  }
  for (final start in const [0x2776, 0x2780, 0x278a]) {
    if (rune >= start && rune < start + 10) return '${rune - start + 1}';
  }
  if (rune >= 0x1d7ce && rune <= 0x1d7ff) {
    return '${(rune - 0x1d7ce) % 10}'; // mathematical digits
  }
  return null;
}

/// Lowercases and folds fullwidth forms, diacritics, combining
/// marks, and common Cyrillic/Greek homoglyphs to plain ASCII,
/// so every adult scan below sees one canonical spelling. The
/// leetspeak symbols `@`/`$` fold to `a`/`s` here; digit
/// leetspeak is handled as a scan variant in [_adultMarkerName]
/// because real markers (`r18`, `18plus`) contain digits.
String _foldMarkerText(String value) {
  // Percent-encoded spellings (`%68%65%6E%74%61%69` in an
  // identity or URL field, double-encoded included) decode
  // before scanning; an invalid escape keeps the raw text.
  var text = value;
  for (var i = 0; i < 3 && text.contains('%'); i++) {
    try {
      final decoded = Uri.decodeComponent(text);
      if (decoded == text) break;
      text = decoded;
    } on FormatException {
      break;
    } on ArgumentError {
      break;
    }
  }
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final decorated = _decoratedFold(rune);
    if (decorated != null) {
      buffer.write(decorated);
      continue;
    }
    if (rune >= 0x0300 && rune <= 0x036f) continue; // combining mark
    // Zero-width, bidi/format controls, soft hyphen, and
    // variation selectors inserted inside a marker
    // (`18<ZWSP>\u7981`, `\u6210<ZWJ>\u4EBA`,
    // `\u6210<VS16>\u4EBA`) carry no meaning: drop them so
    // the marker reads as its plain spelling.
    if ((rune >= 0x200b && rune <= 0x200f) ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2060 && rune <= 0x2064) ||
        rune == 0xfeff ||
        rune == 0x00ad ||
        rune == 0x180e ||
        (rune >= 0xfe00 && rune <= 0xfe0f) ||
        (rune >= 0xe0100 && rune <= 0xe01ef)) {
      continue;
    }
    // Superscript/subscript digits (`\u00B9\u2078\u7981`
    // is `18\u7981`) fold to plain digits.
    if (rune == 0x2070 || rune == 0x2080) {
      buffer.write('0');
      continue;
    }
    if (rune == 0x00b9) {
      buffer.write('1');
      continue;
    }
    if (rune == 0x00b2) {
      buffer.write('2');
      continue;
    }
    if (rune == 0x00b3) {
      buffer.write('3');
      continue;
    }
    if (rune >= 0x2074 && rune <= 0x2079) {
      buffer.writeCharCode(0x34 + rune - 0x2074);
      continue;
    }
    if (rune >= 0x2081 && rune <= 0x2089) {
      buffer.writeCharCode(0x31 + rune - 0x2081);
      continue;
    }
    if (rune == 0x3000) {
      buffer.write(' ');
      continue;
    }
    if (rune >= 0xff01 && rune <= 0xff5e) {
      final ascii = rune - 0xfee0;
      buffer.writeCharCode(
        ascii >= 0x41 && ascii <= 0x5a ? ascii + 0x20 : ascii,
      );
      continue;
    }
    if (rune == 0x40) {
      buffer.write('a'); // @
      continue;
    }
    if (rune == 0x24) {
      buffer.write('s'); // $
      continue;
    }
    if (rune == 0x00a7) {
      buffer.write('s'); // section sign leetspeak
      continue;
    }
    final folded = _markerFoldRunes[rune];
    if (folded != null) {
      buffer.write(folded);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String _normalizeMarkerName(String value) =>
    _foldMarkerText(value).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Whether one marker value names adult content. The value may
/// be a string, a list of strings/maps at any position/length,
/// a single map (`genres: {name: Hentai}` — the shape some
/// providers emit, which string-list cleaning would silently
/// drop), or a map keyed by the marker itself
/// (`{hentai: true}`). Nesting past the payload depth cap is
/// treated as a marker: the gate fails closed rather than
/// recursing on a crafted row.
bool _adultMarkerName(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is List) {
    return value.any((item) => _adultMarkerName(item, depth + 1));
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (_adultMarkerName(entry.value, depth + 1)) return true;
      if (_adultMarkerName('${entry.key}', depth + 1) &&
          _flagTruthy(entry.value, depth + 1)) {
        return true;
      }
    }
    return false;
  }
  if (value is! String) return false;
  final folded = _foldMarkerText(value);
  // Strip a URL scheme only in its exact delimited form
  // (`http://` / `https://`): `https://example.com` must not
  // read as `httpsexamplecom` (a `sex` across the scheme
  // boundary), while a compound that merely starts with the
  // scheme letters (`HttpSexComedy`, `HttpsmutAnime`) or a
  // compound host (`http://sexcdn...`, `http://sexcomedy...`)
  // keeps every letter and is caught in full.
  var scanText = folded.trimLeft();
  if (scanText.startsWith('https://')) {
    scanText = scanText.substring('https://'.length);
  } else if (scanText.startsWith('http://')) {
    scanText = scanText.substring('http://'.length);
  }
  // CJK/Korean adult classifications normalization would erase:
  // `18\u7981` (18-and-over prohibited), `\u6210\u4EBA` (adult),
  // `18\u6B73\u4EE5\u4E0A` (18 and over), and Korean
  // `\uC131\uC778` (adult). Other-script digits already folded
  // to plain digits above, so they read as `18` here too.
  final cjkCompact = scanText.replaceAll(
    RegExp(r'[^a-z0-9\u7981\u6210\u4EBA\u6B72\u6B73\u4EE5\u4E0A\uC131\uC778]'),
    '',
  );
  if (cjkCompact.contains('18\u7981') ||
      cjkCompact.contains('\u6210\u4EBA') ||
      cjkCompact.contains('18\u6B73') ||
      cjkCompact.contains('18\u6B72') ||
      cjkCompact.contains('\uC131\uC778')) {
    return true;
  }
  final tokens = scanText
      .split(RegExp(r'[^a-z0-9+]+'))
      .where((token) => token.isNotEmpty);
  // Whole-token markers that are not safe as substrings
  // (`xxxHOLiC` is a real, non-adult title shape).
  if (tokens.any(
    (token) =>
        token == 'xxx' ||
        token == 'smut' ||
        // Whole token only: `Sussex`/`Middlesex` stay innocent.
        token == 'sex' ||
        token == 'mature' ||
        token == '18+' ||
        token == 'r18+',
  )) {
    return true;
  }
  final normalized = scanText.replaceAll(RegExp(r'[^a-z0-9]'), '');
  // Leetspeak respellings (`h3ntai`, `3cchi`, `s3xual`,
  // `nud1ty`) fold digits back to letters as extra scan
  // variants; `1` is tried as both `i` and `l`. The plain
  // spelling is always scanned too, so digit markers (`r18`)
  // keep working.
  String leetFold(String input, String one) => input
      .replaceAll('0', 'o')
      .replaceAll('1', one)
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't');
  // Symbol leetspeak as an extra variant only, so the plain
  // separators keep their meaning (`Young|Adult`, `(Action)`):
  // `\u20ACcchi`, `(cchi`, `nud|ty`, `nud!ty`, `l\u20ACwd`,
  // and `><` as `x` (`se><ual`, `s3></`).
  final symbolNormalized = scanText
      .replaceAll('><', 'x')
      .replaceAll('\u20AC', 'e')
      .replaceAll('(', 'e')
      .replaceAll('|', 'i')
      .replaceAll('!', 'i')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final variant in [
    normalized,
    leetFold(normalized, 'i'),
    leetFold(normalized, 'l'),
    symbolNormalized,
    leetFold(symbolNormalized, 'i'),
    leetFold(symbolNormalized, 'l'),
  ]) {
    var scanned = variant;
    for (final innocent in _innocentMarkerNames) {
      scanned = scanned.replaceAll(innocent, '');
    }
    // The symbol variant turns a separator into a letter
    // (`Young|Adult` -> `young i adult`); that spelling of the
    // innocent genre is removed too.
    scanned = scanned.replaceAll(RegExp(r'young[a-z]adult'), '');
    if (_adultMarkerSubstrings.any(scanned.contains)) return true;
  }
  return false;
}

/// Whether a raw adult-flag value is truthy in any spelling a
/// provider emits: `true`, a positive number, `true`/`yes`/
/// `on`/`1`, or any of those wrapped in a list/map.
bool _flagTruthy(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is bool) return value;
  // A negative sentinel (`adultsOnly: -1`) is unknown, not
  // safe: fail closed. Only an explicit zero is off.
  if (value is num) return !value.isFinite || value != 0;
  if (value is String) {
    final normalized = _normalizeMarkerName(value);
    return const {
          'true',
          'yes',
          '1',
          'on',
          'enabled',
          'enable',
          'y',
          't',
          'mature',
          'restricted',
          // Descriptor values providers emit for these flags
          // (`nudity: full`, `sexual: frequent`,
          // `erotic: present`, `isExplicit: graphic`, and the
          // genres-map form `{Ecchi: present}`).
          'present',
          'full',
          'frequent',
          'graphic',
          // Descriptor scale values (`nudity: strong`,
          // `sexual: severe`, `erotic: high`,
          // `isExplicit: some`).
          'strong',
          'severe',
          'high',
          'some',
          // More descriptor scale values (`nudity: moderate`,
          // `sexual: partial`, `erotic: pervasive`,
          // `isExplicit: intense`, `hasNudity: detected`).
          'moderate',
          'partial',
          'pervasive',
          'intense',
          'detected',
        }.contains(normalized) ||
        _adultMarkerName(value);
  }
  if (value is List) {
    return value.any((item) => _flagTruthy(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _flagTruthy(item, depth + 1));
  }
  return false;
}

/// Whether a raw `nsfw` value marks the row adult. The field
/// follows MyAnimeList semantics (`white` / `gray` / `black`),
/// so anything that is not an explicitly safe state is adult:
/// `black`, `gray`, `on`, `[true]`, and any other named state
/// a peer invents. Only `white`/`false`/`off`/`0` (and their
/// list-wrapped forms) are safe.
bool _nsfwFlagAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  // The field is present but carries no safe proof (`null`,
  // `[]`, `{}`, `''`): fail closed for a Kids bucket rather
  // than reading an absent state as a safe one.
  if (value == null) return true;
  if (value is bool) return value;
  // `nsfw: -1` is an unknown sentinel, not a safe state.
  if (value is num) return !value.isFinite || value != 0;
  if (value is String) {
    final normalized = _normalizeMarkerName(value);
    if (normalized.isEmpty) return true;
    return !const {
      'white',
      'false',
      'no',
      '0',
      'off',
      'safe',
      'none',
      'green',
      'clear',
    }.contains(normalized);
  }
  if (value is List) {
    return value.isEmpty ||
        value.any((item) => _nsfwFlagAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.isEmpty ||
        value.values.any((item) => _nsfwFlagAdult(item, depth + 1));
  }
  return true;
}

/// Whether a rating/classification string is a known adult
/// code in any spelling, consistently for every rating field
/// name (`rating`, `contentRating`, `ageRating`,
/// `maturityRating`, `maturity`, `classification`): `AO`,
/// `Rx`, bare `18`/`18+`, `Mature` (incl. `Mature 17+`),
/// `TV-MA`, `NC-17`, `R+`, `MA15+`, `CERO Z`, `X-rated` and
/// its reversed spellings (`Rated X`, `rated-x`, `X Rating`,
/// `X certificate`, `Certificate X`), the compounds `X18`,
/// `18R`, `AO18`, `Rx18`, and bare `R`/`X`.
/// Compared on the folded, separator-free form, so `TV - MA`,
/// `CERO-Z`, and fullwidth spellings count too.
bool _adultRatingCode(String value) {
  final folded = _foldMarkerText(value);
  final normalized = folded.replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (normalized.startsWith('mature') ||
      normalized.contains('tvma') ||
      normalized.contains('nc17') ||
      normalized.contains('ceroz') ||
      normalized.contains('ma15') ||
      normalized.contains('xrated') ||
      const {'ao', 'rx', '18', 'x', 'r'}.contains(normalized)) {
    return true;
  }
  final tokens = folded
      .split(RegExp(r'[^a-z0-9+]+'))
      .where((token) => token.isNotEmpty)
      .toList();
  // Reversed X forms as adjacent tokens, so an innocent word
  // that merely starts with `x` (`Rated Xylophone`) stays safe,
  // plus the separator-free compounds (`RatedX`, `XRating`,
  // `XCertificate`, `CertificateX`).
  for (var i = 0; i + 1 < tokens.length; i++) {
    if (const {
      'rated x',
      'x rating',
      'x certificate',
      'certificate x',
      'x certification',
      'certification x',
    }.contains('${tokens[i]} ${tokens[i + 1]}')) {
      return true;
    }
  }
  if (const {
    'ratedx',
    'xrating',
    'xcertificate',
    'certificatex',
    'xcertification',
    'certificationx',
  }.contains(normalized)) {
    return true;
  }
  return tokens.any(
    (token) => const {
      'ao',
      'rx',
      '18',
      '18+',
      'r+',
      'ma15+',
      'mature',
      // Compound adult codes, whole-token only.
      'x18',
      'x18+',
      '18r',
      'ao18',
      'ao18+',
      'rx18',
      'rx18+',
    }.contains(token),
  );
}

/// Whether a raw age-rating value (`contentRating`,
/// `ageRating`, `minimumAge`, ...) puts the row at 18 or
/// over: a number >= 18, or a string naming an age in
/// 18..99 (`18`, `18+`, `R18+`, `ages 18 and up`), or an
/// adult marker name, in any list/map wrapping.
bool _ageRatingAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is bool) return value;
  if (value is num) return value.isFinite && value >= 18;
  if (value is String) {
    if (_adultMarkerName(value) || _adultRatingCode(value)) return true;
    for (final run in RegExp(r'\d+').allMatches(_foldMarkerText(value))) {
      final age = int.tryParse(run.group(0)!);
      if (age != null && age >= 18 && age <= 99) return true;
    }
    return false;
  }
  if (value is List) {
    return value.any((item) => _ageRatingAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _ageRatingAdult(item, depth + 1));
  }
  return false;
}

/// Whether a raw generic rating/classification value names
/// adult content, with the same code table as the age-rating
/// fields. A bare number here is usually a score, not an age,
/// so only the exact adult code `18` counts numerically.
bool _genericRatingAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is num) return value == 18;
  if (value is String) {
    if (_adultRatingCode(value)) return true;
    return _adultMarkerName(value);
  }
  if (value is List) {
    return value.any((item) => _genericRatingAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _genericRatingAdult(item, depth + 1));
  }
  return false;
}

/// Whether a raw `esrb` value is an adult ESRB rating: the
/// shared age-rating codes plus bare `M` (Mature 17+), which
/// is only an adult code in this field, not as a generic
/// rating score.
bool _esrbAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is String) {
    final tokens = _foldMarkerText(value)
        .split(RegExp(r'[^a-z0-9+]+'))
        .where((token) => token.isNotEmpty);
    if (tokens.contains('m')) return true;
  }
  if (value is List) {
    return value.any((item) => _esrbAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _esrbAdult(item, depth + 1));
  }
  return _ageRatingAdult(value, depth);
}

/// Whether a raw `cero` value is an adult CERO rating: the
/// shared age-rating codes plus bare `Z` (18+) and `D` (17+),
/// which are only adult codes in this field.
bool _ceroAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is String) {
    final tokens = _foldMarkerText(value)
        .split(RegExp(r'[^a-z0-9+]+'))
        .where((token) => token.isNotEmpty);
    if (tokens.contains('z') || tokens.contains('d')) return true;
  }
  if (value is List) {
    return value.any((item) => _ceroAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _ceroAdult(item, depth + 1));
  }
  return _ageRatingAdult(value, depth);
}

/// Whether a raw `maturityLevel` value names adult content:
/// an age/adult rating (`Mature`, `Adult`, `18`) or a
/// descriptor level (`high`, `strong`). A bare number is an
/// age here, so only 18+ counts numerically.
bool _maturityLevelAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is num) return value.isFinite && value >= 18;
  if (value is String) {
    return _ageRatingAdult(value, depth) || _flagTruthy(value, depth);
  }
  if (value is List) {
    return value.any((item) => _maturityLevelAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values
        .any((item) => _maturityLevelAdult(item, depth + 1));
  }
  return false;
}

/// Whether the RAW row carries adult evidence in any field
/// that can mark a row adult, checked before truncation or
/// cleaning can erase it: every `genres` item (past position
/// 32, padded past 64 chars, compound, or in `{name: ...}`
/// map form — cleaning would drop all of those), the
/// classification fields `type`/`category`/`status`/
/// `savedFrom`/`dubBadge`, the identity fields
/// `sourceId`/`id`/`showId`/`key` (a slug naming the marker
/// is the same evidence wherever it sits), a marker segment
/// in a URL field, and raw non-allowlist adult flags/ratings
/// (`nsfw: black`, `adultOnly: true`, `contentRating: R18+`,
/// `minimumAge: 18`) that cleaning would silently drop.
/// Titles are deliberately not scanned: a title is the content
/// itself, not a classification, and the `isAdult` proof gate
/// already governs unproven rows.
bool _rawRowHasAdultMarker(Map<dynamic, dynamic> raw) {
  for (final field in const [
    'genres',
    'tags',
    'creators',
    'type',
    'category',
    'status',
    'savedFrom',
    'dubBadge',
    'sourceId',
    'id',
    'showId',
    'key',
    'episodeId',
    'chapterId',
    'imdbId',
    'url',
    'showUrl',
    'episodeUrl',
    'chapterUrl',
    'cover',
    'banner',
    'thumbnail',
  ]) {
    if (_adultMarkerName(raw[field])) return true;
  }
  for (final entry in raw.entries) {
    final key = _normalizeKey('${entry.key}');
    final value = entry.value;
    if (const {'nsfw', 'isnsfw', 'nsfwflag'}.contains(key)) {
      if (_nsfwFlagAdult(value)) return true;
    } else if (const {
      'adult',
      'isadult',
      'adultonly',
      'isadultonly',
      'adultsonly',
      'isadultsonly',
      'adultcontent',
      'isadultcontent',
      'isexplicit',
      'erotic',
      'sexual',
      'sexualcontent',
      'ecchi',
      'lewd',
      'nudity',
      'mature',
      'ismature',
      'maturecontent',
      'explicit',
      'explicitcontent',
      'hentai',
      'erotica',
      'porn',
      'pornographic',
      'xxx',
      'agerestricted',
      'restricted',
      'iserotic',
      'hasnudity',
      'containsnudity',
      'containssexualcontent',
      'adultflag',
      'foradults',
      'isecchi',
      'lewdcontent',
      'hassexualcontent',
      'eroticcontent',
      'nudityflag',
      'adultcontentflag',
      'containseroticcontent',
      'hasexplicitcontent',
      'haseroticcontent',
      'sexualcontentflag',
      'explicitcontentflag',
      'containsexplicitcontent',
      'adultonlyflag',
    }.contains(key)) {
      if (_flagTruthy(value)) return true;
    } else if (const {
      'contentrating',
      'agerating',
      'maturityrating',
      'minimumage',
      'minage',
      'agelimit',
      'minimumagerating',
      'requiredage',
      'certification',
      'rated',
      'pegi',
      'ageclassification',
      'ratingcode',
      'parentalrating',
      'contentclassification',
      'certificate',
      'fsk',
      'recommendedage',
      'maturityclassification',
    }.contains(key)) {
      if (_ageRatingAdult(value)) return true;
    } else if (key == 'cero') {
      if (_ceroAdult(value)) return true;
    } else if (key == 'esrb') {
      if (_esrbAdult(value)) return true;
    } else if (key == 'maturitylevel') {
      if (_maturityLevelAdult(value)) return true;
    } else if (const {
      'rating',
      'maturity',
      'classification',
    }.contains(key)) {
      if (_genericRatingAdult(value)) return true;
    }
  }
  return false;
}

bool _rowAdultForKids(Map<dynamic, dynamic> row) =>
    row['isAdult'] != false || _rawRowHasAdultMarker(row);

