/// Multi-source Detail metadata merge with provenance and conflicts.
///
/// A Detail page is fed by more than one source: the metadata catalogue
/// (AniList / MyAnimeList / TMDB / Simkl), the matched extension source
/// that actually streams or serves chapters, and the badges lookup
/// (IMDb score + age rating). Historically the catalogue silently won
/// every field and the extension's detail was discarded except for its
/// episode list, so a missing catalogue synopsis stayed missing even
/// when the source had one, and nobody could tell where a year or a
/// score came from or that two sources disagreed about it.
///
/// This module is the deterministic merge for those contributions:
///
///  * Priority is the caller's list order (catalogue first, then the
///    extension, then badges) and never changes with arrival timing.
///    The first VALID value for a scalar field wins; later values do
///    not overwrite it, they are recorded as conflicts when they differ
///    materially (see [_materiallyDiffers] thresholds in code).
///  * List fields (genres, cast) are unioned in priority order with
///    case-insensitive dedupe, so a field is genuinely combined rather
///    than first-source-wins.
///  * Every field carries provenance: which sanitized source labels
///    contributed it and which one was chosen. Labels pass through
///    [sanitizeTransparencyLabel], so a credential-bearing or URL-shaped
///    source name can never reach the UI through provenance; a rejected
///    label falls back to a generic kind name, never the raw string.
///  * Unknown stays unknown: absent/invalid values (score 0 or out of
///    range, NaN/Infinity ratings, year 0/`0000`/`N/A`, status unknown,
///    episode count 0) are dropped, never invented or defaulted.
///  * Hostile input is capped, not crashed on: at most
///    [DetailMetadataMerge.maxContributions] contributions, bounded
///    string/list lengths, control/bidi/format characters stripped.
///
/// Privacy gate ([DetailMetadataMerge.project]): the same fail-closed
/// pattern as Detail source transparency. Sensitive fields are the
/// synopsis, cast and cover presence (the cover URL itself never
/// enters a contribution, only whether one exists, so a signed poster
/// URL cannot leak through provenance). For a restricted viewer
/// (guest / incognito / identity not loaded) sensitive fields
/// from a weak (extension) source are dropped unless the title is
/// proven non-adult by a classified source; for an adult title with
/// the 18+ toggle off, extension contributions are dropped entirely
/// and classified sensitive fields go too. Adult genre names are
/// removed from the merged genres whenever the viewer is restricted
/// or the toggle is off. Projection re-runs the merge on the filtered
/// contributions, so conflicts and provenance are recomputed and can
/// never quote a value the gate removed.
library;

import 'package:equatable/equatable.dart';

import '../models/media_detail.dart';
import '../models/media_item.dart' show foldFullwidthLatin;
import '../playback/source_transparency.dart';
import '../privacy/adult_genre.dart';
import '../profiles/profile_scope.dart';

/// One Detail field the merge knows how to combine.
enum DetailMetaField {
  synopsis,
  score,
  year,
  genres,
  status,
  episodeCount,
  cast,
  cover,
}

/// Where a contribution came from. [catalogue] and [badges] are
/// classified sources: their adult marking (or explicit non-adult
/// marking) is evidence. [extension] is weak: it may report adult,
/// but its silence proves nothing.
enum DetailMetaSourceKind { catalogue, extension, badges }

/// What the contributions prove about the title's adult marking.
enum DetailMetaClassification { adult, knownSafe, unknown }

/// The viewer context a merge is projected for. Mirrors
/// `SourceTransparencyContext`'s fail-closed reading: an identity
/// that has not loaded is restricted, never assumed adult. There
/// is no age/Kids leg (owner deleted the age gate totally;
/// ViewerProfile.isKids is constant false): restriction is
/// identity/guest/incognito only, plus the adult toggle.
class DetailMetaGate {
  const DetailMetaGate({
    required this.identityLoaded,
    required this.isGuest,
    required this.isIncognito,
    required this.adultToggle18,
  });

