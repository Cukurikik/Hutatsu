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
/// V2 signals, all from data already on the device: dropped titles
/// subtract their genres (never quoted, never suggested back), a
/// dated ledger seed decays after [becauseYouDecayAfterDays], the
/// reason wording distinguishes a finished title from a finished
/// ledger unit, and the fill diversifies across seeds/genres.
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
import 'package:hutatsu/core/privacy/adult_genre.dart';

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

/// Penalty weight of a dropped title's genres (v2 negative signal):
/// stronger than merely following a genre, weaker than finishing
/// one, so one drop cannot erase a finished title's taste but a
/// genre only ever dropped never recommends.
const int becauseYouDroppedWeight = 2;

/// A dated seed (ledger history) older than this counts one weight
/// step less (v2 decay): last year's finished episode is weaker
/// evidence of today's taste than this month's. Undated seeds
/// (library/tracker status) carry no date and never decay — the
/// scorer does not invent an age it does not know.
const int becauseYouDecayAfterDays = 180;

/// Diversification penalties (v2), subtracted per already-selected
/// pick while greedily choosing which picks make the cap: a row
/// quoted from one seed and one genre is a filter bubble, so the
/// twelfth pick from the same seed must out-score the penalty to
/// crowd out a pick explaining itself differently. Penalties
/// decide inclusion only — display order stays pure score order,
/// so a weaker pick never jumps ahead of a stronger one — and a
/// single-seed profile still gets a full row.
const int becauseYouSameSeedPenalty = 2;
const int becauseYouSameGenrePenalty = 1;

/// One taste seed: a title the active profile finished or is
/// following, with the genres it is known by.
class BecauseYouSeed {
  const BecauseYouSeed({
    required this.key,
    required this.title,
    required this.genres,
    required this.completed,
    required this.weight,
    this.englishTitle,
    this.reading = false,
    this.isAdult = false,
    this.identityKeys = const {},
    this.ageDays,
    this.signal,
    this.tags = const [],
    this.creators = const [],
  });

  /// Stable identity for tie-breaks (exact source+id, or an external
  /// id key). Never shown.
  final String key;
  final String title;

  /// Alternative (English) title spelling, when known: the same work
  /// under its other name. Veto identity only, never quoted.
  final String? englishTitle;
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

  /// Days since the dated activity behind this seed (ledger rows),
  /// or null when the source carries no date. Drives decay only.
  final int? ageDays;

  /// The honest wording for quoting this seed, when the caller
  /// knows it (a ledger unit finished is [BecauseYouSignal.watched],
  /// not finished). Null derives from [completed]/[reading].
  final BecauseYouSignal? signal;

  /// AY31 tag/creator signals (detail metadata: AniList tags,
  /// studios/authors). Ranking only — never quoted in the reason,
  /// so a tag can lift a pick without naming taste the user did
  /// not state. Empty when the seed source carries none.
  final List<String> tags;
  final List<String> creators;

  /// [weight] after decay: a dated seed older than
  /// [becauseYouDecayAfterDays] counts one step less, never below
  /// the watching weight — old taste is weaker, not negative.
  int get effectiveWeight {
    final age = ageDays;
    if (age == null || age <= becauseYouDecayAfterDays) return weight;
    return weight > becauseYouWatchingWeight
        ? weight - 1
        : becauseYouWatchingWeight;
  }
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
       externalKeys = {
         for (final key in externalKeys ?? const <String>{})
           ?becauseYouNormalizeExternalKey(key),
       },
       exactKeys = {
         for (final key in exactKeys ?? const <String>{})
           becauseYouNormalizeIdentityKey(key),
       };

  final Set<(String, String, String)> identityKeys;
  final Set<String> externalKeys;

  /// `sourceId::id` pairs (history and ledger rows carry only these).
  final Set<String> exactKeys;

  void addItem(MediaItem item) {
    final identity = item.identityKey;
    if (identity != null) identityKeys.add(identity);
    externalKeys.addAll(becauseYouExternalKeys(item));
    if (item.id.trim().isNotEmpty) {
      exactKeys.add(becauseYouExactKey(item.sourceId, item.id));
    }
  }

