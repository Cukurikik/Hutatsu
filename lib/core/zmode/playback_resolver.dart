import 'dart:async';


import '../provider/link_patience.dart';
import '../models/episode.dart';
import '../models/video_source.dart';
import '../playback/source_health_store.dart';
import '../playback/source_transparency.dart';
import '../privacy/incognito_mode.dart';
import '../locator/service_locator.dart';
import '../provider/cf_solve_needed.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/js_engine.dart';
import '../provider/provider_manager.dart';
import '../repository/source_repository.dart';
import 'match_store.dart';
import 'source_matcher.dart';
import 'source_order_prefs.dart';
import 'source_score_store.dart';
import 'zmode_ids.dart';
import 'zmode_source_prefs.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Why one source did not end the sweep. Recorded for every candidate so a
/// failure can say what actually happened instead of "no source has this".
///
/// The distinction that matters to a viewer is whether a source ANSWERED.
/// [timedOut], [cloudflare], [unhealthy] and [cooldown] mean it never really
/// did — and telling someone an episode does not exist because four sources
/// were slow is simply untrue. [streamsDead] is a source that answered with
/// links that turned out not to play. The rest are real answers.
enum SweepReason {
  timedOut,
  cloudflare,
  unhealthy,
  cooldown,
  failed,
  streamsDead,
  noTitleMatch,
  episodeMissing,
  noStreams,
}

/// One candidate's verdict in a sweep.
typedef SweepOutcome = ({SourceId sourceId, String name, SweepReason reason});

/// A short, true sentence about why a sweep found nothing, or null when the
/// outcomes say nothing the caller doesn't already know.
///
/// Only speaks up for the reasons that leave the question open — a source that
/// was never really asked, or one whose links turned out to be dead. If every
/// source genuinely answered and genuinely lacked the episode, the caller's
/// own message is already the right one.
String? sweepFailureDetail(List<SweepOutcome> outcomes) {
  String names(SweepReason r) {
    final n = outcomes.where((o) => o.reason == r).map((o) => o.name).toList();
    if (n.isEmpty) return '';
    if (n.length == 1) return n.first;
    if (n.length == 2) return '${n[0]} and ${n[1]}';
    return '${n.first} and ${n.length - 1} others';
  }

  final slow = names(SweepReason.timedOut);
  final deadLinks = names(SweepReason.streamsDead);
  final cf = names(SweepReason.cloudflare);
  final cooling = names(SweepReason.cooldown);
  final unwell = names(SweepReason.unhealthy);

  if (slow.isNotEmpty) return '$slow took too long to answer';
  if (deadLinks.isNotEmpty) return '$deadLinks gave links that would not open';
  if (cf.isNotEmpty) return '$cf needs a Cloudflare check';
  if (cooling.isNotEmpty) return '$cooling was skipped after a recent timeout';
  if (unwell.isNotEmpty) return '$unwell is not responding';
  return null;
}

/// Thrown when no installed source can play this metadata episode — either
/// because no source has the title, the episode is missing everywhere, or
/// every source that has it returned no streams.
class EpisodeNotAvailable implements Exception {
  const EpisodeNotAvailable(
    this.canonical,
    this.episode, {
    this.hadTitleMatch = false,
    this.outcomes = const [],
    this.selectedSourceName,
  });
  final ZCanonical canonical;
  final int episode;

  /// True when at least one source matched the show but none could serve this
  /// episode (missing or empty streams).
  final bool hadTitleMatch;

  /// What each candidate actually did. See [sweepFailureDetail].
  final List<SweepOutcome> outcomes;

  /// Set when a user-selected source alone was checked.
  final String? selectedSourceName;

  @override
  String toString() => hadTitleMatch
      ? 'Episode $episode is not available on any source for $canonical'
      : 'No installed source has $canonical';
}

/// Thrown when a sweep is abandoned because the viewer left playback.
///
/// Its own type on purpose. It is NOT a verdict about the episode: most of the
/// candidates were never asked, so it must not be recorded as a miss and must
/// not be shown to anyone — by the time it is thrown the screen that asked for
/// it is already gone.
class PlaybackAborted implements Exception {
  const PlaybackAborted();

  @override
  String toString() => 'Playback sweep abandoned — the viewer left';
}

/// Result of a successful play-time resolve for `zm://…/ep/n`.
class ResolvedPlayback {
  const ResolvedPlayback({
    required this.match,
    required this.episodeUrl,
    required this.streams,
    required this.show,
    required this.episode,
  });

  final SourceMatch match;
  final EpisodeUrl episodeUrl;
  final List<VideoSource> streams;
  final ZCanonical show;
  final int episode;
}

/// One emission of [PlaybackResolver.resolveProgressive]: the winner so far
/// plus the streams known to date, in final-list order. `done == true` ends
/// the stream; no further events follow a done event.
class ProgressiveResolve {
  const ProgressiveResolve({
    required this.match,
    required this.episodeUrl,
    required this.streams,
    required this.done,
  });

  final SourceMatch match;
  final EpisodeUrl episodeUrl;
  final List<VideoSource> streams;
  final bool done;
}

/// One cached winner: the source episode it resolved to and its match.
typedef _Winner = ({EpisodeUrl episodeUrl, SourceId sourceId, SourceMatch match});

/// Sweeps installed video sources at play time until one can serve streams for
/// a metadata episode. Winner is cached for [polledSources] and next-episode
/// prefetch on the same session.
class PlaybackResolver {
  PlaybackResolver({
    required SourceMatcher matcher,
    required SourceRepository sources,
    required MatchStore store,
    required ZSourcePrefs prefs,
    required SourceHealthStore health,
    required List<({EntityId id, String name})> Function(ZKind) candidates,

    /// Overridable so tests don't have to wait [defaultPerSourceBudget] out.
    Duration? perSourceBudget,

    /// Likewise for [chosenSourceBudget].
    Duration? chosenBudget,

    /// Likewise for [relaxedPerSourceBudget].
    Duration? relaxedBudget,

    /// Counts a play against the source that served it. Optional — see
    /// [_scores].
    SourceScoreStore? scores,
  }) : _budget = perSourceBudget ?? defaultPerSourceBudget,
       _chosenBudget = chosenBudget ?? chosenSourceBudget,
       _relaxedBudget =
           relaxedBudget ?? perSourceBudget ?? relaxedPerSourceBudget,
       _matcher = matcher,
       _sources = sources,
       _store = store,
       _prefs = prefs,
       _health = health,
       _candidates = candidates,
       _scores = scores;

  final SourceMatcher _matcher;
  final SourceRepository _sources;
  final MatchStore _store;
  final ZSourcePrefs _prefs;
  final SourceHealthStore _health;
  final List<({EntityId id, String name})> Function(ZKind) _candidates;

  /// Counts a play against the source that served it, so Auto Resolve can rank
  /// on what has actually worked. Optional: every existing test builds this
  /// resolver without one, and a missing store simply means nothing is counted.
  final SourceScoreStore? _scores;
  late Future<({String title, String? alt, MalId? malId})> Function(ZCanonical c)
  _titleLookup;

  /// Wired by [MetadataRepository] after construction to break the cycle.
  void bindTitleLookup(
    Future<({String title, String? alt, MalId? malId})> Function(ZCanonical c) fn,
  ) {
    _titleLookup = fn;
  }

  /// Cached winning source episode url per `zm://…/ep/n` for poll/prefetch.
  ///
  /// Keyed by url AND category: sub and dub are different episode lists for
  /// the same metadata url, so a single key would hand a dub request whatever
  /// sub resolved earlier — the same stale-cache shape that made a switched
  /// source keep playing the old one.
  ///
  /// The winning match is kept too, so [resolveProgressive] can replay it
  /// without re-sweeping.
  final Map<String, _Winner> _winners = {};

  static String _winKey(EpisodeUrl zmEpisodeUrl, String category) =>
      '$zmEpisodeUrl|$category';

  /// Winner keys a speculative Detail prefetch wrote, plus each warm
  /// still in flight (or landed and not yet cancelled/promoted).
  ///
  /// A prefetch cancel may only drop what its guess created: a winner
  /// an explicit Play sweep wrote — or a guessed winner Play has since
  /// consumed and promoted — survives. Cancelling a warm still in
  /// flight tombstones it, so its late result writes neither the
  /// winner map nor the resolved-stream cache; re-scheduling the same
  /// guess revives the running warm instead of duplicating it.
  final Set<String> _speculativeWinners = {};
  final Map<String, _SpeculativeWarm> _speculativeWarms = {};

  /// Identity of the current winner WRITE per key, plus the explicit
  /// consumptions of that write. A guessed winner Play promoted
  /// synchronously gets its provenance back only when the LAST
  /// in-flight consumption lands nothing usable AND no consumption
  /// of that same write ever succeeded: an identical winner (same
  /// episode url, same source) another Play already consumed — or
  /// an explicit sweep re-wrote — must never be re-marked
  /// speculative by a slower empty/aborted consumption, or a
  /// Detail cancel would drop the winner that Play is using.
  final Map<String, Object> _winnerWriteIds = {};
  final Map<String, _WinnerConsumption> _winnerConsumptions = {};

  /// In-flight resolves keyed by metadata episode url.
  final Map<String, Future<ResolvedPlayback>> _inFlight = {};

  /// How long one candidate may hold the sweep before we move on. Measured on
  /// a real device: a JS provider with its own 15s internal timeout took 15.8s
  /// and then 38s, an Aniyomi source sat 12.5s on a Cloudflare page, another
  /// 7.3s before an IOException — four sources turned a single Play tap into
  /// 100 seconds of frozen UI, because JS providers ran on the UI isolate and
  /// a second spent in one was a second of frames not drawn.
  ///
  /// That last part is no longer true where [JsEngine.runsOffUiIsolate] — the
  /// wait is now just a wait — so this 8s is now only the fallback for where
  /// it IS still true (Apple, which runs JavaScriptCore in-process). There,
  /// 8s of patience would still be 8s of frozen frames.
  ///
  /// Everywhere else, see [relaxedPerSourceBudget].
  static const Duration defaultPerSourceBudget = Duration(seconds: 8);
  final Duration _budget;

  /// What an un-chosen source gets where the wait costs no frames.
  ///
  /// 8s was never the source's fault. It bounded UI freeze, and once provider
  /// JS moved off the UI isolate it stopped bounding anything except total
  /// sweep length — while still being short enough to throw away a source that
  /// simply answers slowly. That produced the reported bug directly: a source
  /// needing ~12s was cut off by Auto Resolve and reported as having nothing,
  /// then played perfectly the moment the viewer picked it by hand, because a
  /// hand-picked source gets [chosenSourceBudget] instead.
  ///
  /// Same patience for both now, so "Auto Resolve says no, picking it says
  /// yes" cannot happen. Total sweep length is bounded by the source cap and
  /// the waves instead — by asking fewer sources and asking them together,
  /// rather than by giving up on each one early.
  /// How many candidates a sweep asks at once.
  ///
  /// Three, not ten: the sweep stops at the first source that answers, so a
  /// bigger wave spends requests on titles that were about to work anyway.
  /// Three roughly thirds the wait when nothing has the episode while asking
  /// at most two sources more than strictly needed when something does.
  ///
  /// Caveat worth knowing: the bundled JS providers share one QuickJS engine
  /// (`_serialized` in provider_manager.dart), so several of THOSE in one wave
  /// still run one after another. CloudStream, Aniyomi and Mihon sources are
  /// native and genuinely overlap, and they are the bulk of a real library.
  static const int sweepWaveSize = 3;

  static const Duration relaxedPerSourceBudget = Duration(seconds: 20);
  final Duration _relaxedBudget;

  /// What a source the viewer PICKED gets instead — pinned for this title, or
  /// set as the default for the kind. Both are an explicit "use this one", and
  /// cutting that off at 8s is what produced "nothing plays" on a source the
  /// viewer knew was fine, just slow.
  ///
  /// Only applied where provider JS runs off the UI isolate
  /// ([JsEngine.runsOffUiIsolate]). The 8s above was never about the source's
  /// patience — it bounded how long the UI could be frozen. Where that is
  /// still true, a 60s wait would still be 60 frozen seconds, so the tight
  /// budget stands.
  static const Duration chosenSourceBudget = Duration(seconds: 60);
  final Duration _chosenBudget;

  /// The budget for [sourceId] given the sources this viewer chose.
  ///
  /// Where the wait is free (JS off the UI isolate), a chosen source still gets
  /// the most patience, and everything else gets [relaxedPerSourceBudget]
  /// rather than the old 8s. Where it is not free, the tight budget applies to
  /// everything, chosen or not — exactly as before.
  Duration _budgetFor(SourceId sourceId, Set<String> chosen) {
    if (!JsEngine.runsOffUiIsolate) return _budget;
    return chosen.contains(sourceId) ? _chosenBudget : _relaxedBudget;
  }

  /// The sources the viewer explicitly picked for [c] — the per-title pin and
  /// the kind-wide default. NOT `lastPlayed`: that is the app's own memory of
  /// a successful Auto Resolve, not a choice anybody made.
  Set<String> _chosenSources(ZCanonical c) => {
    ?_matcher.pinnedSource(c),
    ?_prefs.get(c.kind),
  };

