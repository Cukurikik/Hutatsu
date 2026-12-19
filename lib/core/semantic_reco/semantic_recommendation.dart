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
    if (queriesUsedToday >= maxQueriesPerDay) {
      return const SemanticPlan(block: SemanticBlock.budgetExhausted);
    }
    return SemanticPlan(
      block: SemanticBlock.none,
      model: model,
      namespace: model.namespace,
      topK: topK.clamp(1, maxTopK),
      minScore: minScore.clamp(0.0, 1.0),
      filters: sanitizeFilters(filters),
    );
  }

  /// Deduplicated, charset-valid seed ids, capped. Invalid ids are
  /// dropped, never repaired into a different title.
  static List<String> validSeedIds(List<String> seedIds) {
    final seen = <String>{};
    final out = <String>[];
    for (final id in seedIds) {
      if (out.length >= maxSeeds) break;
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
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed.length > 64) continue;
        out[entry.key] = trimmed;
      } else if (value is int) {
        if (entry.key == 'yearFrom' || entry.key == 'yearTo') {
          if (value < 1900 || value > 2100) continue;
        }
        out[entry.key] = value;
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
    var sumSquares = 0.0;
    for (final component in vector) {
      if (!component.isFinite) return null;
      sumSquares += component * component;
    }
    if (sumSquares <= 0 || !sumSquares.isFinite) return null;
    final norm = math.sqrt(sumSquares);
    return <double>[for (final c in vector) c / norm];
  }

  /// Cosine similarity of two already-normalized vectors, or null
  /// when dimensions differ or a component is non-finite.
  static double? cosine(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return null;
    var dot = 0.0;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].isFinite || !b[i].isFinite) return null;
      dot += a[i] * b[i];
    }
    if (!dot.isFinite) return null;
    return dot.clamp(-1.0, 1.0);
  }

  /// Build the text that may be embedded for one catalog title.
  /// Only [allowedEmbeddingFields] are read; anything else in
  /// [fields] (reviews, user notes, queries) is ignored. URLs and
  /// email-shaped strings are stripped, synopsis and total length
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
        final cleaned = text.replaceAll(_urlOrEmail, ' ').trim();
        if (cleaned.isEmpty) continue;
        parts.add(
          cleaned.length > cap ? cleaned.substring(0, cap) : cleaned,
        );
      }
    }

    add('title', 300);
    add('alternativeTitles', 300);
    add('genres', 200);
    add('creators', 300);
    add('synopsis', maxSynopsisChars);
    final joined = parts.join('\n');
    return joined.length > maxEmbeddingTextChars
        ? joined.substring(0, maxEmbeddingTextChars)
        : joined;
  }

  /// Whether an upsert batch may proceed: bounded, every id valid,
  /// every text non-empty. One bad row blocks the batch whole.
  static bool isValidUpsertBatch(Map<String, String> idToText) {
    if (idToText.isEmpty || idToText.length > maxUpsertBatch) return false;
    for (final entry in idToText.entries) {
      if (!isValidCatalogId(entry.key)) return false;
      if (entry.value.trim().isEmpty) return false;
      if (entry.value.length > maxEmbeddingTextChars) return false;
    }
    return true;
  }

  /// Deterministic rerank: drop below-threshold, seed and owned
  /// ids; dedupe keeping the best score; cap per series; order by
  /// score, then popularity, then id; cap at [topK].
  static List<SemanticCandidate> rerank(
    List<SemanticCandidate> candidates, {
    required double minScore,
    Set<String> excludeIds = const <String>{},
    int topK = defaultTopK,
  }) {
    final best = <String, SemanticCandidate>{};
    for (final candidate in candidates) {
      if (!isValidCatalogId(candidate.id)) continue;
      if (!candidate.score.isFinite || candidate.score < minScore) continue;
      if (excludeIds.contains(candidate.id)) continue;
      final existing = best[candidate.id];
      if (existing == null || candidate.score > existing.score) {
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

  /// Coarse bucket for analytics; raw seeds/titles are never logged.
  static String seedCountBucket(int seedCount) {
    if (seedCount <= 0) return '0';
    if (seedCount == 1) return '1';
    if (seedCount <= 5) return '2-5';
    if (seedCount <= maxSeeds) return '6-$maxSeeds';
    return '>$maxSeeds';
  }
}
