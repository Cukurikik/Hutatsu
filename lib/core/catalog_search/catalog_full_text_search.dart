/// Postgres full-text catalog search foundation (BE12).
///
/// Catalog search today runs through provider/extension surfaces and
/// title suggestions (`lib/core/search/title_suggestion_service.dart`);
/// there is no Postgres `tsvector`/`tsquery` catalog index in the repo
/// (audited: no `tsquery`, `tsvector` or `websearch_to_tsquery` in
/// `lib/`, `supabase/` or `server/`). BE12 is queued behind the BE1
/// production-migration gate, so this file fixes the query rules as
/// pure policy before any migration exists. It grants nothing by
/// itself: no migration, RPC, screen or production change may ship
/// until the BE1/owner gate, and any such round must inherit these
/// rules fail-closed:
///
/// * Raw user text never reaches SQL. It is tokenized here, every
///   token is charset-validated, and only the rebuilt tsquery string
///   may be bound as a parameter. Operators typed by the user
///   (`|`, `!`, `:`, `*`, quotes, parentheses) are punctuation to the
///   tokenizer, never syntax.
/// * An empty or unusable query is blocked with a reason. It never
///   falls back to `LIKE '%raw%'` (sequential scan + wildcard
///   injection) and never reaches the server at all.
/// * The text-search configuration is `simple`: the catalog is
///   multilingual (Indonesian, English, Japanese, ...), and language
///   stemming/stopword surprises from a single-language config would
///   silently drop or mangle titles in the other languages.
/// * Field weights are fixed: title A, alternative titles B,
///   creators C, synopsis D. A synopsis mention must never outrank a
///   title match on weight alone.
/// * Ordering is deterministic: score, then popularity, then id.
///   Pagination is keyset-only with a validated cursor; offset
///   paging over a live catalog skips and repeats rows.
/// * The raw query is private: it is never logged, and in incognito
///   mode not even its shape leaves the device. Analytics may only
///   ever see a coarse token-count bucket, and only outside
///   incognito.
library;

import 'dart:convert';

/// How the tokens of one query combine.
enum CatalogSearchMode {
  /// Every token must match, in any field and any order (`a & b`).
  allTerms,

  /// Tokens must match adjacently and in order (`a <-> b`).
  phrase,
}

/// Why a query may not run. [none] means it may.
enum CatalogSearchBlock {
  none,

  /// Nothing usable survived normalization (empty, punctuation only,
  /// or every token was a stopword / too short).
  emptyQuery,

  /// The raw text exceeded [CatalogFtsPolicy.maxRawLength]; it is
  /// rejected whole, never truncated into a different search.
  queryTooLong,

  /// A filter value failed validation (unknown kind, inverted year
  /// range, malformed genre slug, too many genres).
  invalidFilter,

  /// The pagination cursor did not decode or failed validation.
  invalidCursor,
}

/// Catalog kinds a search may be restricted to. Closed allowlist:
/// anything else is [CatalogSearchBlock.invalidFilter], never passed
/// through to SQL.
enum CatalogKind { anime, film, manga, novel, audio }

/// One validated, ready-to-bind catalog search.
///
/// [tsQuery] is the only string derived from user input that may
/// leave this layer, and only as a bound parameter to
/// `to_tsquery('simple', $1)` (or an RPC argument) — never spliced
/// into SQL text.
class CatalogSearchQuery {
  const CatalogSearchQuery({
    required this.block,
    required this.tokens,
    required this.tsQuery,
    required this.mode,
    required this.kinds,
    required this.genres,
    required this.yearFrom,
    required this.yearTo,
    required this.pageSize,
    required this.cursor,
  });

  final CatalogSearchBlock block;

  /// Normalized tokens, deduplicated, first-seen order.
  final List<String> tokens;

  /// Rebuilt tsquery text; empty when [block] is not
  /// [CatalogSearchBlock.none].
  final String tsQuery;
  final CatalogSearchMode mode;
  final Set<CatalogKind> kinds;
  final List<String> genres;
  final int? yearFrom;
  final int? yearTo;
  final int pageSize;
  final CatalogSearchCursor? cursor;

  bool get mayRun => block == CatalogSearchBlock.none;
}

