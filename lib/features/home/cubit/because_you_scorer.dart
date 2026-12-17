/// Pure taste scorer for the "Because You…" home row (ronde 71).
///
/// No I/O, no DI, no Flutter, no network: the caller assembles seeds,
/// candidates and exclusions from data already on the device (the
/// catalogue sections Home already loaded, the active profile's
/// library / tracker cache / activity ledger, and its history), and
/// this file only ranks. Genre is the only signal in v1 — tags live
/// on the runtime detail model, and fetching detail per title to get
/// them would be a new request, which this row must never make.
///
/// Honesty rules, all enforced here so no caller can soften them:
///  * cold start is absence — no genre-bearing seed, or fewer than
///    [becauseYouMinCandidates] surviving candidates, returns an
///    empty list (never a trending/popular fill-in);
///  * a candidate with no identity key or no genre cannot be
///    recommended (it cannot be deduped or explained);
///  * adult candidates AND adult seeds are dropped unless
///    [adultAllowed] — a seed title must not leak through a reason,
///    and an adult copy of a title vetoes its clean copy from
///    another row/source (a `true` anywhere wins over a `false`
///    snapshot when adult is not allowed). The veto is symmetric
///    and class-wide: adult evidence from a seed, from a candidate
///    in the pool itself, or from the caller's veto-only identities
///    drops BOTH the clean candidate copy and the clean seed that
///    would be quoted for the same title;
///  * every pick carries the seed that actually contributed most to
///    it and the genres they genuinely share.
library;

import 'package:hutatsu/core/collections/stable_sort.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/media_item.dart';

/// Fewest picks that may form a row. Below this the row is absent.
const int becauseYouMinCandidates = 4;

/// Most picks the row ever shows.
const int becauseYouCap = 12;

/// Seed weights: a finished library title says the most, a finished
/// ledger title next (it is real history, but thinner), a title
/// still being watched/ read the least.
const int becauseYouCompletedWeight = 3;
const int becauseYouLedgerWeight = 2;
const int becauseYouWatchingWeight = 1;

/// Most shared genres a reason names.
const int becauseYouReasonGenreCap = 3;

/// One taste seed: a title the active profile finished or is
/// following, with the genres it is known by.
class BecauseYouSeed {
  const BecauseYouSeed({
    required this.key,
    required this.title,
    required this.genres,
    required this.completed,
    required this.weight,
    this.reading = false,
    this.isAdult = false,
    this.identityKeys = const {},
  });

  /// Stable identity for tie-breaks (exact source+id, or an external
  /// id key). Never shown.
  final String key;
  final String title;
  final List<String> genres;
  final bool completed;
  final int weight;

  /// Reading wording for the reason ("you're reading", not watching).
  final bool reading;
  final bool isAdult;

  /// Every identity this seed is known by (external keys, exact
  /// source+id, folded title), so an adult copy of the same work
  /// under another spelling can veto it. Never shown.
  final Set<String> identityKeys;
}

/// Everything a candidate must not be: already in the library or
/// tracker (any status), already in watch/read history or the
/// ledger, or a twin of any of those under another source.
class BecauseYouExclusions {
  BecauseYouExclusions({
    Set<(String, String, String)>? identityKeys,
    Set<String>? externalKeys,
    Set<String>? exactKeys,
  }) : identityKeys = identityKeys ?? <(String, String, String)>{},
       externalKeys = externalKeys ?? <String>{},
       exactKeys = exactKeys ?? <String>{};

  final Set<(String, String, String)> identityKeys;
  final Set<String> externalKeys;

  /// `sourceId::id` pairs (history and ledger rows carry only these).
  final Set<String> exactKeys;

  void addItem(MediaItem item) {
    final identity = item.identityKey;
    if (identity != null) identityKeys.add(identity);
    externalKeys.addAll(becauseYouExternalKeys(item));
    if (item.id.isNotEmpty) exactKeys.add('${item.sourceId}::${item.id}');
  }

  void addExact(String sourceId, String id) {
    if (sourceId.isNotEmpty && id.isNotEmpty) {
      exactKeys.add('$sourceId::$id');
    }
  }

