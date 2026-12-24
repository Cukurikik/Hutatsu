import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../anilist/anilist_service.dart';
import '../mode/content_mode.dart';
import '../models/watch_status.dart';
import '../prefs/auto_track_prefs.dart';
import '../privacy/incognito_mode.dart';
import 'mangabaka_service.dart';
import 'tracker.dart';
import 'tracker_retry_store.dart';
import 'simkl_service.dart';
import 'simkl_playback_session.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

export 'tracker_retry_store.dart';

/// What actually happened to one tracker's write (audit R11). Before this,
/// `_fan` swallowed every error and Apply always looked successful.
enum TrackerWriteOutcome {
  /// The tracker accepted the write.
  succeeded,

  /// The write failed and will not be retried automatically (permanent
  /// rejection, or the retry budget ran out).
  failed,

  /// The write failed transiently (offline/timeout/429/5xx) and is in the
  /// persistent retry queue; it replays when connectivity returns.
  queued,

  /// This tracker cannot take this kind of write at all (e.g. Simkl has no
  /// manga library) — not a failure, and never queued.
  skipped,
}

/// Per-tracker result of a fanned write.
class TrackerWriteResult {
  const TrackerWriteResult(this.trackerName, this.outcome, {this.error});

  final String trackerName;
  final TrackerWriteOutcome outcome;
  final Object? error;

  bool get ok => outcome == TrackerWriteOutcome.succeeded;
  bool get queued => outcome == TrackerWriteOutcome.queued;
  bool get failed => outcome == TrackerWriteOutcome.failed;

  @override
  String toString() => 'TrackerWriteResult($trackerName, $outcome)';
}

/// Fans every list/progress write out to all connected trackers at once
/// (AniList + MyAnimeList + Simkl). Each tracker self-gates (skips when
/// disconnected / auto-sync off / type not applicable), and a failure in one
/// never blocks the others — but failures are no longer swallowed: every
/// write returns a [TrackerWriteResult] per tracker, and transient failures
/// land in a persistent retry queue ([flushRetryQueue] replays them).
class TrackerHub {
  TrackerHub(
    this.trackers, {
    TrackerRetryQueue? retryQueue,
    DateTime Function()? now,
  })  : _retryQueue =
            retryQueue ?? TrackerRetryQueue(HiveTrackerRetryStore()),
        _now = now ?? DateTime.now;

  /// Hub backed by the persistent Hive retry queue, replaying whatever
  /// was queued before the app last closed (audit R11).
  static Future<TrackerHub> withPersistentQueue(
    List<Tracker> trackers,
  ) async {
    await HiveTrackerRetryStore.init();
    final hub = TrackerHub(
      trackers,
      retryQueue: TrackerRetryQueue(HiveTrackerRetryStore()),
    );
    unawaited(hub.flushRetryQueue());
    return hub;
  }

  final List<Tracker> trackers;
  final TrackerRetryQueue _retryQueue;
  final DateTime Function() _now;
  bool _flushing = false;

  TrackerRetryQueue get retryQueue => _retryQueue;

  /// Writes still waiting for a successful replay.
  Future<int> get pendingRetryCount async {
    await _retryQueue.load();
    return _retryQueue.length;
  }

  Iterable<Tracker> get connected => trackers.where((t) => t.isConnected);
  bool get anyConnected => connected.isNotEmpty;

  /// Trackers that can actually sync in [mode]. A reading mode drops
  /// video-only trackers (Simkl), and a watching mode drops reading-only ones
  /// — either way the point is not to offer an account that can never sync a
  /// single title there.
  ///
  /// Display/selection only — the write paths already self-gate per
  /// [MediaKind] (see `MangaBakaService._canWrite`), so this never changes
  /// what gets synced.
  Iterable<Tracker> forMode(ContentMode mode) => mode.isReading
      ? trackers.where((t) => t.supportsReading)
      : trackers.where(trackerSupportsVideo);

  /// [forMode], narrowed to the ones the user has actually connected.
  Iterable<Tracker> connectedForMode(ContentMode mode) =>
      forMode(mode).where((t) => t.isConnected);

