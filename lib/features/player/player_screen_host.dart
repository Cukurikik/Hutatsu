// God-file ronde 4: diekstrak jadi library terpisah, tanpa
// perubahan perilaku.
import 'package:flutter/material.dart';
import 'phone_playback_launch.dart';
import 'player_engine_fallback.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';

// Keep the route alive so returning to Detail still refreshes watched progress.
class PlayerEngineHostState extends State<PlayerScreen> {
  final psFallback = PlayerEngineFallback();
  PhonePlaybackFailure? psFailure;
  PlaybackEngine? psEngine;
  int generation = 0;
  bool changing = false;

  @override
  Widget build(BuildContext context) {
    // Opaque, not blank: the native Activity already finished by the time
    // this shows, so an empty widget lets Detail flash through underneath
    // for a frame. A full-bleed loader reads as "switching player", not
    // "closed".
    if (changing) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2.5,
            ),
          ),
        ),
      );
    }
    final failure = psFailure;
    return PlayerScreen(
      key: ValueKey(generation),
      sourceId: widget.sourceId,
      resume: widget.resume,
      resolveSources: widget.resolveSources,
      resolveDownloadedSources: widget.resolveDownloadedSources,
      localOnly: widget.localOnly,
      pollSources: widget.pollSources,
      episodes: failure?.episodes ?? widget.episodes,
      startIndex: failure?.index ?? widget.startIndex,
      episodesResolver: failure == null ? widget.episodesResolver : null,
      resumeEpisodeId: failure == null ? widget.resumeEpisodeId : null,
      resumeEpisodeNumber: failure == null ? widget.resumeEpisodeNumber : null,
      resumePosition: failure?.position ?? widget.resumePosition,
      history: widget.history,
      showTitle: widget.showTitle,
      showGenres: widget.showGenres,
      showIsAdult: widget.showIsAdult,
      showDescription: widget.showDescription,
      cover: widget.cover,
      coverHeaders: widget.coverHeaders,
      loadingLogo: widget.loadingLogo,
      loadingBackdrop: widget.loadingBackdrop,
      showUrl: widget.showUrl,
      downloadShowId: widget.downloadShowId,
      category: failure?.category ?? widget.category,
      malId: widget.malId,
      scrobbleTitle: widget.scrobbleTitle,
      tmdbId: widget.tmdbId,
      tmdbIsTv: widget.tmdbIsTv,
      imdbId: widget.imdbId,
      peek: widget.peek,
      availableCategories: widget.availableCategories,
      joinRoomCode: widget.joinRoomCode,
      playerOverride: psEngine == null
          ? widget.playerOverride
          : psEngine == PlaybackEngine.mpv
          ? ''
          : PlaybackPrefs.androidPlayerId,
      initialSource: failure == null
          ? widget.initialSource
          : psFallback
                .blockedUrls(
                  EpisodeUrl(failure.episodes[failure.index].url),
                  failure.category,
                )
                .contains(failure.source.url)
          ? null
          : failure.source,
      engineFallback: psFallback,
      engineRecovery: failure != null,
      onEngineChange: (engine, request, teardown) async {
        if (!mounted || changing) return;
        setState(() => changing = true);
        // Wait only for this session, not another paused player underneath it.
        await teardown;
        if (!mounted) return;
        setState(() {
          psEngine = engine;
          psFailure = request;
          generation++;
          changing = false;
        });
      },
      isMovie: widget.isMovie,
    );
  }
}