  void addExact(String sourceId, String id) {
    if (sourceId.trim().isNotEmpty && id.trim().isNotEmpty) {
      exactKeys.add(becauseYouExactKey(sourceId, id));
    }
  }

  /// External keys carried by a history/ledger row. Legacy spellings
  /// (`MAL:777`, `mal:00777`, padded) normalize to the canonical key
  /// a candidate generates; anything that is not a catalogue key at
  /// all is dropped, so a corrupt row cannot invent a match.
  void addExternalKeys(Iterable<String> keys) {
    for (final key in keys) {
      final normalized = becauseYouNormalizeExternalKey(key);
      if (normalized != null) externalKeys.add(normalized);
    }
  }

  bool excludes(MediaItem item) {
    final identity = item.identityKey;
    if (identity != null && identityKeys.contains(identity)) return true;
    if (item.id.trim().isNotEmpty &&
        exactKeys.contains(becauseYouExactKey(item.sourceId, item.id))) {
      return true;
    }
    return becauseYouExternalKeys(item).any(externalKeys.contains);
  }
}

String _stripLeadingZeros(String digits) {
  final stripped = digits.replaceFirst(RegExp(r'^0+'), '');
  return stripped.isEmpty ? '0' : stripped;
}

/// The canonical spelling of a stored external key, or null when
/// [raw] is not a catalogue key. Case, edge padding and leading
/// zeros are legacy spellings of the same key (`MAL:00777` is
/// `mal:777`, `IMDB:TT000123` is `imdb:tt123`), never a different
/// title, so every consumer normalizes through here. A bare
/// `tt<n>` is the IMDb id spelled without its prefix and reads as
/// `imdb:tt<n>`; a bare `tmdb:<n>` has no namespace and is not a
/// key by itself.
String? becauseYouNormalizeExternalKey(String raw) {
  final id =
      foldFullwidthLatin(raw.trim()).toLowerCase().replaceAll('：', ':');
  final simple = RegExp(r'^(mal|al)\s*:\s*(\d+)$').firstMatch(id);
  if (simple != null) {
    return '${simple.group(1)}:${_stripLeadingZeros(simple.group(2)!)}';
  }
  final tmdb = RegExp(r'^tmdb\s*:\s*(movie|tv)\s*:\s*(\d+)$')
      .firstMatch(id);
  if (tmdb != null) {
    return 'tmdb:${tmdb.group(1)}:${_stripLeadingZeros(tmdb.group(2)!)}';
  }
  final imdb = RegExp(r'^(?:imdb\s*:\s*)?tt(\d+)$').firstMatch(id);
  if (imdb != null) return 'imdb:tt${_stripLeadingZeros(imdb.group(1)!)}';
  return null;
}

/// Exact `source::id` key with a canonical-id spelling normalized
/// inside it, so a history row spelling `MAL:00777` and a candidate
/// spelling `mal:777` under the same source are the same exact key.
String becauseYouExactKey(String sourceId, String id) {
  final canonical = becauseYouCanonicalExternalKeys(id);
  final normalizedId = canonical.length == 1 ? canonical.first : id.trim();
  return '${sourceId.trim()}::$normalizedId';
}

/// The folded-title veto identity for [raw], or null when the title
/// folds to nothing (empty / punctuation-only titles contribute no
/// identity, so they cannot veto unrelated titles by an empty
/// match). Folding is the app's own title normalization: case,
/// punctuation, spacing and accents do not make a different work
/// (`Veto: Title!` is `veto title`).
String? becauseYouTitleIdentity(String? raw) {
  if (raw == null) return null;
  final folded = normalizeTitle(raw);
  if (folded.isEmpty) return null;
  return 'title:$folded';
}