/// Keyset cursor over the deterministic ordering
/// (score desc, popularity desc, id asc).
class CatalogSearchCursor {
  const CatalogSearchCursor({
    required this.score,
    required this.popularity,
    required this.id,
  });

  final double score;
  final int popularity;
  final String id;

  /// Opaque transport form. Decoding validates every field; a
  /// tampered cursor is [CatalogSearchBlock.invalidCursor], never a
  /// silent restart from page one.
  String encode() => base64Url.encode(
        utf8.encode(jsonEncode(<String, Object?>{
          's': score,
          'p': popularity,
          'i': id,
        })),
      );

  static CatalogSearchCursor? tryDecode(String raw) {
    if (raw.isEmpty || raw.length > 512) return null;
    try {
      final decoded = jsonDecode(utf8.decode(base64Url.decode(raw)));
      if (decoded is! Map) return null;
      final score = decoded['s'];
      final popularity = decoded['p'];
      final id = decoded['i'];
      if (score is! num || !score.isFinite || score < 0) return null;
      if (popularity is! int || popularity < 0) return null;
      if (id is! String || id.isEmpty || id.length > 128) return null;
      if (!_idPattern.hasMatch(id)) return null;
      return CatalogSearchCursor(
        score: score.toDouble(),
        popularity: popularity,
        id: id,
      );
    } on FormatException {
      return null;
    }
  }

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9._:-]+$');
}

/// One ranked row, for the deterministic ordering rule.
class CatalogSearchHit {
  const CatalogSearchHit({
    required this.id,
    required this.score,
    required this.popularity,
  });

  final String id;
  final double score;
  final int popularity;
}

/// Pure policy for BE12. No I/O, no Flutter, no SQL execution: the
/// SQL fragments below are constants built only from allowlisted
/// identifiers, for the future BE1-gated migration to adopt verbatim.
abstract final class CatalogFtsPolicy {
  static const int maxRawLength = 200;
  static const int maxTokens = 8;
  static const int minTokenLength = 2;
  static const int maxTokenLength = 32;
  static const int maxGenres = 5;
  static const int defaultPageSize = 20;
  static const int maxPageSize = 50;
  static const int minYear = 1900;
  static const int maxYear = 2100;

  /// Typeahead searches are debounced at least this long, and a
  /// prefix is only ever applied to the final Latin token.
  static const Duration typeaheadDebounce = Duration(milliseconds: 300);

  /// Postgres text-search configuration. `simple` on purpose: see
  /// the library doc.
  static const String textSearchConfig = 'simple';

  /// `ts_rank_cd` weights in Postgres order {D, C, B, A}. Title
  /// matches dominate; synopsis matches are a weak signal.
  static const List<double> rankWeights = <double>[0.1, 0.2, 0.4, 1.0];

  /// Field -> weight class, the single source for the migration's
  /// generated `tsvector` column.
  static const Map<String, String> fieldWeights = <String, String>{
    'title': 'A',
    'alternative_titles': 'B',
    'creators': 'C',
    'synopsis': 'D',
  };

  /// Stopwords removed from queries (Indonesian + English function
  /// words). A query of only stopwords is empty, not a match-all.
  /// Title words that happen to be stopwords in one language still
  /// match through the remaining tokens; phrase mode keeps them so
  /// adjacency stays truthful.
  static const Set<String> stopwords = <String>{
    'a', 'an', 'and', 'at', 'by', 'for', 'in', 'is', 'of', 'on',
    'or', 'the', 'to', 'with',
    'ada', 'adalah', 'akan', 'atau', 'dari', 'dan', 'dengan', 'di',
    'ini', 'itu', 'juga', 'ke', 'pada', 'untuk', 'yang',
  };

  static final RegExp _genrePattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
  static final RegExp _tokenPattern = RegExp(r'^[a-z0-9]+$');

  /// The generated-column expression for the future migration, built
  /// only from [fieldWeights] constants. `coalesce` keeps one NULL
  /// field from nulling the whole vector.
  static String get tsvectorExpression {
    final parts = fieldWeights.entries.map(
      (e) => "setweight(to_tsvector('$textSearchConfig', "
          "coalesce(${e.key}, '')), '${e.value}')",
    );
    return parts.join(' || ');
  }