  /// Tighter than [_budget], because the two are asking different questions.
  /// Playback is worth waiting 8s for — it is the thing you asked for. A
  /// browse list is not: a source that cannot say whether it lists an episode
  /// within 5 seconds is not the one you are about to pick.
  static const Duration probeBudget = Duration(seconds: 5);

  /// Sources that blew [perSourceBudget], and when. Without this the very next
  /// automatic sweep (next episode, probe, Home re-ask) pays the same 38
  /// seconds again — which is exactly what the device log showed, twice in a
  /// row for the same source.
  ///
  /// Cleared by [invalidateWinner] / [invalidateShow] when the viewer
  /// explicitly asks to play (episode tap, Retry). The cooldown is only for
  /// background / follow-on work — a tap means "try again".
  ///
  /// Deliberately NOT [SourceHealthStore]: a timeout there is recorded as
  /// "alive but slow" on purpose, so a slow source keeps appearing in search
  /// results (see its `record`). This is a playback-only, session-only memory
  /// with its own short cooldown, so nothing about search changes.
  final Map<String, DateTime> _overBudget = {};
  static const Duration overBudgetCooldown = Duration(minutes: 10);

  /// Sources whose links were handed over and then would not play, per
  /// `zm://…|category`. A source can answer a sweep perfectly and still be
  /// useless: a dead CDN link resolves in two seconds and fails in the player.
  /// Without this the very next resolve hands back the same dead link, so the
  /// player had nowhere to go and said "every source failed" having asked
  /// exactly one.
  ///
  /// Episode-scoped and session-only. Cleared by [invalidateWinner], so an
  /// episode tap or Retry gives every source another chance.
  final Map<String, Set<String>> _unplayable = {};

  /// Records that [sourceId]'s links did not play for this episode, and drops
  /// it as the cached winner so the next resolve sweeps past it.
  ///
  /// Deliberately NOT [invalidateWinner]: that clears the very memory this is
  /// trying to write, and the next sweep would pick the same dead source.
  void markSourceUnplayable(
    EpisodeUrl zmEpisodeUrl,
    SourceId sourceId, {
    String category = 'sub',
  }) {
    final key = _winKey(zmEpisodeUrl, category);
    (_unplayable[key] ??= <String>{}).add(sourceId);
    _dropWinner(key);
    _noSource.remove(key);
    ErrorReporting.debug(
      '[playback] markSourceUnplayable · $sourceId for $zmEpisodeUrl '
      '($category) — ${_unplayable[key]!.length} now excluded',
    );
  }

  /// How many sources have been tried and found unplayable for this episode.
  /// The player says so when it finally gives up.
  int unplayableCount(EpisodeUrl zmEpisodeUrl, {String category = 'sub'}) =>
      _unplayable[_winKey(zmEpisodeUrl, category)]?.length ?? 0;

  /// Bumped by [abortSweeps]. A sweep captures this before its loop and stops
  /// as soon as it no longer matches.
  int _sweepGen = 0;

  /// Stop the playback sweeps that are running right now, at their next
  /// candidate. Called when the viewer leaves the player.
  ///
  /// A sweep walks every installed source at up to [defaultPerSourceBudget]
  /// each, and nothing used to end it early. `.timeout` only stops WAITING:
  /// the JS call underneath keeps the single provider queue — and with it the
  /// UI isolate — busy until its own 15s limit. So backing out while the sweep
  /// was still going left every remaining candidate queueing up behind a
  /// screen nobody could touch, which is what "the app froze" was.
  ///
  /// The candidate already in flight cannot be called back; it finishes either
  /// way. This stops the ones after it, which is where the time went.
  ///
  /// Playback sweeps only. A filtered sweep (downloading) is nobody's
  /// foreground wait — closing the player must not cancel a download.
  void abortSweeps() {
    _sweepGen++;
    // Moving the generation only stops the NEXT candidate — the loop reads it
    // between candidates. The one already in flight was still waited out, up
    // to its whole budget, and at the 25s a chosen source gets that reads as a
    // frozen app. Waking the sweep is what makes leaving immediate.
    if (!_abortSignal.isCompleted) _abortSignal.complete();
    // Fresh signal, so a sweep started after this one isn't born aborted.
    _abortSignal = Completer<void>();
    // The native hunt behind the in-flight candidate is uncancellable from
    // here by waiting — tell it to stop so dead servers stop holding a pool
    // thread to their cap after the screen is gone.
    unawaited(CloudStreamProvider.cancelInFlightLinks());
  }

  /// Completed by [abortSweeps] to wake a sweep blocked on a candidate.
  /// Rotated there, so each abort only wakes the sweeps that were running.
  Completer<void> _abortSignal = Completer<void>();

  /// Sweeps that ended with nothing able to serve the episode, and when.
  ///
  /// The catalogue routinely lists more episodes than any source has — an
  /// airing show's announced count, a season pack a source hasn't finished —
  /// so the LAST episode of a title is often one nobody can play. Rediscovering
  /// that cost a real episode-list fetch against EVERY candidate, ~25s of
  /// frozen UI, and it ran again the moment Home re-asked after you backed out
  /// of the player. The answer doesn't change minute to minute; remember it.
  ///
  /// Short-lived and cleared by [invalidateWinner], so installing a source,
  /// solving a Cloudflare challenge or hitting Retry all get a fresh sweep.
  final Map<String, ({DateTime at, bool hadTitleMatch})> _noSource = {};
  static const Duration noSourceCooldown = Duration(minutes: 5);

  /// Write generation per show (`zm://…/ep/` prefix), bumped by
  /// [invalidateShow], plus one per episode url, bumped by
  /// [invalidateWinner]. A sweep / progressive resolve / speculative
  /// warm captures both when it starts and re-checks them before
  /// every cache write it would make on landing — winner,
  /// [_noSource], last-played, score — and before a join or
  /// promotion revives it. Removing the in-flight flight alone did
  /// not stop a sweep started before the invalidation: it still
  /// landed afterwards and wrote the OLD source straight back (or
  /// over a newer sweep's winner, or a remembered "no source" that
  /// then blocked the new source). A stale sweep still hands its
  /// caller the streams it found; it just writes nothing. The
  /// episode token is separate so retrying one episode does not
  /// stale a warm or sweep for its neighbour.
  final Map<String, int> _showGenerations = {};
  final Map<String, int> _episodeGenerations = {};

  int _generationFor(ZCanonical c) =>
      _showGenerations['${ZmodeIds.showUrl(c)}/ep/'] ?? 0;

  int _episodeGenerationFor(EpisodeUrl zmEpisodeUrl) =>
      _episodeGenerations[zmEpisodeUrl] ?? 0;

  _WriteGeneration _captureGeneration(
    ZCanonical c,
    EpisodeUrl zmEpisodeUrl,
  ) => (
    show: _generationFor(c),
    episode: _episodeGenerationFor(zmEpisodeUrl),
  );

  bool _generationCurrent(
    ZCanonical c,
    EpisodeUrl zmEpisodeUrl,
    _WriteGeneration generation,
  ) =>
      _generationFor(c) == generation.show &&
      _episodeGenerationFor(zmEpisodeUrl) == generation.episode;

  /// Whether [warm] still belongs to the current show/episode
  /// generation. A warm captured before an [invalidateShow] /
  /// [invalidateWinner] is stale: joining, promoting or reviving it
  /// would resurrect the source the invalidation just dropped.
  bool _warmGenerationCurrent(_SpeculativeWarm warm) =>
      (warm.showPrefix == null ||
          (_showGenerations[warm.showPrefix] ?? 0) ==
              warm.showGeneration) &&
      _episodeGenerationFor(warm.zmEpisodeUrl) == warm.episodeGeneration;

  /// Remember [sourceId] as last-played for [show] only while
  /// [generation] is still current — including across the store
  /// await itself. The generation check before the write does not
  /// cover an invalidation landing while the write is in flight:
  /// the forgotten source would be remembered again after the
  /// invalidation that was supposed to forget it. On a stale
  /// landing the previous value is restored, but only when this
  /// write is still the visible one and no newer winner for the
  /// show names the same source — every remember path writes its
  /// winner first, so a newer legitimate remember of this source
  /// is always announced by such a winner and must not be undone.
  /// Returns whether the generation stayed current (the caller
  /// credits the source score only then).
  Future<bool> _rememberLastPlayedIfCurrent(
    ZCanonical show,
    EpisodeUrl zmEpisodeUrl,
    _WriteGeneration generation,
    SourceId sourceId,
  ) async {
    if (!_generationCurrent(show, zmEpisodeUrl, generation)) return false;
    final previous = _store.lastPlayed(show);
    await _store.rememberLastPlayed(show, sourceId);
    if (_generationCurrent(show, zmEpisodeUrl, generation)) return true;
    final prefix = '${ZmodeIds.showUrl(show)}/ep/';
    final newerWinnerSameSource = _winners.entries.any(
      (e) => e.key.startsWith(prefix) && e.value.sourceId == sourceId,
    );
    if (previous != sourceId &&
        _store.lastPlayed(show) == sourceId &&
        !newerWinnerSameSource) {
      if (previous == null) {
        await _store.clearLastPlayed(show);
      } else {
        await _store.rememberLastPlayed(show, SourceId(previous));
      }
    }
    return false;
  }

  bool _recentlyOverBudget(EntityId id) {
    final at = _overBudget[id];
    if (at == null) return false;
    if (DateTime.now().difference(at) < overBudgetCooldown) return true;
    _overBudget.remove(id);
    return false;
  }

  /// Resolves [zmEpisodeUrl] to playable streams, trying sources in priority
  /// order until one succeeds.
  Future<ResolvedPlayback> resolveForPlayback(
    EpisodeUrl zmEpisodeUrl, {
    bool fast = false,
    String category = 'sub',
    bool Function(List<VideoSource> streams)? accept,
  }) {
    // A filtered sweep asks a narrower question; it must neither be answered
    // by, nor become, the shared in-flight future.
    // In-flight dedupe is per category too — a dub request must not be
    // answered by a sub resolve already running for the same url.
    final flightKey = _winKey(zmEpisodeUrl, category);
    if (accept == null) {
      final running = _inFlight[flightKey];
      if (running != null) return running;
    }
    final miss = _noSource[flightKey];
    if (miss != null) {
      if (DateTime.now().difference(miss.at) < noSourceCooldown) {
        ErrorReporting.debug(
          '[playback] resolveForPlayback · $zmEpisodeUrl → no source '
          '(remembered, skipping the sweep)',
        );
        final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
        return Future.error(
          p == null || !miss.hadTitleMatch
              ? NoSourceMatch(p?.show ?? const ZCanonical(ZKind.anime, EntityId('')))
              : EpisodeNotAvailable(p.show, p.episode, hadTitleMatch: true),
        );
      }
      _noSource.remove(flightKey);
    }
    if (accept != null) {
      return _resolve(
        zmEpisodeUrl,
        fast: fast,
        category: category,
        accept: accept,
      );
    }
    late final Future<ResolvedPlayback> f;
    f = _resolve(zmEpisodeUrl, fast: fast, category: category)
        .whenComplete(() {
          // Only the flight still registered for this key closes
          // the pending restore below. invalidateShow may have
          // removed this flight (dropping the winner with it) or a
          // newer sweep may have taken its place; either way this
          // settling sweep must neither evict that newer flight
          // nor restore provenance underneath it.
          if (!identical(_inFlight[flightKey], f)) return;
          _inFlight.remove(flightKey);
          // A consumption that landed empty while this sweep ran
          // had its provenance restore deferred by the sweep guard
          // in _finishWinnerConsumption. If the sweep settled
          // without writing a winner (failed or aborted), close
          // that pending restore now, or cancel/incognito would
          // never recognise the guess again. A sweep that DID
          // write replaced the write identity, so the check inside
          // leaves its explicit winner unmarked.
          _restorePendingWinnerProvenance(flightKey);
        });
    _inFlight[flightKey] = f;
    return f;
  }