/// Normalize any identity key a caller hands in (veto identities,
/// seed identity keys, stored exact keys) to the spelling the
/// scorer itself generates: external keys canonicalized, title
/// identities folded, exact keys' canonical ids normalized.
/// Anything else (a seed key, a catalogue identity) passes through
/// trimmed, so no caller spelling can slip past the veto.
String becauseYouNormalizeIdentityKey(String key) {
  final trimmed = key.trim();
  if (trimmed.toLowerCase().startsWith('title:')) {
    return becauseYouTitleIdentity(trimmed.substring('title:'.length)) ??
        trimmed.toLowerCase();
  }
  final external = becauseYouNormalizeExternalKey(trimmed);
  if (external != null) return external;
  final split = trimmed.indexOf('::');
  if (split > 0) {
    return becauseYouExactKey(
      trimmed.substring(0, split),
      trimmed.substring(split + 2),
    );
  }
  return trimmed;
}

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
/// kind wins over a lost or wrong flag. Scheme, kind and prefix
/// case, edge padding, leading zeros, and a chapter/episode/query
/// suffix are spellings, not different titles: `zm://TV/TMDB:0055`,
/// `MAL:00777` and `mal:777/chapter/1` all read canonically.
Set<String> becauseYouCanonicalExternalKeys(
  String raw, {
  bool? tmdbIsTv,
}) {
  var id = foldFullwidthLatin(raw.trim())
      .replaceAll('：', ':')
      .replaceAll('／', '/');
  // An https chapter/detail url spelling its canonical id in the
  // path (`https://example.com/manga/al:888/chapter/1`) or query
  // (`?show=al:888`) carries the same twin evidence as the zm://
  // spelling; a plain numeric or word segment invents no key.
  final http = RegExp(r'^https?://', caseSensitive: false).firstMatch(id);
  if (http != null) {
    final rest = id.substring(http.end);
    final pathStart = rest.indexOf('/');
    final queryOnlyStart = rest.indexOf('?');
    if (pathStart < 0 && queryOnlyStart < 0) return const {};
    // No path at all (`https://example.com?show=al:888`): the query
    // is still scanned, the host never is.
    final pathAndQuery = (pathStart >= 0 &&
                (queryOnlyStart < 0 || pathStart < queryOnlyStart)
            ? rest.substring(pathStart + 1)
            : rest.substring(queryOnlyStart))
        .split('#')
        .first;
    final queryStart = pathAndQuery.indexOf('?');
    final path =
        queryStart < 0 ? pathAndQuery : pathAndQuery.substring(0, queryStart);
    String? previousSegment;
    for (final segment in path.split('/')) {
      // A tv/movie segment right before a bare `tmdb:<n>` is the
      // namespace evidence, the https mirror of `zm://tv/tmdb:<n>`;
      // without it (and without the caller's flag) the namespace
      // stays unknown rather than guessed.
      final segmentTmdbIsTv = switch (previousSegment?.trim().toLowerCase()) {
        'tv' => true,
        'movie' => false,
        _ => tmdbIsTv,
      };
      final key = _canonicalKeyFromUrlSegment(segment, segmentTmdbIsTv);
      if (key != null) return {key};
      previousSegment = segment;
    }
    if (queryStart >= 0) {
      for (final pair in pathAndQuery.substring(queryStart + 1).split('&')) {
        final eq = pair.indexOf('=');
        final value = eq < 0 ? pair : pair.substring(eq + 1);
        final key = _canonicalKeyFromUrlSegment(value, tmdbIsTv);
        if (key != null) return {key};
      }
    }
    return const {};
  }
  String? linkKind;
  final zm = RegExp(r'^zm://', caseSensitive: false).firstMatch(id);
  if (zm != null) {
    final segments = id
        .substring(zm.end)
        .split('/')
        .where((segment) => segment.trim().isNotEmpty)
        .toList();
    if (segments.length < 2) return const {};
    linkKind = segments.first.trim().toLowerCase();
    id = segments[1];
    tmdbIsTv = switch (linkKind) {
      'tv' => true,
      'movie' => false,
      _ => tmdbIsTv,
    };
  } else {
    // A chapter-style suffix on a canonical id (`mal:777/chapter/1`)
    // still spells the title; a real URL's first segment does not
    // match a canonical prefix and falls through unmatched below.
    final first = id.split('/').first.trim();
    if (RegExp(
          r'^(mal|al|tmdb|imdb):',
          caseSensitive: false,
        ).hasMatch(first) ||
        RegExp(r'^tt\d+$', caseSensitive: false).hasMatch(first)) {
      id = first;
    }
  }
  id = id.split('?').first.split('#').first.trim().toLowerCase();
  final normalized = becauseYouNormalizeExternalKey(id);
  if (normalized != null) return {normalized};
  final tmdb = RegExp(r'^tmdb\s*:\s*(\d+)$').firstMatch(id);
  if (tmdb != null) {
    if (tmdbIsTv == null) return const {};
    return {
      'tmdb:${tmdbIsTv ? 'tv' : 'movie'}:'
          '${_stripLeadingZeros(tmdb.group(1)!)}',
    };
  }
  // A tv/movie link carrying a bare numeric id spells its TMDB id.
  if ((linkKind == 'tv' || linkKind == 'movie') &&
      RegExp(r'^\d+$').hasMatch(id)) {
    return {'tmdb:$linkKind:${_stripLeadingZeros(id)}'};
  }
  // Separator-suffix spellings (`al:888.html`, `tt0000123-ep1`)
  // read through the same segment rule as an https path segment.
  final segmentKey = _canonicalKeyFromUrlSegment(id, tmdbIsTv);
  if (segmentKey != null) return {segmentKey};
  return const {};
}