  /// The most restrictive gate: nothing sensitive from a weak source.
  static const DetailMetaGate restricted = DetailMetaGate(
    identityLoaded: false,
    isGuest: false,
    isIncognito: true,
    adultToggle18: false,
  );

  final bool identityLoaded;
  final bool isGuest;
  final bool isIncognito;

  /// The explicit 18+ source toggle.
  final bool adultToggle18;

  bool get restrictedViewer =>
      !identityLoaded || isGuest || isIncognito;
}

/// One source's claim about a title's metadata, before normalization.
/// Values are raw on purpose (a rating may arrive as NaN from a JS
/// extension); [DetailMetadataMerge.merge] validates and caps them.
class DetailMetaContribution extends Equatable {
  const DetailMetaContribution({
    required this.label,
    required this.kind,
    this.synopsis,
    this.score,
    this.rating,
    this.year,
    this.genres = const [],
    this.status,
    this.episodeCount,
    this.cast = const [],
    this.hasCover = false,
    this.isAdult,
  });

  /// Raw source name; sanitized during the merge, never shown raw.
  final String label;
  final DetailMetaSourceKind kind;
  final String? synopsis;

  /// Score on the 0..100 scale, when the source reports one.
  final num? score;

  /// Rating on the 0..10 scale (IMDb), when the source reports one.
  /// Converted to the 0..100 scale during the merge.
  final num? rating;

  /// Release year as the source spells it (`2024`, `2024-2025`, …).
  final String? year;
  final List<String> genres;
  final MediaStatus? status;

  /// Episodes/chapters the source lists. Zero means "not reported"
  /// for several catalogues, so it reads as unknown, not as none.
  final int? episodeCount;
  final List<String> cast;

  /// Whether the source has poster/banner art. Presence only: the
  /// URL itself is never carried into the merge.
  final bool hasCover;

  /// Adult evidence: true = marked adult, false = explicitly
  /// non-adult (only meaningful from a classified source),
  /// null = the source said nothing.
  final bool? isAdult;

  bool get isClassified => kind != DetailMetaSourceKind.extension;

  /// A contribution read off a fetched [MediaDetail]. A catalogue
  /// detail's `isAdult == false` is an explicit non-adult marking
  /// only when that catalogue actually reported an adult flag
  /// ([MediaDetail.adultFlagReported]: AniList/MAL/TMDB do, Simkl
  /// has no such field); otherwise the `false` is just the model
  /// default and stays unknown, exactly like an extension's. An
  /// adult genre/tag marks the title adult from either kind.
  factory DetailMetaContribution.fromDetail(
    MediaDetail detail, {
    required String label,
    required DetailMetaSourceKind kind,
    int? episodeCount,
  }) {
    final adultMarked =
        detail.isAdult ||
        detail.genres.any(isAdultGenreName) ||
        detail.tags.any((t) => isAdultGenreName(t.name));
    return DetailMetaContribution(
      label: label,
      kind: kind,
      synopsis: detail.description,
      score: detail.score,
      year: detail.year ?? detail.startDate?.year.toString(),
      genres: detail.genres,
      status: detail.status,
      episodeCount: episodeCount ?? detail.episodes.length,
      cast: detail.cast.isNotEmpty
          ? detail.cast
          : [for (final c in detail.castMembers) c.name],
      hasCover: detail.cover != null || detail.banner != null,
      isAdult: adultMarked
          ? true
          : (kind == DetailMetaSourceKind.catalogue &&
                    detail.adultFlagReported
                ? false
                : null),
    );
  }

