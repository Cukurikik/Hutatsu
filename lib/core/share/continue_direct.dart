import 'dart:async';

import '../models/episode.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart' show normalizeTitle;
import '../models/provider_info.dart';
import '../privacy/adult_genre.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Direct-continue decision for the external Continue surfaces
/// (Siri/Shortcuts and the home/lock-screen widget, both arriving
/// as the bare `hutatsu://continue` link, plus the Android
/// widget's titled resume link (`s`/`id` query)).
///
/// Those surfaces used to stop at Detail even though local history
/// already knew the exact episode and position. Playing straight
/// away is only allowed once the title's classification is proven
/// from a fresh detail fetch: a history entry itself carries no
/// genre/rating/adult evidence, so it can never prove itself safe,
/// and a link naming a title (titled resume) proves even less —
/// any app can forge one naming an entry in the active profile's
/// history. Both link shapes therefore run the SAME resolve
/// ([resolveContinueTarget]): fresh classification, gate snapshot
/// re-read, ecosystem adult switch, NSFW-flagged source veto.
/// Anything unproven falls back to Detail honestly — no source,
/// episode or position is ever invented here.

/// What a fresh detail fetch proved about a continue target.
enum ContinueClassification {
  /// At least one allowlisted clean genre, no genre/tag/title
  /// evidence against, no adult flag, and the source itself is
  /// not NSFW-flagged.
  knownSafe,

  /// Adult evidence: the catalogue adult flag, an NSFW-flagged
  /// source, an adult genre or adult rating marker, or an adult
  /// marker in any title/tag (the fail-closed widget rule —
  /// innocent-but-marked titles like "Sex Education" count here
  /// and simply take the Detail fallback when adult is off).
  adult,

  /// No usable genre evidence either way: no allowlisted genre,
  /// an unrecognized genre, or Ecchi (a non-adult genre for
  /// adults, still not proven-safe for autoplay — the ronde
  /// 72/73 rule on the other proven-safe surfaces).
  unknown,
}

/// Genre spellings that carry no classification evidence, folded
/// the [normalizeTitle] way. A detail whose only "genres" are
/// these (`Anime`, `Ongoing`, `TV`, `2024`, `Other`, `General`,
/// a non-adult rating, a language/quality tag) is unknown, not
/// proven safe; beside an allowlisted genre they are simply
/// ignored, because real catalogues mix them into the genre list.
const Set<String> _nonEvidenceGenres = {
  'unknown',
  'unknowngenre',
  'tba',
  'na',
  'none',
  'other',
  'general',
  'anime',
  'manga',
  'manhwa',
  'manhua',
  'webtoon',
  'novel',
  'lightnovel',
  'movie',
  'movies',
  'film',
  'tv',
  'tvseries',
  'series',
  'show',
  'ova',
  'ona',
  'special',
  'specials',
  'ongoing',
  'completed',
  'complete',
  'finished',
  'airing',
  'hiatus',
  'cancelled',
  'canceled',
  'upcoming',
  'sub',
  'dub',
  'subbed',
  'dubbed',
  'subdub',
  'subindo',
  'indo',
  'indonesia',
  'indonesian',
  'english',
  'japanese',
  'korean',
  'chinese',
  'subtitle',
  'subtitles',
  'hd',
  'sd',
  '4k',
  'bluray',
  'webdl',
  'winter',
  'spring',
  'summer',
  'fall',
  'autumn',
  'donghua',
  'aeni',
  'liveaction',
  'cartoon',
  // Non-adult ratings: evidence of a rating, not of a genre.
  'g',
  'pg',
  'pg13',
  'tvy',
  'tvy7',
  'tvpg',
  'tv14',
  'e',
  'e10',
  'e10plus',
  '13',
  '13plus',
  'r13',
  'r13plus',
  '12',
  '12plus',
  '7',
  '7plus',
  'allages',
  'semuaumur',
  'su',
};