/// The canonical key one https path segment / query value spells, or
/// null when it spells none. Percent-encoding (`al%3A888`), a file
/// extension (`al:888.html`, `al:888-chapter-1`) and trailing
/// punctuation are spellings
/// of the same segment; a bare `tmdb:<n>` still needs the caller's
/// namespace, exactly as everywhere else.
String? _canonicalKeyFromUrlSegment(String segment, bool? tmdbIsTv) {
  var value = segment.trim();
  try {
    value = Uri.decodeComponent(value);
  } on FormatException {
    // A malformed escape is just a segment that spells no key.
  }
  value = value.replaceAll(RegExp(r'[.,;]+$'), '');
  final normalized = becauseYouNormalizeExternalKey(value);
  if (normalized != null) return normalized;
  // A separator suffix (`al:888.html`, `al:888-chapter-1`,
  // `tt0000123-ep1`) still spells the same id; a letter glued to
  // the digits (`al:888abc`) does not and invents no key.
  final lowered = value.trim().toLowerCase();
  final simple = RegExp(r'^(mal|al)\s*:\s*(\d+)(?:[-_./].*)?$')
      .firstMatch(lowered);
  if (simple != null) {
    return '${simple.group(1)}:${_stripLeadingZeros(simple.group(2)!)}';
  }
  final tmdbKind =
      RegExp(r'^tmdb\s*:\s*(movie|tv)\s*:\s*(\d+)(?:[-_./].*)?$')
          .firstMatch(lowered);
  if (tmdbKind != null) {
    return 'tmdb:${tmdbKind.group(1)}:'
        '${_stripLeadingZeros(tmdbKind.group(2)!)}';
  }
  final imdb = RegExp(r'^(?:imdb\s*:\s*)?tt(\d+)(?:[-_./].*)?$')
      .firstMatch(lowered);
  if (imdb != null) return 'imdb:tt${_stripLeadingZeros(imdb.group(1)!)}';
  final tmdb = RegExp(r'^tmdb\s*:\s*(\d+)(?:[-_./].*)?$')
      .firstMatch(lowered);
  if (tmdb != null && tmdbIsTv != null) {
    return 'tmdb:${tmdbIsTv ? 'tv' : 'movie'}:'
        '${_stripLeadingZeros(tmdb.group(1)!)}';
  }
  return null;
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
  if (item.imdbId != null && item.imdbId!.trim().isNotEmpty)
    ?becauseYouNormalizeExternalKey(
      item.imdbId!.trim().toLowerCase().startsWith('imdb:')
          ? item.imdbId!
          : 'imdb:${item.imdbId!.trim()}',
    ),
  ...becauseYouCanonicalExternalKeys(
    item.id,
    tmdbIsTv: item.tmdbNamespaceIsTv,
  ),
  ...becauseYouCanonicalExternalKeys(
    item.url,
    tmdbIsTv: item.tmdbNamespaceIsTv,
  ),
};