  /// Whether the "as you watch" writes are allowed through. Reads the
  /// leaf [AutoTrackPrefs] defensively so a context without the prefs
  /// box open (tests, early startup) behaves as it always did rather
  /// than silently going quiet.
  static bool get _autoTrackOn => AutoTrackPrefs.enabled;

  SimklPlaybackSession? simklPlayback({
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    int? episode,
    int? season,
    int? seasonEpisode,
  }) {
    for (final tracker in trackers.whereType<SimklService>()) {
      return tracker.playbackSession(
        malId: malId,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        episode: episode,
        season: season,
        seasonEpisode: seasonEpisode,
        allowed: () => _autoTrackOn && !IncognitoMode.on,
      );
    }
    return null;
  }

  Future<List<TrackerWriteResult>> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
    bool simklLive = false,
  }) async {
    // Only ever called on playback start, so there's no manual path to spare.
    if (!_autoTrackOn) return const [];
    if (IncognitoMode.on) return const []; // incognito: pause auto-tracking
    return _fan(
      op: 'markWatching',
      auto: true,
      args: _args(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
      ),
      kind: kind,
      // [simklLive]: Simkl's own live session already marks it as watching once
      // playback really runs, so a list write at the first frame is skipped.
      skip: (t) => simklLive && t is SimklService,
      run: (t) => t.markWatching(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
      ),
    );
  }

  Future<List<TrackerWriteResult>> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
    bool auto = true,
    bool simklLive = false,
  }) async {
    // [auto] false = the user asked for this one by hand ("Mark as watched"),
    // so the auto-track preference doesn't apply. Incognito still does.
    if (auto && !_autoTrackOn) return const [];
    if (IncognitoMode.on) return const []; // incognito: pause auto-scrobble
    return _fan(
      op: 'scrobble',
      auto: auto,
      args: _args(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
        extra: {
          'episode': episode,
          'season': ?season,
          'seasonEpisode': ?seasonEpisode,
          if (novel) 'novel': true,
        },
      ),
      kind: kind,
      skip: (t) => auto && simklLive && t is SimklService,
      run: (t) => t.scrobble(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        episode: episode,
        season: season,
        seasonEpisode: seasonEpisode,
        kind: kind,
        novel: novel,
      ),
    );
  }

  Future<List<TrackerWriteResult>> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) =>
      _fan(
        op: 'setStatus',
        auto: false,
        args: _args(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          kind: kind,
          extra: {'status': status.name},
        ),
        kind: kind,
        run: (t) => t.setStatus(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          status: status,
          kind: kind,
        ),
      );

  Future<List<TrackerWriteResult>> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) =>
      _fan(
        op: 'removeFromList',
        auto: false,
        args: _args(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          kind: kind,
        ),
        kind: kind,
        run: (t) => t.removeFromList(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          kind: kind,
        ),
      );

  /// Read the user's entry for one title. Queries every connected tracker in
  /// parallel and returns the FIRST that has the title on the user's list —
  /// that becomes the sheet's editable state. Falls back
  /// to the first that returned any data (so total-episodes / next-airing still
  /// show even when the title isn't on a list yet). Null when nothing matched.
  /// [pinnedIds] maps a tracker's [Tracker.displayName] to a chosen native id.
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    Map<String, EntityId>? pinnedIds,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    final results = await fetchEntries(
      malId: malId,
      title: title,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
      pinnedIds: pinnedIds,
      kind: kind,
      novel: novel,
    );
    for (final r in results) {
      if (r.onList) return r;
    }
    return results.isEmpty ? null : results.first;
  }

  /// Every connected tracker's entry for one title, in connection order, with
  /// the ones that answered nothing dropped.
  ///
  /// [fetchEntry] collapses this to a single entry — the combined sheet needs
  /// them all so it can say when two trackers disagree instead of silently
  /// overwriting one with the other.
  Future<List<TrackerEntry>> fetchEntries({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    Map<String, EntityId>? pinnedIds,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    final results = await Future.wait(
      connected.map((t) async {
        try {
          return await t.fetchEntry(
            malId: malId,
            title: title,
            tmdbId: tmdbId,
            tmdbIsTv: tmdbIsTv,
            imdbId: imdbId,
            // S101 jarum101: pinnedId spasi tidak sampai tracker.
            pinnedId: trackerPinnedIdText(pinnedIds?[t.displayName]),
            kind: kind,
            novel: novel,
          );
        } catch (_) {
          return null;
        }
      }),
    );
    return [
      for (final r in results)
        ?r,
    ];
  }

  /// Write status/score/progress for one title to EVERY connected tracker at
  /// once (the sheet's Apply). Not gated by incognito — this is an explicit,
  /// deliberate edit, not passive auto-tracking.
  ///
  /// Returns one result per tracker so the sheet can say exactly which
  /// tracker rejected the write (and whether it was queued for retry)
  /// instead of always claiming "Synced".
  Future<List<TrackerWriteResult>> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    Map<String, EntityId>? pinnedIds,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) {
    // A privacy-only edit is AniList-only; fanning an all-null write to the
    // other trackers would report them "succeeded" for doing nothing.
    final privacyOnly =
        isPrivate != null && status == null && score == null && progress == null;
    return _fan(
      op: 'updateEntry',
      auto: false,
      targets: privacyOnly
          ? connected.whereType<AniListService>()
          : connected,
      argsFor: (t) => _args(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
        extra: {
          if (trackerPinnedIdText(pinnedIds?[t.displayName]) != null)
            'pinnedId': trackerPinnedIdText(pinnedIds?[t.displayName]),
          'status': ?status?.name,
          'score': ?score,
          'progress': ?progress,
          if (isPrivate != null && t is AniListService)
            'isPrivate': isPrivate,
        },
      ),
      kind: kind,
      run: (t) => t.updateEntry(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        pinnedId: trackerPinnedIdText(pinnedIds?[t.displayName]),
        status: status,
        score: score,
        progress: progress,
        isPrivate: t is AniListService ? isPrivate : null,
        kind: kind,
      ),
    );
  }

  /// [updateEntry] against ONE tracker (the per-tracker editor), with the
  /// same honest result + retry queueing as the fanned write.
  Future<TrackerWriteResult> updateEntryOn(
    Tracker tracker, {
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {
    final results = await _fan(
      op: 'updateEntry',
      auto: false,
      targets: [tracker],
      args: _args(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
        extra: {
          'pinnedId': ?trackerPinnedIdText(pinnedId),
          'status': ?status?.name,
          'score': ?score,
          'progress': ?progress,
          'isPrivate': ?isPrivate,
        },
      ),
      kind: kind,
      run: (t) => t.updateEntry(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        pinnedId: trackerPinnedIdText(pinnedId),
        status: status,
        score: score,
        progress: progress,
        isPrivate: isPrivate,
        kind: kind,
      ),
    );
    return results.first;
  }

  /// [removeFromList] against ONE tracker, with the same honest result +
  /// retry queueing as the fanned write.
  Future<TrackerWriteResult> removeFromListOn(
    Tracker tracker, {
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {
    final results = await _fan(
      op: 'removeFromList',
      auto: false,
      targets: [tracker],
      args: _args(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        kind: kind,
        extra: {'pinnedId': ?trackerPinnedIdText(pinnedId)},
      ),
      kind: kind,
      run: (t) => t.removeFromList(
        malId: malId,
        title: title,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        pinnedId: trackerPinnedIdText(pinnedId),
        kind: kind,
      ),
    );
    return results.first;
  }

  /// Candidate matches from every connected tracker (the match-fixer), in
  /// connection order.
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async {
    final lists = await Future.wait(
      connected.map((t) async {
        try {
          return await t.searchEntries(query, kind: kind);
        } catch (_) {
          return const <TrackerSearchResult>[];
        }
      }),
    );
    return [for (final l in lists) ...l];
  }

  /// Replay queued transient failures whose backoff has elapsed (or all of
  /// them with [force], e.g. connectivity just returned). Entries for a
  /// tracker that is currently disconnected, and auto entries while
  /// incognito is on, stay queued. An entry that keeps failing backs off
  /// exponentially and is dropped after [TrackerRetryQueue.maxAttempts].
  Future<List<TrackerWriteResult>> flushRetryQueue({bool force = false}) async {
    if (_flushing) return const [];
    _flushing = true;
    try {
      await _retryQueue.load();
      final nowMs = _now().millisecondsSinceEpoch;
      final results = <TrackerWriteResult>[];
      for (final entry in _retryQueue.entries) {
        if (!force && entry.nextAttemptAtMs > nowMs) continue;
        if (entry.auto && IncognitoMode.on) continue;
        Tracker? tracker;
        for (final t in trackers) {
          if (t.displayName == entry.trackerName) tracker = t;
        }
        if (tracker == null || !tracker.isConnected) continue;
        try {
          await _replay(tracker, entry);
          await _retryQueue.remove(entry);
          results.add(
            TrackerWriteResult(entry.trackerName, TrackerWriteOutcome.succeeded),
          );
        } catch (e) {
          final attempts = entry.attempts + 1;
          if (!_isTransient(e) || attempts >= TrackerRetryQueue.maxAttempts) {
            await _retryQueue.remove(entry);
            results.add(TrackerWriteResult(
              entry.trackerName,
              TrackerWriteOutcome.failed,
              error: e,
            ));
          } else {
            await _retryQueue.replace(entry.copyWith(
              attempts: attempts,
              nextAttemptAtMs: nowMs +
                  TrackerRetryQueue.backoffFor(attempts).inMilliseconds,
              lastError: '$e',
            ));
            results.add(TrackerWriteResult(
              entry.trackerName,
              TrackerWriteOutcome.queued,
              error: e,
            ));
          }
        }
      }
      return results;
    } catch (_) {
      // Storage unavailable: entries stay wherever they were persisted;
      // the next flush (boot / next successful write) tries again.
      return const [];
    } finally {
      _flushing = false;
    }
  }

  Future<void> _replay(Tracker t, TrackerQueuedWrite entry) {
    final a = entry.args;
    // S94 jarum94: args antrean rusak (cast String,
    // malId/episode negatif, score NaN, progress
    // pecahan) membunuh replay valid / menulis nilai
    // karangan — satu definisi kanonik + guard tipe.
    final malId = MalId.fromNullable(trackerPositiveIdText(a['malId']));
    final tmdbId = TmdbId.fromNullable(trackerPositiveIdText(a['tmdbId']));
    // S101 jarum101: replay varian sah (bool 1/'true',
    // enum spasi-case, title/imdb spasi) hilang senyap
    // di ==true/cast mentah — definisi kanonik S99/S100.
    final imdbId = ImdbId.fromNullable(trackerEntryTitleText(a['imdbId']));
    final title = trackerEntryTitleText(a['title']);
    final tmdbIsTv = trackerBoolText(a['tmdbIsTv']) == true;
    final kind = mediaKindFromName(trackerEnumText(a['kind']));
    return switch (entry.op) {
      'markWatching' => t.markWatching(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          kind: kind,
        ),
      'scrobble' => t.scrobble(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          episode: trackerCountText(a['episode']) ?? 0,
          season: trackerCountText(a['season']),
          seasonEpisode: trackerCountText(a['seasonEpisode']),
          kind: kind,
          novel: trackerBoolText(a['novel']) == true,
        ),
      'setStatus' => t.setStatus(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          status: watchStatusFromName(trackerEnumText(a['status'])) ??
              WatchStatus.watching,
          kind: kind,
        ),
      'removeFromList' => t.removeFromList(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          // S96 jarum96: pinnedId kosong jadi null.
          pinnedId: trackerPinnedIdText(a['pinnedId']),
          kind: kind,
        ),
      'updateEntry' => t.updateEntry(
          malId: malId,
          title: title,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
          // S96 jarum96: pinnedId kosong jadi null.
          pinnedId: trackerPinnedIdText(a['pinnedId']),
          status: watchStatusFromName(trackerEnumText(a['status'])),
          // S106 jarum106: score string desimal polos sah
          // (args varian string S101) tidak hilang senyap —
          // trackerFiniteDoubleText S100 dulu, batas 0-10
          // trackerScore10 tetap; NaN/8e0/+8/11 null.
          score: trackerScore10(trackerFiniteDoubleText(a['score'])),
          progress: trackerCountText(a['progress']),
          isPrivate: trackerBoolText(a['isPrivate']),
          kind: kind,
        ),
      _ => Future<void>.value(),
    };
  }

  Map<String, Object?> _args({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required MediaKind kind,
    Map<String, Object?> extra = const {},
  }) =>
      {
        'malId': ?malId,
        'title': ?title,
        'tmdbId': ?tmdbId,
        if (tmdbIsTv) 'tmdbIsTv': true,
        'imdbId': ?imdbId,
        'kind': kind.name,
        ...extra,
      };

  /// Whether [t] has no library for [kind] at all, so the write is a
  /// self-gated no-op rather than a success or a failure.
  bool _notApplicable(Tracker t, MediaKind kind) {
    if (kind == MediaKind.manga) return !t.supportsReading;
    return !trackerSupportsVideo(t);
  }

  /// Run [run] against every target in parallel. One tracker failing never
  /// blocks the rest, but the failure is reported in the result and, when
  /// transient, queued for replay — never swallowed.
  Future<List<TrackerWriteResult>> _fan({
    required String op,
    required bool auto,
    required MediaKind kind,
    required Future<void> Function(Tracker) run,
    Iterable<Tracker>? targets,
    Map<String, Object?>? args,
    Map<String, Object?> Function(Tracker)? argsFor,
    bool Function(Tracker)? skip,
  }) async {
    final list = (targets ?? connected).toList();
    final results = await Future.wait(
      list.map((t) async {
        if ((skip?.call(t) ?? false) || _notApplicable(t, kind)) {
          return TrackerWriteResult(
            t.displayName,
            TrackerWriteOutcome.skipped,
          );
        }
        try {
          await run(t);
          return TrackerWriteResult(
            t.displayName,
            TrackerWriteOutcome.succeeded,
          );
        } catch (e) {
          if (!_isTransient(e)) {
            return TrackerWriteResult(
              t.displayName,
              TrackerWriteOutcome.failed,
              error: e,
            );
          }
          final nowMs = _now().millisecondsSinceEpoch;
          try {
            await _retryQueue.enqueue(TrackerQueuedWrite(
            trackerName: t.displayName,
            op: op,
            args: argsFor?.call(t) ?? args ?? const {},
            auto: auto,
            attempts: 0,
            enqueuedAtMs: nowMs,
            nextAttemptAtMs:
                nowMs + TrackerRetryQueue.backoffFor(0).inMilliseconds,
              lastError: '$e',
            ));
          } catch (_) {
            // The queue itself could not persist (storage unavailable):
            // report a plain failure instead of claiming a retry is coming.
            return TrackerWriteResult(
              t.displayName,
              TrackerWriteOutcome.failed,
              error: e,
            );
          }
          return TrackerWriteResult(
            t.displayName,
            TrackerWriteOutcome.queued,
            error: e,
          );
        }
      }),
    );
    // A success proves connectivity is back: replay older queued writes
    // whose backoff has elapsed. Fire-and-forget so Apply never waits on
    // the backlog; the just-queued entries are not due yet.
    if (results.any((r) => r.ok)) {
      unawaited(flushRetryQueue());
    }
    return results;
  }

  /// Transient = worth replaying later: offline, timeout, rate limit, or a
  /// server-side failure. Everything else (auth rejection, unknown title,
  /// validation) would fail identically on replay.
  static bool _isTransient(Object e) {
    if (e is TrackerWriteException) return e.transient;
    if (e is SocketException || e is TimeoutException || e is HttpException) {
      return true;
    }
    if (e is DioException) {
      final status = e.response?.statusCode;
      if (status != null) return status == 429 || status >= 500;
      return switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionError =>
          true,
        _ => false,
      };
    }
    final message = '$e'.toLowerCase();
    return message.contains('failed host lookup') ||
        message.contains('connection') ||
        message.contains('timed out') ||
        message.contains('timeout') ||
        message.contains('429') ||
        message.contains('502') ||
        message.contains('503') ||
        message.contains('504');
  }
}

/// Whether this tracker has an anime/film library at all. The mirror of
/// [Tracker.supportsReading]: false for MangaBaka, which is reading-only.
///
/// A function rather than another getter on [Tracker] on purpose — the
/// interface is `implements`-only, so a new member would force every other
/// tracker and every test fake to declare it, for one exception. If a second
/// reading-only tracker ever lands, add it here.
bool trackerSupportsVideo(Tracker t) => t is! MangaBakaService;