  /// External keys carried by a history/ledger row. Only the canonical
  /// spellings a candidate can generate are accepted, so a corrupt or
  /// hand-edited row cannot invent an exclusion (or a match).
  void addExternalKeys(Iterable<String> keys) {
    for (final key in keys) {
      if (_externalKeyPattern.hasMatch(key)) externalKeys.add(key);
    }
  }

  bool excludes(MediaItem item) {
    final identity = item.identityKey;
    if (identity != null && identityKeys.contains(identity)) return true;
    if (item.id.isNotEmpty &&
        exactKeys.contains('${item.sourceId}::${item.id}')) {
      return true;
    }
    return becauseYouExternalKeys(item).any(externalKeys.contains);
  }
}

final RegExp _externalKeyPattern = RegExp(
  r'^(mal|al):\d+$|^tmdb:(movie|tv):\d+$|^imdb:tt\d+$',
);

/// External keys spelled by a canonical catalogue id, as history and
/// ledger rows carry it in their show id / show url (`mal:<n>`,
/// `al:<n>`, `tmdb:<n>`, `imdb:tt<n>`, or a `zm://<kind>/<id>` url).
/// This is the only twin evidence those rows have when the title was
/// never saved to My List, so it must be read, not dropped.
/// [tmdbIsTv] selects the TMDB namespace when the caller knows it
/// (the row's format / the item's flag); an unknown namespace yields
/// no TMDB key rather than guessing movie vs TV. A `zm://tv|movie`
/// link kind is stronger evidence than the flag — saved series
/// carry `tmdbIsTv` false while their link says tv — so the link
/// kind wins over a lost or wrong flag.
Set<String> becauseYouCanonicalExternalKeys(
  String raw, {
  bool? tmdbIsTv,
}) {
  var id = raw.trim();
  if (id.startsWith('zm://')) {
    final rest = id.substring('zm://'.length);
    final slash = rest.indexOf('/');
    if (slash < 0) return const {};
    final kind = rest.substring(0, slash);
    id = rest.substring(slash + 1).split('/').first;
    tmdbIsTv = switch (kind) {
      'tv' => true,
      'movie' => false,
      _ => tmdbIsTv,
    };
  }
  final mal = RegExp(r'^mal:(\d+)$').firstMatch(id);
  if (mal != null) return {'mal:${mal.group(1)}'};
  final al = RegExp(r'^al:(\d+)$').firstMatch(id);
  if (al != null) return {'al:${al.group(1)}'};
  final tmdb = RegExp(r'^tmdb:(\d+)$').firstMatch(id);
  if (tmdb != null) {
    if (tmdbIsTv == null) return const {};
    return {'tmdb:${tmdbIsTv ? 'tv' : 'movie'}:${tmdb.group(1)}'};
  }
  final imdb = RegExp(r'^(?:imdb:)?(tt\d+)$').firstMatch(id);
  if (imdb != null && id.startsWith('imdb:')) {
    return {'imdb:${imdb.group(1)}'};
  }
  return const {};
}

/// Cross-source identity keys for [item]: the same work under a
/// different source still carries its catalogue ids. TMDB movie and
/// TV are different namespaces, so the kind rides in the key. A
/// canonical catalogue item may spell its id (`mal:<n>`) without the
/// matching id field being filled, so the id/url spelling counts too.
Set<String> becauseYouExternalKeys(MediaItem item) => {
  if (item.malId != null) 'mal:${item.malId}',
  if (item.anilistId != null) 'al:${item.anilistId}',
  if (item.tmdbId != null)
    'tmdb:${item.tmdbNamespaceIsTv ? 'tv' : 'movie'}:${item.tmdbId}',
  if (item.imdbId != null && item.imdbId!.isNotEmpty) 'imdb:${item.imdbId}',
  ...becauseYouCanonicalExternalKeys(
    item.id,
    tmdbIsTv: item.tmdbNamespaceIsTv,
  ),
  ...becauseYouCanonicalExternalKeys(
    item.url,
    tmdbIsTv: item.tmdbNamespaceIsTv,
  ),
};