  /// The badges lookup (IMDb score + age certification) as a
  /// classified contribution. An adult certification (TV-MA, R,
  /// NC-17, 18+…) marks the title adult; a known non-adult one is
  /// explicit safe evidence; NR/Unrated/unknown spellings prove
  /// nothing either way.
  factory DetailMetaContribution.fromBadges({
    String? ageRating,
    String? imdbRating,
  }) {
    return DetailMetaContribution(
      label: 'IMDb',
      kind: DetailMetaSourceKind.badges,
      rating: imdbRating == null ? null : double.tryParse(imdbRating),
      isAdult: _adultEvidenceFromAgeRating(ageRating),
    );
  }

  DetailMetaContribution _copy({
    String? label,
    bool clearSensitive = false,
    bool clearAdultGenres = false,
  }) {
    return DetailMetaContribution(
      label: label ?? this.label,
      kind: kind,
      synopsis: clearSensitive ? null : synopsis,
      score: score,
      rating: rating,
      year: year,
      genres: clearAdultGenres
          ? [for (final g in genres) if (!isAdultGenreName(g)) g]
          : genres,
      status: status,
      episodeCount: episodeCount,
      cast: clearSensitive ? const [] : cast,
      hasCover: clearSensitive ? false : hasCover,
      isAdult: isAdult,
    );
  }

  @override
  List<Object?> get props => [
    label,
    kind,
    synopsis,
    score,
    rating,
    year,
    genres,
    status,
    episodeCount,
    cast,
    hasCover,
    isAdult,
  ];
}

/// A material disagreement between sources about one field. [entries]
/// quotes each source's (sanitized, capped) value; [chosenLabel] is
/// the deterministic winner by priority. Sensitive-field conflicts
/// only exist in a projection the gate allowed to keep those values.
class DetailMetaConflict extends Equatable {
  const DetailMetaConflict({
    required this.field,
    required this.entries,
    required this.chosenLabel,
  });

  final DetailMetaField field;
  final List<({String label, String value})> entries;
  final String chosenLabel;

  @override
  List<Object?> get props => [field, entries, chosenLabel];
}

/// The merged result: chosen values, per-field provenance, conflicts,
/// and the normalized contributions (kept so the merge can be
/// re-projected for a different viewer or extended with badges
/// without refetching anything).
class DetailMetadataMerge extends Equatable {
  const DetailMetadataMerge._({
    required this.contributions,
    required this.classification,
    required this.synopsis,
    required this.score,
    required this.year,
    required this.genres,
    required this.status,
    required this.episodeCount,
    required this.cast,
    required this.hasCover,
    required this.provenance,
    required this.chosen,
    required this.conflicts,
  });

  /// Hard caps against hostile or broken sources.
  static const int maxContributions = 8;
  static const int maxSynopsisChars = 4000;
  static const int maxGenres = 24;
  static const int maxCast = 50;
  static const int maxEpisodeCount = 100000;

  /// Score disagreement (0..100 scale) that counts as material.
  /// Catalogues routinely differ by a point or two; more than five
  /// is a real disagreement worth surfacing.
  static const int materialScoreDelta = 5;

  /// Normalized contributions in priority order.
  final List<DetailMetaContribution> contributions;
  final DetailMetaClassification classification;

  final String? synopsis;

  /// 0..100, null when unknown (never zero-as-unknown).
  final int? score;
  final int? year;
  final List<String> genres;
  final MediaStatus? status;
  final int? episodeCount;
  final List<String> cast;
  final bool hasCover;

  /// Field → sanitized labels of every source that contributed a
  /// valid value for it, in priority order.
  final Map<DetailMetaField, List<String>> provenance;

  /// Field → sanitized label of the source whose value was chosen.
  final Map<DetailMetaField, String> chosen;

  final List<DetailMetaConflict> conflicts;

  /// Fields no source could fill. Honest unknowns, shown as such.
  List<DetailMetaField> get unknownFields => [
    for (final f in DetailMetaField.values)
      if (!provenance.containsKey(f)) f,
  ];

  bool get hasProvenance => provenance.isNotEmpty;

