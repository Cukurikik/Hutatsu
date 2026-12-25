/// Semantic recommendation foundation (BE10).
///
/// Hutatsu has no vector search today (audited: no Pinecone client,
/// embedding model or semantic-recommendation code in `lib/`; the
/// existing recommendation surfaces are provider/plugin rails and
/// title suggestions). BE10 is queued behind the owner gate for the
/// embedding model choice, so this file fixes the rules as pure
/// policy before any model, index or screen exists. It grants
/// nothing by itself: no Pinecone index, embedding call, network
/// request or UI may ship until the owner approves a model, and any
/// such round must inherit these rules fail-closed:
///
/// * No model is approved by default. [SemanticRecoPolicy] starts
///   with an empty registry, so every plan is blocked until the
///   owner registers a model (id, dimension, version). Vectors from
///   different models or dimensions never share a namespace, and a
///   namespace never contains a user id.
/// * Only catalog metadata may be embedded (title, alternative
///   titles, capped synopsis, genres, creators). User data —
///   history, favorites, reviews, comments, queries — is never
///   embedded, upserted or logged.
/// * Personal seeds (history/favorites) need explicit opt-in and a
///   signed-in, non-incognito session. Incognito blocks semantic
///   recommendation entirely: no seed, vector or query shape leaves
///   the device. Similar-to-title uses catalog metadata only.
/// * Vectors are validated before use: exact model dimension,
///   finite components, non-zero norm. Query results never carry
///   vectors back to the client (`includeValues` is always false)
///   and metadata filters are an allowlist with no age/rating key.
/// * Ordering is deterministic (score, popularity, id), seeds and
///   already-owned titles are excluded, one franchise cannot flood
///   the rail, and any block falls back explicitly to the existing
///   non-semantic rails instead of an empty or silent result.
library;

import 'dart:math' as math;

/// What seeds a recommendation request.
enum SemanticSeedKind {
  /// One catalog title; catalog metadata only, no personal data.
  similarToTitle,

  /// The user's own history/favorites; personal data, opt-in only.
  personal,
}

/// Why a semantic request may not run. [none] means it may.
enum SemanticBlock {
  none,

  /// No embedding model is registered/approved by the owner yet.
  modelNotApproved,

  /// Incognito: nothing personal or query-shaped leaves the device.
  incognito,

  /// Personal seeds without explicit opt-in consent.
  consentMissing,

  /// Personal seeds without a signed-in account (guest is local).
  signedOut,

  /// Seed set empty or every seed id invalid.
  emptySeed,

  /// Vector failed validation (dimension, finite, norm).
  invalidVector,

  /// Session/day query budget exhausted (cost guard).
  budgetExhausted,
}

/// An owner-approved embedding model. Registration is the gate:
/// until one exists, [SemanticRecoPolicy.plan] always blocks.
class EmbeddingModel {
  const EmbeddingModel({
    required this.id,
    required this.dimension,
    required this.version,
  });

  /// Stable model identifier, e.g. a provider model name.
  final String id;

  /// Exact vector dimension this model produces.
  final int dimension;

  /// Index generation; bump when re-embedding the catalog.
  final int version;

  bool get isUsable =>
      SemanticRecoPolicy.isValidModelId(id) &&
      dimension >= SemanticRecoPolicy.minDimension &&
      dimension <= SemanticRecoPolicy.maxDimension &&
      version >= 1;

  /// Pinecone namespace for this model generation. Catalog-wide by
  /// construction: never per-user, so it cannot leak identity and
  /// re-embedding is a namespace swap, not a migration.
  String get namespace => 'catalog-$id-v$version-d$dimension';
}

/// One scored candidate returned by a future vector query.
class SemanticCandidate {
  const SemanticCandidate({
    required this.id,
    required this.score,
    this.popularity = 0,
    this.seriesId,
  });

  final String id;

  /// Cosine similarity in [-1, 1] as reported by the index.
  final double score;
  final int popularity;

  /// Franchise/series grouping for the diversity cap, if known.
  final String? seriesId;
}

/// The validated plan a future round may execute, or the block and
/// the explicit fallback. A blocked plan carries no query at all.
class SemanticPlan {
  const SemanticPlan({
    required this.block,
    this.model,
    this.namespace,
    this.topK = 0,
    this.minScore = 0,
    this.filters = const <String, Object>{},
  });

  final SemanticBlock block;
  final EmbeddingModel? model;
  final String? namespace;
  final int topK;
  final double minScore;

  /// Allowlisted metadata filters only; never age/rating, never
  /// user-derived values.
  final Map<String, Object> filters;

  bool get mayRun => block == SemanticBlock.none;

  /// Vectors are never returned to the client.
  bool get includeValues => false;

  /// Blocked or empty semantic results fall back to the existing
  /// genre/popularity rails, explicitly, never to a blank rail.
  bool get useNonSemanticFallback => !mayRun;
}

/// Pure policy for BE10. No I/O, no network, no storage.
abstract final class SemanticRecoPolicy {
  static const int minDimension = 64;
  static const int maxDimension = 4096;
  static const int maxTopK = 50;
  static const int defaultTopK = 20;
  static const double defaultMinScore = 0.35;
  static const int maxSeeds = 20;
  static const int maxUpsertBatch = 100;
  static const int maxEmbeddingTextChars = 4000;
  static const int maxSynopsisChars = 1500;
  static const int maxPerSeries = 2;
  static const int maxQueriesPerDay = 200;

  /// The only metadata filter keys a query may carry. There is
  /// deliberately no age, rating or maturity key.
  static const Set<String> allowedFilterKeys = <String>{
    'mediaType',
    'yearFrom',
    'yearTo',
    'language',
    'genre',
  };

  /// The only catalog fields that may be embedded.
  static const Set<String> allowedEmbeddingFields = <String>{
    'title',
    'alternativeTitles',
    'synopsis',
    'genres',
    'creators',
  };

  static final RegExp _modelId = RegExp(r'^[a-z0-9][a-z0-9._-]{1,63}$');
  static final RegExp _catalogId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$');
  static final RegExp _urlOrEmail = RegExp(
    r'(https?://\S+|www\.\S+|\S+@\S+\.\S+)',
    caseSensitive: false,
  );

