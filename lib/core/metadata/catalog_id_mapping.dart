import 'package:hutatsu/core/types/id_url_types.dart';

/// Cross-catalogue identity mapping (TMDB / MAL / AniList / Kitsu) built
/// around one invariant: **never guess an id**. A wrong id does not 404 —
/// it plays a completely different show. Every ambiguous, partial, or
/// title-only case therefore resolves to [UncertainMapping] or
/// [UnmappedMapping], and the caller must fall back to a route that does
/// not need the mapping (or say plainly it cannot play this title),
/// instead of silently airing the wrong title.
///
/// The resolver is a pure function over an already-loaded snapshot of
/// [CrossCatalogRow]s, so it is exercised with no network. Rows normally
/// come from a build-time snapshot of a cross-id dataset (the
/// `anime-lists` family shape, see [parseCrossCatalogDataset]) or from
/// authoritative external ids a catalogue returns about itself.
///
/// Episode numbering does not carry over between catalogues: MAL files a
/// long-running series as one entry per cour, so season/episode
/// conversion comes from the row's `season` + `episodeOffset` fields,
/// never from arithmetic on the episode number alone.

enum Catalog { tmdb, mal, anilist, kitsu }

enum CatalogMediaKind { movie, tv, unknown }

/// Where a row's identity claim came from. This drives the confidence
/// score; [titleOnly] can never reach the confident threshold.
enum MappingProvenance {
  /// A catalogue stated the other id about itself (e.g. external_ids).
  authoritative,

  /// An id-join row from a cross-catalogue dataset snapshot.
  dataset,

  /// Season/offset derived because the data admits exactly one reading
  /// (a single non-film row for the series: season 1, offset 0).
  derived,

  /// Matched by title/year only. Never confident on its own.
  titleOnly,
}

/// The ids one title carries across catalogues. Any subset may be known.
/// [tmdbIsTv] disambiguates TMDB's movie vs TV namespaces, which reuse
/// the same numeric space — a bare TMDB id without it is not an identity.
class CatalogIds {
  const CatalogIds({
    this.tmdb,
    this.tmdbIsTv,
    this.mal,
    this.anilist,
    this.kitsu,
  });

  final TmdbId? tmdb;
  final bool? tmdbIsTv;
  final MalId? mal;
  final AnilistId? anilist;
  final KitsuId? kitsu;

  bool get isEmpty =>
      tmdb == null && mal == null && anilist == null && kitsu == null;

  bool has(Catalog catalog) => switch (catalog) {
    Catalog.tmdb => tmdb != null,
    Catalog.mal => mal != null,
    Catalog.anilist => anilist != null,
    Catalog.kitsu => kitsu != null && kitsu!.isNotEmpty,
  };

  /// The id in [catalog] as a comparable value, or null when unknown.
  /// TMDB ids are namespaced (`tv:123` vs `movie:123` vs `?:123`) so a
  /// movie and a series sharing a number never compare equal.
  Object? idFor(Catalog catalog) => switch (catalog) {
    Catalog.tmdb =>
      tmdb == null
          ? null
          : '${tmdbIsTv == null ? '?' : (tmdbIsTv! ? 'tv' : 'movie')}:$tmdb',
    Catalog.mal => mal,
    Catalog.anilist => anilist,
    Catalog.kitsu => (kitsu == null || kitsu!.isEmpty) ? null : kitsu,
  };

  /// Stable dedupe key: the first known id in catalogue order.
  String? get dedupeKey {
    for (final c in Catalog.values) {
      final id = idFor(c);
      if (id != null) return '${c.name}:$id';
    }
    return null;
  }

  /// Every catalogue key this title is known by, for dedupe checks
  /// that must match on ANY shared id, not just the first.
  Set<String> get allKeys => {
    for (final c in Catalog.values)
      if (idFor(c) != null) '${c.name}:${idFor(c)}',
  };

  CatalogIds merge(CatalogIds other) => CatalogIds(
    tmdb: tmdb ?? other.tmdb,
    tmdbIsTv: tmdbIsTv ?? other.tmdbIsTv,
    mal: mal ?? other.mal,
    anilist: anilist ?? other.anilist,
    kitsu: kitsu ?? other.kitsu,
  );

  Map<String, dynamic> toJson() => {
    if (tmdb != null) 'tmdbId': tmdb,
    if (tmdbIsTv != null) 'tmdbIsTv': tmdbIsTv,
    if (mal != null) 'malId': mal,
    if (anilist != null) 'anilistId': anilist,
    if (kitsu != null) 'kitsuId': kitsu,
  };