  /// Merge [raw] contributions in priority order (first = highest).
  /// Duplicate (kind, sanitized label) contributions keep the first
  /// occurrence only, so a source cannot argue with itself.
  ///
  /// Adult evidence is scanned from ALL of [raw] before the cap and
  /// the dedupe: two extensions whose labels both sanitize to the
  /// generic `Source`, or an adult marking past the contribution
  /// cap, must still tighten the classification — dropping the
  /// contribution that carries the marking must never drop the
  /// marking itself. Safe evidence, by contrast, only counts from
  /// contributions the merge actually kept.
  factory DetailMetadataMerge.merge(
    List<DetailMetaContribution> raw, {
    DetailMetaClassification? classificationOverride,
  }) {
    final seen = <(DetailMetaSourceKind, String)>{};
    final contributions = <DetailMetaContribution>[];
    for (final c in raw.take(maxContributions)) {
      final n = _normalize(c);
      if (!seen.add((n.kind, n.label))) continue;
      contributions.add(n);
    }

    final classification =
        classificationOverride ??
        (_hasAdultEvidence(raw)
            ? DetailMetaClassification.adult
            : _classify(contributions));
    final provenance = <DetailMetaField, List<String>>{};
    final chosen = <DetailMetaField, String>{};
    final conflicts = <DetailMetaConflict>[];

    void note(DetailMetaField f, String label) {
      (provenance[f] ??= []).add(label);
      chosen.putIfAbsent(f, () => label);
    }

    // Scalar fields: first valid value wins, material disagreement
    // from later sources is recorded, never silently overwritten.
    String? synopsis;
    final synopsisEntries = <({String label, String value})>[];
    int? score;
    final scoreEntries = <({String label, String value, int raw})>[];
    int? year;
    final yearEntries = <({String label, String value, int raw})>[];
    MediaStatus? status;
    final statusEntries = <({String label, String value})>[];
    int? episodeCount;
    final episodeEntries = <({String label, String value, int raw})>[];
    var hasCover = false;

    for (final c in contributions) {
      if (c.synopsis != null) {
        note(DetailMetaField.synopsis, c.label);
        synopsis ??= c.synopsis;
        synopsisEntries.add((label: c.label, value: c.synopsis!));
      }
      final s = c.score?.toInt();
      if (s != null) {
        note(DetailMetaField.score, c.label);
        score ??= s;
        scoreEntries.add((label: c.label, value: _scoreText(s), raw: s));
      }
      final y = c.year == null ? null : int.tryParse(c.year!);
      if (y != null) {
        note(DetailMetaField.year, c.label);
        year ??= y;
        yearEntries.add((label: c.label, value: '$y', raw: y));
      }
      if (c.status != null) {
        note(DetailMetaField.status, c.label);
        status ??= c.status;
        statusEntries.add((label: c.label, value: c.status!.name));
      }
      if (c.episodeCount != null) {
        note(DetailMetaField.episodeCount, c.label);
        episodeCount ??= c.episodeCount;
        episodeEntries.add((
          label: c.label,
          value: '${c.episodeCount}',
          raw: c.episodeCount!,
        ));
      }
      if (c.hasCover) {
        note(DetailMetaField.cover, c.label);
        hasCover = true;
      }
    }

    if (synopsisEntries.length > 1 &&
        synopsisEntries.any(
          (e) => _synopsisDiffers(synopsisEntries.first.value, e.value),
        )) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.synopsis,
          entries: [
            for (final e in synopsisEntries)
              (label: e.label, value: _cap(e.value, 160)),
          ],
          chosenLabel: synopsisEntries.first.label,
        ),
      );
    }
    if (scoreEntries.length > 1 &&
        scoreEntries.any(
          (e) => (e.raw - scoreEntries.first.raw).abs() > materialScoreDelta,
        )) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.score,
          entries: [
            for (final e in scoreEntries) (label: e.label, value: e.value),
          ],
          chosenLabel: scoreEntries.first.label,
        ),
      );
    }
    if (yearEntries.length > 1 &&
        yearEntries.any((e) => e.raw != yearEntries.first.raw)) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.year,
          entries: [
            for (final e in yearEntries) (label: e.label, value: e.value),
          ],
          chosenLabel: yearEntries.first.label,
        ),
      );
    }
    if (statusEntries.length > 1 &&
        statusEntries.any((e) => e.value != statusEntries.first.value)) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.status,
          entries: statusEntries,
          chosenLabel: statusEntries.first.label,
        ),
      );
    }
    if (episodeEntries.length > 1 &&
        episodeEntries.any((e) => e.raw != episodeEntries.first.raw)) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.episodeCount,
          entries: [
            for (final e in episodeEntries) (label: e.label, value: e.value),
          ],
          chosenLabel: episodeEntries.first.label,
        ),
      );
    }

    // List fields: union in priority order, deduped. A genre set
    // that differs between sources is a conflict (the union is shown,
    // the disagreement is not hidden); cast only conflicts when two
    // sources name completely disjoint people, since differing cast
    // completeness is normal.
    final genres = _union(
      contributions,
      (c) => c.genres,
      maxGenres,
      (label) => note(DetailMetaField.genres, label),
    );
    final genreSets = [
      for (final c in contributions)
        if (c.genres.isNotEmpty)
          (label: c.label, keys: c.genres.map(_foldKey).toSet(), raw: c.genres),
    ];
    if (genreSets.length > 1 &&
        genreSets.any((g) => !_sameSet(g.keys, genreSets.first.keys))) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.genres,
          entries: [
            for (final g in genreSets)
              (label: g.label, value: _cap(g.raw.join(', '), 160)),
          ],
          chosenLabel: genreSets.first.label,
        ),
      );
    }

    final cast = _union(
      contributions,
      (c) => c.cast,
      maxCast,
      (label) => note(DetailMetaField.cast, label),
    );
    final castSets = [
      for (final c in contributions)
        if (c.cast.isNotEmpty)
          (label: c.label, keys: c.cast.map(_foldKey).toSet(), raw: c.cast),
    ];
    if (castSets.length > 1 &&
        castSets
            .skip(1)
            .any((g) => g.keys.intersection(castSets.first.keys).isEmpty)) {
      conflicts.add(
        DetailMetaConflict(
          field: DetailMetaField.cast,
          entries: [
            for (final g in castSets)
              (label: g.label, value: _cap(g.raw.take(5).join(', '), 160)),
          ],
          chosenLabel: castSets.first.label,
        ),
      );
    }

    // Stable conflict order by field, whatever order sources used.
    conflicts.sort((a, b) => a.field.index.compareTo(b.field.index));

    return DetailMetadataMerge._(
      contributions: List.unmodifiable(contributions),
      classification: classification,
      synopsis: synopsis,
      score: score,
      year: year,
      genres: List.unmodifiable(genres),
      status: status,
      episodeCount: episodeCount,
      cast: List.unmodifiable(cast),
      hasCover: hasCover,
      provenance: Map.unmodifiable({
        for (final e in provenance.entries)
          e.key: List<String>.unmodifiable(e.value),
      }),
      chosen: Map.unmodifiable(chosen),
      conflicts: List.unmodifiable(conflicts),
    );
  }

  /// This merge with one more contribution appended at the lowest
  /// priority (badges arriving after the detail painted). Replacing
  /// an existing contribution of the same kind+label keeps the
  /// result deterministic when badges refresh.
  ///
  /// An adult classification is sticky here exactly as in
  /// [project]: the retained contributions are normalized, so adult
  /// evidence the original merge dropped — a duplicate-label or
  /// past-cap contribution, an adult genre past the genre cap — is
  /// no longer in them, and re-merging without the override would
  /// let a later safe badges rating loosen adult to knownSafe and
  /// reopen the restricted gate. knownSafe/unknown are NOT
  /// overridden: new evidence may still tighten knownSafe to adult
  /// or settle unknown either way.
  DetailMetadataMerge withContribution(DetailMetaContribution extra) {
    final n = _normalize(extra);
    return DetailMetadataMerge.merge(
      [
        for (final c in contributions)
          if (!(c.kind == n.kind && c.label == n.label)) c,
        extra,
      ],
      classificationOverride:
          classification == DetailMetaClassification.adult
              ? DetailMetaClassification.adult
              : null,
    );
  }

  /// The merge as [gate]'s viewer may see it. [titleAdult] lets the
  /// caller fold in adult evidence that lives outside the
  /// contributions (the listing item's flag/genres): it can only
  /// tighten the classification, never loosen it.
  DetailMetadataMerge project(DetailMetaGate gate, {bool titleAdult = false}) {
    final adult =
        titleAdult || classification == DetailMetaClassification.adult;
    final knownSafe =
        !adult && classification == DetailMetaClassification.knownSafe;
    final restricted = gate.restrictedViewer;
    final adultBlocked = adult && (restricted || !gate.adultToggle18);
    final weakSensitiveBlocked = restricted && !knownSafe;
    final stripAdultGenres = restricted || !gate.adultToggle18;

    if (!adultBlocked &&
        !weakSensitiveBlocked &&
        !stripAdultGenres &&
        !titleAdult) {
      return this;
    }
    return DetailMetadataMerge.merge(
      [
        for (final c in contributions)
          if (!(adultBlocked && !c.isClassified))
            c._copy(
            // A restricted viewer never learns a weak source's name
            // for a title that is not proven safe; the generic label
            // keeps provenance honest without naming the source.
              label: restricted && !knownSafe && !c.isClassified
                ? 'Source'
                : null,
              clearSensitive:
                adultBlocked || (weakSensitiveBlocked && !c.isClassified),
              clearAdultGenres: stripAdultGenres,
            ),
      ],
      // Stripping adult genres/contributions for the gate must not
      // rewrite history: the projection still knows the title is
      // adult (or unknown), it just cannot show the evidence.
      classificationOverride: adult
          ? DetailMetaClassification.adult
          : classification,
    );
  }

  @override
  List<Object?> get props => [
    contributions,
    classification,
    synopsis,
    score,
    year,
    genres,
    status,
    episodeCount,
    cast,
    hasCover,
    conflicts,
  ];
}