  /// Control and bidi/format characters (newline excepted: a
  /// multi-line synopsis is legitimate catalog text). They are
  /// corrupt provider data, never catalog prose: sanitizeFilters
  /// already drops them fail-closed, and embedding text must not
  /// carry them into the model either. The class is the full C0
  /// (bar newline) and C1 control ranges plus every format
  /// character with no orthographic role in a title or synopsis
  /// (soft hyphen, Arabic letter mark, deprecated format chars,
  /// interlinear annotation anchors, astral tag/format chars) —
  /// a partial list let C1 controls and those format chars ride
  /// into the model and past the upsert gate. ZWNJ/ZWJ stay:
  /// they are real Persian/Arabic orthography and emoji glue,
  /// not corrupt data. Unicode mode so astral ranges match whole
  /// code points, never surrogate halves.
  static final RegExp _controlOrFormat = RegExp(
    '[\u0000-\u0009\u000B-\u001F\u007F-\u009F\u00AD'
    '\u0600-\u0605\u061C\u06DD\u070F\u0890\u0891\u08E2'
    '\u180E\u200B\u200E\u200F\u202A-\u202E\u2060-\u2064'
    // Invisible filler/blank characters outside Cf, line and
    // paragraph separators, and the object replacement char are
    // the same corrupt catalog text: they render as nothing (or
    // a placeholder), so they must not ride into the model or
    // past the upsert/filter gates either.
    '\u034F\u115F\u1160\u17B4\u17B5\u2028\u2029\u2800'
    '\u3164\uFFA0\uFFFC'
    // Noncharacters (U+FDD0-U+FDEF plus U+nFFFE/U+nFFFF in
    // every plane) are permanently unassigned, never catalog
    // prose: the same corrupt text, fail-closed at every gate.
    '\uFDD0-\uFDEF\uFFFE\uFFFF'
    '\u{1FFFE}\u{1FFFF}\u{2FFFE}\u{2FFFF}\u{3FFFE}\u{3FFFF}'
    '\u{4FFFE}\u{4FFFF}\u{5FFFE}\u{5FFFF}\u{6FFFE}\u{6FFFF}'
    '\u{7FFFE}\u{7FFFF}\u{8FFFE}\u{8FFFF}\u{9FFFE}\u{9FFFF}'
    '\u{AFFFE}\u{AFFFF}\u{BFFFE}\u{BFFFF}\u{CFFFE}\u{CFFFF}'
    '\u{DFFFE}\u{DFFFF}\u{EFFFE}\u{EFFFF}\u{FFFFE}\u{FFFFF}'
    '\u{10FFFE}\u{10FFFF}'
    // U+2065 (unassigned, between word joiner and the bidi
    // isolates), the unassigned specials U+FFF0-U+FFF8 and the
    // replacement character U+FFFD (a failed decode, never
    // catalog prose) are the same corrupt text. Variation
    // selectors stay: VS16 is legitimate emoji presentation
    // and astral selectors carry CJK ideograph variants.
    '\u2065\uFFF0-\uFFF8\uFFFD'
    '\u2066-\u206F\uFEFF\uFFF9-\uFFFB'
    '\u{110BD}\u{110CD}\u{13430}-\u{1343F}'
    '\u{1BCA0}-\u{1BCA3}\u{1D173}-\u{1D17A}'
    '\u{E0001}\u{E0020}-\u{E007F}'
    // The rest of the tag plane is unassigned: U+E0000,
    // U+E0002-U+E001F, U+E0080-U+E00FF and U+E01F0-U+E0FFF
    // sit between the language tag, the tag characters and
    // the CJK variation selectors, render as nothing, and are
    // never catalog prose. The selectors U+E0100-U+E01EF
    // stay: they carry real ideograph variants.
    '\u{E0000}\u{E0002}-\u{E001F}\u{E0080}-\u{E00FF}'
    '\u{E01F0}-\u{E0FFF}'
    // Private-use characters (U+E000-U+F8FF plus the two
    // supplementary private-use planes) have no interoperable
    // meaning: in catalog data they are provider icon-font
    // glyphs, never prose, and carry no semantics for the
    // embedding model. Mongolian free variation selectors,
    // ZWNJ/ZWJ, NBSP and variation selectors stay: they are
    // real orthography and emoji presentation.
    '\uE000-\uF8FF\u{F0000}-\u{FFFFD}'
    '\u{100000}-\u{10FFFD}]',
    unicode: true,
  );

  static bool isValidModelId(String id) => _modelId.hasMatch(id);
  static bool isValidCatalogId(String id) => _catalogId.hasMatch(id);

  /// Decide whether a request may run, fail-closed, in gate order:
  /// model approval, incognito, consent, account, seeds, budget.
  static SemanticPlan plan({
    required List<EmbeddingModel> approvedModels,
    required String modelId,
    required SemanticSeedKind seedKind,
    required List<String> seedIds,
    required bool incognito,
    required bool personalOptIn,
    required bool signedIn,
    int queriesUsedToday = 0,
    int topK = defaultTopK,
    double minScore = defaultMinScore,
    Map<String, Object> filters = const <String, Object>{},
  }) {
    EmbeddingModel? model;
    for (final candidate in approvedModels) {
      if (candidate.id == modelId && candidate.isUsable) {
        model = candidate;
        break;
      }
    }
    if (model == null) {
      return const SemanticPlan(block: SemanticBlock.modelNotApproved);
    }
    if (incognito) {
      return const SemanticPlan(block: SemanticBlock.incognito);
    }
    if (seedKind == SemanticSeedKind.personal) {
      if (!personalOptIn) {
        return const SemanticPlan(block: SemanticBlock.consentMissing);
      }
      if (!signedIn) {
        return const SemanticPlan(block: SemanticBlock.signedOut);
      }
    }
    final seeds = validSeedIds(seedIds);
    if (seeds.isEmpty) {
      return const SemanticPlan(block: SemanticBlock.emptySeed);
    }
    // A negative counter is corrupt, not unused budget: fail
    // closed on the cost guard instead of letting it bypass.
    if (queriesUsedToday < 0 || queriesUsedToday >= maxQueriesPerDay) {
      return const SemanticPlan(block: SemanticBlock.budgetExhausted);
    }
    return SemanticPlan(
      block: SemanticBlock.none,
      model: model,
      namespace: model.namespace,
      topK: topK.clamp(1, maxTopK),
      // A non-finite threshold stays non-finite: clamping would
      // launder -Infinity into 0.0 (admitting every candidate in
      // rerank, defeating its fail-closed guard) and NaN into a
      // fabricated 1.0. rerank admits nothing for either.
      minScore: minScore.isFinite ? minScore.clamp(0.0, 1.0) : minScore,
      filters: sanitizeFilters(filters),
    );
  }