/// Adult rating markers a provider may file under "genres",
/// folded (`R17+` -> `r17`, `17+` -> `17`, `Rx` -> `rx`,
/// `TV-MA` -> `tvma`, `D17+` -> `d17`). [isAdultGenreName]
/// already catches the `18`/`21` token spellings; these are the
/// ones it deliberately leaves alone elsewhere.
const Set<String> _adultRatingGenres = {
  'r',
  'r17',
  'r17plus',
  '17',
  '17plus',
  'rx',
  'tvma',
  'ma',
  'ma15',
  'ma15plus',
  'd17',
  'd21',
  'x',
  'ao',
  'adultsonly',
};

/// Mid-teen ratings: not adult evidence, but not proven-safe
/// either — a title carrying only these (or these beside a clean
/// genre) takes the Detail fallback instead of autoplay.
const Set<String> _unprovenRatingGenres = {
  '15',
  '15plus',
  'r15',
  '16',
  '16plus',
  'r16',
  'tv16',
};

/// The clean genres that prove a continue target safe, folded.
/// AniList's list (minus Ecchi/Hentai), TMDB movie/TV, MAL
/// genres/demographics/themes, the genre chips this app offers,
/// and the Indonesian spellings Indonesian sources file under.
/// Anything outside this list is unrecognized evidence: it does
/// not make a title adult, but it does stop autoplay (Detail),
/// because a genre word nobody vetted can be a euphemism.
/// Ecchi, Harem and Boys/Girls Love are deliberately absent —
/// suggestive, not proven-safe.
const Set<String> _knownSafeGenres = {
  // AniList / TMDB / MAL core genres.
  'action',
  'adventure',
  'animation',
  'avantgarde',
  'awardwinning',
  'biography',
  'childcare',
  'children',
  'childrens',
  'comedy',
  'crime',
  'detective',
  'documentary',
  'drama',
  'educational',
  'family',
  'fantasy',
  'filmnoir',
  'gourmet',
  'history',
  'historical',
  'horror',
  'isekai',
  'josei',
  'kids',
  'kodomo',
  'kodomomuke',
  'magicalgirl',
  'mahoushoujo',
  'martialarts',
  'mecha',
  'medical',
  'military',
  'music',
  'musical',
  'mystery',
  'mythology',
  'news',
  'organizedcrime',
  'parody',
  'performingarts',
  'pets',
  'police',
  'politics',
  'psychological',
  'racing',
  'reality',
  'reincarnation',
  'romance',
  'samurai',
  'school',
  'scifi',
  'sciencefiction',
  'seinen',
  'shoujo',
  'shounen',
  'sliceoflife',
  'soap',
  'space',
  'sports',
  'strategy',
  'strategygame',
  'superpower',
  'superpowers',
  'supernatural',
  'survival',
  'suspense',
  'talk',
  'thriller',
  'timetravel',
  'vampire',
  'vampires',
  'videogame',
  'videogames',
  'villainess',
  'visualarts',
  'war',
  'western',
  'workplace',
  'youngadult',
  // MAL's "Adult Cast" theme: adult characters, not adult
  // content. Special-cased here so the `adult` marker scan
  // below does not misread it; other surfaces keep their rule.
  'adultcast',
  // MAL themes.
  'anthropomorphic',
  'cgdct',
  'combatsports',
  'crossdressing',
  'delinquents',
  'gaghumor',
  'gore',
  'highstakesgame',
  'idols',
  'idolsfemale',
  'idolsmale',
  'iyashikei',
  'lovepolygon',
  'lovestatusquo',
  'magic',
  'demon',
  'demons',
  'game',
  'games',
  'otakuculture',
  'romanticsubtext',
  'showbiz',
  'teamsports',
  // Compounds and TMDB TV spellings.
  'actionadventure',
  'actionandadventure',
  'scifiandfantasy',
  'warandpolitics',
  'romanticcomedy',
  'romcom',
  'dramacomedy',
  'comedydrama',
  'actioncomedy',
  'actiondrama',
  'historicaldrama',
  'crimedrama',
  'familydrama',
  'teen',
  'teendrama',
  'comingofage',
  // Theme words extension sources file as genres.
  'fairytale',
  'folklore',
  'legend',
  'superhero',
  'superheroes',
  'monster',
  'monsters',
  'ghost',
  'ghosts',
  'zombie',
  'zombies',
  'alien',
  'aliens',
  'robot',
  'robots',
  'spy',
  'heist',
  'revenge',
  'dystopian',
  'postapocalyptic',
  'apocalyptic',
  'cyberpunk',
  'steampunk',
  'noir',
  'gangster',
  'mafia',
  'courtroom',
  'legal',
  'political',
  'love',
  'heartwarming',
  'feelgood',
  // Indonesian spellings.
  'aksi',
  'petualangan',
  'komedi',
  'fantasi',
  'horor',
  'misteri',
  'romansa',
  'romantis',
  'fiksiilmiah',
  'sejarah',
  'perang',
  'keluarga',
  'animasi',
  'dokumenter',
  'kriminal',
  'kejahatan',
  'musik',
  'olahraga',
  'supranatural',
  'anak',
  'sekolah',
  'militer',
  'sihir',
  'vampir',
  'beladiri',
  'senibeladiri',
  'permainan',
  'detektif',
  'medis',
  'mitologi',
  'parodi',
  'polisi',
  'luarangkasa',
  'kekuatansuper',
  'perjalananwaktu',
  'reinkarnasi',
  'kehidupanseharihari',
  'remaja',
  'biografi',
  'edukasi',
  'pendidikan',
  'kuliner',
  'memasak',
  'hewan',
  'peliharaan',
  'balapan',
  'bertahanhidup',
  'senipertunjukan',
  'tempatkerja',
  'gadispenyihir',
  'iblis',
};