/// Whether any contribution in [cs] marks the title adult, by flag
/// or by adult genre. Read off the raw contributions, before
/// normalization caps genre lists or sanitizes labels, so evidence
/// the merge is about to drop still tightens the classification.
bool _hasAdultEvidence(List<DetailMetaContribution> cs) => cs.any(
  (c) => c.isAdult == true || c.genres.any(isAdultGenreName),
);

DetailMetaClassification _classify(List<DetailMetaContribution> cs) {
  var safe = false;
  for (final c in cs) {
    if (c.isAdult == true || c.genres.any(isAdultGenreName)) {
      return DetailMetaClassification.adult;
    }
    if (c.isClassified && c.isAdult == false) safe = true;
  }
  return safe
      ? DetailMetaClassification.knownSafe
      : DetailMetaClassification.unknown;
}

/// Validate, sanitize and cap one contribution. Invalid values
/// become absent (unknown); nothing is defaulted or invented.
DetailMetaContribution _normalize(DetailMetaContribution c) {
  final label =
      sanitizeTransparencyLabel(c.label) ??
      switch (c.kind) {
        DetailMetaSourceKind.catalogue => 'Catalogue',
        DetailMetaSourceKind.extension => 'Source',
        DetailMetaSourceKind.badges => 'IMDb',
      };

  int? score;
  final rawScore = c.score;
  if (rawScore != null && rawScore.isFinite) {
    final v = rawScore.round();
    if (v >= 1 && v <= 100) score = v;
  }
  if (score == null) {
    final rawRating = c.rating;
    if (rawRating != null && rawRating.isFinite) {
      final v = (rawRating * 10).round();
      if (v >= 1 && v <= 100) score = v;
    }
  }

  return DetailMetaContribution(
    label: label,
    kind: c.kind,
    synopsis: _cleanSynopsis(c.synopsis),
    score: score,
    year: _parseYear(c.year)?.toString(),
    genres: _cleanList(c.genres, DetailMetadataMerge.maxGenres),
    status: c.status == MediaStatus.unknown ? null : c.status,
    episodeCount:
        (c.episodeCount != null &&
            c.episodeCount! >= 1 &&
            c.episodeCount! <= DetailMetadataMerge.maxEpisodeCount)
        ? c.episodeCount
        : null,
    cast: _cleanList(c.cast, DetailMetadataMerge.maxCast),
    hasCover: c.hasCover,
    isAdult: c.isAdult,
  );
}