  /// Progressive twin of [resolveForPlayback]: yields the first genuine hit
  /// without awaiting the rest of the sweep, then keeps yielding late
  /// arrivals until every wave settles or the viewer leaves.
  ///
  /// With Auto Resolve active, uses the same budgets, skip memory
  /// ([_overBudget]) and abort machinery as [_resolve]. An explicitly selected
  /// source is resolved alone; its later mirrors are collected by polling.
  /// The last successful source is also tried alone; failure starts the sweep.
  /// Download callers must keep using [resolveForPlayback]: a file needs every
  /// mirror upfront.
  ///
  /// Ordering is candidate order, exactly as [_resolve] reads its waves back:
  /// a wave's candidates are asked at once, but a hit is yielded only once
  /// every higher-priority candidate in its wave has answered. The pinned
  /// source is asked before its wave-mates are even started, so a fast
  /// non-pinned hit can never slip out ahead of a slow pinned miss — and a
  /// pinned miss means they are never asked at all.
  ///
  /// When a winner is already cached, the first event carries its streams
  /// immediately (same short-circuit as [sources]) and the stream ends — the
  /// poll path still collects the rest, exactly as on a replay today.
  Stream<ProgressiveResolve> resolveProgressive(
    EpisodeUrl zmEpisodeUrl, {
    String category = 'sub',
    bool stopAfterFirstWave = false,
  }) async* {
    // Read FIRST, before any await — same reason as [_resolve]: a generation
    // taken after one reads whatever an abort already set, so the sweep it
    // was meant to stop never sees a change.
    final gen = _sweepGen;
    // Derived ONCE per sweep, not per candidate — same reason as [_resolve].
    final abortFuture = _abortSignal.future.then<_Attempt?>((_) => null);
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p == null) {
      throw ArgumentError('not a metadata episode url: $zmEpisodeUrl');
    }
    // Captured before any await, same reason as [gen] above: taken
    // later it would read whatever an invalidateShow already bumped.
    final showGen = _captureGeneration(p.show, zmEpisodeUrl);
    // A sweep that found nothing is remembered by the full path; a replay
    // through here answers from that memory instead of paying the sweep again.
    final flightKey = _winKey(zmEpisodeUrl, category);
    final miss = _noSource[flightKey];
    if (miss != null) {
      if (DateTime.now().difference(miss.at) < noSourceCooldown) {
        if (!miss.hadTitleMatch) throw NoSourceMatch(p.show);
        throw EpisodeNotAvailable(p.show, p.episode, hadTitleMatch: true);
      }
      _noSource.remove(flightKey);
    }
    // A speculative warm for this exact episode is already resolving
    // the matched source: Play joins it instead of sweeping a second
    // time, and the join promotes the guess to explicit. In incognito
    // the guess is cancelled, never joined. An empty warm (matched
    // source lacks the episode) falls through to the real sweep.
    // A winner for ANOTHER source already owns this key (a hand
    // pick through useProbed, or an explicit sweep): Play reads
    // that winner below instead of waiting on the other guess.
    final warm = _speculativeWarms[flightKey];
    final winnerBeforeWarm = _winners[flightKey];
    if (warm?.future != null &&
        _warmGenerationCurrent(warm!) &&
        (IncognitoMode.on ||
            winnerBeforeWarm == null ||
            winnerBeforeWarm.sourceId == warm.sourceId)) {
      if (IncognitoMode.on) {
        cancelPrefetchedMatched(zmEpisodeUrl, category: category);
      } else {
        warm.promoted = true;
        warm.cancelled = false;
        // Promote the repository layer in the same synchronous step:
        // a cancel that already tombstoned the stream resolve must
        // not make the joined warm land empty under Play.
        if (warm.episodeUrl != null) {
          _sources.promotePrefetch(
            warm.episodeUrl!,
            sourceId: warm.sourceId,
          );
        }
        List<VideoSource> warmed;
        try {
          warmed = await Future.any<List<VideoSource>>([
            warm.future!,
            abortFuture.then<List<VideoSource>>(
              (_) => throw const PlaybackAborted(),
            ),
          ]);
        } on PlaybackAborted {
          rethrow;
        } catch (_) {
          warmed = const []; // guess failed: explicit sweep below
        }
        if (gen != _sweepGen) throw const PlaybackAborted();
        final warmedWinner = _winners[flightKey];
        if (warmed.isNotEmpty &&
            warmedWinner != null &&
            _warmGenerationCurrent(warm)) {
          final consumption = _beginWinnerConsumption(flightKey);
          // Through the explicit path, so the resolved-stream entry
          // is promoted out of guesshood with the winner.
          final List<VideoSource> streams;
          try {
            streams = await _sources.sources(
              warmedWinner.episodeUrl,
              sourceId: warmedWinner.sourceId,
              fast: true,
            );
          } catch (_) {
            _finishWinnerConsumption(
              flightKey,
              warmedWinner,
              consumption,
              consumed: false,
            );
            rethrow;
          }
          _finishWinnerConsumption(
            flightKey,
            warmedWinner,
            consumption,
            consumed: streams.isNotEmpty,
          );
          if (streams.isNotEmpty) {
            yield ProgressiveResolve(
              match: warmedWinner.match,
              episodeUrl: warmedWinner.episodeUrl,
              streams: streams,
              done: true,
            );
            return;
          }
        }
      }
    }
    // A speculative winner that already landed is never consumed or
    // promoted in incognito: drop it and sweep fresh below.
    _dropSpeculativeWinnerForIncognito(flightKey, zmEpisodeUrl, category);
    // Winner-cache short-circuit, same as [sources]: a replay opens on the
    // cached winner's streams immediately instead of re-sweeping. `fast: true`
    // is what Play passes on that path today (prefetch/TTL/first-link).
    final hit = _winners[flightKey];
    if (hit != null) {
      // Play is consuming this winner NOW: promote it out of
      // guesshood synchronously, BEFORE the await below. Removing
      // the provenance only after the streams land left a window in
      // which a Detail cancel dropped the winner (and its resolved
      // entry) from underneath the Play that was using it.
      final consumption = _beginWinnerConsumption(flightKey);
      // A cached winner is resolved on the foreground Play path. Race the
      // provider call with the sweep abort so leaving the player does not
      // wait for a slow native/network lookup to return.
      final List<VideoSource> streams;
      try {
        streams = await Future.any<List<VideoSource>>([
          _sources.sources(hit.episodeUrl, sourceId: hit.sourceId, fast: true),
          abortFuture.then<List<VideoSource>>(
            (_) => throw const PlaybackAborted(),
          ),
        ]);
      } catch (_) {
        // Nothing was consumed by THIS Play: provenance returns
        // only if no other consumption of this winner write is
        // running or already succeeded (see _finishWinnerConsumption).
        _finishWinnerConsumption(
          flightKey,
          hit,
          consumption,
          consumed: false,
        );
        rethrow;
      }
      if (gen != _sweepGen) {
        _finishWinnerConsumption(
          flightKey,
          hit,
          consumption,
          consumed: false,
        );
        throw const PlaybackAborted();
      }
      _finishWinnerConsumption(
        flightKey,
        hit,
        consumption,
        consumed: streams.isNotEmpty,
      );
      if (streams.isNotEmpty) {
        yield ProgressiveResolve(
          match: hit.match,
          episodeUrl: hit.episodeUrl,
          streams: streams,
          done: true,
        );
        return;
      }
      // Stale winner: serves nothing anymore. Drop it and sweep fresh rather
      // than handing playback an empty list.
      _dropWinner(flightKey);
    }
    final t = await _titleLookup(p.show);
    // Explicit per-title and kind-wide choices both mean use this source, not
    // merely put it first in an Auto Resolve sweep.
    final selectedSource = _matcher.sourceForTitle(p.show);
    final ordered = _orderedCandidates(p.show);
    if (ordered.isEmpty) {
      throw NoSourceMatch(p.show);
    }

    final chosen = _chosenSources(p.show);
    final dead =
        _unplayable[_winKey(zmEpisodeUrl, category)] ?? const <String>{};
    final outcomes = <SweepOutcome>[];
    void note(SourceId sourceId, SweepReason reason) => outcomes.add((
      sourceId: sourceId,
      name: _sources.displayName(sourceId),
      reason: reason,
    ));

    var hadTitleMatch = false;

    // One candidate, start to finish — same body as [_resolve]'s `ask`, minus
    // the download branch: progressive is always the foreground wait.
    Future<_Attempt?> ask(SourceId sourceId) async {
      _Attempt? attempt;
      final budget = _budgetFor(sourceId, chosen);
      try {
        final call = runZoned(
          () => _tryCandidate(
            p,
            sourceId,
            t,
            // Playback needs the first usable link, not every mirror. CloudStream
            // can return early while its native link session keeps resolving;
            // the player picks up those later links through pollSources.
            fast: true,
            category: category,
            onTitleMatch: () => hadTitleMatch = true,
            onMiss: (reason) => note(sourceId, reason),
          ),
          zoneValues: {patientLinksKey: chosen.contains(sourceId)},
        ).timeout(budget);
        // Stop WAITING when the viewer leaves; the answer underneath is
        // dropped, exactly as for an over-budget candidate.
        attempt = await Future.any<_Attempt?>([call, abortFuture]);
        // The loser still completes. Swallow it, or the TimeoutException
        // nobody is waiting for surfaces as an unhandled async error.
        if (attempt == null) {
          unawaited(call.then<void>((_) {}, onError: (_) {}));
        }
      } on TimeoutException {
        _overBudget[sourceId] = DateTime.now();
        note(sourceId, SweepReason.timedOut);
      } catch (_) {
        note(sourceId, SweepReason.failed);
      }
      return attempt;
    }

    // Streams known to date, in candidate order, URL-deduped. Every event
    // carries a copy of this — never the last hit alone.
    final acc = <VideoSource>[];
    final seenUrls = <String>{};
    _Attempt? firstHit;
    var winnerWritten = false;

    // Records one genuine hit and builds its event. Winner cache, last-played
    // and score go to the FIRST genuine hit in candidate order only — the
    // single-winner bookkeeping [_resolve] does. Late arrivals only extend
    // the accumulated list.
    Future<ProgressiveResolve> recordHit(_Attempt attempt) async {
      if (!winnerWritten) {
        winnerWritten = true;
        firstHit = attempt;
        // Stale generation (invalidateShow landed mid-sweep): the
        // caller still gets these streams below, but nothing is
        // written back over the invalidation.
        if (_generationCurrent(p.show, zmEpisodeUrl, showGen)) {
          _writeWinner(
            _winKey(zmEpisodeUrl, category),
            (
              episodeUrl: attempt.episodeUrl,
              sourceId: attempt.match.sourceId,
              match: attempt.match,
            ),
            speculative: false,
          );
          if (!attempt.match.pinned &&
              await _rememberLastPlayedIfCurrent(
                p.show,
                zmEpisodeUrl,
                showGen,
                attempt.match.sourceId,
              )) {
            await _scores?.bump(EntityId(attempt.match.sourceId));
          }
        }
      }
      for (final s in attempt.streams) {
        if (seenUrls.add(s.url)) acc.add(s);
      }
      return ProgressiveResolve(
        match: attempt.match,
        episodeUrl: attempt.episodeUrl,
        streams: [...acc],
        done: false,
      );
    }

    // A manually selected source is the whole playback resolution, not merely
    // the first wave. Finish after its fast links; the player's poll path still
    // collects late mirrors belonging to this same winning provider.
    if (selectedSource != null) {
      final attempt = await ask(SourceId(selectedSource));
      if (gen != _sweepGen) throw const PlaybackAborted();
      if (attempt != null) {
        final event = await recordHit(attempt);
        yield ProgressiveResolve(
          match: event.match,
          episodeUrl: event.episodeUrl,
          streams: event.streams,
          done: true,
        );
        return;
      }
    }

    final remembered = selectedSource == null
        ? _rememberedPlaybackSource(p.show, ordered)
        : null;
    for (final candidates in _candidateWaves(
      selectedSource == null ? ordered : const <String>[],
      firstAlone: remembered != null,
    )) {
      // Same bargain as [_resolve]: a wave already in flight cannot be
      // recalled, so leaving stops the NEXT wave, not this one.
      if (gen != _sweepGen) {
        throw const PlaybackAborted();
      }

      // The cheap, synchronous rules first — same pre-filter as [_resolve],
      // so a skipped source never occupies a slot in the wave.
      final wave = <String>[];
      for (final sourceId in candidates) {
        if (dead.contains(sourceId)) {
          note(SourceId(sourceId), SweepReason.streamsDead);
          continue;
        }
        if (CfSolveNeeded.sourceFlagged(SourceId(sourceId))) {
          note(SourceId(sourceId), SweepReason.cloudflare);
          continue;
        }
        if (_health.isSkippable(EntityId(sourceId))) {
          note(SourceId(sourceId), SweepReason.unhealthy);
          continue;
        }
        // A source pinned to this title by hand is never skipped for an earlier
        // timeout: they asked for it, so it gets tried (and may fail) each time.
        if (sourceId != _matcher.pinnedSource(p.show) &&
            _recentlyOverBudget(EntityId(sourceId))) {
          note(SourceId(sourceId), SweepReason.cooldown);
          continue;
        }
        wave.add(sourceId);
      }
      if (wave.isEmpty) continue;

      // Asked at once, yielded in candidate order: every landing is parked by
      // candidate id and the wave drains from the front, so a hit is yielded
      // only once all higher-priority candidates in the wave have answered.
      final pending = <String, Future<_Attempt?>>{
        for (final id in wave) id: ask(SourceId(id)),
      };
      final verdicts = <String, _Attempt?>{};
      var cursor = 0;
      while (verdicts.length < pending.length) {
        // Fresh wrappers each round over the same ask futures; the landed
        // VALUE carries its candidate id, so attribution can never slip no
        // matter how many asks complete in the same microtask. Keyed by
        // candidate id — never by list position.
        final landed = await Future.any([
          for (final entry in pending.entries)
            if (!verdicts.containsKey(entry.key))
              entry.value.then<({EntityId id, _Attempt? attempt})>(
                (a) => (id: EntityId(entry.key), attempt: a),
              ),
        ]);
        verdicts[landed.id] = landed.attempt;
        // Same post-wait check as [_resolve]: the wave races the abort
        // signal, so a null here may mean the viewer left, not a miss.
        if (gen != _sweepGen) {
          throw const PlaybackAborted();
        }
        while (cursor < wave.length && verdicts.containsKey(wave[cursor])) {
          final id = wave[cursor++];
          final attempt = verdicts[id];
          if (attempt == null) continue;
          yield await recordHit(attempt);
        }
      }
      // A remembered show needs only its own source's mirrors; polling still
      // collects late links. A failed remembered source falls through normally.
      if (firstHit != null &&
          (stopAfterFirstWave ||
              (remembered != null && candidates.singleOrNull == remembered))) {
        break;
      }
    }

