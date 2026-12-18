import '../models/episode.dart';
import '../privacy/adult_genre.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Direct-continue decision for the external Continue surfaces
/// (Siri/Shortcuts and the home/lock-screen widget, both arriving
/// as the bare `hutatsu://continue` link).
///
/// Those surfaces used to stop at Detail even though local history
/// already knew the exact episode and position. Playing straight
/// away is only allowed once the title's classification is proven
/// from a fresh detail fetch: a history entry itself carries no
/// genre/rating/adult evidence, so it can never prove itself safe.
/// Anything unproven falls back to Detail honestly — no source,
/// episode or position is ever invented here.

/// What a fresh detail fetch proved about a continue target.
enum ContinueClassification {
  /// Genres present, every one clean, no adult flag, and neither
  /// title carries an adult marker.
  knownSafe,

  /// Adult evidence: the catalogue adult flag, an adult genre, or
  /// an adult marker in a title (the fail-closed widget rule —
  /// innocent-but-marked titles like "Sex Education" count here
  /// and simply take the Detail fallback when adult is off).
  adult,

  /// No usable genre evidence either way.
  unknown,
}

/// Genre spellings that carry no classification evidence. A detail
/// whose only "genres" are these is unknown, not proven safe.
const Set<String> _nonEvidenceGenres = {
  'unknown',
  'unknown genre',
  'tba',
  'n/a',
  'na',
  'none',
  '-',
};

/// Classifies a continue target from fresh detail evidence.
/// [englishTitle] is checked beside [title] for the same reason
/// Spotlight checks both: a clean-looking copy can hide an adult
/// alias.
ContinueClassification classifyContinueTarget({
  required bool isAdult,
  required List<String> genres,
  required String title,
  String? englishTitle,
}) {
  if (isAdult) return ContinueClassification.adult;
  if (genres.any(isAdultGenreName)) return ContinueClassification.adult;
  if (isAdultGenreName(title)) return ContinueClassification.adult;
  final english = englishTitle;
  if (english != null &&
      english.isNotEmpty &&
      isAdultGenreName(english)) {
    return ContinueClassification.adult;
  }
  final evidence = genres
      .map((g) => g.trim().toLowerCase())
      .where((g) => g.isNotEmpty && !_nonEvidenceGenres.contains(g));
  if (evidence.isEmpty) return ContinueClassification.unknown;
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
/// unloading, the governing adult switch flipping either way —
/// invalidates the resolve: nothing opens under a gate the
/// resolve did not start under.
class ContinueGateSnapshot {
  const ContinueGateSnapshot({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.identityKey,
    required this.adultAllowed,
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
      other.adultAllowed == adultAllowed;

  @override
  int get hashCode => Object.hash(
    identityLoaded,
    isKids,
    incognito,
    identityKey,
    adultAllowed,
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
/// Exact id first; when a provider regenerated its opaque ids,
/// a UNIQUE episode-number match is the fallback (the TV resume
/// rule — a number that repeats across seasons/groups must not
/// guess). -1 means the saved position is not in this list and
/// the caller must not invent one.
int continueEpisodeIndex(
  List<Episode> episodes, {
  required EpisodeId episodeId,
  required double? episodeNumber,
}) {
  if (episodeId.isNotEmpty) {
    final byId = episodes.indexWhere((e) => e.id == EntityId(episodeId));
    if (byId >= 0) return byId;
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