  /// Normalizes raw text into tokens: lowercased, Latin diacritics
  /// folded, punctuation treated as separators, CJK runs split into
  /// overlapping bigrams (a spaceless Japanese title is otherwise
  /// one unsearchable lexeme under `simple`).
  static List<String> tokenize(String raw) {
    final folded = _fold(raw.toLowerCase());
    final tokens = <String>[];
    final seen = <String>{};
    void add(String token) {
      if (token.length < minTokenLength ||
          token.length > maxTokenLength) {
        return;
      }
      if (seen.add(token)) tokens.add(token);
    }

    final latin = StringBuffer();
    final cjk = <int>[];
    void flushLatin() {
      if (latin.isNotEmpty) {
        add(latin.toString());
        latin.clear();
      }
    }

    void flushCjk() {
      if (cjk.isEmpty) return;
      if (cjk.length == 1) {
        // A single CJK character is a meaningful title token even
        // though it is below the Latin minimum length.
        final token = String.fromCharCode(cjk.single);
        if (seen.add(token)) tokens.add(token);
      } else {
        for (var i = 0; i + 1 < cjk.length; i++) {
          add(String.fromCharCodes(<int>[cjk[i], cjk[i + 1]]));
        }
      }
      cjk.clear();
    }

    for (final rune in folded.runes) {
      if (_isCjk(rune)) {
        flushLatin();
        cjk.add(rune);
      } else if ((rune >= 0x61 && rune <= 0x7a) ||
          (rune >= 0x30 && rune <= 0x39)) {
        flushCjk();
        latin.writeCharCode(rune);
      } else {
        flushLatin();
        flushCjk();
      }
    }
    flushLatin();
    flushCjk();
    return tokens;
  }

  /// Builds a validated query, or a blocked one with the reason.
  ///
  /// [typeahead] applies a prefix match to the final Latin token
  /// only (length >= 3), never in phrase mode and never to a CJK
  /// bigram: prefixing every token turns AND into a scan.
  static CatalogSearchQuery build({
    required String raw,
    CatalogSearchMode mode = CatalogSearchMode.allTerms,
    bool typeahead = false,
    Set<CatalogKind> kinds = const <CatalogKind>{},
    List<String> genres = const <String>[],
    int? yearFrom,
    int? yearTo,
    int pageSize = defaultPageSize,
    String? cursor,
  }) {
    CatalogSearchQuery blocked(CatalogSearchBlock block) =>
        CatalogSearchQuery(
          block: block,
          tokens: const <String>[],
          tsQuery: '',
          mode: mode,
          kinds: kinds,
          genres: const <String>[],
          yearFrom: yearFrom,
          yearTo: yearTo,
          pageSize: pageSize.clamp(1, maxPageSize),
          cursor: null,
        );

    if (raw.length > maxRawLength) {
      return blocked(CatalogSearchBlock.queryTooLong);
    }
    if (genres.length > maxGenres ||
        genres.any((g) => g.length > 48 || !_genrePattern.hasMatch(g)) ||
        (yearFrom != null && (yearFrom < minYear || yearFrom > maxYear)) ||
        (yearTo != null && (yearTo < minYear || yearTo > maxYear)) ||
        (yearFrom != null && yearTo != null && yearFrom > yearTo)) {
      return blocked(CatalogSearchBlock.invalidFilter);
    }
    CatalogSearchCursor? decodedCursor;
    if (cursor != null) {
      decodedCursor = CatalogSearchCursor.tryDecode(cursor);
      if (decodedCursor == null) {
        return blocked(CatalogSearchBlock.invalidCursor);
      }
    }

    var tokens = tokenize(raw);
    if (mode == CatalogSearchMode.allTerms) {
      tokens = tokens.where((t) => !stopwords.contains(t)).toList();
    }
    if (tokens.isEmpty) {
      return blocked(CatalogSearchBlock.emptyQuery);
    }
    if (tokens.length > maxTokens) {
      tokens = tokens.sublist(0, maxTokens);
    }

    final parts = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      // Defense in depth: tokenize() only emits [a-z0-9] or CJK, but
      // the tsquery is rebuilt only from tokens that re-validate.
      if (!_tokenPattern.hasMatch(token) && !_isAllCjk(token)) {
        return blocked(CatalogSearchBlock.emptyQuery);
      }
      final isLast = i == tokens.length - 1;
      final prefix = typeahead &&
          mode == CatalogSearchMode.allTerms &&
          isLast &&
          token.length >= 3 &&
          _tokenPattern.hasMatch(token);
      parts.add(prefix ? "'$token':*" : "'$token'");
    }
    final joiner = mode == CatalogSearchMode.phrase ? ' <-> ' : ' & ';