String becauseYouNormalizeGenre(String genre) =>
    foldFullwidthLatin(genre.trim()).toLowerCase();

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
    final normalized = becauseYouNormalizeGenre(genre);
    if (normalized.isEmpty) continue;
    // A genre that is adult by definition follows the same gate as
    // an adult flag: off (Kids / adult metadata off) means it
    // neither seeds, nor matches, nor is named in a reason. A clean
    // genre beside it may still carry the pick.
    if (!adultAllowed && isAdultGenreName(genre)) continue;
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
/// title AND folded englishTitle (the same work arriving from two
/// stores may share nothing else, and its main title spelling
/// itself flips romaji/English with the language preference, so
/// the alternative title is an identity in both directions).
/// Empty id/title contribute nothing, so an identity-less adult
/// copy cannot veto unrelated identity-less titles by an
/// empty-string match.
Set<String> becauseYouItemIdentities(MediaItem item) => {
  ...becauseYouExternalKeys(item),
  if (item.id.trim().isNotEmpty) becauseYouExactKey(item.sourceId, item.id),
  if (_identityText(item).isNotEmpty) 'identity:${_identityText(item)}',
  ?becauseYouTitleIdentity(item.title),
  ?becauseYouTitleIdentity(item.englishTitle),
};

/// Every identity a seed is known by, normalized to the spellings
/// [becauseYouItemIdentities] generates, so adult evidence in any
/// spelling vetoes the clean seed and vice versa.
Set<String> becauseYouSeedIdentities(BecauseYouSeed seed) => {
  becauseYouNormalizeIdentityKey(seed.key),
  ?becauseYouTitleIdentity(seed.title),
  ?becauseYouTitleIdentity(seed.englishTitle),
  for (final key in seed.identityKeys) becauseYouNormalizeIdentityKey(key),
};

