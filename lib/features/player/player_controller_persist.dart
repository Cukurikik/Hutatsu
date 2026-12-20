// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import '../../core/di/injector.dart';
import '../../core/discord/discord_presence.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/share/share_link.dart';
import '../../core/metadata/episode_metadata_service.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/models/episode.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/watch_history.dart';
import '../../core/state/session_snapshot.dart';
import '../watch_together/model/room_state.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';

extension PlayerCubitPersist on PlayerCubit {
  Future<void> persist({bool flush = false}) async {
    if (peek) return; // just looking — leave saved progress alone
    // Nothing watched yet — don't overwrite a real mark with position 0.
    if (lastPos <= Duration.zero) return;
    // Ignore a clearly bogus position (mpv occasionally emits a spurious huge
    // value mid-seek) — saving it corrupts the resume mark and can make a title
    // un-resumable (it then tries to seek past the end forever).
    if (lastDur > Duration.zero &&
        lastPos > lastDur + const Duration(seconds: 5)) {
      return;
    }
    // While we're still trying to seek back to a resume point, don't let the low
    // positions we play through in the meantime clobber the saved mark.
    if (pendingResume > Duration.zero &&
        lastPos + const Duration(seconds: 3) < pendingResume) {
      return;
    }
    // Glitch guard: during playback the position can't legitimately advance much
    // faster than wall-clock. A big forward jump that ISN'T a user seek is a
    // garbage value (broken-metadata remote MP4s emit these) — saving it would
    // corrupt the mark and stall every future resume. Reject it.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (goodPosMs > 0 && nowMs - userSeekMs > 3000) {
      final elapsed = Duration(milliseconds: nowMs - goodPosMs);
      final jump = lastPos - goodPos;
      if (jump > elapsed * 4 + const Duration(seconds: 10)) {
        return; // implausible
      }
    }
    goodPos = lastPos;
    goodPosMs = nowMs;
    // Save resume even when the duration is unknown (downloaded HLS files):
    // ResumeMark.finished is false at duration 0, so resume still seeks back.
    await resume.save(
      sourceId,
      ShowId(showKey),
      EpisodeId(currentEpisode.id),
      lastPos,
      lastDur,
    );
    // P4: snapshot the exact session (queue + index + position) so a
    // process death mid-episode can reopen it as-is. Watch-party
    // sessions are not solo-restorable; peek already returned above;
    // incognito is refused inside the store.
    if (roomRole == RoomRole.none &&
        sl.isRegistered<SessionSnapshotStore>()) {
      unawaited(
        sl<SessionSnapshotStore>()
            .save(
              SessionSnapshot(
                kind: SessionKind.player,
                sourceId: sourceId,
                showId: showKey,
                showTitle: showTitle ?? currentEpisode.title,
                showUrl: showUrl,
                cover: cover,
                category: pcActiveCategory,
                malId: malId,
                queue: episodes,
                index: state.currentIndex,
                positionMs: lastPos.inMilliseconds,
                durationMs: lastDur.inMilliseconds,
                updatedMs: DateTime.now().millisecondsSinceEpoch,
              ),
            )
            .catchError((_) {}),
      );
    }
    final h = history;
    final title = showTitle;
    if (h != null && title != null) {
      await h.save(
        HistoryEntry(
          sourceId: sourceId,
          showId: ShowId(showUrl ?? sourceId),
          showTitle: title,
          cover: cover,
          coverHeaders: coverHeaders,
          thumbnail: currentEpisode.thumbnail,
          showUrl: ShowUrl(showUrl ?? ''),
          category: pcActiveCategory,
          episodeId: EpisodeId(currentEpisode.id),
          episodeNumber: currentEpisode.number,
          episodeUrl: EpisodeUrl(currentEpisode.url),
          position: lastPos,
          duration: lastDur,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
          malId: malId,
        ),
        flush: flush,
      );
    }
    maybeScrobble();
  }
  void syncSimkl({bool? buffering, bool completed = false}) {
    if (peek ||
        isClosed ||
        simklOpening ||
        state.loadingSources ||
        state.active == null ||
        !startedThisSource ||
        !sl.isRegistered<TrackerHub>()) {
      return;
    }
    final ep = currentEpisode;
    final n = ep.number;
    simklPlayback ??= sl<TrackerHub>().simklPlayback(
      malId: malId,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
      episode: n != null && n.isFinite && n > 0 && n == n.truncateToDouble()
          ? n.toInt()
          : null,
      season: ep.season,
      seasonEpisode: seasonEpisodeOf(episodes, ep),
    );
    simklPlayback?.update(
      positionMs: lastPos.inMilliseconds,
      durationMs: lastDur.inMilliseconds,
      playing: pcPlaying && !(buffering ?? player.state.buffering),
      completed: completed,
    );
  }
  /// Mark the anime CURRENT when playback starts.
  void markWatching() {
    if (peek) return;
    if (malId == null &&
        (scrobbleTitle == null || scrobbleTitle!.isEmpty) &&
        tmdbId == null &&
        (imdbId == null || imdbId!.isEmpty)) {
      return;
    }
    if (!sl.isRegistered<TrackerHub>()) return;
    sl<TrackerHub>().markWatching(
      malId: malId,
      title: scrobbleTitle,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
    );
  }
  void maybeScrobble({bool force = false}) {
    if (malId == null &&
        (scrobbleTitle == null || scrobbleTitle!.isEmpty) &&
        tmdbId == null &&
        (imdbId == null || imdbId!.isEmpty)) {
      return; // nothing to identify the title by
    }
    if (!force) {
      if (lastDur <= Duration.zero) return; // can't gauge % without duration
      if (lastPos.inMilliseconds < lastDur.inMilliseconds * 0.92) return;
    }
    final idx = state.currentIndex;
    if (scrobbled.contains(idx)) return;
    final ep = currentEpisode.number;
    if (ep == null || ep <= 0 || ep != ep.truncateToDouble()) return;
    if (!sl.isRegistered<TrackerHub>()) return;
    scrobbled.add(idx);
    sl<TrackerHub>().scrobble(
      malId: malId,
      title: scrobbleTitle,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
      episode: ep.toInt(),
      simklLive: simklPlayback != null && lastDur > Duration.zero,
      // Deliberately the raw field, not seasonOf(): that falls back to parsing
      // the episode title, and a guessed season written into someone's watch
      // history is worse than the flat numbering it would replace.
      season: currentEpisode.season,
      seasonEpisode: seasonEpisodeOf(episodes, currentEpisode),
    );
  }
  /// Push "Watching {title}" with timestamps Discord interpolates into a
  /// progress bar. Waits for a known duration so Discord doesn't keep a first
  /// payload with no end time (rate-limited).
  void pushDiscordWatching() {
    final discordTitle = showTitle ?? scrobbleTitle;
    if (discordTitle == null ||
        discordTitle.isEmpty ||
        lastDur <= Duration.zero ||
        !sl.isRegistered<DiscordRpc>()) {
      return;
    }
    unawaited(
      sl<DiscordRpc>().setWatching(
        title: discordTitle,
        episodeLabel: discordEpisodeLabel(
          currentEpisode,
          fallbackNumber: state.currentIndex + 1,
        ),
        posterUrl: cover,
        position: lastPos,
        duration: lastDur,
        playing: !discordPaused,
        // Friend tapping "Open in Hutatsu" lands on this exact title (or the
        // install page without the app). Same anime/movie call as episode
        // enrichment so the link's type hint matches.
        openUrl: WebUrl.fromNullable(ShareLink.watchUrl(
          sourceId: sourceId,
          url: WebUrl.fromNullable(showUrl),
          title: discordTitle,
          type: (scrobbleTitle != null || malId != null)
              ? ProviderType.anime
              : ProviderType.movie,
          cover: cover,
        )),
      ),
    );
  }
  Future<void> enrichEpisodeTitles() async {
    if (!sl.isRegistered<EpisodeMetadataService>()) return;
    try {
      final next = await sl<EpisodeMetadataService>().enrich(
        episodes: episodes,
        type: (scrobbleTitle != null || malId != null)
            ? ProviderType.anime
            : ProviderType.movie,
        malId: malId,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
      );
      if (isClosed || identical(next, episodes)) return;
      episodes = next;
    } catch (_) {
      /* keep source titles */
    }
  }
  /// Client-mode: apply the host's state without re-broadcasting. Seeks only on
  /// meaningful drift (the controller already gates with needsCorrection).
  Future<void> applyRemote({
    required bool playing,
    required Duration position,
    double? rate,
  }) async {
    if ((lastPos - position).abs() > const Duration(milliseconds: 2500)) {
      // Reuse the robust resume machinery so the seek lands on flaky hosts.
      pendingResume = position;
      await player.seek(position);
    }
    if (rate != null && rate > 0) player.setRate(rate);
    if (playing && !player.state.playing) player.play();
    if (!playing && player.state.playing) player.pause();
  }
  void closeBody() {
    simklPlayback?.stop();
    // Leaving supersedes anything still in flight. Every delayed continuation
    // in here bails when pcGen moves on, so bumping it once is what stops one
    // firing into a disposed player: the resume watchdog sleeps 15s, then 4s
    // more, then seeks — and a tester who left before that landed on
    // `Assertion failed: "[Player] has been disposed"`. Its only other guard
    // was "a newer open replaced me", which closing never was.
    //
    // Before persist, which doesn't consult pcGen — the resume mark is still
    // written on the way out.
    pcGen++;
    ErrorReporting.info(
      '[player-lifecycle] cubit close start gen=$pcGen '
      'active=${state.active?.label ?? state.active?.url ?? 'none'}',
    );
    // SILENCE FIRST, then detach the player. Exit must not wait for storage,
    // network, torrent cleanup, or a provider callback; those finish after the
    // route is gone. Native player teardown is coordinated separately below so
    // it cannot race an in-flight player.open().
    unawaited(player.pause().catchError((_) {}));
    unawaited(persist(flush: true).catchError((_) {}));
    // P4: explicit exit ends the restorable session. Process death
    // never reaches closeBody, which is exactly the case the snapshot
    // exists for. Ordered after persist so the clear wins the race.
    if (sl.isRegistered<SessionSnapshotStore>()) {
      unawaited(
        sl<SessionSnapshotStore>()
            .clearIfMatches(
              kind: SessionKind.player,
              sourceId: sourceId,
              showId: showKey,
            )
            .catchError((_) {}),
      );
    }
    // Leaving the player → drop Watching. Do not immediately restore a
    // "Playing" browse status; that is what kept the profile occupied after
    // the episode ended. Detail screens set browsing on their own init.
    if (sl.isRegistered<DiscordRpc>()) {
      sl<DiscordRpc>().clear(delay: DiscordRpc.playerExitClearDelay);
    }
    for (final s in pcSubs) {
      s.cancel();
    }
    // Leaving drops the progressive subscription with it: late sweep events
    // have no listener, so nothing merges into a closed player. (The sweep
    // itself still ends via abortSweeps from the player screen's dispose.)
    unawaited(cancelProgressive().catchError((_) {}));
    startTimer?.cancel();
    neverStartedTimer?.cancel();
    toastTimer?.cancel();
    discordPauseTimer?.cancel();
    // Stop any active torrent stream + delete its buffered pieces.
    unawaited(stopTorrent().catchError((_) {}));
    toast.dispose();
    subtitleStyleRev.dispose();
    fillerEpisodes.dispose();
    abRepeat.dispose();
    // Stop first, wait for any in-flight open to settle, then dispose. The
    // route has already gone; this runs independently without allowing a late
    // open callback to recreate the old native video surface.
    pcNativeTeardown ??= lifecycle
        .close(
          stop: () async {
            ErrorReporting.info('[player-lifecycle] native stop start');
            try {
              await player.stop();
              ErrorReporting.info('[player-lifecycle] native stop done');
            } catch (error) {
              ErrorReporting.info(
                '[player-lifecycle] native stop error $error',
              );
            }
          },
          dispose: () async {
            ErrorReporting.info('[player-lifecycle] native dispose start');
            try {
              await player.dispose();
              ErrorReporting.info('[player-lifecycle] native dispose done');
            } catch (error) {
              ErrorReporting.info(
                '[player-lifecycle] native dispose error $error',
              );
            }
          },
        )
        .catchError((_) {});
    unawaited(pcNativeTeardown!);
  }
}