    final done = firstHit;
    if (done == null) {
      // Nothing answered — the same verdicts the full sweep reports, and
      // the same short-lived memory so the next tap answers instantly.
      final blocked = _matcher.cfBlockedUrl(p.show.kind);
      if (blocked != null && !hadTitleMatch) {
        ErrorReporting.debug(
          '[playback] resolveProgressive · CF blocked for kind=${p.show.kind} '
          'url=$blocked',
        );
      }
      // A stale sweep's "nothing has it" must not block the source
      // the viewer just switched to; the verdict still throws below.
      if (_generationCurrent(p.show, zmEpisodeUrl, showGen)) {
        _noSource[_winKey(zmEpisodeUrl, category)] = (
          at: DateTime.now(),
          hadTitleMatch: hadTitleMatch,
        );
      }
      if (hadTitleMatch) {
        throw EpisodeNotAvailable(
          p.show,
          p.episode,
          hadTitleMatch: true,
          outcomes: outcomes,
          selectedSourceName: selectedSource == null
              ? null
              : _sources.displayName(SourceId(selectedSource)),
        );
      }
      throw NoSourceMatch(
        p.show,
        outcomes: outcomes,
        selectedSourceName: selectedSource == null
            ? null
            : _sources.displayName(SourceId(selectedSource)),
      );
    }
    // The full accumulation in candidate order — not the last hit alone.
    // `match` is the recorded winner: the first genuine hit, i.e. what the
    // full sweep would have returned.
    yield ProgressiveResolve(
      match: done.match,
      episodeUrl: done.episodeUrl,
      streams: [...acc],
      done: true,
    );
  }

  Future<ResolvedPlayback> _resolve(
    EpisodeUrl zmEpisodeUrl, {
    required bool fast,
    String category = 'sub',
    bool Function(List<VideoSource> streams)? accept,
  }) async {
    // Read FIRST, before any await. Taken after one and it reads whatever the
    // abort already set, so the sweep it was meant to stop never sees a change
    // and runs to the end — which is the bug, silently reintroduced.
    final gen = _sweepGen;
    // Derived ONCE per sweep, not per candidate: every `then` registers a
    // listener on the completer, and one per candidate would pile up 37 of
    // them each sweep on a signal that usually never fires.
    final abortFuture = _abortSignal.future.then<_Attempt?>((_) => null);
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p == null) {
      ErrorReporting.debug('_resolve → ArgumentError: not a zm episode url', context: 'playback');
      throw ArgumentError('not a metadata episode url: $zmEpisodeUrl');
    }
    // Captured before the first await, same reason as [gen] above.
    final showGen = _captureGeneration(p.show, zmEpisodeUrl);
    ErrorReporting.debug(
      '[playback] _resolve · url=$zmEpisodeUrl episode=${p.episode} '
      'show=${p.show.kind}/${p.show.id} fast=$fast',
    );
    final t = await _titleLookup(p.show);
    ErrorReporting.debug(
      '[playback] _resolve · titleLookup → "${t.title}" '
      '(alt="${t.alt}" malId=${t.malId})',
    );
    // The source the viewer pinned to THIS title by hand — stronger than the
    // mode-wide preference in [_chosenSources], and the only one that stops
    // the sweep below.
    final pinned = _matcher.pinnedSource(p.show);
    final ordered = _orderedCandidates(p.show);
    ErrorReporting.debug(
      '[playback] _resolve · ${ordered.length} ordered candidates '
      '(${ordered.join(", ")})',
    );
    if (ordered.isEmpty) {
      ErrorReporting.debug('_resolve → NoSourceMatch (no candidates)', context: 'playback');
      throw NoSourceMatch(p.show);
    }

    final chosen = _chosenSources(p.show);
    final dead =
        _unplayable[_winKey(zmEpisodeUrl, category)] ?? const <String>{};
    final outcomes = <SweepOutcome>[];
    void note(SourceId sourceId, SweepReason reason) => outcomes.add((
      sourceId: sourceId,
      name: _sources.displayName(sourceId),
      reason: reason,
    ));

    var hadTitleMatch = false;

    // One candidate, start to finish. Lifted out of the loop VERBATIM so the
    // sweep can run several at once without the per-source rules changing: the
    // try/catch is still per candidate, so one source throwing ("no sources in
    // response") or hanging cannot kill the others.
    Future<_Attempt?> ask(SourceId sourceId) async {
      ErrorReporting.debug('_resolve · trying $sourceId', context: 'playback');
      _Attempt? attempt;
      final budget = _budgetFor(sourceId, chosen);
      try {
        final call = runZoned(
          () => _tryCandidate(
            p,
            sourceId,
            t,
            fast: fast,
            category: category,
            onTitleMatch: () => hadTitleMatch = true,
            onMiss: (reason) => note(sourceId, reason),
          ),
          zoneValues: {patientLinksKey: chosen.contains(sourceId)},
        ).timeout(budget);
        if (accept == null) {
          // Stop WAITING when the viewer leaves. The request underneath is not
          // cancellable, so it finishes in the background and its answer is
          // dropped — exactly what already happens to an over-budget one.
          attempt = await Future.any<_Attempt?>([call, abortFuture]);
          // The loser still completes. Swallow it, or the TimeoutException
          // nobody is waiting for surfaces as an unhandled async error.
          if (attempt == null) {
            unawaited(call.then<void>((_) {}, onError: (_) {}));
          }
        } else {
          // A filtered sweep (downloading) is nobody's foreground wait, and
          // abortSweeps deliberately leaves it alone — see its doc. Closing
          // the player must not cancel a download.
          attempt = await call;
        }
      } on TimeoutException {
        _overBudget[sourceId] = DateTime.now();
        note(sourceId, SweepReason.timedOut);
        ErrorReporting.debug(
          '[playback] _resolve · $sourceId → over ${budget.inSeconds}s '
          'budget, skipping it for ${overBudgetCooldown.inMinutes}m',
        );
      } catch (e) {
        note(sourceId, SweepReason.failed);
        ErrorReporting.debug(
          '_resolve · $sourceId → error during resolution: $e', context: 'playback',
        );
      }
      return attempt;
    }

    // Walked in WAVES rather than one at a time. A sweep that finds nothing
    // used to be the sum of every candidate's wait; now it is the sum of each
    // wave's slowest member, which is what a failing Play tap actually costs.
    //
    // Deliberately small. The sweep stops at the first source that answers, so
    // a wave of ten would fire ten requests where one would have done on every
    // title that works — paying on the common case to speed up the rare one.
    // Three is enough to cut the wait meaningfully and small enough that the
    // waste is a rounding error.
    //
    // Results are read back in CANDIDATE order, never completion order: the
    // list is the viewer's own priority, and letting whichever source answers
    // first win would quietly replace their ordering with a race.
    final remembered = accept == null
        ? _rememberedPlaybackSource(p.show, ordered)
        : null;
    outer:
    for (final candidates in _candidateWaves(
      ordered,
      firstAlone: remembered != null,
    )) {
      // Once per wave rather than once per candidate. A wave already in flight
      // cannot be recalled — the requests underneath are not cancellable — so
      // leaving stops the NEXT wave, not this one. That is the same bargain as
      // before, just measured in threes.
      if (accept == null && gen != _sweepGen) {
        ErrorReporting.debug(
          '[playback] _resolve · abandoned before source wave — '
          'the viewer left',
        );
        throw const PlaybackAborted();
      }

      // The cheap, synchronous rules first, so a skipped source never occupies
      // a slot in the wave. Each still notes its own reason, and still only
      // for candidates the sweep actually reached — pre-filtering the whole
      // list would report sources it never got to.
      final wave = <String>[];
      for (final sourceId in candidates) {
        // Asked already this episode, and its links would not play. Handing
        // them back a second time is how "every source failed (tried 1)"
        // happened with twenty more sources sitting untouched.
        if (dead.contains(sourceId)) {
          ErrorReporting.debug(
            '_resolve · skip $sourceId (its links did not play)', context: 'playback',
          );
          note(SourceId(sourceId), SweepReason.streamsDead);
          continue;
        }
        if (CfSolveNeeded.sourceFlagged(SourceId(sourceId))) {
          ErrorReporting.debug('_resolve · skip $sourceId (CF blocked)', context: 'playback');
          note(SourceId(sourceId), SweepReason.cloudflare);
          continue;
        }
        if (_health.isSkippable(EntityId(sourceId))) {
          ErrorReporting.debug('_resolve · skip $sourceId (unhealthy)', context: 'playback');
          note(SourceId(sourceId), SweepReason.unhealthy);
          continue;
        }
        // A source pinned to this title by hand is never skipped for an earlier
        // timeout: they asked for it, so it gets tried (and may fail) each time.
        if (sourceId != _matcher.pinnedSource(p.show) &&
            _recentlyOverBudget(EntityId(sourceId))) {
          ErrorReporting.debug(
            '_resolve · skip $sourceId (over budget recently)', context: 'playback',
          );
          note(SourceId(sourceId), SweepReason.cooldown);
          continue;
        }
        wave.add(sourceId);
      }
      if (wave.isEmpty) continue;

      // `ask` never throws — every failure inside it is caught and returns
      // null — so one bad source in a wave cannot take the others down.
      final answers = await Future.wait([for (final id in wave) ask(SourceId(id))]);

      // Again on the way out, not only on the way in. Every candidate in the
      // wave races the abort signal and comes back null the moment it fires,
      // so the wave itself ends promptly — but if this was the LAST wave the
      // loop would then fall through to the bottom and report "nothing has
      // this episode", which is not what happened. The viewer left.
      if (accept == null && gen != _sweepGen) {
        ErrorReporting.debug(
          '[playback] _resolve · abandoned mid source wave — '
          'the viewer left',
        );
        throw const PlaybackAborted();
      }

      for (var i = 0; i < wave.length; i++) {
        final sourceId = wave[i];
        final attempt = answers[i];
        if (attempt == null) {
          // A source the viewer PICKED by hand is not a candidate among others.
          // Walking past it to whatever answers next meant pinning AnimePahe and
          // silently getting Netflix 25 seconds later — the substitution was
          // never mentioned, so it read as the pin being ignored. Stop here and
          // let the failure say what happened to the source they chose.
          //
          // Playback only (accept == null): a download sweep is looking for a
          // file any source can provide, not honouring a viewing choice. And
          // only when it FAILED — a pin that answers still hands off to the
          // player's own dead-link failover, which is a different question.
          // gen check first: the viewer LEAVING is not the pin failing, and the
          // top of the loop still has to throw PlaybackAborted for it.
          if (accept == null && sourceId == pinned && gen == _sweepGen) {
            ErrorReporting.debug(
              '[playback] _resolve · $sourceId was pinned by hand and did not '
              'answer — not substituting another source',
            );
            // The whole sweep, not just this wave: the point is that no OTHER
            // source gets substituted, and the rest of the wave is other
            // sources. Their answers are discarded with the loop.
            break outer;
          }
          continue;
        }

        // The caller can require more than "has streams". Downloading does: a
        // source can play perfectly and still hand back only DASH manifests,
        // which never become a file. Asking here keeps it to ONE sweep that
        // walks every candidate — the alternative was re-running the whole
        // sweep per rejected source, which is quadratic and froze the app.
        if (accept != null && !accept(attempt.streams)) {
          ErrorReporting.debug(
            '[playback] _resolve · ${attempt.match.sourceId} answered but the '
            'caller rejected its streams — next candidate',
          );
          continue;
        }

        // A filtered sweep answers a narrower question, so it must not become
        // the remembered winner: playback would inherit a source picked for
        // being downloadable rather than for playing well.
        if (accept != null) {
          return ResolvedPlayback(
            match: attempt.match,
            episodeUrl: attempt.episodeUrl,
            streams: attempt.streams,
            show: p.show,
            episode: p.episode,
          );
        }

        // Written here rather than inside _tryCandidate so an abandoned
        // (timed-out) candidate that finishes later can never overwrite the
        // winner of the source we actually settled on. The generation
        // check is the same guard one level up: a sweep started before
        // an invalidateShow lands stale and writes nothing back —
        // its caller still receives the streams below.
        if (_generationCurrent(p.show, zmEpisodeUrl, showGen)) {
          _writeWinner(
            _winKey(zmEpisodeUrl, category),
            (
              episodeUrl: attempt.episodeUrl,
              sourceId: attempt.match.sourceId,
              match: attempt.match,
            ),
            speculative: false,
          );
          // Per-title only — remembered for THIS show's own re-ranking (see
          // `_orderedCandidates`). This must never write the kind-wide
          // `ZSourcePrefs` default: that's an explicit, rare user choice (the
          // "source went quiet" recovery picker), and a single successful
          // Auto Resolve play silently promoting itself to play EVERY title of
          // the kind is exactly the bug this design fixes.
          if (!attempt.match.pinned &&
              await _rememberLastPlayedIfCurrent(
                p.show,
                zmEpisodeUrl,
                showGen,
                attempt.match.sourceId,
              )) {
            await _scores?.bump(EntityId(attempt.match.sourceId));
          }
        }
        ErrorReporting.debug(
          '[playback] $zmEpisodeUrl -> ${attempt.match.sourceId} '
          '(${attempt.streams.length} streams)',
        );
        return ResolvedPlayback(
          match: attempt.match,
          episodeUrl: attempt.episodeUrl,
          streams: attempt.streams,
          show: p.show,
          episode: p.episode,
        );
      }
    }

    final blocked = _matcher.cfBlockedUrl(p.show.kind);
    if (blocked != null && !hadTitleMatch) {
      ErrorReporting.debug(
        '[playback] _resolve · CF blocked for kind=${p.show.kind} '
        'url=$blocked',
      );
      // Let CloudflareRequiredException propagate from SourceRepository if thrown;
      // cfBlockedUrl covers suppressed searches.
    }

    // Stale generation: don't remember a "no source" the viewer
    // already invalidated past; the verdict still throws below.
    if (_generationCurrent(p.show, zmEpisodeUrl, showGen)) {
      _noSource[_winKey(zmEpisodeUrl, category)] = (
        at: DateTime.now(),
        hadTitleMatch: hadTitleMatch,
      );
    }
    if (hadTitleMatch) {
      ErrorReporting.debug(
        '[playback] _resolve → EpisodeNotAvailable '
        '(hadTitleMatch=true, episode=${p.episode})',
      );
      throw EpisodeNotAvailable(
        p.show,
        p.episode,
        hadTitleMatch: true,
        outcomes: outcomes,
      );
    }
    ErrorReporting.debug(
      '[playback] _resolve → NoSourceMatch · '
      '${sweepFailureDetail(outcomes) ?? "every source answered"}',
    );
    throw NoSourceMatch(p.show, outcomes: outcomes);
  }

  /// Returns streams for [zmEpisodeUrl], sweeping sources when needed.
  ///
  /// When a winner is already cached, it is reused regardless of [fast] —
  /// this avoids re-running the full source sweep (title match → episode list
  /// → stream resolve) for the same episode just because the native player's
  /// Server picker calls back for its mirror list. [fast] is still forwarded
  /// to [SourceRepository.sources] so stream URLs are resolved with the fast
  /// path (first usable link) and served from the TTL cache when fresh.
  Future<List<VideoSource>> sources(
    EpisodeUrl zmEpisodeUrl, {
    bool fast = false,
    String category = 'sub',
  }) async {
    final key = _winKey(zmEpisodeUrl, category);
    // Join a speculative warm already resolving this episode (fast
    // playback only — a download needs every mirror, not the guess's
    // first links), promoting it to explicit. Incognito never joins
    // a guess; it cancels it and resolves fresh below.
    final warm = _speculativeWarms[key];
    if (fast &&
        warm?.future != null &&
        _warmGenerationCurrent(warm!) &&
        _winners[key] == null) {
      if (IncognitoMode.on) {
        cancelPrefetchedMatched(zmEpisodeUrl, category: category);
      } else {
        warm.promoted = true;
        warm.cancelled = false;
        // Same cross-layer promotion as resolveProgressive: lift a
        // tombstone a cancel already placed on the stream resolve.
        if (warm.episodeUrl != null) {
          _sources.promotePrefetch(
            warm.episodeUrl!,
            sourceId: warm.sourceId,
          );
        }
        List<VideoSource> warmed;
        try {
          warmed = await warm.future!;
        } catch (_) {
          warmed = const []; // guess failed: explicit sweep below
        }
        final warmedWinner = _winners[key];
        if (warmed.isNotEmpty &&
            warmedWinner != null &&
            _warmGenerationCurrent(warm)) {
          final consumption = _beginWinnerConsumption(key);
          try {
            final streams = await _sources.sources(
              warmedWinner.episodeUrl,
              sourceId: warmedWinner.sourceId,
              fast: true,
            );
            _finishWinnerConsumption(
              key,
              warmedWinner,
              consumption,
              consumed: streams.isNotEmpty,
            );
            return streams;
          } catch (_) {
            _finishWinnerConsumption(
              key,
              warmedWinner,
              consumption,
              consumed: false,
            );
            rethrow;
          }
        }
        // Matched source had nothing: the explicit caller keeps its
        // sweep fallback below.
      }
    }
    // A speculative winner that already landed is never consumed or
    // promoted in incognito: drop it and sweep fresh below.
    _dropSpeculativeWinnerForIncognito(key, zmEpisodeUrl, category);
    final hit = _winners[key];
    if (hit != null) {
      // Promote synchronously, before the await: Play is consuming
      // this winner, so a Detail cancel landing while the streams
      // resolve must not drop the winner or its resolved entry.
      // Provenance returns if nothing usable lands, so a later
      // cancel can still drop the unused guess.
      final consumption = _beginWinnerConsumption(key);
      try {
        final streams = await _sources.sources(
          hit.episodeUrl,
          sourceId: hit.sourceId,
          fast: fast,
        );
        _finishWinnerConsumption(
          key,
          hit,
          consumption,
          consumed: streams.isNotEmpty,
        );
        return streams;
      } catch (_) {
        _finishWinnerConsumption(key, hit, consumption, consumed: false);
        rethrow;
      }
    }
    return (await resolveForPlayback(
      zmEpisodeUrl,
      fast: fast,
      category: category,
    )).streams;
  }

  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl zmEpisodeUrl, {
    String category = 'sub',
  }) async {
    final key = _winKey(zmEpisodeUrl, category);
    // Polling a landed speculative winner would promote the guess;
    // in incognito it is dropped and resolved fresh instead.
    _dropSpeculativeWinnerForIncognito(key, zmEpisodeUrl, category);
    var winner = _winners[key];
    if (winner == null) {
      await resolveForPlayback(zmEpisodeUrl, category: category);
      winner = _winners[key];
    }
    if (winner == null) {
      return (sources: const <VideoSource>[], done: true);
    }
    // The player is polling this winner's mirrors: explicit playback.
    // Marked consumed synchronously, so a slower empty consumption
    // of the same winner write cannot re-mark it speculative.
    _markWinnerConsumed(key);
    return _sources.polledSources(winner.episodeUrl, sourceId: winner.sourceId);
  }

  /// The source that last resolved [zmEpisodeUrl], if any this session.
  SourceId? resolvedSourceId(EpisodeUrl zmEpisodeUrl, {String category = 'sub'}) =>
      _winners[_winKey(zmEpisodeUrl, category)]?.sourceId;

  /// Drop the cached winner for [zmEpisodeUrl] so the next
  /// [resolveForPlayback] re-sweeps sources instead of reusing the failed one.
  ///
  /// Also clears over-budget cooldowns: an episode tap / Retry is the viewer
  /// asking to try again, so a source that timed out on the previous attempt
  /// must be eligible. Background sweeps keep the cooldown until this runs.
  void invalidateWinner(EpisodeUrl zmEpisodeUrl) {
    // Bump FIRST: a sweep / warm for this episode that started
    // before the retry captured the old episode generation and must
    // land write-free, however the maps below happen to look. The
    // show token is untouched — the neighbour episodes keep theirs.
    _episodeGenerations[zmEpisodeUrl] =
        (_episodeGenerations[zmEpisodeUrl] ?? 0) + 1;
    // Also drops a remembered "nothing has this episode": Retry and the
    // player's own source-switch both come through here, and they must get a
    // real sweep rather than the cached no.
    //
    // EVERY category: the keys carry one now, and a caller retrying an episode
    // means "forget what you know about it", not "forget the sub cut".
    bool mine(String k) => k == zmEpisodeUrl || k.startsWith('$zmEpisodeUrl|');
    // Each map walked on its own. A sweep that found nothing leaves a
    // _noSource entry and no winner at all, so walking _winners alone
    // would clear nothing and Retry would keep answering from the
    // remembered no. The in-flight flight goes too: a retry joining
    // the pre-invalidation sweep would be answered by the very
    // resolve it asked to forget, and that sweep's landing is stale
    // now anyway.
    final winners = _winners.keys.where(mine).toList();
    final misses = _noSource.keys.where(mine).toList();
    final flights = _inFlight.keys.where(mine).toList();
    // A speculative warm for this episode was resolving the source
    // being forgotten: tombstone it, forced even when Play promoted
    // it, or its late landing writes that source straight back. A
    // settled warm is dropped from the map outright (its resolved
    // entry goes with the cancel); an in-flight one stays
    // tombstoned, and the generation guard keeps any later join,
    // promotion or re-schedule from reviving it — re-scheduling
    // starts a fresh warm instead.
    final warms = _speculativeWarms.entries
        .where((e) => mine(e.key))
        .toList();
    for (final entry in warms) {
      final warm = entry.value;
      warm.cancelled = true;
      warm.promoted = false;
      if (warm.episodeUrl != null) {
        _sources.cancelPrefetch(warm.episodeUrl!, sourceId: warm.sourceId);
      }
      if (warm.future == null) _speculativeWarms.remove(entry.key);
    }
    for (final k in winners) {
      _dropWinner(k);
    }
    for (final k in misses) {
      _noSource.remove(k);
    }
    for (final k in flights) {
      _inFlight.remove(k);
    }
    for (final k in _unplayable.keys.where(mine).toList()) {
      _unplayable.remove(k);
    }
    final clearedBudget = _overBudget.isNotEmpty;
    if (clearedBudget) _overBudget.clear();
    if (winners.isNotEmpty ||
        misses.isNotEmpty ||
        flights.isNotEmpty ||
        warms.isNotEmpty ||
        clearedBudget) {
      ErrorReporting.debug(
        '[playback] invalidateWinner · $zmEpisodeUrl '
        '(${winners.length} winner(s), ${misses.length} miss(es), '
        '${flights.length} flight(s), ${warms.length} warm(s) tombstoned'
        '${clearedBudget ? ', over-budget cleared' : ''})',
      );
    }
  }

  /// Write [winner] as a new generation for [key]: consumptions of
  /// an older write (even an identical episode url + source) can
  /// no longer restore provenance onto this one.
  void _writeWinner(
    String key,
    _Winner winner, {
    required bool speculative,
  }) {
    _winners[key] = winner;
    _winnerWriteIds[key] = Object();
    _winnerConsumptions.remove(key);
    if (speculative) {
      _speculativeWinners.add(key);
    } else {
      _speculativeWinners.remove(key);
    }
  }

  /// Drop the cached winner for [key] with its write identity and
  /// consumption state. A consumption still in flight finishes
  /// against a missing/changed write and restores nothing.
  void _dropWinner(String key) {
    _winners.remove(key);
    _speculativeWinners.remove(key);
    _winnerWriteIds.remove(key);
    _winnerConsumptions.remove(key);
  }

  /// Begin an explicit consumption of the winner cached at [key],
  /// promoting it out of guesshood synchronously (before any
  /// await) and refcounting it against other consumptions of the
  /// same write. Every Play path that uses the cached winner —
  /// [sources], [resolveProgressive] (warm join and hit),
  /// [polledSources] — goes through here, so a slower empty
  /// consumption can tell whether another Play is using, or has
  /// already used, the identical winner.
  _WinnerConsumption _beginWinnerConsumption(String key) {
    final writeId = _winnerWriteIds[key] ??= Object();
    var consumption = _winnerConsumptions[key];
    if (consumption == null || !identical(consumption.writeId, writeId)) {
      consumption = _WinnerConsumption(
        writeId,
        wasSpeculative: _speculativeWinners.contains(key),
      );
      _winnerConsumptions[key] = consumption;
    }
    consumption.inFlight++;
    _speculativeWinners.remove(key);
    return consumption;
  }

  /// End one consumption begun by [_beginWinnerConsumption].
  /// Speculative provenance returns to [hit] only when this was
  /// the last in-flight consumption of that winner write, no
  /// consumption of the write ever succeeded, no explicit sweep
  /// for the key is still running, and the cached winner is
  /// still that same write — never merely an identical one an
  /// explicit sweep re-wrote meanwhile. While a sweep IS running
  /// the restore is deferred, not dropped: restoring at once
  /// would let a Detail cancel tombstone the explicit candidate
  /// resolve, so [resolveForPlayback] closes the pending restore
  /// via [_restorePendingWinnerProvenance] when that sweep
  /// settles without writing a winner.
  void _finishWinnerConsumption(
    String key,
    _Winner hit,
    _WinnerConsumption consumption, {
    required bool consumed,
  }) {
    consumption.inFlight--;
    if (consumed) consumption.consumed = true;
    if (consumption.inFlight > 0 ||
        consumption.consumed ||
        !consumption.wasSpeculative ||
        _inFlight.containsKey(key)) {
      return;
    }
    final current = _winners[key];
    if (current != null &&
        current.episodeUrl == hit.episodeUrl &&
        current.sourceId == hit.sourceId &&
        identical(_winnerWriteIds[key], consumption.writeId)) {
      _speculativeWinners.add(key);
    }
  }

  /// Close a provenance restore [_finishWinnerConsumption] had to
  /// defer while an explicit sweep for [key] was still in flight.
  ///
  /// Called when that sweep settles. Provenance returns only if
  /// the cached winner is still the very write the empty
  /// consumption belonged to (same write identity — a sweep that
  /// succeeded re-wrote the winner, even an identical one, and
  /// cleared the consumption state), no consumption of that write
  /// is still in flight or ever landed usable streams, the write
  /// began as a guess, and no newer sweep has taken the key over.
  /// A consumption still in flight finishes later through
  /// [_finishWinnerConsumption] itself, by then sweep-free.
  void _restorePendingWinnerProvenance(String key) {
    final consumption = _winnerConsumptions[key];
    if (consumption == null ||
        consumption.inFlight > 0 ||
        consumption.consumed ||
        !consumption.wasSpeculative ||
        _inFlight.containsKey(key)) {
      return;
    }
    if (_winners[key] == null ||
        !identical(_winnerWriteIds[key], consumption.writeId)) {
      return;
    }
    _speculativeWinners.add(key);
  }

  /// Mark the winner at [key] consumed outright (polling mirrors
  /// is explicit playback even if the poll itself lands empty),
  /// so no slower empty consumption can re-mark it speculative.
  void _markWinnerConsumed(String key) {
    final winner = _winners[key];
    if (winner == null) {
      _speculativeWinners.remove(key);
      return;
    }
    final consumption = _beginWinnerConsumption(key);
    _finishWinnerConsumption(key, winner, consumption, consumed: true);
  }

  /// Drop every cached winner for [c] — the whole show, not one episode.
  ///
  /// Changing a title's source has to come through here. [_winners] is keyed
  /// per EPISODE and [sources] short-circuits on it without consulting the
  /// pin, so switching source left every episode still resolving through the
  /// source that played last: press play and you got the old source's stream.
  /// It cleared itself on restart, which is the only reason it looked
  /// intermittent rather than broken.
  void invalidateShow(ZCanonical c) {
    final prefix = '${ZmodeIds.showUrl(c)}/ep/';
    // Bump FIRST: any sweep/progressive already running for this show
    // captured the old generation and must land write-free, however
    // the maps below happen to look right now.
    _showGenerations[prefix] = (_showGenerations[prefix] ?? 0) + 1;
    // Each map walked on its own. A show whose sweep found nothing has a
    // _noSource entry and no winner, so keying the loop off _winners would
    // leave the remembered "no source" in place and the new source would
    // never get asked.
    final winners = _winners.keys.where((k) => k.startsWith(prefix)).toList();
    final misses = _noSource.keys.where((k) => k.startsWith(prefix)).toList();
    // An in-flight resolve was started for the OLD source; letting it settle
    // would write that source straight back into _winners.
    final flights = _inFlight.keys.where((k) => k.startsWith(prefix)).toList();
    // A speculative warm still in flight for this show was resolving
    // the OLD source: tombstone it, or its late landing writes that
    // source straight back into _winners after the switch. Forced
    // even when Play promoted the warm — the join then lands empty
    // and falls through to a sweep on the new source. A settled warm
    // is dropped from the map outright; an in-flight one stays
    // tombstoned, and its captured generation is stale now, so no
    // join, promotion or re-schedule can revive it — re-scheduling
    // starts a fresh warm on the current generation instead.
    final warms = _speculativeWarms.entries
        .where((e) => e.key.startsWith(prefix))
        .toList();
    for (final entry in warms) {
      final warm = entry.value;
      warm.cancelled = true;
      warm.promoted = false;
      if (warm.episodeUrl != null) {
        _sources.cancelPrefetch(warm.episodeUrl!, sourceId: warm.sourceId);
      }
      if (warm.future == null) _speculativeWarms.remove(entry.key);
    }
    for (final k in winners) {
      _dropWinner(k);
    }
    for (final k in misses) {
      _noSource.remove(k);
    }
    for (final k in flights) {
      _inFlight.remove(k);
    }
    // Source switch / CF solve — same "try again" intent as an episode tap.
    final clearedBudget = _overBudget.isNotEmpty;
    if (clearedBudget) _overBudget.clear();
    if (winners.isNotEmpty ||
        misses.isNotEmpty ||
        flights.isNotEmpty ||
        warms.isNotEmpty ||
        clearedBudget) {
      ErrorReporting.debug(
        '[playback] invalidateShow · $prefix '
        '(${winners.length} winner(s), ${misses.length} miss(es), '
        '${warms.length} warm(s) tombstoned'
        '${clearedBudget ? ', over-budget cleared' : ''})',
      );
    }
  }

  /// n-th entry in [eps] (1-based), same positional rule as detail playback.
  static Episode? _episodeAtIndex(List<Episode> eps, int n) {
    final i = n - 1;
    if (i < 0 || i >= eps.length) return null;
    return eps[i];
  }

  /// Answered over a method channel by native code, rather than by the JS
  /// runtime on this isolate — which decides whether a probe can run alongside
  /// its neighbours or has to wait its turn.
  static bool _isNativeSource(EntityId id) =>
      id.startsWith('cs:') ||
      id.startsWith('ani:') ||
      id.startsWith('mihon:') ||
      id.startsWith('lnr:') ||
      id.startsWith('tsun:') ||
      id.startsWith('iread:') ||
      id.startsWith('kota:') ||
      id.startsWith('shos:');

  /// Every source [probeEach] is going to ask, in the order it will ask them.
  ///
  /// Exposed so a list can show the whole queue up front — a row appearing out
  /// of nowhere reads as a stall, whereas a pending row turning into an answer
  /// reads as progress, and the count tells you how much is left.
  List<({EntityId id, String name})> candidatesForEpisode(EpisodeUrl zmEpisodeUrl) {
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p == null) return const [];
    return [
      for (final id in _orderedCandidates(p.show))
        (id: EntityId(id), name: _sources.displayName(SourceId(id))),
    ];
  }

  /// One candidate's verdict, as [probeEach] reports it.
  ///
  /// [streams] non-empty means this source can play the episode right now.
  /// [checking] is true for the row emitted BEFORE the work starts, so a list
  /// can show which source is being asked rather than a bare spinner.
  /// Bounded by TIME, not by a count of sources.
  ///
  /// Counting was the wrong dial. Measured on device, most candidates answer
  /// in 0-1ms — they have a remembered miss for this title and cost nothing to
  /// ask. Capping at twelve *sources* therefore spent the whole allowance on
  /// free questions and stopped before the interesting ones, so the viewer had
  /// to keep pressing "Keep checking" to get through a list that would have
  /// finished on its own in seconds.
  ///
  /// [wallClock] bounds the pass instead, which is what actually protects
  /// someone with a hundred sources: cheap ones stay free, and only genuinely
  /// slow ones eat the budget. [skip] lets a caller resume past a stop.
  ///
  /// Each candidate is a real scrape, and JS providers run on this isolate —
  /// so the yield between them is not politeness, it is the only chance the UI
  /// gets to draw the answer that just landed.
  Stream<SourceProbe> probeEach(
    EpisodeUrl zmEpisodeUrl, {
    Duration wallClock = const Duration(seconds: 20),
    Set<String> skip = const {},

    /// The cut being probed. The episode sheet probes the default
    /// sub cut; the category rides on every [SourceProbe] so a
    /// pick through [useProbed] writes the winner key of the cut
    /// that was actually probed, never a bare url key playback
    /// (which reads `url|category`) cannot see.
    String category = 'sub',
  }) {
    final out = StreamController<SourceProbe>();
    final clock = Stopwatch()..start();
    var stopped = false;
    bool full() => stopped || out.isClosed || clock.elapsed > wallClock;

    Future<void> run() async {
      final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
      if (p == null) return;
      final t = await _titleLookup(p.show);
      final all = _orderedCandidates(
        p.show,
      ).where((id) => !skip.contains(id)).toList();
      ErrorReporting.debug(
        '[probe] ── pass start · ${all.length} to ask · '
        'up to ${wallClock.inSeconds}s',
      );

      /// True when this one blew its budget — the JS lane uses that to stop.
      Future<bool> probeOne(SourceId sourceId) async {
        if (full()) return false;
        final name = _sources.displayName(sourceId);
        if (CfSolveNeeded.sourceFlagged(sourceId) ||
            _health.isSkippable(EntityId(sourceId)) ||
            _recentlyOverBudget(EntityId(sourceId))) {
          if (!out.isClosed) {
            out.add(
              SourceProbe(
                sourceId: sourceId,
                name: name,
                skipped: true,
                category: category,
              ),
            );
          }
          return false;
        }
        // Re-checked here, not just on entry: several probes are in flight at
        // once, and a hit landing while this one was queued means it is no
        // longer wanted.
        if (full()) return false;
        if (!out.isClosed) {
          out.add(
            SourceProbe(
              sourceId: sourceId,
              name: name,
              checking: true,
              category: category,
            ),
          );
        }
        Episode? srcEp;
        SourceMatch? match;
        Duration? rateLimitRetryAfter;
        // Timed and logged per source: without this the probe was invisible in
        // a device log — a ten-second stall showed up as a gap between two
        // unrelated lines, with nothing saying who was being waited on.
        final sw = Stopwatch()..start();
        var how = 'no';
        try {
          // Passive: a survey must never pop the blocking Cloudflare WebView.
          // One challenged source did exactly that and stalled the app for
          // twelve seconds — after its own probe had already been abandoned.
          // Challenged sources are recorded via CfSolveNeeded instead, so the
          // solve can still be offered when the viewer actually picks one.
          (match, srcEp) = await _passively(
            () => _hasEpisode(p, sourceId, t, category: category),
          ).timeout(probeBudget);
          how = srcEp != null ? 'HAS' : 'no';
        } on TimeoutException {
          _overBudget[sourceId] = DateTime.now();
          how = 'timeout';
        } catch (e) {
          // A 429 from the probe must reach the caller as a rate
          // limit, not collapse into "hasEpisode: false" — the
          // transparency gate cools the source down from this.
          rateLimitRetryAfter = sourceProbeRateLimitRetryAfter(e);
          how = 'error: $e';
        }
        ErrorReporting.debug('$sourceId → $how (${sw.elapsedMilliseconds}ms)', context: 'probe');
        final timedOut = how == 'timeout';
        if (!out.isClosed) {
          out.add(
            SourceProbe(
              sourceId: sourceId,
              name: name,
              episodeUrl: EpisodeUrl.fromNullable(srcEp?.url),
              match: match,
              rateLimited: rateLimitRetryAfter != null,
              retryAfter: rateLimitRetryAfter,
              category: category,
            ),
          );
        }
        return timedOut;
      }

      // TWO LANES, because the sources are not alike.
      //
      // CloudStream, Aniyomi and Mihon answer over a method channel — the work
      // happens on a native thread pool, so several at once cost this isolate
      // nothing but the replies. Those go in parallel, a few at a time.
      //
      // JS providers run in flutter_js ON this isolate, and calls to it are
      // deliberately serialized (running them concurrently is what used to
      // SIGABRT the runtime). Those stay one at a time — "parallel" there
      // would not be faster, it would be a crash.
      //
      // The two lanes run together, so a slow JS provider no longer holds up
      // twenty native ones behind it.
      final native = <String>[];
      final js = <String>[];
      for (final id in all) {
        (_isNativeSource(EntityId(id)) ? native : js).add(id);
      }

      // Workers pulling from a shared queue, NOT batches of five: a batch is
      // only as fast as its slowest member, so one source sitting on its whole
      // budget stalled four others that had already answered. A worker that
      // finishes takes the next id immediately.
      var next = 0;
      Future<void> nativeWorker() async {
        while (!full()) {
          if (next >= native.length) return;
          final id = native[next++];
          await probeOne(SourceId(id));
          await Future<void>.delayed(Duration.zero);
        }
      }

      Future<void> nativeLane() =>
          Future.wait([for (var i = 0; i < 5; i++) nativeWorker()]);

      Future<void> jsLane() async {
        for (final id in js) {
          if (full()) return;
          final timedOut = await probeOne(SourceId(id));
          // ONE timeout ends this lane for the pass.
          //
          // `.timeout()` abandons the WAIT, not the work: a JS call that blew
          // its budget is still running on the shared runtime, so the next JS
          // probe queues behind it and burns its own budget waiting for a
          // runtime that is still busy. Measured on device: animekai timed out
          // at 5.001s and hianime timed out at 5.001s immediately after —
          // ten seconds to learn nothing, from a source that had answered in
          // 620ms earlier in the same session.
          //
          // The remaining JS sources are left UNASKED rather than reported as
          // misses, and "Keep checking" retries them once the runtime is free.
          if (timedOut) {
            ErrorReporting.debug(
              'JS lane stopped — runtime busy after $id timed out', context: 'probe',
            );
            return;
          }
          await Future<void>.delayed(Duration.zero);
        }
      }

      await Future.wait([nativeLane(), jsLane()]);
    }

    out.onCancel = () => stopped = true;
    unawaited(
      run().whenComplete(() {
        if (!out.isClosed) out.close();
      }),
    );
    return out.stream;
  }

  /// In incognito, drop a speculative winner that already landed —
  /// explicit paths must neither consume its streams nor promote it
  /// out of guesshood. Tombstones a warm still in flight as well.
  /// An explicit (or already promoted) winner is untouched.
  void _dropSpeculativeWinnerForIncognito(
    String key,
    EpisodeUrl zmEpisodeUrl,
    String category,
  ) {
    if (!IncognitoMode.on || !_speculativeWinners.contains(key)) return;
    final winner = _winners[key];
    cancelPrefetchedMatched(zmEpisodeUrl, category: category);
    // A promoted warm makes the cancel above a no-op for the winner;
    // the landed guess still has to go.
    if (_winners[key] != null && _speculativeWinners.contains(key)) {
      _dropWinner(key);
      if (winner != null) {
        _sources.cancelPrefetch(winner.episodeUrl, sourceId: winner.sourceId);
      }
    }
  }

  /// Speculative Detail-prefetch warm for [zmEpisodeUrl] through the
  /// ALREADY MATCHED [sourceId] only — matched-only, fail-closed.
  ///
  /// Unlike [sources] with a named source, an empty answer here NEVER
  /// falls back to an Auto Resolve sweep: opening a Detail page must
  /// not probe every installed candidate on a guess. The streams land
  /// in the resolved cache under the source's own episode URL and the
  /// winner map, both marked speculative so [cancelPrefetchedMatched]
  /// can drop exactly what the guess created. An explicit winner for a
  /// different source is left alone and nothing is warmed.
  Future<List<VideoSource>> prefetchMatched(
    EpisodeUrl zmEpisodeUrl,
    SourceId sourceId, {
    String category = 'sub',
  }) {
    if (IncognitoMode.on) return Future.value(const []);
    final key = _winKey(zmEpisodeUrl, category);
    final existing = _speculativeWarms[key];
    if (existing != null && existing.future != null) {
      if (existing.sourceId == sourceId &&
          _warmGenerationCurrent(existing)) {
        // Same guess re-scheduled (cancel/re-enter): revive the
        // running warm instead of starting a duplicate resolve.
        // The repository layer revives in the same step: in the
        // stream-resolve window the cancel tombstoned its state
        // too, and reviving only this flag landed the warm empty
        // with no winner written.
        existing.cancelled = false;
        if (existing.episodeUrl != null) {
          _sources.revivePrefetch(
            existing.episodeUrl!,
            sourceId: existing.sourceId,
          );
        }
        return existing.future!;
      }
      // A different source, or the same source from a stale
      // generation (an invalidateShow / invalidateWinner landed
      // since it started): never revive that warm. Cancel it and
      // start fresh below on the current generation.
      _cancelWarm(key, existing);
    }
    final parsed = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    final warm = _SpeculativeWarm(
      sourceId,
      zmEpisodeUrl: zmEpisodeUrl,
      showPrefix: parsed == null
          ? null
          : '${ZmodeIds.showUrl(parsed.show)}/ep/',
      showGeneration: parsed == null ? 0 : _generationFor(parsed.show),
      episodeGeneration: _episodeGenerationFor(zmEpisodeUrl),
    );
    _speculativeWarms[key] = warm;
    final future = _prefetchMatched(key, zmEpisodeUrl, warm, category);
    warm.future = future;
    void settle(List<VideoSource>? streams) {
      if (identical(warm.future, future)) warm.future = null;
      if (!identical(_speculativeWarms[key], warm)) return;
      // Residue rules. A cancelled warm leaves nothing once it
      // lands. A promoted warm is Play's now: its cancel is a no-op
      // either way, so keeping it only leaks one entry per episode.
      // A warm that failed or found nothing before it ever reached
      // the stream resolve cached nothing and wrote no winner, so
      // nothing needs its cancel. A landed guess that DID write
      // (winner or resolved entry) stays, only so its cancel can
      // drop exactly what it created.
      final nothingCached =
          (streams == null || streams.isEmpty) &&
          warm.episodeUrl == null &&
          !warm.wroteWinner &&
          !_speculativeWinners.contains(key);
      if ((warm.cancelled && !warm.promoted) ||
          warm.promoted ||
          nothingCached) {
        _speculativeWarms.remove(key);
      }
    }

    unawaited(
      future.then<void>(
        (streams) => settle(streams),
        onError: (_) => settle(null),
      ),
    );
    return future;
  }

  Future<List<VideoSource>> _prefetchMatched(
    String key,
    EpisodeUrl zmEpisodeUrl,
    _SpeculativeWarm warm,
    String category,
  ) async {
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p == null) return const [];
    // A winner for a DIFFERENT source already owns this category
    // key — an explicit sweep, or a hand pick through useProbed,
    // which writes the same `url|category` key playback reads:
    // the guess is obsolete and must neither warm nor write over
    // it. A winner in another category (the dub cut) is a
    // different episode list and does not block this warm.
    final winnerAtStart = _winners[key];
    if (winnerAtStart != null) {
      if (winnerAtStart.sourceId != warm.sourceId) return const [];
      warm.episodeUrl = winnerAtStart.episodeUrl;
      // A speculative winner an earlier warm landed is this warm's
      // to drop on cancel; an explicit winner never is.
      warm.wroteWinner = _speculativeWinners.contains(key);
      final streams = await _sources.sourcesSpeculative(
        winnerAtStart.episodeUrl,
        sourceId: winnerAtStart.sourceId,
      );
      if ((warm.cancelled && !warm.promoted) ||
          !_warmGenerationCurrent(warm)) {
        // Only cancel the repository entry while this warm still
        // owns the key: a fresh warm that replaced a stale one
        // shares the repository resolve, and cancelling here would
        // tombstone the fresh guess instead.
        if (identical(_speculativeWarms[key], warm)) {
          _sources.cancelPrefetch(
            winnerAtStart.episodeUrl,
            sourceId: winnerAtStart.sourceId,
          );
        }
        return const [];
      }
      return streams;
    }
    final t = await _titleLookup(p.show);
    // persistGuess: false — a speculative warm must never write a
    // MatchStore guess: it would persist a viewing trace, and a
    // match deleted (or a cancel landing) mid-warm would be undone
    // by the late save. abandoned stops the search itself once the
    // guess is cancelled underneath it.
    final (match, ep) = await _hasEpisode(
      p,
      warm.sourceId,
      t,
      category: category,
      abandoned: () =>
          (warm.cancelled && !warm.promoted) ||
          !_warmGenerationCurrent(warm),
      persistGuess: false,
    );
    // Matched source has no such episode: stop. No sweep, ever, on a
    // speculative warm.
    if (match == null || ep == null) return const [];
    warm.episodeUrl = EpisodeUrl(ep.url);
    if ((warm.cancelled && !warm.promoted) ||
        !_warmGenerationCurrent(warm)) {
      return const [];
    }
    if (_winners[key] != null) {
      // An explicit sweep, a hand pick, or another warm landed a
      // winner for this category while
      // this guess was matching: the warm is redundant now, and
      // warming on would only risk overwriting that winner.
      return const [];
    }
    final streams = await _sources.sourcesSpeculative(
      EpisodeUrl(ep.url),
      sourceId: match.sourceId,
    );
    if (streams.isEmpty) return const [];
    if ((warm.cancelled && !warm.promoted) ||
        !_warmGenerationCurrent(warm)) {
      // Same ownership rule as the winner-at-start path: a stale
      // warm replaced by a fresh one must not cancel the shared
      // repository resolve out from under the fresh guess.
      if (identical(_speculativeWarms[key], warm)) {
        _sources.cancelPrefetch(EpisodeUrl(ep.url), sourceId: match.sourceId);
      }
      return const [];
    }
    if (_winners[key] != null) {
      // A winner appeared while the streams resolved. Never
      // overwrite it and never re-mark it speculative: provenance
      // stays with whoever wrote it, so cancelling this guess
      // cannot drop an explicit Play winner (or another warm's).
      return streams;
    }
    _writeWinner(
      key,
      (
        episodeUrl: EpisodeUrl(ep.url),
        sourceId: match.sourceId,
        match: match,
      ),
      speculative: !warm.promoted,
    );
    warm.wroteWinner = true;
    return streams;
  }

  /// Drop what a [prefetchMatched] guess created for [zmEpisodeUrl]:
  /// its speculative winner and the resolved streams cached under the
  /// source's own episode URL. A warm still in flight is tombstoned,
  /// so its late result writes neither. An explicit winner — or a
  /// guess Play already promoted — survives untouched.
  void cancelPrefetchedMatched(
    EpisodeUrl zmEpisodeUrl, {
    String category = 'sub',
    SourceId? sourceId,
  }) {
    final key = _winKey(zmEpisodeUrl, category);
    final warm = _speculativeWarms[key];
    final winner = _winners[key];
    if (sourceId != null &&
        warm != null &&
        warm.sourceId != sourceId &&
        winner?.sourceId != sourceId) {
      // A newer plan for a different source owns this episode now;
      // the old plan's cancel must not drop it.
      return;
    }
    if (warm != null &&
        (sourceId == null || warm.sourceId == sourceId)) {
      _cancelWarm(key, warm);
    } else if (winner != null && _speculativeWinners.contains(key)) {
      // Old plan's guessed winner, newer warm already running: drop
      // the winner without tombstoning the newer guess.
      _dropWinner(key);
      _sources.cancelPrefetch(winner.episodeUrl, sourceId: winner.sourceId);
    }
    if (warm != null &&
        warm.future == null &&
        (sourceId == null || warm.sourceId == sourceId)) {
      _speculativeWarms.remove(key);
    }
  }

  void _cancelWarm(String key, _SpeculativeWarm warm) {
    if (warm.promoted) return;
    warm.cancelled = true;
    final winner = _winners[key];
    if (warm.wroteWinner &&
        winner != null &&
        winner.sourceId == warm.sourceId &&
        winner.episodeUrl == warm.episodeUrl &&
        _speculativeWinners.contains(key)) {
      // Only a winner this very warm wrote (and nobody promoted
      // since) is dropped. An explicit sweep winner that landed
      // during the warm — or another warm's guess — survives.
      _dropWinner(key);
      _sources.cancelPrefetch(winner.episodeUrl, sourceId: winner.sourceId);
    } else if (warm.wroteWinner &&
        winner != null &&
        winner.sourceId == warm.sourceId &&
        winner.episodeUrl == warm.episodeUrl &&
        !_speculativeWinners.contains(key)) {
      // This warm's own guess, already promoted by a Play
      // consumption still in flight (provenance removed
      // synchronously, streams not yet landed): the winner AND its
      // resolved entry are the viewer's now. Dropping the entry
      // here would pull the streams from under that Play.
    } else if (warm.episodeUrl != null) {
      // Explicit winner (kept) or no winner yet: drop only the
      // speculative stream entry / tombstone the in-flight resolve.
      _sources.cancelPrefetch(warm.episodeUrl!, sourceId: warm.sourceId);
    }
  }

  /// Streams for [zmEpisodeUrl] from EXACTLY [sourceId] — no sweep, no
  /// remembered winner.
  ///
  /// For callers that already know which source they mean. Downloading is the
  /// one that matters: the record stores the source the user was looking at,
  /// asked for it by name, and got whichever source last PLAYED the episode
  /// instead, because the name was dropped on the way through. Returns an
  /// empty list when that source doesn't have it, rather than quietly
  /// substituting another — a download from a source you didn't choose is the
  /// bug, not the fallback.
  Future<List<VideoSource>> sourcesFrom(
    EpisodeUrl zmEpisodeUrl,
    SourceId sourceId, {
    bool fast = false,
    String category = 'sub',
  }) async {
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p == null) return const [];
    final t = await _titleLookup(p.show);
    final (match, ep) = await _hasEpisode(p, sourceId, t, category: category);
    if (match == null || ep == null) {
      ErrorReporting.debug('sourcesFrom · $sourceId has no ep ${p.episode}', context: 'playback');
      return const [];
    }
    return _sources.sources(EpisodeUrl(ep.url), sourceId: match.sourceId, fast: fast);
  }

  /// Warms Continue Watching from the source already remembered for this
  /// title, without starting an Auto Resolve sweep.
  ///
  /// A background prewarm is speculative work: if the remembered source no
  /// longer has the episode, leave playback to handle that after a real tap.
  /// Contacting fallback sources here makes merely opening Home run provider
  /// searches the viewer never requested.
  Future<List<VideoSource>> prewarmRememberedSource(
    EpisodeUrl zmEpisodeUrl, {
    String category = 'sub',
  }) async {
    final parsed = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (parsed == null) return const [];
    final remembered = _store.bestFor(parsed.show);
    if (remembered == null) return const [];
    final title = await _titleLookup(parsed.show);
    await _hasEpisode(parsed, remembered.sourceId, title, category: category);
    return const [];
  }

  /// [body] with the blocking Cloudflare solver disabled, when the JS provider
  /// manager is available to disable it. A no-op otherwise (tests, TV boot)
  /// rather than a hard dependency — suppression is an optimisation, never a
  /// correctness gate.
  Future<T> _passively<T>(Future<T> Function() body) =>
      sl.isRegistered<ProviderManager>()
      ? sl<ProviderManager>().asPassiveSweep(body)
      : body();

  /// Does [sourceId] LIST this episode? Deliberately stops there.
  ///
  /// The expensive half of resolving a source is the streams: server
  /// enumeration, the extractor round-trips, the host that answers in its own
  /// time. Measured on device, that turned a single probe into three to
  /// thirteen seconds — for a list whose only question is "who has it".
  ///
  /// So this asks the title and the episode list and stops. The answer is
  /// slightly optimistic — a source can list an episode and still have no
  /// working server — but that is the failure the player already handles with
  /// failover and an honest message, and it is worth trading for a list that
  /// answers in well under a second per source.
  Future<(SourceMatch?, Episode?)> _hasEpisode(
    ({ZCanonical show, int episode}) p,
    SourceId sourceId,
    ({String title, String? alt, MalId? malId}) t, {
    String category = 'sub',
    bool Function()? abandoned,
    bool persistGuess = true,
  }) async {
    final match = await _matcher.matchOn(
      p.show,
      sourceId,
      title: t.title,
      altTitle: t.alt,
      malId: t.malId,
      abandoned: abandoned,
      persistGuess: persistGuess,
    );
    if (match == null) return (null, null);
    final eps = await _sources.episodes(
      WebUrl(match.showUrl),
      sourceId: match.sourceId,
      category: category,
    );
    return (match, _episodeAtIndex(eps, p.episode));
  }

  /// Make [sourceId]'s already-probed result the one playback uses, so opening
  /// the player after a pick doesn't re-resolve anything.
  /// The winner cache holds only (episode url, source id), so a probe that
  /// stopped short of the streams is enough — the player resolves them for the
  /// one source that was picked, which is the work that had to happen anyway.
  Future<void> useProbed(EpisodeUrl zmEpisodeUrl, SourceProbe probe) async {
    // Everything up to the rememberLastPlayed await below is
    // synchronous, so the generation captured there is the one this
    // pick started on.
    final url = probe.episodeUrl;
    final m = probe.match;
    if (url == null || m == null) return;
    // The pick owns the winner key of the category that was
    // probed (the sheet probes sub by default) — the same
    // `url|category` key sources/resolveProgressive/
    // resolvedSourceId read. Writing the bare url instead left
    // the pick invisible to playback, so an explicit winner for
    // another source in this category kept playing over the
    // viewer's hand pick. Replacing that winner here drops the
    // other source for THIS category only: the other cut's
    // winner (dub when the pick is sub, and vice versa) is a
    // different episode list and survives untouched.
    final key = _winKey(zmEpisodeUrl, probe.category);
    _noSource.remove(key);
    final previous = _winners[key];
    _writeWinner(
      key,
      (episodeUrl: url, sourceId: m.sourceId, match: m),
      speculative: false,
    );
    if (previous != null && previous.sourceId != m.sourceId) {
      // A landed guess for another source is obsolete the moment
      // the viewer picks: drop its speculative stream entry with
      // the winner it wrote. An explicit winner's entry is not
      // speculative, so the cancel leaves it cached — only the
      // winner slot changed hands. A same-source guess needs no
      // marking either: the write above replaced its write
      // identity, so a slower empty consumption of the guessed
      // write can no longer hand provenance back over the pick.
      _sources.cancelPrefetch(
        previous.episodeUrl,
        sourceId: previous.sourceId,
      );
    }
    // Only a warm for the PICKED source in the PICKED category,
    // still on the current generation, is promoted. Promoting
    // another source's guess made it explicit and cancel-proof,
    // so it landed over the pick; promoting a stale warm
    // resurrects the source an invalidation just dropped; and a
    // warm in the other category is that cut's own guess, not
    // this pick's to promote or drop. The other guess in this
    // category stays speculative and cancellable, and its
    // landing writes no winner over the pick (see
    // _prefetchMatched).
    final warm = _speculativeWarms[key];
    if (warm != null &&
        warm.sourceId == m.sourceId &&
        _warmGenerationCurrent(warm)) {
      warm.promoted = true;
      warm.cancelled = false;
      if (warm.episodeUrl != null) {
        _sources.promotePrefetch(
          warm.episodeUrl!,
          sourceId: warm.sourceId,
        );
      }
    }
    final p = ZmodeIds.parseEpisode(WebUrl(zmEpisodeUrl));
    if (p != null && !m.pinned) {
      // Captured before the await: an invalidation landing while
      // last-played is remembered must not let this pick credit
      // — or re-remember — the source it just forgot.
      final generation = _captureGeneration(p.show, zmEpisodeUrl);
      if (await _rememberLastPlayedIfCurrent(
        p.show,
        zmEpisodeUrl,
        generation,
        m.sourceId,
      )) {
        await _scores?.bump(EntityId(m.sourceId));
      }
    }
  }

  /// One candidate's whole attempt — title match, episode list, streams — as a
  /// single future, so [perSourceBudget] can cap all three together. Null when
  /// this source simply doesn't have the title or the episode; it throws only
  /// when the source itself failed.
  Future<_Attempt?> _tryCandidate(
    ({ZCanonical show, int episode}) p,
    SourceId sourceId,
    ({String title, String? alt, MalId? malId}) t, {
    required bool fast,
    required void Function() onTitleMatch,
    required void Function(SweepReason) onMiss,
    String category = 'sub',
  }) async {
    final match = await _matcher.matchOn(
      p.show,
      sourceId,
      title: t.title,
      altTitle: t.alt,
      malId: t.malId,
    );
    if (match == null) {
      ErrorReporting.debug('_resolve · $sourceId → no title match', context: 'playback');
      onMiss(SweepReason.noTitleMatch);
      return null;
    }
    onTitleMatch();

    final srcEp = _episodeAtIndex(
      await _sources.episodes(
        WebUrl(match.showUrl),
        sourceId: match.sourceId,
        category: category,
      ),
      p.episode,
    );
    if (srcEp == null) {
      ErrorReporting.debug(
        '_resolve · $sourceId → episode ${p.episode} not found', context: 'playback',
      );
      onMiss(SweepReason.episodeMissing);
      return null;
    }

    final streams = await _sources.sources(
      EpisodeUrl(srcEp.url),
      sourceId: match.sourceId,
      fast: fast,
    );
    if (streams.isEmpty) {
      ErrorReporting.debug(
        '_resolve · $sourceId → 0 streams for ep ${p.episode}', context: 'playback',
      );
      onMiss(SweepReason.noStreams);
      return null;
    }
    return _Attempt(match: match, episodeUrl: EpisodeUrl(srcEp.url), streams: streams);
  }

  String? _rememberedPlaybackSource(ZCanonical c, List<String> ordered) {
    if (ordered.isEmpty ||
        (c.kind == ZKind.manga || c.kind == ZKind.novel) ||
        _matcher.sourceForTitle(c) != null) {
      return null;
    }
    final last = _store.lastPlayed(c);
    if (last == null || ordered.first != last) return null;
    final match = _store.get(c, SourceId(last));
    return match != null && match.showUrl.isNotEmpty ? last : null;
  }

  /// Try the remembered source without starting unrelated provider requests.
  Iterable<List<String>> _candidateWaves(
    List<String> ordered, {
    bool firstAlone = false,
  }) sync* {
    var start = 0;
    if (firstAlone && ordered.isNotEmpty) {
      yield [ordered.first];
      start = 1;
    }
    for (; start < ordered.length; start += sweepWaveSize) {
      yield ordered.skip(start).take(sweepWaveSize).toList();
    }
  }

  List<String> _orderedCandidates(ZCanonical c) {
    final all = _candidates(c.kind);
    if (all.isEmpty) return const [];

    final ids = all.map((s) => s.id).toList();
    final pinned = _matcher.pinnedSource(c);
    final last = _store.lastPlayed(c);
    final preferred = _prefs.get(c.kind);

    int rank(EntityId id) {
      if (id == pinned) return 0;
      if (id == last) return 1;
      if (id == preferred) return 2;
      return 3 + _healthRank(id);
    }

    // Position in the incoming list IS the user's Source Priority order (see
    // `orderedCandidates` in zmode_module). Dart's List.sort is only stable
    // below 32 elements — past that it switches to quicksort — and a real
    // library has more candidates than that, so ranking without an explicit
    // positional tiebreak silently scrambled the priority the user set.
    final position = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    final sorted = ids.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : position[a]!.compareTo(position[b]!);
      });
    // Bounded by the SAME number the Source Priority screen shows. It used to
    // cap only the title-match sweep, so "Try the top 3 sources" still asked
    // all 32 here — the setting meant one thing on that screen and another in
    // the player, which makes it not a setting.
    //
    // A pinned source and the last one that played rank 0 and 1 above, so the
    // sources most likely to work are inside any cap, however small.
    //
    // The cost, deliberately taken: set it low and if those few serve dead
    // links the episode does not play, even though a source further down
    // would have. The failure sheet says only the top sources were checked,
    // and the slider is the fix. A hidden floor here would put the lie back.
    return sorted.take(_sweepCap(c.kind)).toList();
  }

  /// How many sources a sweep may walk, from the user's Source Priority
  /// setting. Falls back to the whole list where that store is not registered
  /// — several tests build this resolver without DI, and bounding them to a
  /// number they never set would change what they are testing.
  int _sweepCap(ZKind kind) => sl.isRegistered<SourceOrderPrefs>()
      ? sl<SourceOrderPrefs>().cap(kind)
      : 1 << 30;

  int _healthRank(EntityId id) => switch (_health.statusOf(id)) {
    SourceHealth.ok => 0,
    SourceHealth.slow => 1,
    SourceHealth.dead => 2,
  };
}