bool _isEcchiFolded(String folded) => folded.contains('ecchi');

bool _isNonEvidenceFolded(String folded) {
  if (_nonEvidenceGenres.contains(folded)) return true;
  // A bare number is a year/count, never a genre (`2024`); the
  // rating numbers were already claimed by the rating sets.
  if (RegExp(r'^\d+$').hasMatch(folded)) return true;
  // Season + year filings (`Winter 2024`, `2024 Winter`).
  if (RegExp(
    r'^(winter|spring|summer|fall|autumn)\d{4}$',
  ).hasMatch(folded)) {
    return true;
  }
  if (RegExp(
    r'^\d{4}(winter|spring|summer|fall|autumn)$',
  ).hasMatch(folded)) {
    return true;
  }
  return false;
}

/// Classifies a continue target from fresh detail evidence.
/// [englishTitle], [nativeTitle] and [synonyms] are checked
/// beside [title] for the same reason Spotlight checks the
/// alternative title: a clean-looking copy can hide an adult
/// alias. [tags] (AniList's finer labels) are marker-checked
/// the same way. [sourceNsfw] is the entry source's own NSFW
/// flag (any ecosystem): a title from an NSFW-flagged source is
/// adult evidence however clean its detail looks, so it only
/// autoplays under that ecosystem's adult switch.
ContinueClassification classifyContinueTarget({
  required bool isAdult,
  required List<String> genres,
  required String title,
  String? englishTitle,
  String? nativeTitle,
  List<String> synonyms = const [],
  List<String> tags = const [],
  bool sourceNsfw = false,
}) {
  if (isAdult || sourceNsfw) return ContinueClassification.adult;
  var unproven = false;
  for (final name in [title, englishTitle, nativeTitle, ...synonyms]) {
    if (name == null || name.isEmpty) continue;
    if (isAdultGenreName(name)) return ContinueClassification.adult;
    if (_isEcchiFolded(normalizeTitle(name))) unproven = true;
  }
  for (final tag in tags) {
    if (tag.trim().isEmpty) continue;
    if (isAdultGenreName(tag)) return ContinueClassification.adult;
    final folded = normalizeTitle(tag);
    if (_adultRatingGenres.contains(folded)) {
      return ContinueClassification.adult;
    }
    if (_isEcchiFolded(folded)) unproven = true;
  }
  var evidence = 0;
  for (final raw in genres) {
    // Providers file `Action, Adventure` as one string as often
    // as two; each part must prove itself on its own.
    for (final part in raw.split(RegExp(r'[,;/&|]'))) {
      final folded = normalizeTitle(part);
      if (folded.isEmpty) continue;
      if (_knownSafeGenres.contains(folded)) {
        evidence++;
        continue;
      }
      if (_adultRatingGenres.contains(folded) ||
          isAdultGenreName(part)) {
        return ContinueClassification.adult;
      }
      if (_isEcchiFolded(folded) ||
          _unprovenRatingGenres.contains(folded)) {
        unproven = true;
        continue;
      }
      if (_isNonEvidenceFolded(folded)) continue;
      // A genre word nobody vetted: not adult, never safe.
      unproven = true;
    }
  }
  if (unproven || evidence == 0) return ContinueClassification.unknown;
  return ContinueClassification.knownSafe;
}

