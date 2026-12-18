import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/watch_history.dart';
import 'next_up_helpers.dart';
import 'player_engine_fallback.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_args.dart';
import 'phone_native_play.dart';
export 'phone_playback_args.dart' show phoneNativeStarted, phoneNativeInFront, phoneControlLayoutForSave, phoneWatchPageData, phoneWatchActionIndex, phoneMimeFor, phoneSubtitleMime, phoneMirrorLabel, autoDownloadedPhoneSubtitle, nextEpisodePrecacheRequest, phoneSourceMap, phonePlayerArgs, phoneScrobbleOnLaunch, phoneShouldScrobbleOnProgress, PhoneSourcesPoll, PhonePlaybackFailure, launchPhonePlayback;

/// Drives [PhonePlayerActivity] over `zangetsu/phone_player`.
///
/// Resolution and persistence stay in Dart; the Activity is only a player.
/// Only one player is on screen at a time, so plain statics hold the session.
/// API publik tetap; implementasi di library terpisah (god-file ronde 4).
class PhoneNativePlayer {
  static Future<void> closeDockedPlayback() => phoneNativeCloseDockedPlayback();
  /// Returns false when the Activity cannot be started; stream errors are
  /// shown inside the native player so the user can retry or leave.
  static Future<bool> play({
    required SourceId sourceId,
    required List<Episode> episodes,
    required int startIndex,
    required ResumeStore resume,
    required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
    resolveSources,
    Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
    resolveDownloadedSources,
    PhoneSourcesPoll? pollSources,
    int resumePosition = 0,
    bool peek = false,
    ShowUrl? showUrl,
    ShowId? downloadShowId,
    bool allowDownloads = true,
    String? showTitle,
    List<String> showGenres = const [],
    bool showIsAdult = false,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    ImageUrl? loadingArtwork,
    ImageUrl? loadingLogo,
    String category = 'sub',
    List<String> availableCategories = const [],
    String? showDescription,
    WatchHistory? history,
    VideoSource? initialSource,
    MalId? malId,
    String? scrobbleTitle,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    bool isMovie = false,
    PlayerEngineFallback? engineFallback,
    void Function(PhonePlaybackFailure)? onEngineFallback,
    bool forceInitialResume = false,
    ({Widget content, VoidCallback restore})? Function()? onDocked,
    void Function(bool reveal)? onMinimizing,
    NextUpThemePalette? nextUpPalette,
    Map<String, String>? nextUpStrings,
  }) => phoneNativePlay(sourceId: sourceId, episodes: episodes, startIndex: startIndex, resume: resume, resolveSources: resolveSources, resolveDownloadedSources: resolveDownloadedSources, pollSources: pollSources, resumePosition: resumePosition, peek: peek, showUrl: showUrl, downloadShowId: downloadShowId, allowDownloads: allowDownloads, showTitle: showTitle, showGenres: showGenres, showIsAdult: showIsAdult, cover: cover, coverHeaders: coverHeaders, loadingArtwork: loadingArtwork, loadingLogo: loadingLogo, category: category, availableCategories: availableCategories, showDescription: showDescription, history: history, initialSource: initialSource, malId: malId, scrobbleTitle: scrobbleTitle, tmdbId: tmdbId, tmdbIsTv: tmdbIsTv, imdbId: imdbId, isMovie: isMovie, engineFallback: engineFallback, onEngineFallback: onEngineFallback, forceInitialResume: forceInitialResume, onDocked: onDocked, onMinimizing: onMinimizing, nextUpPalette: nextUpPalette, nextUpStrings: nextUpStrings);
}
