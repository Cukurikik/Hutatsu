import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/tv/tv_playback_failure.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_native_danmaku.dart';
import 'tv_native_state.dart';

export 'tv_native_danmaku.dart' show nativeExoDanmakuPayload;
import 'tv_native_play.dart';
import 'tv_native_sources.dart';


/// Launches and services the fully-native TV player (TvPlayerActivity —
/// real-window ExoPlayer/SurfaceView) instead of the Flutter platform-view
/// player, for TVs that black-screen the embedded surface.
///
/// The channel is bidirectional on `hutatsu/tv_player`:
///  - Dart → native `launch`      : open the player with the first episode ready.
///  - native → Dart `resolveEpisode`: resolve a stream on demand (episode switch,
///                                     Next Episode) using the SAME resolver +
///                                     [pickDefault] the Flutter player uses.
///  - native → Dart `saveProgress` : persist resume + Continue Watching for an
///                                     episode (on switch and on exit).
///
/// Resolution and persistence stay entirely in Dart; nothing here touches the
/// phone (media_kit) player.
/// API publik tetap; implementasi di library terpisah (god-file ronde 4).
class TvNativePlayer {
  static TvPlaybackLoadFailure? get lastFailure => lastFailureState;
  static set lastFailure(TvPlaybackLoadFailure? v) => lastFailureState = v;
  static String? get lastPlaybackErrorCode => lastPlaybackErrorCodeState;
  static set lastPlaybackErrorCode(String? v) => lastPlaybackErrorCodeState = v;
  static int? get lastPlaybackErrorIndex => lastPlaybackErrorIndexState;
  static set lastPlaybackErrorIndex(int? v) => lastPlaybackErrorIndexState = v;
  @visibleForTesting
  static Duration get refreshTimeout => refreshTimeoutState;
  static set refreshTimeout(Duration v) => refreshTimeoutState = v;
  static const Duration pollSnapshotTimeout = Duration(seconds: 2);
  /// Returns `false` when the episode could not be resolved or started (no
  /// sources, torrent blocked, etc.). Callers should surface that to the user;
  /// this method itself has no UI.
  static Future<bool> play({
    required SourceId sourceId,
    required List<Episode> episodes,
    required int startIndex,
    required ResumeStore resume,
    required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
    resolveSources,
    Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? pollSources,
    ShowUrl? showUrl,
    String? showTitle,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    ImageUrl? loadingArtwork,
    ImageUrl? loadingLogo,
    String category = 'sub',
    List<String> availableCategories = const [],
    MalId? malId,
    String? scrobbleTitle,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    String? synopsis,
    String? year,
    List<String> cast = const [],
    List<String> showGenres = const [],
    bool showIsAdult = false,
    void Function()? onLaunched,
  }) => tvNativePlay(sourceId: sourceId, episodes: episodes, startIndex: startIndex, resume: resume, resolveSources: resolveSources, pollSources: pollSources, showUrl: showUrl, showTitle: showTitle, cover: cover, coverHeaders: coverHeaders, loadingArtwork: loadingArtwork, loadingLogo: loadingLogo, category: category, availableCategories: availableCategories, malId: malId, scrobbleTitle: scrobbleTitle, tmdbId: tmdbId, tmdbIsTv: tmdbIsTv, imdbId: imdbId, synopsis: synopsis, year: year, cast: cast, showGenres: showGenres, showIsAdult: showIsAdult, onLaunched: onLaunched);
  /// Test hook for native→Dart calls (the channel handler is private).
  @visibleForTesting
  static Future<dynamic> debugHandleNativeCall(MethodCall call) => tvNativeDebugHandleNativeCall(call);
  /// [existing] in order, each replaced by its [fresh] twin (newer headers,
  /// cookies and tokens), then the new [fresh] links. One entry per url.
  @visibleForTesting
  static List<VideoSource> mergeSourcesByUrl(
    List<VideoSource> existing,
    List<VideoSource> fresh,
  ) => tvNativeMergeSourcesByUrl(existing, fresh);
  /// Human label for a mirror in the Server picker, built like the phone and
  /// PC Sources sheet: the provider's own name (else "Server N"), then Sub /
  /// Dub / Raw with the audio language when known, then the resolution. Two
  /// servers with the same name ("Vidstream") then read "Vidstream · Sub" and
  /// "Vidstream · Dub". Parts the name already contains are not repeated.
  @visibleForTesting
  static String serverLabel(VideoSource src, int i) => tvNativeServerLabel(src, i);
  /// "Sub", "Dub" or "Raw" for [src], with its audio language in brackets
  /// when the provider gave one ("Dub (English)", "Dub (EN)"). Null when the
  /// source says nothing about its audio.
  @visibleForTesting
  static String? audioTag(VideoSource src) => tvNativeAudioTag(src);
  static Future<Map<String, bool>> handleDanmakuToggle() =>
      tvNativeHandleDanmakuToggle();
}