/// Which adult switch governs a history entry's source, so an
/// adult title only autoplays when the switch for ITS ecosystem
/// is on: metadata-catalogue titles follow the adult-metadata
/// switch, Aniyomi sources their own switch, and every other
/// (JS/CloudStream/unknown) source the general NSFW-sources
/// switch. Turning on one ecosystem's switch never silently
/// enables autoplay for another's adult titles.
bool continueAdultAllowedForSource(
  SourceId sourceId, {
  required bool nsfwSources,
  required bool adultMetadata,
  required bool showNsfwAniyomi,
}) {
  if (sourceId == ZmodeIds.sourceId) return adultMetadata;
  if (sourceId.startsWith('ani:')) return showNsfwAniyomi;
  return nsfwSources;
}

/// One reading of every gate a direct continue depends on, taken
/// before the classification resolve and re-read after it. Any
/// difference — profile/account flip, Kids, incognito, identity
/// unloading, the governing adult switch flipping either way,
/// the source's NSFW flag appearing or clearing — invalidates
/// the resolve: nothing opens under a gate the resolve did not
/// start under.
class ContinueGateSnapshot {
  const ContinueGateSnapshot({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.identityKey,
    required this.adultAllowed,
    this.sourceNsfw = false,
  });

  /// Profile store loaded for the current account. Before that
  /// the history bucket may still be the previous identity's, so
  /// an unloaded identity is treated exactly like Kids.
  final bool identityLoaded;

  final bool isKids;
  final bool incognito;

  /// Owner+profile key, so an adult-to-adult profile switch is
  /// visible even when no other field flips.
  final String identityKey;

  /// The governing adult switch for this entry's source (see
  /// [continueAdultAllowedForSource]).
  final bool adultAllowed;

  /// The entry source is NSFW-flagged in some ecosystem's
  /// manifest/registry. Classification evidence, not a switch:
  /// it makes the title adult however clean its detail looks.
  final bool sourceNsfw;

  /// Kids, incognito, or an identity that has not finished
  /// loading: a history entry proves no classification, so
  /// nothing may autoplay — and no title/art may leak either.
  bool get blocked => incognito || !identityLoaded || isKids;

  @override
  bool operator ==(Object other) =>
      other is ContinueGateSnapshot &&
      other.identityLoaded == identityLoaded &&
      other.isKids == isKids &&
      other.incognito == incognito &&
      other.identityKey == identityKey &&
      other.adultAllowed == adultAllowed &&
      other.sourceNsfw == sourceNsfw;

  @override
  int get hashCode => Object.hash(
    identityLoaded,
    isKids,
    incognito,
    identityKey,
    adultAllowed,
    sourceNsfw,
  );
}