  /// Tolerant reader for our own persisted shape and common aliases.
  /// Non-positive numeric ids are treated as absent, never as identity.
  factory CatalogIds.fromJson(Map<String, dynamic> json) {
    int? pos(Object? v) {
      final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      return (n == null || n <= 0) ? null : n;
    }

    final kitsuRaw = json['kitsuId'] ?? json['kitsu_id'];
    final kitsu = kitsuRaw == null ? null : '$kitsuRaw'.trim();
    return CatalogIds(
      tmdb: TmdbId.fromNullable(pos(json['tmdbId'] ?? json['tmdb_id'])),
      tmdbIsTv: json['tmdbIsTv'] is bool
          ? json['tmdbIsTv'] as bool
          : switch ('${json['mediaType'] ?? json['media_type'] ?? ''}') {
              'tv' => true,
              'movie' => false,
              _ => null,
            },
      mal: MalId.fromNullable(
        pos(json['malId'] ?? json['mal_id'] ?? json['idMal']),
      ),
      anilist: AnilistId.fromNullable(
        pos(json['anilistId'] ?? json['anilist_id'] ?? json['idAnilist']),
      ),
      kitsu: (kitsu == null ||
              kitsu.isEmpty ||
              (int.tryParse(kitsu) != null && int.parse(kitsu) <= 0))
          ? null
          : KitsuId(kitsu),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogIds &&
      other.tmdb == tmdb &&
      other.tmdbIsTv == tmdbIsTv &&
      other.mal == mal &&
      other.anilist == anilist &&
      other.kitsu == kitsu;

  @override
  int get hashCode => Object.hash(tmdb, tmdbIsTv, mal, anilist, kitsu);

  @override
  String toString() => 'CatalogIds(${toJson()})';
}

/// One snapshot row: a title's ids plus, for TV, which season/cour this
/// entry covers. [season] and [episodeOffset] are in the TMDB numbering
/// system only — they must never be cross-read from another system's
/// fields, which genuinely disagree in real datasets.
class CrossCatalogRow {
  const CrossCatalogRow({
    required this.ids,
    this.kind = CatalogMediaKind.unknown,
    this.season,
    this.episodeOffset,
    this.provenance = MappingProvenance.dataset,
    this.year,
    this.titles = const [],
  });

  final CatalogIds ids;
  final CatalogMediaKind kind;

  /// TMDB season this entry belongs to, when the dataset states it.
  final int? season;

  /// Episodes of [season] that came before this cour. Null means the
  /// dataset did not state it — that is unknown, NOT zero. Defaulting
  /// it to 0 silently shifts an entire season.
  final int? episodeOffset;

  final MappingProvenance provenance;
  final int? year;
  final List<String> titles;

  CrossCatalogRow copyWith({
    int? season,
    int? episodeOffset,
    MappingProvenance? provenance,
  }) => CrossCatalogRow(
    ids: ids,
    kind: kind,
    season: season ?? this.season,
    episodeOffset: episodeOffset ?? this.episodeOffset,
    provenance: provenance ?? this.provenance,
    year: year,
    titles: titles,
  );
}

class MappingCandidate {
  const MappingCandidate({
    required this.row,
    required this.score,
    required this.reasons,
  });

  final CrossCatalogRow row;

  /// 0..1 confidence. [CatalogIdResolver.confidentThreshold] is the bar
  /// for acting on a mapping without asking/falling back.
  final double score;
  final List<String> reasons;
}

sealed class MappingResult {
  const MappingResult();
}

/// Safe to act on: one unambiguous target at or above the threshold.
class ConfidentMapping extends MappingResult {
  const ConfidentMapping({
    required this.ids,
    required this.target,
    required this.score,
    required this.reasons,
    this.mappedEpisode,
  });

  final CatalogIds ids;

  /// The resolved id in the requested catalogue (see [CatalogIds.idFor]).
  final Object target;
  final double score;
  final List<String> reasons;

  /// Episode number inside the target entry (cour-adjusted), when an
  /// episode was asked for. Null for id-only resolution.
  final int? mappedEpisode;
}

/// Something matched, but acting on it would be a guess. The caller
/// falls back to a route that does not need this mapping, or asks.
/// [candidates] is for display/diagnostics, not for picking the first.
class UncertainMapping extends MappingResult {
  const UncertainMapping({required this.reason, this.candidates = const []});

  final String reason;
  final List<MappingCandidate> candidates;
}

/// No row bridges these catalogues for this title. A normal outcome —
/// real mappings are partial — not an error.
class UnmappedMapping extends MappingResult {
  const UnmappedMapping({required this.reason});
  final String reason;
}

/// Snapshot bookkeeping so a refresh can be audited instead of re-argued.
class MappingSnapshotStats {
  const MappingSnapshotStats({
    required this.rows,
    required this.droppedInvalid,
    required this.ambiguousSlots,
    required this.derivedRows,
    this.generatedAt,
  });

  final int rows;
  final int droppedInvalid;

  /// `(series, season, offset)` slots claimed by several different
  /// foreign ids. Those rows are excluded from confident resolution:
  /// there is no non-guessing way to choose between them.
  final int ambiguousSlots;
  final int derivedRows;
  final DateTime? generatedAt;
}

class CatalogIdResolver {
  CatalogIdResolver._(this._rows, this._ambiguous, this.stats);

  factory CatalogIdResolver.fromRows(
    List<CrossCatalogRow> input, {
    DateTime? generatedAt,
  }) {
    var droppedInvalid = 0;
    final valid = <CrossCatalogRow>[];
    for (final row in input) {
      final ids = row.ids;
      final badNumeric =
          (ids.tmdb != null && ids.tmdb! <= 0) ||
          (ids.mal != null && ids.mal! <= 0) ||
          (ids.anilist != null && ids.anilist! <= 0);
      if (ids.isEmpty || badNumeric) {
        droppedInvalid++;
        continue;
      }
      if ((row.season != null && row.season! < 0) ||
          (row.episodeOffset != null && row.episodeOffset! < 0)) {
        droppedInvalid++;
        continue;
      }
      valid.add(row);
    }

    // Derivation: a series with exactly one non-film row in the whole
    // snapshot and no stated season admits exactly one reading —
    // season 1, offset 0. Two or more rows are genuinely ambiguous and
    // stay underived. Grouping is by TMDB series id when present,
    // otherwise by MAL id (the cour-split side).
    var derivedRows = 0;
    final groups = <String, List<int>>{};
    for (var i = 0; i < valid.length; i++) {
      final row = valid[i];
      if (row.kind == CatalogMediaKind.movie) continue;
      final key =
          row.ids.idFor(Catalog.tmdb) != null
              ? 'tmdb:${row.ids.idFor(Catalog.tmdb)}'
              : row.ids.mal != null
              ? 'mal:${row.ids.mal}'
              : null;
      if (key != null) groups.putIfAbsent(key, () => []).add(i);
    }
    for (final indexes in groups.values) {
      if (indexes.length != 1) continue;
      final i = indexes.single;
      final row = valid[i];
      if (row.season == null &&
          row.provenance != MappingProvenance.titleOnly) {
        valid[i] = row.copyWith(
          season: 1,
          episodeOffset: row.episodeOffset ?? 0,
          provenance: MappingProvenance.derived,
        );
        derivedRows++;
      }
    }

    // Ambiguous slots: same (TMDB series, season, offset) claimed by
    // rows whose foreign ids disagree. Drop the whole slot from
    // confident resolution rather than picking a winner.
    final slotRows = <String, List<int>>{};
    for (var i = 0; i < valid.length; i++) {
      final row = valid[i];
      if (row.ids.tmdb == null || row.season == null) continue;
      if (row.episodeOffset == null) continue;
      final key =
          '${row.ids.idFor(Catalog.tmdb)}|${row.season}|${row.episodeOffset}';
      slotRows.putIfAbsent(key, () => []).add(i);
    }
    final ambiguous = <int>{};
    var ambiguousSlots = 0;
    for (final indexes in slotRows.values) {
      if (indexes.length < 2) continue;
      final foreign = <String>{
        for (final i in indexes)
          '${valid[i].ids.mal}|${valid[i].ids.anilist}|${valid[i].ids.kitsu}',
      };
      if (foreign.length > 1) {
        ambiguousSlots++;
        ambiguous.addAll(indexes);
      }
    }

    return CatalogIdResolver._(
      List.unmodifiable(valid),
      ambiguous,
      MappingSnapshotStats(
        rows: valid.length,
        droppedInvalid: droppedInvalid,
        ambiguousSlots: ambiguousSlots,
        derivedRows: derivedRows,
        generatedAt: generatedAt,
      ),
    );
  }

  final List<CrossCatalogRow> _rows;
  final Set<int> _ambiguous;
  final MappingSnapshotStats stats;

  static const double confidentThreshold = 0.8;

  static double baseScore(MappingProvenance provenance) => switch (provenance) {
    MappingProvenance.authoritative => 1.0,
    MappingProvenance.dataset => 0.95,
    MappingProvenance.derived => 0.8,
    MappingProvenance.titleOnly => 0.5,
  };

  /// Resolve [fromId] in catalogue [from] to catalogue [to].
  ///
  /// [fromId] is the raw id value (int for TMDB/MAL/AniList, String for
  /// Kitsu); for TMDB pass [kind] so the movie/TV namespace is pinned —
  /// without it, a number claimed by both namespaces is uncertain.
  /// Pass [season]/[episode] (TMDB numbering) to also map the episode
  /// across a cour split.
  MappingResult resolve({
    required Catalog from,
    required Object fromId,
    required Catalog to,
    CatalogMediaKind kind = CatalogMediaKind.unknown,
    int? season,
    int? episode,
  }) {
    if (episode != null && episode <= 0) {
      return const UnmappedMapping(reason: 'episode must be positive');
    }
    if (from == to) {
      return ConfidentMapping(
        ids: const CatalogIds(),
        target: fromId,
        score: 1,
        reasons: const ['identity'],
        mappedEpisode: episode,
      );
    }

    final matching = <int>[];
    for (var i = 0; i < _rows.length; i++) {
      final row = _rows[i];
      if (!_sourceMatches(row, from, fromId, kind)) continue;
      if (!row.ids.has(to)) continue;
      matching.add(i);
    }
    if (matching.isEmpty) {
      return UnmappedMapping(
        reason: 'no ${from.name}→${to.name} row for this title',
      );
    }

    MappingCandidate candidate(int i, List<String> extra) {
      final row = _rows[i];
      return MappingCandidate(
        row: row,
        score: baseScore(row.provenance),
        reasons: ['provenance:${row.provenance.name}', ...extra],
      );
    }

    // Ambiguous-slot rows never resolve confidently.
    final usable = matching.where((i) => !_ambiguous.contains(i)).toList();
    if (usable.isEmpty) {
      return UncertainMapping(
        reason: 'slot claimed by several different ids; refusing to guess',
        candidates: [for (final i in matching) candidate(i, ['ambiguous'])],
      );
    }

    final isMovie =
        kind == CatalogMediaKind.movie ||
        usable.every((i) => _rows[i].kind == CatalogMediaKind.movie);

    if (isMovie) {
      if (episode != null && episode > 1) {
        return const UncertainMapping(
          reason: 'movie entry has no episode beyond 1',
        );
      }
      return _singleTarget(usable, to, candidate, mappedEpisode: episode);
    }

    if (season == null || episode == null) {
      // Id-only: a cour-split series legitimately has several target
      // entries. Without a season/episode there is no single answer.
      return _singleTarget(usable, to, candidate);
    }

    // Cour pick: among this season's rows, the one whose offset is
    // strictly below the episode and latest-starting contains it.
    final seasonRows = usable.where((i) => _rows[i].season == season).toList();
    if (seasonRows.isEmpty) {
      return UncertainMapping(
        reason: 'no row states season $season; season is not derivable here',
        candidates: [for (final i in usable) candidate(i, const [])],
      );
    }
    final withOffset = seasonRows
        .where((i) => _rows[i].episodeOffset != null)
        .toList();
    if (withOffset.isEmpty) {
      return UncertainMapping(
        reason:
            'episode offset not stated for season $season; '
            'unknown offset is not zero',
        candidates: [for (final i in seasonRows) candidate(i, const [])],
      );
    }
    final containing = withOffset
        .where((i) => _rows[i].episodeOffset! < episode)
        .toList();
    if (containing.isEmpty) {
      return UncertainMapping(
        reason: 'episode $episode precedes every stated cour of season $season',
        candidates: [for (final i in seasonRows) candidate(i, const [])],
      );
    }
    final bestOffset = containing
        .map((i) => _rows[i].episodeOffset!)
        .reduce((a, b) => a > b ? a : b);
    final best = containing
        .where((i) => _rows[i].episodeOffset == bestOffset)
        .toList();
    return _singleTarget(
      best,
      to,
      candidate,
      mappedEpisode: episode - bestOffset,
    );
  }

  MappingResult _singleTarget(
    List<int> indexes,
    Catalog to,
    MappingCandidate Function(int, List<String>) candidate, {
    int? mappedEpisode,
  }) {
    final targets = <Object, List<int>>{};
    for (final i in indexes) {
      final target = _rows[i].ids.idFor(to);
      if (target != null) targets.putIfAbsent(target, () => []).add(i);
    }
    if (targets.isEmpty) {
      return UnmappedMapping(reason: 'no ${to.name} id on matching rows');
    }
    if (targets.length > 1) {
      return UncertainMapping(
        reason:
            '${targets.length} different ${to.name} entries match; '
            'refusing to pick one',
        candidates: [for (final i in indexes) candidate(i, const [])],
      );
    }
    // One target, possibly stated by several rows: take the strongest
    // provenance. Title-only evidence stays below the threshold.
    var bestIndex = indexes.first;
    var bestScore = -1.0;
    for (final i in indexes) {
      final score = baseScore(_rows[i].provenance);
      if (score > bestScore) {
        bestScore = score;
        bestIndex = i;
      }
    }
    final best = candidate(bestIndex, const []);
    if (bestScore < confidentThreshold) {
      return UncertainMapping(
        reason:
            'only ${best.row.provenance.name} evidence '
            '(score ${bestScore.toStringAsFixed(2)} < $confidentThreshold)',
        candidates: [best],
      );
    }
    if (mappedEpisode != null && mappedEpisode <= 0) {
      return const UncertainMapping(reason: 'mapped episode is not positive');
    }
    return ConfidentMapping(
      ids: best.row.ids,
      target: targets.keys.single,
      score: bestScore,
      reasons: best.reasons,
      mappedEpisode: mappedEpisode,
    );
  }

  bool _sourceMatches(
    CrossCatalogRow row,
    Catalog from,
    Object fromId,
    CatalogMediaKind kind,
  ) {
    switch (from) {
      case Catalog.tmdb:
        if (row.ids.tmdb == null || row.ids.tmdb != fromId) return false;
        // Pin the namespace when the caller knows it; a row that states
        // the opposite namespace is a different title sharing a number.
        if (kind == CatalogMediaKind.tv && row.ids.tmdbIsTv == false) {
          return false;
        }
        if (kind == CatalogMediaKind.movie && row.ids.tmdbIsTv == true) {
          return false;
        }
        return true;
      case Catalog.mal:
        return row.ids.mal != null && row.ids.mal == fromId;
      case Catalog.anilist:
        return row.ids.anilist != null && row.ids.anilist == fromId;
      case Catalog.kitsu:
        return row.ids.kitsu != null && row.ids.kitsu == '$fromId';
    }
  }

  /// Score a title-search candidate. Title evidence alone is capped
  /// below [confidentThreshold]: remakes, sequels, and localised titles
  /// make confident title joins wrong often enough that the only safe
  /// use is ranking candidates for a human/fallback, never auto-play.
  /// An id join ([idJoined]) is what lifts a candidate over the bar.
  static MappingCandidate scoreTitleCandidate({
    required CrossCatalogRow candidate,
    required String queryTitle,
    int? queryYear,
    CatalogMediaKind queryKind = CatalogMediaKind.unknown,
    bool idJoined = false,
  }) {
    var score = 0.0;
    final reasons = <String>[];
    final q = normalizeTitle(queryTitle);
    final titles = candidate.titles.map(normalizeTitle).toSet();
    if (q.isNotEmpty && titles.contains(q)) {
      score += 0.45;
      reasons.add('exact normalized title');
    } else if (q.isNotEmpty &&
        titles.any((t) => t.isNotEmpty && (t.startsWith(q) || q.startsWith(t)))) {
      score += 0.15;
      reasons.add('title prefix only');
    } else {
      reasons.add('title differs');
    }
    if (queryYear != null && candidate.year != null) {
      final delta = (candidate.year! - queryYear).abs();
      if (delta == 0) {
        score += 0.25;
        reasons.add('year exact');
      } else if (delta == 1) {
        score += 0.15;
        reasons.add('year within 1');
      } else {
        score -= 0.3;
        reasons.add('year differs by $delta');
      }
    } else {
      reasons.add('year unknown on one side');
    }
    if (queryKind != CatalogMediaKind.unknown &&
        candidate.kind != CatalogMediaKind.unknown) {
      if (queryKind == candidate.kind) {
        score += 0.1;
        reasons.add('kind matches');
      } else {
        score -= 0.3;
        reasons.add('kind differs');
      }
    }
    if (idJoined) {
      score += 0.35;
      reasons.add('id join');
    } else {
      // Hard cap: no id join, no confident mapping, however pretty the
      // title/year match looks.
      if (score > 0.64) score = 0.64;
      reasons.add('title-only evidence capped below confident');
    }
    return MappingCandidate(
      row: candidate,
      score: score.clamp(0.0, 1.0),
      reasons: reasons,
    );
  }

  /// Lowercase, keep only a–z 0–9 — so "Re:ZERO" and "Re Zero" compare
  /// equal. Deliberately lossy; it ranks candidates, it does not join.
  static String normalizeTitle(String s) =>
      s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
}

/// Parse a cross-id dataset snapshot in the `anime-lists` family shape
/// (`anime-list-mini.json`): entries carrying `mal_id`, `anilist_id`,
/// `kitsu_id`, `themoviedb_id`, plus `season` / `episode_offset`.
///
/// Strictness rules, each preventing a silent mis-play:
///  * TMDB-keyed rows read `season.tmdb` / `episode_offset.tmdb` ONLY.
///    A map without the `tmdb` key yields null (unknown), never the
///    `tvdb` value and never a defaulted 0.
///  * `themoviedb_id` may be a bare int (namespace unknown) or a map
///    like `{"tv": 123}` / `{"movie": 456}`; a map claiming both
///    namespaces for one entry is dropped as contradictory.
///  * Rows with no usable id at all are dropped and counted.
({List<CrossCatalogRow> rows, int dropped}) parseCrossCatalogDataset(
  List<dynamic> entries,
) {
  final rows = <CrossCatalogRow>[];
  var dropped = 0;

  int? posInt(Object? v) {
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return (n == null || n <= 0) ? null : n;
  }

  int? tmdbNumbering(Object? v) {
    if (v is num) return v.toInt();
    if (v is Map) {
      final tmdb = v['tmdb'];
      return tmdb is num ? tmdb.toInt() : null;
    }
    return null;
  }

  for (final entry in entries) {
    if (entry is! Map) {
      dropped++;
      continue;
    }
    final e = Map<String, dynamic>.from(entry);

    TmdbId? tmdb;
    bool? tmdbIsTv;
    var contradictory = false;
    final rawTmdb = e['themoviedb_id'] ?? e['tmdb_id'];
    if (rawTmdb is Map) {
      final tv = posInt(rawTmdb['tv']);
      final movie = posInt(rawTmdb['movie']);
      if (tv != null && movie != null) {
        contradictory = true;
      } else if (tv != null) {
        tmdb = TmdbId(tv);
        tmdbIsTv = true;
      } else if (movie != null) {
        tmdb = TmdbId(movie);
        tmdbIsTv = false;
      }
    } else {
      tmdb = TmdbId.fromNullable(posInt(rawTmdb));
    }
    if (contradictory) {
      dropped++;
      continue;
    }

    final kitsuRaw = e['kitsu_id'];
    final kitsu = kitsuRaw == null ? null : '$kitsuRaw'.trim();
    final ids = CatalogIds(
      tmdb: tmdb,
      tmdbIsTv: tmdbIsTv,
      mal: MalId.fromNullable(posInt(e['mal_id'])),
      anilist: AnilistId.fromNullable(posInt(e['anilist_id'])),
      kitsu: (kitsu == null ||
              kitsu.isEmpty ||
              (int.tryParse(kitsu) != null && int.parse(kitsu) <= 0))
          ? null
          : KitsuId(kitsu),
    );
    if (ids.isEmpty) {
      dropped++;
      continue;
    }

    final type = '${e['type'] ?? ''}'.toUpperCase();
    final kind = switch (type) {
      'MOVIE' => CatalogMediaKind.movie,
      'TV' || 'TV_SHORT' || 'ONA' || 'OVA' || 'SPECIAL' =>
        CatalogMediaKind.tv,
      _ => tmdbIsTv == null
          ? CatalogMediaKind.unknown
          : (tmdbIsTv ? CatalogMediaKind.tv : CatalogMediaKind.movie),
    };

    rows.add(
      CrossCatalogRow(
        ids: ids,
        kind: kind,
        season: kind == CatalogMediaKind.movie
            ? null
            : tmdbNumbering(e['season']),
        episodeOffset: kind == CatalogMediaKind.movie
            ? null
            : tmdbNumbering(e['episode_offset']),
      ),
    );
  }
  return (rows: rows, dropped: dropped);
}
