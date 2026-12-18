// Find-in-chapter engine for the novel reader (Reader v2).
//
// Pure Dart, no Flutter imports: the sheet UI lives in novel_find_sheet.dart
// and this file is unit-tested directly. Matching is case-insensitive and
// folds common Latin diacritics one-to-one (é→e, ü→u, ñ→n …) so a query
// typed without accents still finds the accented text, while every folded
// character keeps the same index as the original — match offsets therefore
// address the ORIGINAL plain text, which is what snippets and the scroll
// fraction are computed from.

/// One match inside a chapter's plain text.
class NovelFindMatch {
  const NovelFindMatch({
    required this.offset,
    required this.length,
    required this.snippet,
    required this.fraction,
    this.pageIndex,
  });

  /// Character offset of the match in the searched plain text. For paged
  /// search this is the offset inside that page's plain text.
  final int offset;

  /// Length of the matched run (the query length; folding is 1:1).
  final int length;

  /// Short context around the match, whitespace-collapsed, with ellipses
  /// where it was cut.
  final String snippet;

  /// offset / text length, 0..1 — where in the chapter the match sits.
  /// The scroll reader jumps to this fraction of its scroll extent.
  final double fraction;

  /// Set only by [findInPages]: which paginated page holds the match.
  final int? pageIndex;
}

/// Hard cap so a one-letter query in a huge chapter cannot build an
/// unbounded result list. The sheet says when results were truncated.
const int novelFindMaxResults = 200;

/// Minimum query length. One character matches everywhere and helps nobody.
const int novelFindMinQuery = 2;

final RegExp _scriptStyle = RegExp(
  r'<(script|style)[^>]*>.*?</\1>',
  dotAll: true,
  caseSensitive: false,
);
final RegExp _blockTag = RegExp(
  r'</?(p|div|br|hr|li|ul|ol|h[1-6]|blockquote|tr|section|article)[^>]*>',
  caseSensitive: false,
);
final RegExp _anyTag = RegExp(r'<[^>]*>');
final RegExp _numericEntity = RegExp(r'&#(x[0-9a-fA-F]+|\d+);');
final RegExp _blankLines = RegExp(r'\n{3,}');

const Map<String, String> _entities = {
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&apos;': "'",
  '&#39;': "'",
  '&nbsp;': ' ',
  '&hellip;': '…',
  '&mdash;': '—',
  '&ndash;': '–',
  '&lsquo;': '‘',
  '&rsquo;': '’',
  '&ldquo;': '“',
  '&rdquo;': '”',
};

/// Chapter HTML → searchable plain text. Block tags become newlines so
/// paragraphs stay separate; inline tags vanish; entities decode. Script
/// and style bodies are dropped whole — their text is never read.
String novelPlainText(String html) {
  var text = html.replaceAll(_scriptStyle, ' ');
  text = text.replaceAll(_blockTag, '\n');
  text = text.replaceAll(_anyTag, '');
  text = text.replaceAllMapped(_numericEntity, (m) {
    final raw = m.group(1)!;
    final code = raw.startsWith('x')
        ? int.tryParse(raw.substring(1), radix: 16)
        : int.tryParse(raw);
    if (code == null || code <= 0 || code > 0x10FFFF) return ' ';
    return String.fromCharCode(code);
  });
  _entities.forEach((entity, value) {
    text = text.replaceAll(entity, value);
  });
  return text.replaceAll(_blankLines, '\n\n').trim();
}