/// What an external Continue tap may do.
enum ContinueDecision {
  /// Open the player at the saved episode/position.
  play,

  /// Honest fallback: open Detail and let it resolve/gate.
  detail,

  /// Open nothing; a generic toast that names no title.
  blocked,
}

/// The whole direct-continue rule in one place.
///
/// [entryComplete] is false when history lacks the show/source/
/// episode identity a direct play needs; [sourceInstalled] is
/// false when the entry's source is gone; [hasEpisodeMatch] is
/// false when the fresh episode list no longer contains the
/// saved episode; [playerReady] is false when the player's own
/// stores are not registered yet. Each of those is a Detail
/// fallback, never a guessed episode. An adult title plays only under its
/// ecosystem's adult switch; an unknown classification never
/// autoplays.
ContinueDecision decideContinue({
  required ContinueGateSnapshot gate,
  required ContinueClassification classification,
  required bool entryComplete,
  required bool sourceInstalled,
  required bool hasEpisodeMatch,
  required bool playerReady,
}) {
  if (gate.blocked) return ContinueDecision.blocked;
  if (!entryComplete ||
      !sourceInstalled ||
      !hasEpisodeMatch ||
      !playerReady) {
    return ContinueDecision.detail;
  }
  return switch (classification) {
    ContinueClassification.knownSafe => ContinueDecision.play,
    ContinueClassification.adult =>
      gate.adultAllowed
          ? ContinueDecision.play
          : ContinueDecision.detail,
    ContinueClassification.unknown => ContinueDecision.detail,
  };
}

/// Index of the saved episode in a fresh episode list, or -1.
/// Exact id first — but an id that repeats in the list is not
/// exact: the saved episode NUMBER narrows the duplicates, and
/// if it cannot (no number, or several duplicates share it) the
/// match is ambiguous and -1, never the first duplicate. When
/// a provider regenerated its opaque ids, a UNIQUE
/// episode-number match is the fallback (the TV resume rule —
/// a number that repeats across seasons/groups must not guess).
/// -1 means the saved position is not in this list and the
/// caller must not invent one.
int continueEpisodeIndex(
  List<Episode> episodes, {
  required EpisodeId episodeId,
  required double? episodeNumber,
}) {
  if (episodeId.isNotEmpty) {
    final byId = [
      for (var i = 0; i < episodes.length; i++)
        if (episodes[i].id == EntityId(episodeId)) i,
    ];
    if (byId.length == 1) return byId.single;
    if (byId.length > 1) {
      if (episodeNumber == null) return -1;
      final narrowed = [
        for (final i in byId)
          if (episodes[i].number == episodeNumber) i,
      ];
      return narrowed.length == 1 ? narrowed.single : -1;
    }
  }
  if (episodeNumber == null) return -1;
  var match = -1;
  for (var i = 0; i < episodes.length; i++) {
    if (episodes[i].number == episodeNumber) {
      if (match >= 0) return -1;
      match = i;
    }
  }
  return match;
}

/// One external Continue tap at a time: a second tap while a
/// resolve is in flight (Siri repeat, widget double-tap, titled
/// and bare taps racing) must not stack a second player, and a
/// tap while the player this guard opened is still up must not
/// stack another one on top of it. The player slot frees when
/// its route completes (popped or removed).
class ContinueTapGuard {
  bool _resolving = false;
  bool _playerOpen = false;

  bool get busy => _resolving || _playerOpen;

  /// Claims the resolve slot; false when a resolve or a
  /// continue-opened player already owns the surface.
  bool tryBeginResolve() {
    if (busy) return false;
    _resolving = true;
    return true;
  }

  void endResolve() => _resolving = false;

  /// Holds the surface while [route] (the pushed player) lives.
  void trackPlayer(Future<Object?> route) {
    _playerOpen = true;
    route.then(
      (_) => _playerOpen = false,
      onError: (_) => _playerOpen = false,
    );
  }
}