String _normalizeGenre(String genre) => genre.trim().toLowerCase();

/// Strip control / bidi-override characters from text that will be
/// quoted in a reason, and cap its length. A seed title is data from
/// a catalogue or a source; it must not be able to spoof the row's
/// own text direction or balloon the card.
String becauseYouSafeText(String raw, {int maxChars = 120}) {
  final cleaned = String.fromCharCodes(
    raw.runes.where(
      (r) =>
          r >= 0x20 &&
          !(r >= 0x7f && r <= 0x9f) &&
          r != 0x061c &&
          r != 0x200e &&
          r != 0x200f &&
          !(r >= 0x202a && r <= 0x202e) &&
          !(r >= 0x2066 && r <= 0x2069) &&
          r != 0xfeff,
    ),
  ).trim();
  if (cleaned.length <= maxChars) return cleaned;
  return '${cleaned.substring(0, maxChars - 1)}…';
}

class _Seed {
  _Seed(this.seed, this.genres);
  final BecauseYouSeed seed;

  /// Normalized genre -> display spelling (the seed's own).
  final Map<String, String> genres;
}

class _Candidate {
  _Candidate(this.item, this.genres);
  final MediaItem item;

  /// Normalized genre -> display spelling (the candidate's own).
  final Map<String, String> genres;
}

Map<String, String> _genreMap(List<String> genres, bool adultAllowed) {
  final out = <String, String>{};
  for (final genre in genres) {
    final normalized = _normalizeGenre(genre);
    if (normalized.isEmpty) continue;
    // The one genre that is adult by definition follows the same
    // gate as an adult flag: off means it neither seeds nor matches.
    if (!adultAllowed && normalized == 'hentai') continue;
    out.putIfAbsent(normalized, () => becauseYouSafeText(genre, maxChars: 40));
  }
  return out;
}