  /// Deduplicated, charset-valid seed ids, capped. A padded id is
  /// the same title as its plain form (series and exclude ids are
  /// trimmed the same way), so it normalizes instead of dropping
  /// the seed; blank or charset-invalid ids are dropped, never
  /// repaired into a different title.
  static List<String> validSeedIds(List<String> seedIds) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in seedIds) {
      if (out.length >= maxSeeds) break;
      final id = raw.trim();
      if (!isValidCatalogId(id) || !seen.add(id)) continue;
      out.add(id);
    }
    return out;
  }

  /// Keep only allowlisted filter keys with sane values. Unknown
  /// keys (including any age/rating key) are dropped, not passed.
  static Map<String, Object> sanitizeFilters(Map<String, Object> filters) {
    final out = <String, Object>{};
    for (final entry in filters.entries) {
      if (!allowedFilterKeys.contains(entry.key)) continue;
      final value = entry.value;
      // Each key has exactly one value type: years are ints, the
      // rest are strings. A wrong-typed value (an int mediaType, a
      // string year) is corrupt, not a filter to pass through.
      if (entry.key == 'yearFrom' || entry.key == 'yearTo') {
        if (value is int && value >= 1900 && value <= 2100) {
          out[entry.key] = value;
        }
      } else if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed.length > 64) continue;
        // A filter value is a catalog label, never user-derived
        // shape: control characters or a URL/email in it are
        // corrupt (or leaked) data, dropped fail-closed exactly
        // as embeddingText strips them. Plain labels, including
        // internal spaces, pass unchanged.
        if (trimmed.codeUnits.any((c) => c < 0x20 || c == 0x7f) ||
            _controlOrFormat.hasMatch(trimmed) ||
            _hasCorruptFlagOrJoiner(trimmed) ||
            _urlOrEmail.hasMatch(trimmed)) {
          continue;
        }
        out[entry.key] = trimmed;
      }
      // Any other type is dropped fail-closed.
    }
    final from = out['yearFrom'];
    final to = out['yearTo'];
    if (from is int && to is int && from > to) {
      out.remove('yearFrom');
      out.remove('yearTo');
    }
    return out;
  }

  /// Validate and L2-normalize a vector for [model]. Returns null
  /// on wrong dimension, non-finite components or zero norm.
  static List<double>? normalizeVector(
    List<double> vector,
    EmbeddingModel model,
  ) {
    if (!model.isUsable || vector.length != model.dimension) return null;
    // Scale by the largest component before squaring: a finite
    // vector at 1e200 would overflow sumSquares to Infinity and
    // one at 1e-200 would underflow it to 0, rejecting a valid
    // non-zero vector either way. Scaled components lie in
    // [-1, 1], so their squares can do neither.
    var maxAbs = 0.0;
    for (final component in vector) {
      if (!component.isFinite) return null;
      final abs = component.abs();
      if (abs > maxAbs) maxAbs = abs;
    }
    if (maxAbs <= 0) return null;
    var sumSquares = 0.0;
    for (final component in vector) {
      final scaled = component / maxAbs;
      sumSquares += scaled * scaled;
    }
    final norm = math.sqrt(sumSquares);
    return <double>[for (final c in vector) (c / maxAbs) / norm];
  }

  /// Cosine similarity of two already-normalized vectors, or null
  /// when dimensions differ or a component is non-finite.
  static double? cosine(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return null;
    // Scale each vector by its largest component before the dot
    // product: finite vectors at 1e200 overflow the raw dot to
    // Infinity (rejected as null) and ones at 1e-200 underflow it
    // to 0, although their cosine is exactly 1 either way. Cosine
    // is scale-invariant, so scaled components in [-1, 1] give the
    // same value for ordinary vectors.
    var maxA = 0.0;
    var maxB = 0.0;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].isFinite || !b[i].isFinite) return null;
      final absA = a[i].abs();
      if (absA > maxA) maxA = absA;
      final absB = b[i].abs();
      if (absB > maxB) maxB = absB;
    }
    if (maxA <= 0 || maxB <= 0) return 0;
    var dot = 0.0;
    var sumA = 0.0;
    var sumB = 0.0;
    for (var i = 0; i < a.length; i++) {
      final scaledA = a[i] / maxA;
      final scaledB = b[i] / maxB;
      dot += scaledA * scaledB;
      sumA += scaledA * scaledA;
      sumB += scaledB * scaledB;
    }
    final cosine = dot / (math.sqrt(sumA) * math.sqrt(sumB));
    if (!cosine.isFinite) return null;
    return cosine.clamp(-1.0, 1.0);
  }

  /// Build the text that may be embedded for one catalog title.
  /// Only [allowedEmbeddingFields] are read; anything else in
  /// [fields] (reviews, user notes, queries) is ignored. URLs,
  /// email-shaped strings and control/bidi format characters are
  /// stripped, synopsis and total length
  /// are capped, and an empty result means "do not embed".
  static String embeddingText(Map<String, Object?> fields) {
    final parts = <String>[];
    void add(String key, int cap) {
      final value = fields[key];
      final texts = switch (value) {
        final String s => <String>[s],
        final List<Object?> list => <String>[
            for (final item in list)
              if (item is String) item,
          ],
        _ => const <String>[],
      };
      for (final text in texts) {
        final cleaned = _stripCorruptFlagOrJoiner(
          text.replaceAll(_urlOrEmail, ' ').replaceAll(_controlOrFormat, ' '),
        ).trim();
        if (cleaned.isEmpty) continue;
        final capped = _capText(cleaned, cap);
        if (capped.isNotEmpty) parts.add(capped);
      }
    }

    add('title', 300);
    add('alternativeTitles', 300);
    add('genres', 200);
    add('creators', 300);
    add('synopsis', maxSynopsisChars);
    return _capText(parts.join('\n'), maxEmbeddingTextChars);
  }

  /// Cap [text] at [cap] code units without splitting a surrogate
  /// pair: a cap landing between the halves would leave a lone
  /// high surrogate, corrupt text for the embedding model, so the
  /// orphaned half is dropped and the result stays within cap.
  static String _capText(String text, int cap) {
    var end = text.length <= cap ? text.length : cap;
    if (end > 0 && end < text.length) {
      final last = text.codeUnitAt(end - 1);
      if (last >= 0xD800 && last <= 0xDBFF) end--;
    }
    // A cap can also split a flag (regional-indicator pair) or
    // leave a zero-width joiner dangling at the end, and short
    // uncapped text can arrive already ending that way: a lone
    // regional indicator and a trailing joiner are corrupt
    // catalog text for the model, exactly like the lone
    // surrogate above, so they are dropped either way. A whole
    // flag pair and internal joiners stay exactly as they are.
    while (end > 0) {
      final runes = text.substring(0, end).runes.toList();
      if (runes.isEmpty) break;
      final tail = runes.last;
      if (tail == 0x200D || tail == 0x200C) {
        end--;
        continue;
      }
      if (tail >= 0x1F1E6 && tail <= 0x1F1FF) {
        var count = 0;
        for (var i = runes.length - 1;
            i >= 0 && runes[i] >= 0x1F1E6 && runes[i] <= 0x1F1FF;
            i--) {
          count++;
        }
        if (count.isOdd) {
          end -= 2;
          continue;
        }
      }
      break;
    }
    return text.substring(0, end).trimRight();
  }

  /// Whether an upsert batch may proceed: bounded, every id valid,
  /// every text non-empty. One bad row blocks the batch whole.
  /// Text must already be embedding-clean: [embeddingText] strips
  /// control/bidi format characters and URLs/emails and never
  /// emits a lone surrogate, so any of those here means the row
  /// bypassed it and is corrupt provider data, not catalog prose.
  static bool isValidUpsertBatch(Map<String, String> idToText) {
    if (idToText.isEmpty || idToText.length > maxUpsertBatch) return false;
    for (final entry in idToText.entries) {
      if (!isValidCatalogId(entry.key)) return false;
      if (entry.value.trim().isEmpty) return false;
      if (entry.value.length > maxEmbeddingTextChars) return false;
      if (_controlOrFormat.hasMatch(entry.value)) return false;
      if (_urlOrEmail.hasMatch(entry.value)) return false;
      if (_hasLoneSurrogate(entry.value)) return false;
      if (_hasCorruptFlagOrJoiner(entry.value)) return false;
    }
    return true;
  }

  /// A lone regional indicator (an odd-length run anywhere, not
  /// only at the end), a dangling joiner (leading, trailing or
  /// next to whitespace), or a combining mark / variation
  /// selector with no base character since the last whitespace:
  /// embeddingText drops all of them wherever they sit, so any
  /// here means the row bypassed it. A whole flag pair, a joiner
  /// between non-whitespace, and a mark or selector on a real
  /// base (an accented letter, an emoji presentation, a keycap)
  /// stay legitimate.
  static bool _hasCorruptFlagOrJoiner(String text) {
    final runes = text.runes.toList();
    var hasBase = false;
    for (var i = 0; i < runes.length; i++) {
      final rune = runes[i];
      if (_isBlankRune(rune)) {
        hasBase = false;
        continue;
      }
      if (_isMarkOrSelector(rune)) {
        if (!hasBase) return true;
        continue;
      }
      if (rune != 0x200D && rune != 0x200C) {
        hasBase = !_isProsePunctuation(rune);
      }
      if ((rune == 0x200D || rune == 0x200C) &&
          _isDanglingJoiner(runes, i)) {
        return true;
      }
      if (rune >= 0x1F1E6 && rune <= 0x1F1FF) {
        var count = 0;
        while (i < runes.length &&
            runes[i] >= 0x1F1E6 &&
            runes[i] <= 0x1F1FF) {
          count++;
          i++;
        }
        i--;
        if (count.isOdd) return true;
      }
    }
    return false;
  }

  static bool _isDanglingJoiner(List<int> runes, int index) {
    bool blank(int rune) =>
        rune == 0x20 || rune == 0x09 || rune == 0x0A || rune == 0x0D;
    if (index == 0 || index == runes.length - 1) return true;
    // A joiner next to prose punctuation joins nothing either:
    // it is the same dangling shape as one next to whitespace.
    return blank(runes[index - 1]) ||
        blank(runes[index + 1]) ||
        _isProsePunctuation(runes[index - 1]) ||
        _isProsePunctuation(runes[index + 1]);
  }

  /// Prose punctuation is never a base character: a combining
  /// mark, selector or skin-tone modifier after it stands alone
  /// exactly as one after whitespace does. Keycap bases # and *
  /// are deliberately absent: they carry U+20E3 legitimately.
  static bool _isProsePunctuation(int rune) =>
      rune == 0x21 ||
      rune == 0x22 ||
      rune == 0x27 ||
      rune == 0x28 ||
      rune == 0x29 ||
      rune == 0x2C ||
      rune == 0x2E ||
      rune == 0x2F ||
      rune == 0x3A ||
      rune == 0x3B ||
      rune == 0x3F ||
      rune == 0x5B ||
      rune == 0x5D ||
      rune == 0x7B ||
      rune == 0x7D ||
      rune == 0xAB ||
      rune == 0xBB ||
      (rune >= 0x2018 && rune <= 0x201F) ||
      rune == 0x2026 ||
      rune == 0x2039 ||
      rune == 0x203A ||
      rune == 0x3001 ||
      rune == 0x3002 ||
      (rune >= 0x3008 && rune <= 0x3011) ||
      rune == 0xFF01 ||
      rune == 0xFF08 ||
      rune == 0xFF09 ||
      rune == 0xFF0C ||
      rune == 0xFF0E ||
      rune == 0xFF1A ||
      rune == 0xFF1B ||
      rune == 0xFF1F ||
      rune == 0xFF3B ||
      rune == 0xFF3D;

  static bool _isBlankRune(int rune) =>
      rune == 0x20 || rune == 0x09 || rune == 0x0A || rune == 0x0D;

  /// Combining diacritical/symbol marks, variation selectors,
  /// emoji skin-tone modifiers (U+1F3FB-U+1F3FF) and Mongolian
  /// free variation selectors (U+180B-U+180D): meaningful only
  /// on a preceding base character, corrupt catalog text standing
  /// alone. Script-internal combining
  /// blocks are not listed: they are ordinary orthography in
  /// their scripts and never stand at a word start in real text
  /// the way a stray accent or presentation selector does.
  static bool _isMarkOrSelector(int rune) =>
      (rune >= 0x0300 && rune <= 0x036F) ||
      (rune >= 0x1AB0 && rune <= 0x1AFF) ||
      (rune >= 0x1DC0 && rune <= 0x1DFF) ||
      (rune >= 0x20D0 && rune <= 0x20FF) ||
      (rune >= 0xFE00 && rune <= 0xFE0F) ||
      (rune >= 0xFE20 && rune <= 0xFE2F) ||
      (rune >= 0xE0100 && rune <= 0xE01EF) ||
      (rune >= 0x1F3FB && rune <= 0x1F3FF) ||
      (rune >= 0x180B && rune <= 0x180D) ||
      // Siklus237: Cyrillic titlo combining letters and
      // musical combining stem/flag/articulation marks are
      // the same baseless shape: on a real base they are
      // ordinary orthography and stay exact, standing alone
      // they are corrupt catalog text.
      (rune >= 0x2DE0 && rune <= 0x2DFF) ||
      (rune >= 0x1D165 && rune <= 0x1D169) ||
      (rune >= 0x1D16D && rune <= 0x1D172) ||
      (rune >= 0x1D17B && rune <= 0x1D182) ||
      // Siklus238: Hebrew accents/points and Arabic vowel
      // marks are the same baseless shape: on a real base
      // they are ordinary orthography and stay exact,
      // standing alone they are corrupt catalog text.
      (rune >= 0x0591 && rune <= 0x05BD) ||
      rune == 0x05BF ||
      (rune >= 0x05C1 && rune <= 0x05C2) ||
      (rune >= 0x05C4 && rune <= 0x05C7) ||
      (rune >= 0x064B && rune <= 0x065F) ||
      rune == 0x0670 ||
      (rune >= 0x06D6 && rune <= 0x06DC) ||
      (rune >= 0x06DF && rune <= 0x06E4) ||
      (rune >= 0x06E7 && rune <= 0x06E8) ||
      (rune >= 0x06EA && rune <= 0x06ED) ||
      // Siklus239: Devanagari and Bengali combining vowel
      // signs, virama and accents are the same baseless
      // shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      (rune >= 0x0900 && rune <= 0x0902) ||
      rune == 0x093A ||
      rune == 0x093C ||
      (rune >= 0x0941 && rune <= 0x0948) ||
      rune == 0x094D ||
      (rune >= 0x0951 && rune <= 0x0957) ||
      (rune >= 0x0962 && rune <= 0x0963) ||
      rune == 0x0981 ||
      rune == 0x09BC ||
      (rune >= 0x09C1 && rune <= 0x09C4) ||
      rune == 0x09CD ||
      (rune >= 0x09E2 && rune <= 0x09E3) ||
      // Siklus240: Thai and Lao combining vowel signs,
      // tone marks and accents are the same baseless
      // shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      rune == 0x0E31 ||
      (rune >= 0x0E34 && rune <= 0x0E3A) ||
      (rune >= 0x0E47 && rune <= 0x0E4E) ||
      rune == 0x0EB1 ||
      (rune >= 0x0EB4 && rune <= 0x0EBC) ||
      (rune >= 0x0EC8 && rune <= 0x0ECD) ||
      // Siklus241: Tamil and Myanmar combining vowel signs,
      // virama and medials are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog text.
      rune == 0x0B82 ||
      rune == 0x0BC0 ||
      rune == 0x0BCD ||
      (rune >= 0x102D && rune <= 0x1030) ||
      (rune >= 0x1032 && rune <= 0x1037) ||
      rune == 0x1039 ||
      rune == 0x103A ||
      rune == 0x103D ||
      rune == 0x103E ||
      rune == 0x1058 ||
      rune == 0x1059 ||
      (rune >= 0x105E && rune <= 0x1060) ||
      (rune >= 0x1071 && rune <= 0x1074) ||
      rune == 0x1082 ||
      rune == 0x1085 ||
      rune == 0x1086 ||
      rune == 0x108D ||
      rune == 0x109D ||
      // Siklus242: Tibetan, Khmer and Malayalam combining
      // vowel signs, virama, coeng and subjoined consonants
      // are the same baseless shape: on a real base they are
      // ordinary orthography and stay exact, standing alone
      // they are corrupt catalog text.
      (rune >= 0x0F71 && rune <= 0x0F7D) ||
      (rune >= 0x0F80 && rune <= 0x0F84) ||
      (rune >= 0x0F86 && rune <= 0x0F87) ||
      (rune >= 0x0F90 && rune <= 0x0FBC) ||
      (rune >= 0x17B7 && rune <= 0x17BD) ||
      rune == 0x17C6 ||
      (rune >= 0x17C9 && rune <= 0x17D3) ||
      rune == 0x17DD ||
      (rune >= 0x0D00 && rune <= 0x0D01) ||
      (rune >= 0x0D3B && rune <= 0x0D3C) ||
      (rune >= 0x0D41 && rune <= 0x0D44) ||
      rune == 0x0D4D ||
      (rune >= 0x0D62 && rune <= 0x0D63) ||
      // Siklus243: Gurmukhi, Gujarati and Oriya combining
      // vowel signs, nukta and virama are the same baseless
      // shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      (rune >= 0x0A01 && rune <= 0x0A02) ||
      rune == 0x0A3C ||
      (rune >= 0x0A41 && rune <= 0x0A42) ||
      (rune >= 0x0A47 && rune <= 0x0A48) ||
      (rune >= 0x0A4B && rune <= 0x0A4D) ||
      rune == 0x0A51 ||
      (rune >= 0x0A70 && rune <= 0x0A71) ||
      rune == 0x0A75 ||
      (rune >= 0x0A81 && rune <= 0x0A82) ||
      rune == 0x0ABC ||
      (rune >= 0x0AC1 && rune <= 0x0AC5) ||
      (rune >= 0x0AC7 && rune <= 0x0AC8) ||
      rune == 0x0ACD ||
      (rune >= 0x0AE2 && rune <= 0x0AE3) ||
      (rune >= 0x0AFA && rune <= 0x0AFF) ||
      rune == 0x0B01 ||
      rune == 0x0B3C ||
      rune == 0x0B3F ||
      (rune >= 0x0B41 && rune <= 0x0B44) ||
      rune == 0x0B4D ||
      (rune >= 0x0B55 && rune <= 0x0B56) ||
      (rune >= 0x0B62 && rune <= 0x0B63) ||
      // Siklus244: Telugu, Kannada and Sinhala combining
      // vowel signs, nukta and virama are the same baseless
      // shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      rune == 0x0C00 ||
      rune == 0x0C04 ||
      rune == 0x0C3C ||
      (rune >= 0x0C3E && rune <= 0x0C40) ||
      (rune >= 0x0C46 && rune <= 0x0C48) ||
      (rune >= 0x0C4A && rune <= 0x0C4D) ||
      (rune >= 0x0C55 && rune <= 0x0C56) ||
      (rune >= 0x0C62 && rune <= 0x0C63) ||
      rune == 0x0C81 ||
      rune == 0x0CBC ||
      rune == 0x0CBF ||
      rune == 0x0CC6 ||
      (rune >= 0x0CCC && rune <= 0x0CCD) ||
      (rune >= 0x0CE2 && rune <= 0x0CE3) ||
      rune == 0x0D81 ||
      rune == 0x0DCA ||
      (rune >= 0x0DD2 && rune <= 0x0DD4) ||
      rune == 0x0DD6 ||
      // Siklus245: Telugu, Kannada and Sinhala spacing (Mc)
      // vowel signs, anusvara and visarga are the same
      // baseless shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they are
      // corrupt catalog text.
      (rune >= 0x0C01 && rune <= 0x0C03) ||
      (rune >= 0x0C41 && rune <= 0x0C44) ||
      (rune >= 0x0C82 && rune <= 0x0C83) ||
      rune == 0x0CBE ||
      (rune >= 0x0CC0 && rune <= 0x0CC4) ||
      (rune >= 0x0CC7 && rune <= 0x0CC8) ||
      (rune >= 0x0CCA && rune <= 0x0CCB) ||
      (rune >= 0x0CD5 && rune <= 0x0CD6) ||
      rune == 0x0CF3 ||
      (rune >= 0x0D82 && rune <= 0x0D83) ||
      (rune >= 0x0DCF && rune <= 0x0DD1) ||
      (rune >= 0x0DD8 && rune <= 0x0DDF) ||
      (rune >= 0x0DF2 && rune <= 0x0DF3) ||
      // Siklus246: Devanagari, Bengali and Tamil spacing
      // (Mc) vowel signs, anusvara and visarga are the same
      // baseless shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they are
      // corrupt catalog text.
      rune == 0x0903 ||
      rune == 0x093B ||
      (rune >= 0x093E && rune <= 0x0940) ||
      (rune >= 0x0949 && rune <= 0x094C) ||
      (rune >= 0x094E && rune <= 0x094F) ||
      (rune >= 0x0982 && rune <= 0x0983) ||
      (rune >= 0x09BE && rune <= 0x09C0) ||
      (rune >= 0x09C7 && rune <= 0x09C8) ||
      (rune >= 0x09CB && rune <= 0x09CC) ||
      rune == 0x09D7 ||
      (rune >= 0x0BBE && rune <= 0x0BBF) ||
      (rune >= 0x0BC1 && rune <= 0x0BC2) ||
      (rune >= 0x0BC6 && rune <= 0x0BC8) ||
      (rune >= 0x0BCA && rune <= 0x0BCC) ||
      rune == 0x0BD7 ||
      // Siklus247: Gurmukhi, Gujarati and Oriya spacing
      // (Mc) vowel signs, anusvara and visarga are the same
      // baseless shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they are
      // corrupt catalog text.
      rune == 0x0A03 ||
      (rune >= 0x0A3E && rune <= 0x0A40) ||
      rune == 0x0A83 ||
      (rune >= 0x0ABE && rune <= 0x0AC0) ||
      rune == 0x0AC9 ||
      (rune >= 0x0ACB && rune <= 0x0ACC) ||
      (rune >= 0x0B02 && rune <= 0x0B03) ||
      rune == 0x0B3E ||
      rune == 0x0B40 ||
      (rune >= 0x0B47 && rune <= 0x0B48) ||
      (rune >= 0x0B4B && rune <= 0x0B4C) ||
      rune == 0x0B57 ||
      // Siklus248: Malayalam, Myanmar and Khmer spacing
      // (Mc) vowel signs, medials and tone marks are the
      // same baseless shape: on a real base they are
      // ordinary orthography and stay exact, standing
      // alone they are corrupt catalog text.
      (rune >= 0x0D02 && rune <= 0x0D03) ||
      (rune >= 0x0D3E && rune <= 0x0D40) ||
      (rune >= 0x0D46 && rune <= 0x0D48) ||
      (rune >= 0x0D4A && rune <= 0x0D4C) ||
      rune == 0x0D57 ||
      (rune >= 0x102B && rune <= 0x102C) ||
      rune == 0x1031 ||
      rune == 0x1038 ||
      (rune >= 0x103B && rune <= 0x103C) ||
      (rune >= 0x1056 && rune <= 0x1057) ||
      (rune >= 0x1062 && rune <= 0x1064) ||
      (rune >= 0x1067 && rune <= 0x106D) ||
      (rune >= 0x1083 && rune <= 0x1084) ||
      (rune >= 0x1087 && rune <= 0x108C) ||
      rune == 0x108F ||
      (rune >= 0x109A && rune <= 0x109C) ||
      rune == 0x17B6 ||
      (rune >= 0x17BE && rune <= 0x17C5) ||
      (rune >= 0x17C7 && rune <= 0x17C8) ||
      // Siklus249: Tibetan, Limbu and Lepcha spacing (Mc)
      // vowel signs are the same baseless shape: on a real
      // base they are ordinary orthography and stay exact,
      // standing alone they are corrupt catalog text.
      (rune >= 0x0F3E && rune <= 0x0F3F) ||
      rune == 0x0F7F ||
      (rune >= 0x1923 && rune <= 0x1926) ||
      (rune >= 0x1929 && rune <= 0x192B) ||
      (rune >= 0x1930 && rune <= 0x1931) ||
      (rune >= 0x1933 && rune <= 0x1938) ||
      (rune >= 0x1C24 && rune <= 0x1C2B) ||
      (rune >= 0x1C34 && rune <= 0x1C35) ||
      // Siklus259: Lepcha non-spacing (Mn) vowel/consonant
      // signs and nukta are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog text.
      (rune >= 0x1C2C && rune <= 0x1C33) ||
      (rune >= 0x1C36 && rune <= 0x1C37) ||
      // Siklus250: Saurashtra, Javanese and Balinese spacing
      // (Mc) vowel signs, anusvara and visarga are the same
      // baseless shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they are
      // corrupt catalog text.
      (rune >= 0xA880 && rune <= 0xA881) ||
      (rune >= 0xA8B4 && rune <= 0xA8C3) ||
      rune == 0xA983 ||
      (rune >= 0xA9B4 && rune <= 0xA9B5) ||
      (rune >= 0xA9BA && rune <= 0xA9BB) ||
      (rune >= 0xA9BE && rune <= 0xA9C0) ||
      rune == 0x1B04 ||
      rune == 0x1B35 ||
      rune == 0x1B3B ||
      (rune >= 0x1B3D && rune <= 0x1B41) ||
      (rune >= 0x1B43 && rune <= 0x1B44) ||
      // Siklus251: Tai Tham, Cham and Meetei Mayek spacing
      // (Mc) vowel signs are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog text.
      rune == 0x1A55 ||
      rune == 0x1A57 ||
      rune == 0x1A61 ||
      (rune >= 0x1A63 && rune <= 0x1A64) ||
      (rune >= 0x1A6D && rune <= 0x1A72) ||
      (rune >= 0xAA2F && rune <= 0xAA30) ||
      (rune >= 0xAA33 && rune <= 0xAA34) ||
      rune == 0xAA4D ||
      (rune >= 0xABE3 && rune <= 0xABE4) ||
      (rune >= 0xABE6 && rune <= 0xABE7) ||
      (rune >= 0xABE9 && rune <= 0xABEA) ||
      rune == 0xABEC ||
      // Siklus252: Sundanese, Buginese and Meetei Mayek
      // Extensions spacing (Mc) vowel signs are the same
      // baseless shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      rune == 0x1B82 ||
      rune == 0x1BA1 ||
      (rune >= 0x1BA6 && rune <= 0x1BA7) ||
      rune == 0x1BAA ||
      (rune >= 0x1A19 && rune <= 0x1A1A) ||
      rune == 0xAAEB ||
      (rune >= 0xAAEE && rune <= 0xAAEF) ||
      rune == 0xAAF5 ||
      // Siklus253: Philippine script marks (Tagalog,
      // Hanunoo, Buhid, Tagbanwa vowel signs and pamudpod,
      // Mc/Mn) are the same baseless shape: on a real base
      // they are ordinary orthography and stay exact,
      // standing alone they are corrupt catalog text.
      (rune >= 0x1712 && rune <= 0x1715) ||
      (rune >= 0x1732 && rune <= 0x1734) ||
      (rune >= 0x1752 && rune <= 0x1753) ||
      (rune >= 0x1772 && rune <= 0x1773) ||
      // Siklus254: Limbu and Buginese vowel signs and
      // marks (Mc/Mn) are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog
      // text.
      (rune >= 0x1920 && rune <= 0x1922) ||
      (rune >= 0x1927 && rune <= 0x1928) ||
      rune == 0x1932 ||
      (rune >= 0x1939 && rune <= 0x193B) ||
      (rune >= 0x1A17 && rune <= 0x1A18) ||
      rune == 0x1A1B ||
      // Siklus255: Tai Tham combining vowel signs, tone
      // marks and accents are the same baseless shape:
      // on a real base they are ordinary orthography and
      // stay exact, standing alone they are corrupt
      // catalog text.
      rune == 0x1A56 ||
      (rune >= 0x1A58 && rune <= 0x1A5E) ||
      rune == 0x1A60 ||
      rune == 0x1A62 ||
      (rune >= 0x1A65 && rune <= 0x1A6C) ||
      (rune >= 0x1A73 && rune <= 0x1A7C) ||
      rune == 0x1A7F ||
      // Siklus256: Balinese combining vowel signs, signs
      // and musical combining marks are the same baseless
      // shape: on a real base they are ordinary
      // orthography and stay exact, standing alone they
      // are corrupt catalog text.
      (rune >= 0x1B00 && rune <= 0x1B03) ||
      rune == 0x1B34 ||
      (rune >= 0x1B36 && rune <= 0x1B3A) ||
      rune == 0x1B3C ||
      rune == 0x1B42 ||
      (rune >= 0x1B6B && rune <= 0x1B73) ||
      // Siklus257: Sundanese combining vowel signs, signs
      // and virama are the same baseless shape: on a real
      // base they are ordinary orthography and stay exact,
      // standing alone they are corrupt catalog text.
      (rune >= 0x1B80 && rune <= 0x1B81) ||
      (rune >= 0x1BA2 && rune <= 0x1BA5) ||
      (rune >= 0x1BA8 && rune <= 0x1BA9) ||
      (rune >= 0x1BAB && rune <= 0x1BAD) ||
      // Siklus258: Batak vowel/consonant signs are the
      // same baseless shape: on a real base they are
      // ordinary orthography and stay exact, standing
      // alone they are corrupt catalog text.
      (rune >= 0x1BE6 && rune <= 0x1BF3) ||
      // Siklus260: Syriac superscript alaph and vowel/
      // accent marks are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog
      // text.
      rune == 0x0711 ||
      (rune >= 0x0730 && rune <= 0x074A) ||
      // Siklus261: Vedic Extensions tone/chant marks and
      // spacing signs are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog
      // text.
      (rune >= 0x1CD0 && rune <= 0x1CD2) ||
      (rune >= 0x1CD4 && rune <= 0x1CE8) ||
      rune == 0x1CED ||
      rune == 0x1CF4 ||
      (rune >= 0x1CF7 && rune <= 0x1CF9) ||
      // Siklus262: Thaana, NKo and Samaritan combining
      // vowel/tone marks are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog
      // text.
      (rune >= 0x07A6 && rune <= 0x07B0) ||
      (rune >= 0x07EB && rune <= 0x07F3) ||
      rune == 0x07FD ||
      (rune >= 0x0816 && rune <= 0x0819) ||
      (rune >= 0x081B && rune <= 0x0823) ||
      (rune >= 0x0825 && rune <= 0x0827) ||
      (rune >= 0x0829 && rune <= 0x082D) ||
      // Siklus263: Arabic, Mandaic and Arabic Extended-B
      // combining marks are the same baseless shape: on a
      // real base they are ordinary orthography and stay
      // exact, standing alone they are corrupt catalog text.
      (rune >= 0x0610 && rune <= 0x061A) ||
      (rune >= 0x0859 && rune <= 0x085B) ||
      (rune >= 0x0898 && rune <= 0x089F) ||
      (rune >= 0x08CA && rune <= 0x08E1) ||
      (rune >= 0x08E3 && rune <= 0x08FF) ||
      // Siklus264: remaining BMP Mc/Mn/Me marks below A900
      // (Cyrillic, Bengali, Lao, Tibetan, Ethiopic,
      // Mongolian, Coptic, Tifinagh, ideographic, kana,
      // Bamum, Syloti Nagri, Saurashtra and Devanagari
      // Extended) are the same baseless shape: on a real
      // base they are ordinary orthography and stay exact,
      // standing alone they are corrupt catalog text.
      (rune >= 0x0483 && rune <= 0x0489) ||
      rune == 0x09FE ||
      rune == 0x0ECE ||
      (rune >= 0x0F18 && rune <= 0x0F19) ||
      rune == 0x0F35 ||
      rune == 0x0F37 ||
      rune == 0x0F39 ||
      rune == 0x0F7E ||
      (rune >= 0x0F8D && rune <= 0x0F8F) ||
      rune == 0x0FC6 ||
      (rune >= 0x135D && rune <= 0x135F) ||
      rune == 0x180F ||
      (rune >= 0x1885 && rune <= 0x1886) ||
      rune == 0x18A9 ||
      (rune >= 0x2CEF && rune <= 0x2CF1) ||
      rune == 0x2D7F ||
      (rune >= 0x302A && rune <= 0x302F) ||
      (rune >= 0x3099 && rune <= 0x309A) ||
      (rune >= 0xA66F && rune <= 0xA672) ||
      (rune >= 0xA674 && rune <= 0xA67D) ||
      (rune >= 0xA69E && rune <= 0xA69F) ||
      (rune >= 0xA6F0 && rune <= 0xA6F1) ||
      rune == 0xA802 ||
      rune == 0xA806 ||
      rune == 0xA80B ||
      (rune >= 0xA823 && rune <= 0xA827) ||
      rune == 0xA82C ||
      (rune >= 0xA8C4 && rune <= 0xA8C5) ||
      (rune >= 0xA8E0 && rune <= 0xA8F1) ||
      rune == 0xA8FF;

  /// Drop the corrupt shapes [_hasCorruptFlagOrJoiner] rejects:
  /// the last indicator of an odd-length run (whole pairs in the
  /// run stay), every dangling joiner, and every combining mark
  /// or variation selector with no base since the last
  /// whitespace (a dropped mark never becomes the next mark's
  /// base, so a baseless run drops whole).
  static String _stripCorruptFlagOrJoiner(String text) {
    final runes = text.runes.toList();
    final drop = <int>{};
    var hasBase = false;
    for (var i = 0; i < runes.length; i++) {
      final rune = runes[i];
      if (_isBlankRune(rune)) {
        hasBase = false;
        continue;
      }
      if (_isMarkOrSelector(rune)) {
        if (!hasBase) drop.add(i);
        continue;
      }
      if (rune != 0x200D && rune != 0x200C) {
        hasBase = !_isProsePunctuation(rune);
      }
      if ((rune == 0x200D || rune == 0x200C) &&
          _isDanglingJoiner(runes, i)) {
        drop.add(i);
      }
      if (rune >= 0x1F1E6 && rune <= 0x1F1FF) {
        final start = i;
        while (i < runes.length &&
            runes[i] >= 0x1F1E6 &&
            runes[i] <= 0x1F1FF) {
          i++;
        }
        if ((i - start).isOdd) drop.add(i - 1);
        i--;
      }
    }
    if (drop.isEmpty) return text;
    return String.fromCharCodes(<int>[
      for (var i = 0; i < runes.length; i++)
        if (!drop.contains(i)) runes[i],
    ]);
  }

  static bool _hasLoneSurrogate(String text) {
    for (var i = 0; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (i + 1 >= text.length) return true;
        final next = text.codeUnitAt(i + 1);
        if (next < 0xDC00 || next > 0xDFFF) return true;
        i++;
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return true;
      }
    }
    return false;
  }

  /// Deterministic rerank: drop below-threshold, seed and owned
  /// ids; dedupe keeping the best score; cap per series; order by
  /// score, then popularity, then id; cap at [topK]. A non-finite
  /// [minScore] is a corrupt threshold and admits nothing:
  /// `score < NaN` is always false, so without this guard a NaN
  /// (or -Infinity) threshold would fail open and admit every
  /// candidate however weak.
  static List<SemanticCandidate> rerank(
    List<SemanticCandidate> candidates, {
    required double minScore,
    Set<String> excludeIds = const <String>{},
    int topK = defaultTopK,
  }) {
    if (!minScore.isFinite) return const <SemanticCandidate>[];
    // Normalize exclusions once: a padded ' a ' is the same seed
    // or owned title as 'a' (series ids are trimmed the same
    // way), so it must not leak back into the rail. Blank or
    // charset-invalid exclusions match no valid candidate id.
    final excluded = <String>{
      for (final id in excludeIds)
        if (isValidCatalogId(id.trim())) id.trim(),
    };
    final best = <String, SemanticCandidate>{};
    for (final raw in candidates) {
      // Normalize the series id once, before dedupe and the cap:
      // a padded ' s1 ' is the same series as 's1' (otherwise it
      // evades the per-series cap in its own bucket), and a blank
      // series is unknown, exactly like null (otherwise each blank
      // variant gets its own bucket and a blank duplicate beats a
      // known series on the full tie as the smaller id). A series
      // id outside the catalog charset ('s 1', a URL) is corrupt
      // index data, not a series: unknown too, so it neither
      // takes a cap bucket nor beats a known series on the tie.
      // Case variants ('S1' vs 's1') are the same franchise
      // grouping, not two series: lowercase is the grouping
      // identity, so they share one cap bucket and one tie
      // outcome instead of flooding the rail past the cap.
      final trimmedSeries = raw.seriesId?.trim();
      final validSeries =
          trimmedSeries != null && isValidCatalogId(trimmedSeries)
              ? trimmedSeries.toLowerCase()
              : null;
      // A padded candidate id is the same title as its plain form
      // (seed, series and exclude ids are trimmed the same way):
      // normalize it so the row is kept under the plain identity
      // and dedupes/excludes against it, instead of dropping a
      // valid candidate for index padding alone.
      final trimmedId = raw.id.trim();
      final candidate = validSeries == raw.seriesId && trimmedId == raw.id
          ? raw
          : SemanticCandidate(
              id: trimmedId,
              score: raw.score,
              popularity: raw.popularity,
              seriesId: validSeries,
            );
      if (!isValidCatalogId(candidate.id)) continue;
      // Cosine similarity lives in [-1, 1] by construction; a score
      // outside that range is corrupt index data, not a stronger
      // match, and must not lead the rail or shadow a valid
      // duplicate of the same id.
      if (!candidate.score.isFinite ||
          candidate.score < -1 ||
          candidate.score > 1 ||
          candidate.score < minScore) {
        continue;
      }
      if (excluded.contains(candidate.id)) continue;
      final existing = best[candidate.id];
      // A duplicate at the same score keeps the more popular row:
      // otherwise the deterministic score/popularity/id order
      // depends on which duplicate the index happened to list
      // first. A strictly higher score still wins outright. On a
      // full score/popularity tie the series decides the same way
      // in any input order: a known series beats an unknown one
      // (so the per-series cap cannot be evaded by listing the
      // null-series duplicate first), then the smaller series id.
      if (existing == null ||
          candidate.score > existing.score ||
          (candidate.score == existing.score &&
              (candidate.popularity > existing.popularity ||
                  (candidate.popularity == existing.popularity &&
                      _seriesWins(candidate.seriesId, existing.seriesId))))) {
        best[candidate.id] = candidate;
      }
    }
    final sorted = best.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        final byPopularity = b.popularity.compareTo(a.popularity);
        if (byPopularity != 0) return byPopularity;
        return a.id.compareTo(b.id);
      });
    final perSeries = <String, int>{};
    final out = <SemanticCandidate>[];
    final cap = topK.clamp(1, maxTopK);
    for (final candidate in sorted) {
      if (out.length >= cap) break;
      final series = candidate.seriesId;
      if (series != null) {
        final count = perSeries[series] ?? 0;
        if (count >= maxPerSeries) continue;
        perSeries[series] = count + 1;
      }
      out.add(candidate);
    }
    return out;
  }

  /// Whether series [a] deterministically beats series [b] on a
  /// full duplicate tie: known beats unknown, then smaller id.
  static bool _seriesWins(String? a, String? b) {
    if (a == b) return false;
    if (a == null) return false;
    if (b == null) return true;
    return a.compareTo(b) < 0;
  }

  /// Coarse bucket for analytics; raw seeds/titles are never logged.
  static String seedCountBucket(int seedCount) {
    if (seedCount <= 0) return '0';
    if (seedCount == 1) return '1';
    if (seedCount <= 5) return '2-5';
    if (seedCount <= maxSeeds) return '6-$maxSeeds';
    return '>$maxSeeds';
  }
}