/// The outcome of one shared continue resolve: what may open,
/// the fresh detail it was proven from (null when no fetch ran
/// or it failed/timed out), and the saved episode's index in
/// that detail's list (-1 when unmatched or unplayable here).
class ContinueResolveOutcome {
  const ContinueResolveOutcome({
    required this.decision,
    required this.classification,
    required this.detail,
    required this.episodeIndex,
  });

  final ContinueDecision decision;
  final ContinueClassification classification;
  final MediaDetail? detail;
  final int episodeIndex;
}

/// The one resolve behind every external Continue surface —
/// bare `hutatsu://continue` and the titled resume link
/// alike, so a forged/stale titled link can never autoplay
/// what the bare link would have sent to Detail.
///
/// Reads the gate, fetches a fresh detail (only when the gate
/// is open, the entry is complete, the source is installed and
/// a fetcher exists), then re-reads the gate: any flip during
/// the fetch blocks everything, Detail included, because Detail
/// would name the previous identity's title under the new one.
/// [fetchDetail] receives an `abandoned` probe (timeout or gate
/// flip) so queued provider work can be dropped instead of
/// holding the serialized queue for an answer that may no
/// longer open anything. A fetch failure or the [timeout] is a
/// Detail fallback, never a guessed episode.
Future<ContinueResolveOutcome> resolveContinueTarget({
  required ContinueGateSnapshot Function() gate,
  required bool entryComplete,
  required bool sourceInstalled,
  required bool Function() playerReady,
  required Future<MediaDetail> Function(bool Function() abandoned)?
  fetchDetail,
  required EpisodeId episodeId,
  required double? episodeNumber,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final gateBefore = gate();
  MediaDetail? detail;
  var episodeIndex = -1;
  if (!gateBefore.blocked &&
      entryComplete &&
      sourceInstalled &&
      fetchDetail != null) {
    var timedOut = false;
    try {
      detail = await fetchDetail(
        () => timedOut || gate() != gateBefore,
      ).timeout(
        timeout,
        onTimeout: () {
          timedOut = true;
          throw TimeoutException('continue classification');
        },
      );
      episodeIndex = continueEpisodeIndex(
        detail.episodes,
        episodeId: episodeId,
        episodeNumber: episodeNumber,
      );
      // A reading-type detail must never reach the video
      // player (the Detail guard, mirrored): Detail's own
      // Continue routes it to the reader. An episode the
      // catalogue already knows is unavailable likewise
      // stays on Detail, which offers the source sweep
      // instead of dropping the viewer into a failing player.
      if (detail.type == ProviderType.manga ||
          detail.type == ProviderType.novel ||
          (episodeIndex >= 0 && !detail.episodes[episodeIndex].available)) {
        episodeIndex = -1;
      }
    } catch (_) {
      // Fetch failed or timed out: Detail is the honest
      // fallback — it shows its own loader and error state.
      detail = null;
      episodeIndex = -1;
    }
  }
  final gateAfter = gate();
  final classification = detail == null
      ? ContinueClassification.unknown
      : classifyContinueTarget(
          isAdult: detail.isAdult,
          genres: detail.genres,
          title: detail.title,
          englishTitle: detail.englishTitle,
          nativeTitle: detail.nativeTitle,
          synonyms: detail.synonyms,
          tags: [for (final tag in detail.tags) tag.name],
          sourceNsfw: gateAfter.sourceNsfw,
        );
  // The identity/gate moved under the resolve: nothing opens
  // — not even Detail, which would name the previous
  // identity's title under the new one.
  final decision = gateAfter != gateBefore
      ? ContinueDecision.blocked
      : decideContinue(
          gate: gateAfter,
          classification: classification,
          entryComplete: entryComplete,
          sourceInstalled: sourceInstalled,
          hasEpisodeMatch: episodeIndex >= 0,
          playerReady: playerReady(),
        );
  return ContinueResolveOutcome(
    decision: decision,
    classification: classification,
    detail: detail,
    episodeIndex: episodeIndex,
  );
}