String _genreListKey(List<String> genres) =>
    (genres.map(becauseYouNormalizeGenre).toList()..sort()).join('\u0001');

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

  /// Dropped titles (v2 negative signal): their genres subtract
  /// from affinity, the title itself is never quoted or suggested
  /// (a clean copy of a dropped title is still dropped), and a
  /// positive copy of the same title loses its quote. Adult-gated
  /// exactly like positive seeds: when adult is not allowed an
  /// adult dropped title contributes veto evidence only (its
  /// clean twin is never suggested or quoted), never affinity
  /// suppression, so adult taste cannot suppress a Kids row.
  List<BecauseYouSeed> negativeSeeds = const [],
  Set<String> hiddenIdentities = const {},
  Map<String, int> lessLikeGenrePenalty = const {},

  /// AY31 candidate tag/creator signals keyed by candidate item id.
  /// A shared tag or creator with a seed adds a bounded bonus on
  /// top of genre affinity; it can never admit a candidate whose
  /// genres do not already carry it (score gate below runs on the
  /// genre score first), and adult-gated seeds contribute nothing.
  Map<String, List<String>> candidateTags = const {},
  Map<String, List<String>> candidateCreators = const {},
}) {
  // Seeds: genre-bearing only, adult-gated, deduped by identity key
  // and by folded title (the same finished title arriving from both
  // the library and the ledger is one signal, not two). The
  // strongest copy wins under a TOTAL order — weight, completed,
  // title, key, then the genre list itself — so two copies of one
  // title with different genres (My List vs tracker) resolve to the
  // same winner whatever order the stores returned them in.
  int seedCompare(BecauseYouSeed a, BecauseYouSeed b) {
    var c = b.effectiveWeight.compareTo(a.effectiveWeight);
    if (c != 0) return c;
    c = (b.completed ? 1 : 0).compareTo(a.completed ? 1 : 0);
    if (c != 0) return c;
    c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    if (c != 0) return c;
    c = a.key.compareTo(b.key);
    if (c != 0) return c;
    // Fresher dated copy wins (daily ledger rows of one title);
    // undated counts as fresh, matching its undecayed weight.
    c = (a.ageDays ?? 0).compareTo(b.ageDays ?? 0);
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
  // dropped titles (veto evidence only: usableFrom still bars
  // them from usableNegative, so their genres never subtract
  // from affinity), adult candidates in the pool (whatever their
  // genres or exclusions: the evidence counts even when that
  // copy could never be a pick), and the caller's veto-only
  // identities — then drop any seed or candidate sharing one.
  Set<String> seedIdentities(BecauseYouSeed seed) =>
      becauseYouSeedIdentities(seed);
  final adultVeto = <String>{
    if (!adultAllowed) ...{
      for (final key in adultVetoIdentities)
        becauseYouNormalizeIdentityKey(key),
      for (final seed in seeds)
        if (seed.isAdult) ...seedIdentities(seed),
      for (final seed in negativeSeeds)
        if (seed.isAdult) ...seedIdentities(seed),
      for (final item in candidates)
        if (item.isAdult) ...becauseYouItemIdentities(item),
    },
  };
  // Genre-bearing, adult-gated, veto-clean seeds deduped by key
  // and folded title under the total order above. Shared by the
  // positive and negative (dropped) signals so both obey exactly
  // the same gates.
  List<_Seed> usableFrom(List<BecauseYouSeed> input) {
    final byKey = <String, _Seed>{};
    for (final seed in input) {
      if (seed.isAdult && !adultAllowed) continue;
      if (adultVeto.isNotEmpty &&
          seedIdentities(seed).any(adultVeto.contains)) {
        continue;
      }
      if (seed.title.trim().isEmpty) continue;
      final genres = _genreMap(seed.genres, adultAllowed);
      if (genres.isEmpty) continue;
      final existing = byKey[seed.key];
      if (existing == null || seedWins(seed, existing.seed)) {
        byKey[seed.key] = _Seed(seed, genres);
      }
    }
    final byTitle = <String, _Seed>{};
    for (final entry in byKey.values) {
      final folded = normalizeTitle(entry.seed.title);
      final titleKey =
          folded.isEmpty ? entry.seed.title.trim().toLowerCase() : folded;
      final existing = byTitle[titleKey];
      if (existing == null || seedWins(entry.seed, existing.seed)) {
        byTitle[titleKey] = entry;
      }
    }
    return byTitle.values.toList();
  }

  // Dropped identities, from every adult-gate-passing dropped copy
  // (even a genre-less one): a dropped title is never quoted via a
  // positive copy and never suggested via a clean candidate copy.
  // A dropped copy that itself intersects the adult veto is
  // excluded when adult is not allowed: adult evidence must not
  // strip the quote from a same-title remake (a different work,
  // e.g. Foo mal:2) that the veto itself does not touch.
  final droppedIdentities = <String>{
    for (final seed in negativeSeeds)
      if ((adultAllowed || !seed.isAdult) &&
          (adultAllowed ||
              !seedIdentities(seed).any(adultVeto.contains)))
        ...seedIdentities(seed),
  };
  // Candidate suppression uses identity evidence only, not the
  // folded title: a remake sharing a dropped title's name is a
  // different work and may still be suggested (the title identity
  // above only stops the dropped name being quoted as a reason).
  final droppedCandidateIdentities = <String>{
    for (final key in droppedIdentities)
      if (!key.startsWith('title:')) key,
  };
  final usableNegative = usableFrom(negativeSeeds);
  final usableSeeds = [
    for (final entry in usableFrom(seeds))
      if (!seedIdentities(entry.seed).any(droppedIdentities.contains))
        entry,
  ];
  if (usableSeeds.isEmpty) return const [];

  // Net genre affinity: finished/followed genres minus dropped
  // genres. A genre at or below zero cannot carry a pick or be
  // named in its reason.
  final affinity = <String, int>{};
  for (final entry in usableSeeds) {
    for (final genre in entry.genres.keys) {
      affinity[genre] =
          (affinity[genre] ?? 0) + entry.seed.effectiveWeight;
    }
  }
  for (final entry in usableNegative) {
    for (final genre in entry.genres.keys) {
      affinity[genre] = (affinity[genre] ?? 0) - entry.seed.weight;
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
    if (hiddenIdentities.isNotEmpty &&
        becauseYouItemIdentities(item).any(
          hiddenIdentities.map(becauseYouNormalizeIdentityKey).contains,
        )) {
      continue;
    }
    // A dropped title is not suggested back through another
    // source's clean copy.
    if (droppedCandidateIdentities.isNotEmpty &&
        becauseYouItemIdentities(item)
            .any(droppedCandidateIdentities.contains)) {
      continue;
    }
    final genres = _genreMap(item.genres, adultAllowed);
    if (genres.isEmpty) continue;
    // At least one genre must be net-positive: a candidate whose
    // only matching genres were dropped away has no honest reason.
    if (!genres.keys.any((g) => (affinity[g] ?? 0) > 0)) continue;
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

  // AY31 tag/creator affinity from the same usable (adult-gated,
  // deduped) seeds that carry genre affinity — a seed that may not
  // seed genres may not seed tags either.
  Set<String> folded(Iterable<String> values) => {
    for (final v in values) becauseYouNormalizeGenre(v),
  }..remove('');
  final seedTags = <String>{
    for (final entry in usableSeeds) ...folded(entry.seed.tags),
  };
  final seedCreators = <String>{
    for (final entry in usableSeeds) ...folded(entry.seed.creators),
  };
  int signalBonus(MediaItem item) {
    var bonus = 0;
    for (final tag in folded(candidateTags[item.id.value] ?? const [])) {
      if (seedTags.contains(tag) && bonus < 4) bonus += 1;
    }
    for (final creator in folded(
      candidateCreators[item.id.value] ?? const [],
    )) {
      if (seedCreators.contains(creator) && bonus < 6) bonus += 2;
    }
    return bonus;
  }

  final picks = <(BecauseYouPick, String, String)>[];
  for (final candidate in deduped) {
    // Net score counts dropped genres against the pick; the
    // reason may only name net-positive shared genres.
    final score =
        candidate.genres.keys.fold<int>(
          0,
          (sum, g) => sum + (affinity[g] ?? 0),
        ) -
        candidate.genres.keys.fold<int>(
          0,
          (sum, g) => sum + (lessLikeGenrePenalty[g] ?? 0),
        );
    if (score <= 0) continue;
    final totalScore = score + signalBonus(candidate.item);
    final matched = [
      for (final genre in candidate.genres.keys)
        if ((affinity[genre] ?? 0) > 0) genre,
    ];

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
      final contribution = entry.seed.effectiveWeight * shared.length;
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
    picks.add((
      BecauseYouPick(
        item: candidate.item,
        score: totalScore,
        reason: BecauseYouReason(
          seedTitle: becauseYouSafeText(best.seed.title),
          seedCompleted: best.seed.completed,
          reading: best.seed.reading,
          signal: best.seed.signal,
          genres: [
            for (final genre in reasonGenres) candidate.genres[genre]!,
          ],
        ),
      ),
      best.seed.key,
      reasonGenres.isEmpty ? '' : reasonGenres.first,
    ));
  }

  final ordered = stableSorted(picks, (x, y) {
    final a = x.$1;
    final b = y.$1;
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

  // Diversified inclusion (v2): greedily choose the cap's picks by
  // adjusted score, penalising picks already explained by the
  // same seed / lead genre, then display the chosen picks in the
  // pure total order above. Ties keep that order, so the result
  // is still fully deterministic and input order never decides.
  final remaining = [for (var i = 0; i < ordered.length; i++) (i, ordered[i])];
  final chosen = <(int, BecauseYouPick)>[];
  final seedCounts = <String, int>{};
  final genreCounts = <String, int>{};
  while (remaining.isNotEmpty && chosen.length < cap) {
    var bestIndex = 0;
    var bestAdjusted = -1 << 30;
    for (var i = 0; i < remaining.length; i++) {
      final (_, (pick, seedKey, leadGenre)) = remaining[i];
      final adjusted =
          pick.score -
          becauseYouSameSeedPenalty * (seedCounts[seedKey] ?? 0) -
          becauseYouSameGenrePenalty * (genreCounts[leadGenre] ?? 0);
      if (adjusted > bestAdjusted) {
        bestAdjusted = adjusted;
        bestIndex = i;
      }
    }
    final (rank, (pick, seedKey, leadGenre)) = remaining.removeAt(bestIndex);
    chosen.add((rank, pick));
    seedCounts[seedKey] = (seedCounts[seedKey] ?? 0) + 1;
    genreCounts[leadGenre] = (genreCounts[leadGenre] ?? 0) + 1;
  }
  chosen.sort((a, b) => a.$1.compareTo(b.$1));
  return List.unmodifiable([for (final (_, pick) in chosen) pick]);
}