int _scoreDescNullLast(int? a, int? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

String _identityText(MediaItem item) {
  final key = item.identityKey;
  if (key == null) return '';
  return '${key.$1}\u0001${key.$2}\u0001${key.$3}';
}

/// Every identity a title is known by, for the adult veto: external
/// keys, exact source+id, exact catalogue identity, and the folded
/// title (the same work arriving from two stores may share nothing
/// else). Empty id/title contribute nothing, so an identity-less
/// adult copy cannot veto unrelated identity-less titles by an
/// empty-string match.
Set<String> becauseYouItemIdentities(MediaItem item) => {
  ...becauseYouExternalKeys(item),
  if (item.id.isNotEmpty) '${item.sourceId}::${item.id}',
  if (_identityText(item).isNotEmpty) 'identity:${_identityText(item)}',
  if (item.title.trim().isNotEmpty)
    'title:${item.title.trim().toLowerCase()}',
};

String _genreListKey(List<String> genres) =>
    (genres.map(_normalizeGenre).toList()..sort()).join('\u0001');

/// Rank [candidates] against [seeds]. Returns an unmodifiable list,
/// empty when the row must be absent (cold start / too few picks).
///
/// Order is a total order — taste score, then catalogue score
/// (null last), then title case-folded, then identity — so a
/// refresh never reshuffles the row and input order never decides.
List<BecauseYouPick> scoreBecauseYou({
  required List<MediaItem> candidates,
  required List<BecauseYouSeed> seeds,
  required BecauseYouExclusions exclusions,
  required bool adultAllowed,
  int minCandidates = becauseYouMinCandidates,
  int cap = becauseYouCap,

  /// Adult-evidence identities gathered by the caller from sources
  /// that may veto but must never seed or be quoted (a tracker
  /// library shown to a Kids profile, adult section copies of
  /// another kind). Honoured only when adult is not allowed.
  Set<String> adultVetoIdentities = const {},
}) {
  // Seeds: genre-bearing only, adult-gated, deduped by identity key
  // and by folded title (the same finished title arriving from both
  // the library and the ledger is one signal, not two). The
  // strongest copy wins under a TOTAL order — weight, completed,
  // title, key, then the genre list itself — so two copies of one
  // title with different genres (My List vs tracker) resolve to the
  // same winner whatever order the stores returned them in.
  int seedCompare(BecauseYouSeed a, BecauseYouSeed b) {
    var c = b.weight.compareTo(a.weight);
    if (c != 0) return c;
    c = (b.completed ? 1 : 0).compareTo(a.completed ? 1 : 0);
    if (c != 0) return c;
    c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    if (c != 0) return c;
    c = a.key.compareTo(b.key);
    if (c != 0) return c;
    c = _genreListKey(a.genres).compareTo(_genreListKey(b.genres));
    if (c != 0) return c;
    c = (a.reading ? 1 : 0).compareTo(b.reading ? 1 : 0);
    if (c != 0) return c;
    return (a.isAdult ? 1 : 0).compareTo(b.isAdult ? 1 : 0);
  }

  bool seedWins(BecauseYouSeed a, BecauseYouSeed b) => seedCompare(a, b) < 0;
  // Adult veto: when adult is not allowed, a title any copy marks
  // adult must not seed through a clean copy from another row or
  // source, and must not be suggested through one either. Collect
  // every identity of the adult copies first — adult seeds, adult
  // candidates in the pool (whatever their genres or exclusions:
  // the evidence counts even when that copy could never be a
  // pick), and the caller's veto-only identities — then drop any
  // seed or candidate sharing one.
  Set<String> seedIdentities(BecauseYouSeed seed) => {
    seed.key,
    if (seed.title.trim().isNotEmpty)
      'title:${seed.title.trim().toLowerCase()}',
    ...seed.identityKeys,
  };
  final adultVeto = <String>{
    if (!adultAllowed) ...{
      ...adultVetoIdentities,
      for (final seed in seeds)
        if (seed.isAdult) ...seedIdentities(seed),
      for (final item in candidates)
        if (item.isAdult) ...becauseYouItemIdentities(item),
    },
  };
  final seedByKey = <String, _Seed>{};
  for (final seed in seeds) {
    if (seed.isAdult && !adultAllowed) continue;
    if (adultVeto.isNotEmpty &&
        seedIdentities(seed).any(adultVeto.contains)) {
      continue;
    }
    if (seed.title.trim().isEmpty) continue;
    final genres = _genreMap(seed.genres, adultAllowed);
    if (genres.isEmpty) continue;
    final existing = seedByKey[seed.key];
    if (existing == null || seedWins(seed, existing.seed)) {
      seedByKey[seed.key] = _Seed(seed, genres);
    }
  }
  final seedByTitle = <String, _Seed>{};
  for (final entry in seedByKey.values) {
    final titleKey = entry.seed.title.trim().toLowerCase();
    final existing = seedByTitle[titleKey];
    if (existing == null || seedWins(entry.seed, existing.seed)) {
      seedByTitle[titleKey] = entry;
    }
  }
  final usableSeeds = seedByTitle.values.toList();
  if (usableSeeds.isEmpty) return const [];

  final affinity = <String, int>{};
  for (final entry in usableSeeds) {
    for (final genre in entry.genres.keys) {
      affinity[genre] = (affinity[genre] ?? 0) + entry.seed.weight;
    }
  }

  // Candidates: identifiable, genre-bearing, adult-gated, not
  // excluded, and sharing at least one genre with the seeds.
  final pool = <_Candidate>[];
  for (final item in candidates) {
    if (item.identityKey == null) continue;
    if (item.isAdult && !adultAllowed) continue;
    // Clean copy of a title another copy marks adult: vetoed, the
    // same fail-closed rule the seeds above already obey.
    if (adultVeto.isNotEmpty &&
        becauseYouItemIdentities(item).any(adultVeto.contains)) {
      continue;
    }
    if (exclusions.excludes(item)) continue;
    final genres = _genreMap(item.genres, adultAllowed);
    if (genres.isEmpty) continue;
    if (!genres.keys.any(affinity.containsKey)) continue;
    pool.add(_Candidate(item, genres));
  }

  // Dedupe twins across sections/sources: the most complete copy
  // (most genres, then catalogue score) wins, in a total order so
  // the winner never depends on section order. A candidate sharing
  // ANY identity/external key with an accepted one is its twin.
  final dedupeOrder = stableSorted(pool, (a, b) {
    var c = b.genres.length.compareTo(a.genres.length);
    if (c != 0) return c;
    c = _scoreDescNullLast(a.item.score, b.item.score);
    if (c != 0) return c;
    c = a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
    if (c != 0) return c;
    c = _identityText(a.item).compareTo(_identityText(b.item));
    if (c != 0) return c;
    c = _genreListKey(a.item.genres).compareTo(_genreListKey(b.item.genres));
    if (c != 0) return c;
    c = a.item.sourceId.compareTo(b.item.sourceId);
    if (c != 0) return c;
    c = a.item.id.compareTo(b.item.id);
    if (c != 0) return c;
    return a.item.url.compareTo(b.item.url);
  });
  final seenKeys = <String>{};
  final deduped = <_Candidate>[];
  for (final candidate in dedupeOrder) {
    final keys = <String>{
      'identity:${_identityText(candidate.item)}',
      ...becauseYouExternalKeys(candidate.item),
    };
    if (keys.any(seenKeys.contains)) continue;
    seenKeys.addAll(keys);
    deduped.add(candidate);
  }

  final picks = <BecauseYouPick>[];
  for (final candidate in deduped) {
    final matched = [
      for (final genre in candidate.genres.keys)
        if (affinity.containsKey(genre)) genre,
    ];
    final score = matched.fold<int>(0, (sum, g) => sum + affinity[g]!);

    // The reason quotes the seed that contributed most to THIS
    // candidate (weight x shared genres), never a global favourite.
    _Seed? best;
    var bestContribution = -1;
    List<String> bestShared = const [];
    for (final entry in usableSeeds) {
      final shared = [
        for (final genre in matched)
          if (entry.genres.containsKey(genre)) genre,
      ];
      if (shared.isEmpty) continue;
      final contribution = entry.seed.weight * shared.length;
      final better =
          contribution > bestContribution ||
          (contribution == bestContribution &&
              best != null &&
              ((entry.seed.completed && !best.seed.completed) ||
                  (entry.seed.completed == best.seed.completed &&
                      (entry.seed.weight > best.seed.weight ||
                          (entry.seed.weight == best.seed.weight &&
                              (entry.seed.title.toLowerCase().compareTo(
                                        best.seed.title.toLowerCase(),
                                      ) <
                                      0 ||
                                  (entry.seed.title.toLowerCase() ==
                                          best.seed.title.toLowerCase() &&
                                      seedCompare(entry.seed, best.seed) <
                                          0)))))));
      if (better) {
        best = entry;
        bestContribution = contribution;
        bestShared = shared;
      }
    }
    if (best == null) continue;

    final reasonGenres = stableSorted(bestShared, (a, b) {
      final c = affinity[b]!.compareTo(affinity[a]!);
      return c != 0 ? c : a.compareTo(b);
    }).take(becauseYouReasonGenreCap);
    picks.add(
      BecauseYouPick(
        item: candidate.item,
        score: score,
        reason: BecauseYouReason(
          seedTitle: becauseYouSafeText(best.seed.title),
          seedCompleted: best.seed.completed,
          reading: best.seed.reading,
          genres: [
            for (final genre in reasonGenres) candidate.genres[genre]!,
          ],
        ),
      ),
    );
  }

  final ordered = stableSorted(picks, (a, b) {
    var c = b.score.compareTo(a.score);
    if (c != 0) return c;
    c = _scoreDescNullLast(a.item.score, b.item.score);
    if (c != 0) return c;
    c = a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
    if (c != 0) return c;
    c = _identityText(a.item).compareTo(_identityText(b.item));
    if (c != 0) return c;
    c = a.item.sourceId.compareTo(b.item.sourceId);
    if (c != 0) return c;
    c = a.item.id.compareTo(b.item.id);
    if (c != 0) return c;
    return a.item.url.compareTo(b.item.url);
  });
  if (ordered.length < minCandidates) return const [];
  return List.unmodifiable(ordered.take(cap));
}
