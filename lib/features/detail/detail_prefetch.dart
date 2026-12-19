// Predictive Detail prefetch: warm at most the episode Play/Continue will
// start plus the ONE episode after it (video), or the ONE chapter after the
// reading resume point (manga) — never a sweep, never a download, and never
// past the Kids / incognito / NSFW gate. The plan and the gate are pure
// functions so they can be tested without a screen; the coordinator owns
// the stay-delay debounce and the cancel token for one Detail visit.

import 'dart:async';

import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/provider_info.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/reading/chapter_nav.dart';
import 'detail_hero_meta.dart';

/// What one Detail build asks the prefetch owner to consider warming.
/// The phone body and the TV stage build the same request, so both go
/// through one gate and one cancel token in the parent screen state.
class DetailPrefetchRequest {
  const DetailPrefetchRequest({
    required this.detail,
    required this.resumeIndex,
    required this.category,
    this.ageRating,
  });

  final MediaDetail detail;

  /// Index Play/Continue (video) or Read/Continue (reading) would open.
  final int resumeIndex;
  final String category;

  /// Age certification from title badges, once enrichment lands it.
  final String? ageRating;
}

/// Why a predictive prefetch must not run. [none] is the only go.
enum DetailPrefetchBlock {
  none,
  incognito,
  kids,
  adultNsfwOff,
  sourceUnhealthy,

  /// T8 Data Saver: speculative warming spends data nobody asked for.
  dataSaver,
}

bool _isEcchiGenre(String genre) =>
    genre.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '').contains('ecchi');

/// Any adult evidence on the title: an explicit flag, an adult (or Ecchi)
/// genre, or an adult age certification. Mirrors the evidence the Kids
/// gate blocks on, so prefetch can never be looser than the page itself.
bool detailPrefetchAdultEvidence({
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
}) {
  if (itemIsAdult || detailIsAdult) return true;
  if (genres.any((g) => isAdultGenreName(g) || _isEcchiGenre(g))) {
    return true;
  }
  return detailAgeRatingIsAdult(ageRating);
}

/// Whether the NSFW switches allow warming an ADULT title through
/// [effectiveSourceId], per ecosystem — never an OR across switches.
///
/// The three switches guard different ecosystems, so one being on must
/// not license speculative work in another:
/// - a metadata (Z Mode) title needs [adultMetadata] for the title
///   itself AND the switch of the source that will actually resolve;
/// - an Aniyomi (`ani:`) source needs [showNsfwAniyomi];
/// - every other source (JS, CloudStream, Mihon, Mangayomi, …) needs
///   the general [nsfwSources].
///
/// Unknown/empty source ids fail closed.
bool detailPrefetchNsfwAllowed({
  required bool titleIsMetadata,
  required String effectiveSourceId,
  required bool nsfwSources,
  required bool adultMetadata,
  required bool showNsfwAniyomi,
}) {
  if (effectiveSourceId.trim().isEmpty) return false;
  final sourceAllowed = effectiveSourceId.startsWith('ani:')
      ? showNsfwAniyomi
      : nsfwSources;
  if (!sourceAllowed) return false;
  if (titleIsMetadata && !adultMetadata) return false;
  return true;
}

/// The fail-closed gate for speculative work.
///
/// - Incognito blocks everything: a background resolve writes stream/page
///   URLs into in-memory caches, which is exactly the trace incognito
///   exists to suppress. An explicit Play/Read tap is unaffected.
/// - Kids needs the same proven-safe classification the page needs;
///   unknown blocks, exactly like adult.
/// - An adult title additionally needs NSFW allowed; with it off, an
///   adult title that reached Detail some other way warms nothing.
/// - A source inside its fresh search-dead window is never probed
///   speculatively. That is ALL [sourceSkippable] proves: the health
///   store only marks a source dead on a hard search error, so a
///   429 / Cloudflare-blocked / timed-out source reads as alive there
///   and is NOT skipped by this gate.
DetailPrefetchBlock detailPrefetchBlock({
  required bool incognito,
  required bool isKids,
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
  required bool nsfwAllowed,
  required bool sourceSkippable,
  bool dataSaver = false,
}) {
  if (incognito) return DetailPrefetchBlock.incognito;
  if (detailKidsClassification(
        isKids: isKids,
        itemIsAdult: itemIsAdult,
        detailIsAdult: detailIsAdult,
        genres: genres,
        ageRating: ageRating,
      ) !=
      DetailKidsClassification.allowed) {
    return DetailPrefetchBlock.kids;
  }
  if (!nsfwAllowed &&
      detailPrefetchAdultEvidence(
        itemIsAdult: itemIsAdult,
        detailIsAdult: detailIsAdult,
        genres: genres,
        ageRating: ageRating,
      )) {
    return DetailPrefetchBlock.adultNsfwOff;
  }
  if (dataSaver) return DetailPrefetchBlock.dataSaver;
  if (sourceSkippable) return DetailPrefetchBlock.sourceUnhealthy;
  return DetailPrefetchBlock.none;
}