/// Diacritic fold table, strictly one character in → one character out so
/// indices never shift. Covers Latin-1 letters plus the common Latin
/// Extended-A vowels/consonants novel sources actually use.
const Map<String, String> _fold = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
  'ă': 'a', 'ą': 'a', 'ǎ': 'a', 'ạ': 'a', 'ả': 'a', 'ấ': 'a',
  'ầ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a', 'ắ': 'a', 'ằ': 'a', 'ẳ': 'a',
  'ẵ': 'a', 'ặ': 'a',
  'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
  'ď': 'd', 'đ': 'd', 'ð': 'd',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e',
  'ę': 'e', 'ě': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ế': 'e', 'ề': 'e',
  'ể': 'e', 'ễ': 'e', 'ệ': 'e',
  'ĝ': 'g', 'ğ': 'g', 'ġ': 'g', 'ģ': 'g',
  'ĥ': 'h', 'ħ': 'h',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ĩ': 'i', 'ī': 'i', 'ĭ': 'i',
  'į': 'i', 'ı': 'i', 'ị': 'i', 'ỉ': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l', 'ļ': 'l', 'ľ': 'l', 'ŀ': 'l', 'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o',
  'ŏ': 'o', 'ő': 'o', 'ǒ': 'o', 'ọ': 'o', 'ỏ': 'o', 'ố': 'o', 'ồ': 'o',
  'ổ': 'o', 'ỗ': 'o', 'ộ': 'o', 'ớ': 'o', 'ờ': 'o', 'ở': 'o', 'ỡ': 'o',
  'ợ': 'o', 'ơ': 'o',
  'ŕ': 'r', 'ŗ': 'r', 'ř': 'r',
  'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's', 'ß': 's',
  'ţ': 't', 'ť': 't', 'ŧ': 't', 'ț': 't',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ũ': 'u', 'ū': 'u', 'ŭ': 'u',
  'ů': 'u', 'ű': 'u', 'ų': 'u', 'ǔ': 'u', 'ụ': 'u', 'ủ': 'u', 'ứ': 'u',
  'ừ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u', 'ư': 'u',
  'ý': 'y', 'ÿ': 'y', 'ŷ': 'y', 'ỳ': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
  'ź': 'z', 'ż': 'z', 'ž': 'z',
  'æ': 'a', 'œ': 'o',
};

/// Lowercase + diacritic fold, index-preserving (see [_fold]).
String foldForFind(String input) {
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buffer.write(_fold[ch] ?? ch);
  }
  return buffer.toString();
}

String _snippet(String text, int offset, int length) {
  const context = 42;
  final start = offset - context < 0 ? 0 : offset - context;
  final end = offset + length + context > text.length
      ? text.length
      : offset + length + context;
  var slice = text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
  if (start > 0) slice = '…$slice';
  if (end < text.length) slice = '$slice…';
  return slice.trim();
}

/// All non-overlapping matches of [query] in [plainText], in reading order.
/// Returns empty for a query shorter than [novelFindMinQuery] (after trim)
/// or empty text. At most [novelFindMaxResults] matches.
List<NovelFindMatch> findInChapter(String plainText, String query) {
  final needle = foldForFind(query.trim());
  if (needle.length < novelFindMinQuery || plainText.isEmpty) return const [];
  final haystack = foldForFind(plainText);
  // Folding is 1:1 per character, but toLowerCase can expand a few exotic
  // code points (İ → i̇). If lengths diverged, offsets would lie — bail to
  // a plain lowercase search on the original instead of misreporting.
  final safe = haystack.length == plainText.length;
  final searchIn = safe ? haystack : plainText.toLowerCase();
  final searchFor = safe ? needle : query.trim().toLowerCase();
  if (searchFor.length < novelFindMinQuery) return const [];
  final matches = <NovelFindMatch>[];
  var from = 0;
  while (matches.length < novelFindMaxResults) {
    final at = searchIn.indexOf(searchFor, from);
    if (at < 0) break;
    matches.add(
      NovelFindMatch(
        offset: at,
        length: searchFor.length,
        snippet: _snippet(plainText, at, searchFor.length),
        fraction: plainText.isEmpty ? 0 : at / plainText.length,
      ),
    );
    from = at + searchFor.length;
  }
  return matches;
}

/// Paged-mode search: [pageTexts] are each paginated page's plain text.
/// Matches carry their page index so the reader can jump straight there.
/// The global cap still applies across pages.
List<NovelFindMatch> findInPages(List<String> pageTexts, String query) {
  final matches = <NovelFindMatch>[];
  for (var page = 0; page < pageTexts.length; page++) {
    if (matches.length >= novelFindMaxResults) break;
    for (final match in findInChapter(pageTexts[page], query)) {
      if (matches.length >= novelFindMaxResults) break;
      matches.add(
        NovelFindMatch(
          offset: match.offset,
          length: match.length,
          snippet: match.snippet,
          fraction: pageTexts.length <= 1
              ? 0
              : page / (pageTexts.length - 1),
          pageIndex: page,
        ),
      );
    }
  }
  return matches;
}