final RegExp _formatChars = RegExp(
  '[\u00AD\u180E\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
);

String? _cleanSynopsis(String? raw) {
  if (raw == null) return null;
  var s = stripUnsafeProfileChars(raw)
      .replaceAll(_formatChars, '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (s.isEmpty) return null;
  if (s.length > DetailMetadataMerge.maxSynopsisChars) {
    s = s.substring(0, DetailMetadataMerge.maxSynopsisChars).trimRight();
  }
  return s.isEmpty ? null : s;
}

List<String> _cleanList(List<String> raw, int cap) {
  final out = <String>[];
  final seen = <String>{};
  for (final item in raw.take(cap * 2)) {
    final clean = sanitizeTransparencyLabel(item, maxLength: 80);
    if (clean == null) continue;
    if (!seen.add(_foldKey(clean))) continue;
    out.add(clean);
    if (out.length >= cap) break;
  }
  return out;
}

/// First plausible 4-digit year in [raw], or null. `0000`, `N/A`,
/// five-digit runs and out-of-range years are unknown, not clamped.
int? _parseYear(String? raw) {
  if (raw == null) return null;
  final m = RegExp(r'(?<!\d)(\d{4})(?!\d)').firstMatch(raw);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  return (y >= 1870 && y <= 2100) ? y : null;
}

bool? _adultEvidenceFromAgeRating(String? raw) {
  if (raw == null) return null;
  final s = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;
  const adult = {
    'TV-MA', 'NC-17', 'R', 'X', '18+', '18', '21+', '21', 'A', 'III',
    'R18', 'R-18', 'ADULTS ONLY',
  };
  if (adult.contains(s)) return true;
  const safe = {
    'G', 'PG', 'PG-13', 'TV-Y', 'TV-Y7', 'TV-G', 'TV-PG', 'TV-14',
    'U', '0', '6', '7', '12', '12A', '13', '15', '16', '17',
    'ALL', 'EVERYONE',
  };
  if (safe.contains(s)) return false;
  return null;
}

List<String> _union(
  List<DetailMetaContribution> contributions,
  List<String> Function(DetailMetaContribution) pick,
  int cap,
  void Function(String label) note,
) {
  final out = <String>[];
  final seen = <String>{};
  for (final c in contributions) {
    final items = pick(c);
    if (items.isEmpty) continue;
    note(c.label);
    for (final item in items) {
      if (!seen.add(_foldKey(item))) continue;
      out.add(item);
      if (out.length >= cap) return out;
    }
  }
  return out;
}

/// Dedupe/conflict key for a cast or genre name. Latin text folds
/// the title way (case, spacing and punctuation stripped, fullwidth
/// Latin folded first, Latin diacritics dropped as before). A name
/// with no Latin letters or digits at all — CJK, Arabic, Cyrillic
/// cast and genres are ordinary Detail data — would fold to the
/// empty string and every such name would dedupe against every
/// other, silently dropping all but the first. Those fall back to
/// the whole normalized string (trimmed, lowercased, whitespace
/// collapsed), so distinct non-Latin names stay distinct while
/// exact/case duplicates still dedupe.
///
/// A MIXED name (Latin/digits plus a non-Latin script: 田中A,
/// محمد 1, アニメ2024, Action アクション) must not fold to just
/// its Latin/digit part either — 田中A and 佐藤A would both key as
/// `a` and collapse into one. Mixed keys keep both parts in
/// original order (Latin/digit runes folded, non-Latin
/// letters/marks/numbers kept lowercased, spacing and punctuation
/// dropped), prefixed with a NUL sentinel no other key can carry:
/// a pure Latin key is `[a-z0-9]+`, a pure non-Latin fallback
/// contains no `[a-z0-9]` at all, and sanitized labels/synopses
/// contain no NUL. The three categories can therefore never
/// collide with each other, and within mixed names only the
/// differences the Latin fold already ignores (case, spacing,
/// punctuation, Latin diacritics) dedupe.
String _foldKey(String s) {
  final lowered = foldFullwidthLatin(s).toLowerCase();
  final key = StringBuffer();
  var hasLatinOrDigit = false;
  var hasNonLatin = false;
  for (final r in lowered.runes) {
    if ((r >= 0x61 && r <= 0x7a) || (r >= 0x30 && r <= 0x39)) {
      hasLatinOrDigit = true;
      key.writeCharCode(r);
    } else if (_isNonLatinKeyRune(r)) {
      hasNonLatin = true;
      key.writeCharCode(r);
    }
  }
  if (!hasLatinOrDigit) {
    return s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }
  return hasNonLatin ? '\u0000$key' : key.toString();
}

/// Whether [r] is a non-Latin letter/mark/number worth keeping in
/// a mixed [_foldKey]: Greek, Cyrillic, Hebrew, Arabic, Indic,
/// CJK, kana, hangul and friends, including their combining marks
/// (an Arabic or Indic name stripped of its marks is a different
/// name). Latin blocks are excluded so Latin diacritics keep
/// folding away exactly as before, and punctuation, symbols,
/// separators and format characters drop like Latin spacing and
/// punctuation do.
bool _isNonLatinKeyRune(int r) {
  if (r < 0x0370) return false; // Latin, IPA, modifiers, combining
  if (r >= 0x1e00 && r <= 0x1eff) return false; // Latin Ext. Additional
  if (r >= 0x2c60 && r <= 0x2c7f) return false; // Latin Extended-C
  if (r >= 0xa720 && r <= 0xa7ff) return false; // Latin Extended-D
  if (r >= 0xab30 && r <= 0xab6f) return false; // Latin Extended-E
  if (r >= 0x10780 && r <= 0x107ba) return false; // Latin Extended-F
  if (r >= 0x1df00 && r <= 0x1dfff) return false; // Latin Extended-G
  return _nonLatinKeyChar.hasMatch(String.fromCharCode(r));
}

final RegExp _nonLatinKeyChar = RegExp(
  r'[^\p{P}\p{S}\p{Z}\p{C}]',
  unicode: true,
);

bool _sameSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// Two synopses differ materially when neither is (normalized) a
/// prefix-truncation of the other: sources routinely carry the same
/// text cut at different lengths, and that is not a disagreement.
bool _synopsisDiffers(String a, String b) {
  final na = _foldKey(a);
  final nb = _foldKey(b);
  if (na == nb) return false;
  final shorter = na.length <= nb.length ? na : nb;
  final longer = na.length <= nb.length ? nb : na;
  if (shorter.length >= 40 && longer.startsWith(shorter)) return false;
  return true;
}

String _scoreText(int score100) => (score100 / 10).toStringAsFixed(1);

String _cap(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';