/// Episode/chapter indices worth warming, in order, at most two.
///
/// Video: the resume episode (what Play opens — the pre-existing warm)
/// plus the episode immediately after it, so finishing one episode
/// does not start the next resolve from cold. Unavailable rows (not
/// aired / not on the matched source) are never resolved speculatively,
/// and never jumped over either: warming the episode BEHIND an
/// unavailable one spends a resolve on a guess the viewer cannot reach
/// next, and an unavailable resume episode means Play itself has
/// nothing to start, so nothing behind it is warmed at all.
///
/// Manga: only the chapter after the reading resume point, staying with
/// the scanlation group being read. The resume chapter itself is what
/// the reader is about to fetch explicitly; warming both would double
/// an 8–14s page-list fetch for a guess. An unavailable resume chapter
/// warms nothing behind it, same as video.
///
/// Novel: nothing. Chapter text has no cache to warm into, so a
/// speculative fetch would spend data and keep nothing.
List<int> detailPrefetchTargetIndices({
  required List<Episode> episodes,
  required int resumeIndex,
  required ProviderType type,
}) {
  if (resumeIndex < 0 || resumeIndex >= episodes.length) return const [];
  bool usable(Episode e) => e.available && e.url.trim().isNotEmpty;
  switch (type) {
    case ProviderType.manga:
      if (!usable(episodes[resumeIndex])) return const [];
      final next = adjacentChapterIndex(episodes, resumeIndex, step: 1);
      if (next == null || !usable(episodes[next])) return const [];
      return [next];
    case ProviderType.novel:
      return const [];
    case ProviderType.anime:
    case ProviderType.movie:
      if (!usable(episodes[resumeIndex])) return const [];
      return [
        resumeIndex,
        if (resumeIndex + 1 < episodes.length &&
            usable(episodes[resumeIndex + 1]))
          resumeIndex + 1,
      ];
  }
}

/// Debounce + cancel token for one Detail visit's predictive prefetch.
///
/// A plan is identified by [key] (title + source + category + target
/// URLs). Rebuilds re-scheduling the same key are no-ops except that the
/// latest [stillAllowed] replaces the old one, so enrichment landing an
/// adult age rating — or a profile/incognito flip — closes the gate
/// before the stay-delay fires. A different key (source/category switch,
/// new episode list) cancels the pending plan and drops anything it had
/// already cached via its `onCancel`. [cancel] does the same on close.
///
/// A provider call already RUNNING cannot be recalled (the JS engine is
/// one-at-a-time; see JsCallScheduler) — cancellation drops queued work,
/// stops the next target, and removes the cached result so no stream or
/// page URL is retained for a title the viewer has left.
class DetailPrefetchCoordinator {
  Timer? _timer;
  String? _key;
  int _generation = 0;
  bool _started = false;
  bool Function()? _stillAllowed;
  void Function()? _onCancel;

  /// Whether a plan is pending or has fired for this visit.
  bool get hasPlan => _key != null;

  void schedule({
    required String key,
    required Duration delay,
    required bool Function() stillAllowed,
    required Future<void> Function(bool Function() alive) run,
    void Function()? onCancel,
  }) {
    if (_key == key) {
      // Same plan, fresher gate evidence (badges, profile, prefs).
      _stillAllowed = stillAllowed;
      _onCancel = onCancel;
      // Fresher evidence can also CLOSE the gate on a plan that has
      // already started (an adult badge landing, a Kids flip): drop it
      // and its cache now instead of at some later target boundary.
      if (!stillAllowed()) cancel();
      return;
    }
    cancel();
    _key = key;
    _stillAllowed = stillAllowed;
    _onCancel = onCancel;
    final generation = ++_generation;
    bool alive() => generation == _generation && _key == key;
    _timer = Timer(delay, () {
      _timer = null;
      if (!alive()) return;
      if (!(_stillAllowed?.call() ?? false)) {
        // The gate closed during the stay-delay. Drop the plan entirely
        // so a later rebuild may schedule it again if the gate reopens.
        cancel();
        return;
      }
      _started = true;
      // Fire-and-forget, failure silent: a wrong guess must never
      // surface as an error, and explicit Play/Read retries for real.
      unawaited(run(alive).catchError((_) {}));
    });
  }

  /// Re-read the gate for the current plan, cancelling (and dropping
  /// its cache) when it has closed since the plan was scheduled.
  ///
  /// The screen calls this from its incognito / profile / NSFW-switch
  /// listeners, so a flip AFTER the stay-delay fired still drops the
  /// warmed entries instead of only stopping the next target. Returns
  /// whether a plan remains.
  bool recheckGate() {
    if (_key == null) return false;
    bool allowed;
    try {
      allowed = _stillAllowed?.call() ?? false;
    } catch (_) {
      allowed = false; // a gate that cannot be read is closed
    }
    if (allowed) return true;
    cancel();
    return false;
  }

  /// Cancel the pending/started plan, if any. Safe to call repeatedly.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    if (_key == null) return;
    _generation++;
    final onCancel = _onCancel;
    final started = _started;
    _key = null;
    _stillAllowed = null;
    _onCancel = null;
    _started = false;
    // Only a started plan can have cached anything worth dropping.
    if (started) onCancel?.call();
  }
}