/// One candidate's successful attempt, before it is promoted to the sweep's
/// answer. Separate from [ResolvedPlayback] because it carries only what the
/// candidate itself produced — the show/episode are the sweep's to add.
class _Attempt {
  const _Attempt({
    required this.match,
    required this.episodeUrl,
    required this.streams,
  });
  final SourceMatch match;
  final EpisodeUrl episodeUrl;
  final List<VideoSource> streams;
}

/// One source's answer while [PlaybackResolver.probeEach] walks the list.
class SourceProbe {
  const SourceProbe({
    required this.sourceId,
    required this.name,
    this.pending = false,
    this.checking = false,
    this.skipped = false,
    this.episodeUrl,
    this.match,
    this.rateLimited = false,
    this.retryAfter,
    this.category = 'sub',
  });

  final SourceId sourceId;
  final String name;

  /// Queued but not reached yet. Never emitted by [PlaybackResolver.probeEach]
  /// — the sheet seeds its list with these from [candidatesForEpisode] so the
  /// whole queue is visible from the first frame.
  final bool pending;

  /// Emitted before the work starts, so the row can show what's happening.
  final bool checking;

  /// Never asked: Cloudflare-blocked, marked unhealthy, or over budget too
  /// recently. Reported rather than hidden — "not asked" is not "hasn't got it".
  final bool skipped;

