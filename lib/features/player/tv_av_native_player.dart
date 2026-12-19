import 'dart:async';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/tv/tv_playback_failure.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_av_native_state.dart';
import 'tv_av_native_play.dart';
export 'tv_av_native_play.dart' show appleTvDanmakuPayload;


/// Launches the Apple TV native player over `zangetsu/tv_player`.
///
/// Uses AVKit [TvSystemPlayerViewController] (`playerMode: system`) with
/// transport menus, Episodes tab, and Up Next.
///
/// Channel contract mirrors Android [TvNativePlayer] on `zangetsu/tv_player`:
///  - Dart → native `launch` / `setFillerInfo`
///  - native → Dart `resolveEpisode` / `saveProgress` / prefs / skips / subs
///
/// Resolution and persistence stay in Dart. No torrent / DRM / volume boost
/// on Apple TV.
/// API publik tetap; implementasi di library terpisah (god-file ronde 4).
class TvAvNativePlayer {
  static TvPlaybackLoadFailure? get lastFailure => lastFailureState;
  static Future<Map<String, bool>> handleDanmakuToggle() =>
      tvAvNativeHandleDanmakuToggle();
  static set lastFailure(TvPlaybackLoadFailure? v) => lastFailureState = v;
  static Future<bool> play({
    required SourceId sourceId,
    required List<Episode> episodes,
    required int startIndex,
    required ResumeStore resume,
    required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
    resolveSources,
    ShowUrl? showUrl,
    String? showTitle,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    ImageUrl? loadingArtwork,
    ImageUrl? loadingLogo,
    void Function()? onOpeningPlayer,
    void Function()? onLaunched,
    String category = 'sub',
    List<String> availableCategories = const [],
    MalId? malId,
    String? scrobbleTitle,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    List<String> showGenres = const [],
    bool showIsAdult = false,
  }) => tvAvNativePlay(sourceId: sourceId, episodes: episodes, startIndex: startIndex, resume: resume, resolveSources: resolveSources, showUrl: showUrl, showTitle: showTitle, cover: cover, coverHeaders: coverHeaders, loadingArtwork: loadingArtwork, loadingLogo: loadingLogo, onOpeningPlayer: onOpeningPlayer, onLaunched: onLaunched, category: category, availableCategories: availableCategories, malId: malId, scrobbleTitle: scrobbleTitle, tmdbId: tmdbId, tmdbIsTv: tmdbIsTv, imdbId: imdbId, showGenres: showGenres, showIsAdult: showIsAdult);
}