    return CatalogSearchQuery(
      block: CatalogSearchBlock.none,
      tokens: List<String>.unmodifiable(tokens),
      tsQuery: parts.join(joiner),
      mode: mode,
      kinds: Set<CatalogKind>.unmodifiable(kinds),
      genres: List<String>.unmodifiable(genres),
      yearFrom: yearFrom,
      yearTo: yearTo,
      pageSize: pageSize.clamp(1, maxPageSize),
      cursor: decodedCursor,
    );
  }

  /// Deterministic ordering: score desc, popularity desc, id asc.
  /// Equal scores must never shuffle between pages.
  static int compareHits(CatalogSearchHit a, CatalogSearchHit b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byPopularity = b.popularity.compareTo(a.popularity);
    if (byPopularity != 0) return byPopularity;
    return a.id.compareTo(b.id);
  }

  /// Whether [hit] sorts strictly after [cursor] in [compareHits]
  /// order — the keyset predicate the RPC must mirror in SQL.
  static bool isAfterCursor(
    CatalogSearchHit hit,
    CatalogSearchCursor cursor,
  ) {
    return compareHits(
          hit,
          CatalogSearchHit(
            id: cursor.id,
            score: cursor.score,
            popularity: cursor.popularity,
          ),
        ) >
        0;
  }

  /// The only analytics shape a query may take: a coarse token-count
  /// bucket, and only outside incognito. The raw query and its
  /// tokens are never logged anywhere.
  static String? analyticsBucket({
    required int tokenCount,
    required bool incognito,
  }) {
    if (incognito) return null;
    if (tokenCount <= 0) return '0';
    if (tokenCount == 1) return '1';
    if (tokenCount <= 3) return '2-3';
    return '4+';
  }

  static bool _isCjk(int rune) =>
      (rune >= 0x3040 && rune <= 0x30ff) || // Hiragana + Katakana
      (rune >= 0x3400 && rune <= 0x4dbf) || // CJK ext A
      (rune >= 0x4e00 && rune <= 0x9fff) || // CJK unified
      (rune >= 0xac00 && rune <= 0xd7af); // Hangul syllables

  static bool _isAllCjk(String token) => token.runes.every(_isCjk);

  /// Folds Latin diacritics and drops combining marks so `Pokémon`,
  /// `Pokemon` and `poke\u0301mon` search identically.
  static String _fold(String input) {
    final out = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x300 && rune <= 0x36f) continue; // combining marks
      final folded = _diacritics[rune];
      if (folded != null) {
        out.write(folded);
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }

  static const Map<int, String> _diacritics = <int, String>{
    0xe0: 'a', 0xe1: 'a', 0xe2: 'a', 0xe3: 'a', 0xe4: 'a', 0xe5: 'a',
    0xe6: 'ae', 0xe7: 'c', 0xe8: 'e', 0xe9: 'e', 0xea: 'e', 0xeb: 'e',
    0xec: 'i', 0xed: 'i', 0xee: 'i', 0xef: 'i', 0xf0: 'd', 0xf1: 'n',
    0xf2: 'o', 0xf3: 'o', 0xf4: 'o', 0xf5: 'o', 0xf6: 'o', 0xf8: 'o',
    0xf9: 'u', 0xfa: 'u', 0xfb: 'u', 0xfc: 'u', 0xfd: 'y', 0xfe: 'th',
    0xff: 'y', 0xdf: 'ss', 0x153: 'oe', 0x111: 'd', 0x142: 'l',
    0x15f: 's', 0x21b: 't', 0x11f: 'g', 0x131: 'i',
  };
}