  final EpisodeUrl? episodeUrl;
  final SourceMatch? match;

  /// The probe was rate-limited (429); [retryAfter] is the
  /// server's ask when it sent one. Callers cooling sources
  /// down (the transparency gate) record it from here.
  final bool rateLimited;
  final Duration? retryAfter;
  /// The cut this probe asked about (`sub` unless the caller
  /// probed another). [PlaybackResolver.useProbed] writes the
  /// pick's winner under this category's key, so the probed
  /// episode url is never handed to the other cut's playback.
  final String category;

  /// This source lists the episode. Not a promise that it will play — see
  /// [PlaybackResolver._hasEpisode] for why the check stops there.
  bool get hasEpisode => episodeUrl != null;
}


/// Explicit consumptions of one winner write (see
/// [PlaybackResolver._beginWinnerConsumption]): how many are
/// still in flight, whether the write began as a guess, and
/// whether any consumption of it ever landed usable streams.
class _WinnerConsumption {
  _WinnerConsumption(this.writeId, {required this.wasSpeculative});

  /// Identity of the winner write these consumptions belong to.
  final Object writeId;
  final bool wasSpeculative;
  int inFlight = 0;
  bool consumed = false;
}

/// The write generation a sweep / warm captured at start: the
/// show token (bumped by invalidateShow) and the episode token
/// (bumped by invalidateWinner). Landing writes and join/promotion
/// revivals are allowed only while both are still current.
typedef _WriteGeneration = ({int show, int episode});

/// One speculative matched-source warm: which source it guessed, the
/// source episode URL once known, and whether a cancel tombstoned it
/// or an explicit Play join promoted it meanwhile.
class _SpeculativeWarm {
  _SpeculativeWarm(
    this.sourceId, {
    required this.zmEpisodeUrl,
    required this.showPrefix,
    required this.showGeneration,
    required this.episodeGeneration,
  });

  final SourceId sourceId;

  /// The metadata episode this guess is for, and the show/episode
  /// generation it captured when it started. [showPrefix] is null
  /// only for a non-metadata url, which no invalidateShow can name;
  /// the episode token still guards it.
  final EpisodeUrl zmEpisodeUrl;
  final String? showPrefix;
  final int showGeneration;
  final int episodeGeneration;
  EpisodeUrl? episodeUrl;
  Future<List<VideoSource>>? future;
  bool cancelled = false;
  bool promoted = false;

  /// Whether the winner currently cached for this episode is this
  /// warm's own guess (written by it, or adopted from an earlier
  /// warm of the same source). Only then may its cancel drop the
  /// winner; an explicit sweep winner is never this warm's to drop.
  bool wroteWinner = false;
}
