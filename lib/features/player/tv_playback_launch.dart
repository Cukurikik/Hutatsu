import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/title_logo_service.dart';
import '../../l10n/l10n.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_item.dart';
import '../../core/models/video_source.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/playback/tv_playback_helpers.dart';
import '../../core/playback/playback_launch_outcome.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/repository/source_repository.dart';
import '../../core/tv/tv_load_error_dialog.dart';
import '../../core/tv/tv_playback_failure.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/zmode/zmode_ids.dart';
import '../shell/tv_source_picker.dart';
import 'playback_loading_title.dart';
import 'tv_av_native_player.dart';
import 'tv_native_player.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Which TV player backend to use.
enum TvPlayerKind {
  /// Stock AVPlayerViewController (Apple TV).
  avPlayerSystem,

  nativeExo,
  exoView,
}

/// How many dead sources to walk past on TV before giving up and asking. The
/// phone player uses the same ceiling (`_maxSourceHops`, player_controller).
const int kMaxTvSourceHops = 3;

/// Pure routing: Apple TV always uses system AVKit; Android TV keeps native
/// Exo vs platform-view.
TvPlayerKind tvPlayerKind({
  required bool appleTv,
  required bool nativeTvPlayer,
}) {
  if (appleTv) return TvPlayerKind.avPlayerSystem;
  if (nativeTvPlayer) return TvPlayerKind.nativeExo;
  return TvPlayerKind.exoView;
}

/// When no playback sources are installed for [showUrl]'s mode, shows the TV
/// install-sources dialog and returns false.
Future<bool> ensureTvPlaybackSourcesOrPrompt(
  BuildContext context, {
  ShowUrl? showUrl,
}) async {
  ErrorReporting.debug(
    '[tv-playback] ensureTvPlaybackSourcesOrPrompt · showUrl=$showUrl',
  );
  final failure = noSourcesFailureForPlay(showUrl: showUrl);
  if (failure == null) {
    ErrorReporting.debug('[tv-playback] ensureTvPlaybackSourcesOrPrompt → sources OK');
    return true;
  }
  ErrorReporting.debug(
    '[tv-playback] ensureTvPlaybackSourcesOrPrompt → BLOCKED · $failure',
  );
  if (!context.mounted) return false;
  await showTvPlaybackLoadError(context, failure: failure);
  return false;
}

/// Routes a TV play request to the platform player.
///
/// When [skipOverlay] is true the blocking "Finding …" overlay is suppressed
/// — the caller is already confident the source works (e.g. Continue Watching
/// resume) so there's no need to cover the screen while sources resolve.
///
/// Returns how the launch ended (see [PlaybackLaunchOutcome]); the
/// future still completes only when the player session closes, as
/// existing callers expect. [onLaunched] fires once at the actual
/// handoff — native player opening on a resolved source, or the
/// platform-view player route pushed — so a measuring caller can
/// settle success then instead of after the session. A launch that
/// never starts (no sources prompt dismissed, source lookup failed,
/// episode unavailable, context unmounted) never fires it and
/// returns `cancelled`/`failed` instead of swallowing the failure.
Future<PlaybackLaunchOutcome> launchTvPlayback({
  required BuildContext context,
  required SourceId sourceId,
  required List<Episode> episodes,
  required int startIndex,
  required ResumeStore resume,
  required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl) resolveSources,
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
  MediaItem? listItem,
  String? synopsis,
  String? year,
  List<String> cast = const [],
  bool skipOverlay = false,

  /// Where the watch history says the [startIndex] episode was left. It is
  /// written as this device's resume mark when there is none (another audio
  /// version or entry) or when it differs (the episode was played on another
  /// device since). A mark the viewer set to "watched" by hand is kept.
  Duration? startPosition,
  Duration? startDuration,

  /// How many dead sources this attempt has already walked past. 0 is a fresh
  /// play; anything higher is an automatic hop and must NOT reset what we
  /// just learned. See the invalidateWinner guard below.
  int sourceHop = 0,
  void Function()? onLaunched,
}) async {
  ErrorReporting.debug(
    '[tv-playback] launchTvPlayback · sourceId=$sourceId '
    'episodes=${episodes.length} startIdx=$startIndex '
    'showUrl=$showUrl showTitle=$showTitle category=$category',
  );
  // Episode tap / Retry — drop any remembered miss and over-budget cooldowns
  // so sources that timed out on the last attempt get another chance. Auto
  // next-episode and probes keep those cooldowns; this path is intentional.
  //
  // NOT on a source hop: invalidateWinner clears the unplayable set too, so
  // hopping through here would forget the dead source we just excluded and
  // the sweep would hand back the same one, forever.
  if (sourceHop == 0 &&
      showUrl != null &&
      ZmodeIds.isZ(WebUrl(showUrl)) &&
      startIndex >= 0 &&
      startIndex < episodes.length &&
      sl.isRegistered<PlaybackResolver>()) {
    sl<PlaybackResolver>().invalidateWinner(EpisodeUrl(episodes[startIndex].url));
  }
  final mode = playbackContentMode(showUrl: showUrl);
  var launched = false;
  void markLaunched() {
    if (launched) return;
    launched = true;
    onLaunched?.call();
  }

  /// Terminal outcome for a player session that reported [started]:
  /// a handoff that already fired stays `launched` even if the
  /// session later errored into the recovery dialog; a session
  /// that started without an early signal (short session, backend
  /// with no opening callback) fires [onLaunched] now, at the end.
  PlaybackLaunchOutcome outcomeFor(bool started) {
    if (started) markLaunched();
    return launched
        ? PlaybackLaunchOutcome.launched
        : PlaybackLaunchOutcome.failed;
  }

  if (!await ensureTvPlaybackSourcesOrPrompt(context, showUrl: showUrl)) {
    // The install-sources prompt was dismissed without playing;
    // an unmounted context never even showed it.
    return context.mounted
        ? PlaybackLaunchOutcome.cancelled
        : PlaybackLaunchOutcome.failed;
  }
  if (sourceHop == 0 &&
      startPosition != null &&
      startPosition > Duration.zero &&
      startIndex >= 0 &&
      startIndex < episodes.length) {
    await _seedResumeMark(
      resume,
      sourceId: sourceId,
      showId: ShowId(showUrl ?? sourceId),
      episodeId: EpisodeId(episodes[startIndex].id),
      position: startPosition,
      duration: startDuration ?? Duration.zero,
    );
    if (!context.mounted) return PlaybackLaunchOutcome.failed;
  }

  // First hop only — a source retry is the same play, not a new title.
  if (sourceHop == 0) {
    final item =
        listItem ??
        mediaItemForPlayback(
          sourceId: sourceId,
          showUrl: showUrl,
          showTitle: showTitle,
          cover: cover,
          coverHeaders: coverHeaders,
          malId: malId,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
          imdbId: imdbId,
        );
    if (item != null) maybeAutoAddToMyList(item);
  }

  final prefs = sl<PlaybackPrefs>();
  final kind = tvPlayerKind(
    appleTv: isAppleTv,
    nativeTvPlayer: prefs.nativeTvPlayer,
  );
  ErrorReporting.debug(
    '[tv-playback] launchTvPlayback · playerKind=$kind '
    'appleTv=$isAppleTv nativeTvPlayer=${prefs.nativeTvPlayer}',
  );

  TvPlaybackLoadFailure? resolveFailure;
  Future<List<VideoSource>> trackedResolve(WebUrl url) async {
    ErrorReporting.debug('[tv-playback] resolveSources · $url');
    try {
      final streams = await resolveSources(EpisodeUrl(url));
      ErrorReporting.debug(
        '[tv-playback] resolveSources → ${streams.length} streams '
        'for $url',
      );
      if (streams.isEmpty) {
        resolveFailure ??= const TvPlaybackLoadFailure(
          TvPlaybackLoadFailureKind.episodeNotAvailable,
        );
        ErrorReporting.debug('[tv-playback] resolveSources → EMPTY streams');
      }
      return streams;
    } catch (e) {
      resolveFailure ??= classifyPlaybackError(e, mode: mode);
      ErrorReporting.debug('[tv-playback] resolveSources → ERROR $e');
      rethrow;
    }
  }

  final startupLogo = ThemeController.titleLogo
      ? (loadingLogo ??
            listItem?.titleLogo ??
            (listItem != null && sl.isRegistered<TitleLogoService>()
                ? sl<TitleLogoService>().cachedLogoFor(listItem)
                : null))
      : null;
  VoidCallback? dismissLoading;
  if (!skipOverlay && kind == TvPlayerKind.avPlayerSystem && context.mounted) {
    dismissLoading = showTvPlaybackLoadingOverlay(
      context,
      child: PlaybackLoadingTitle(
        title: showTitle?.trim() ?? '',
        logo: ImageUrl.fromNullable(startupLogo),
        status: context.l10n.loading,
      ),
    );
  }

  try {
    if (kind == TvPlayerKind.avPlayerSystem) {
      TvAvNativePlayer.lastFailure = null;
      final started = await TvAvNativePlayer.play(
        sourceId: sourceId,
        episodes: episodes,
        startIndex: startIndex,
        resume: resume,
        resolveSources: ((EpisodeUrl v) => (trackedResolve)(WebUrl(v))),
        showUrl: showUrl,
        showTitle: showTitle,
        cover: cover,
        coverHeaders: coverHeaders,
        loadingArtwork: loadingArtwork ?? listItem?.banner,
        loadingLogo: ImageUrl.fromNullable(startupLogo),
        onOpeningPlayer: dismissLoading,
        onLaunched: markLaunched,
        category: category,
        availableCategories: availableCategories,
        malId: malId,
        scrobbleTitle: scrobbleTitle,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        showGenres: listItem?.genres ?? const [],
        showIsAdult: listItem?.isAdult ?? false,
      );
      if (!started && context.mounted) {
        // Dismiss the loading overlay BEFORE showing the error dialog so
        // the user doesn't see both the overlay and the dialog simultaneously.
        dismissLoading?.call();
        await showTvPlaybackLoadError(
          context,
          failure:
              TvAvNativePlayer.lastFailure ??
              resolveFailure ??
              TvPlaybackLoadFailure(
                TvPlaybackLoadFailureKind.generic,
                mode: mode,
              ),
        );
      }
      return outcomeFor(started);
    }

    if (kind == TvPlayerKind.nativeExo) {
      TvNativePlayer.lastFailure = null;
      TvNativePlayer.lastPlaybackErrorCode = null;
      final started = await TvNativePlayer.play(
        sourceId: sourceId,
        episodes: episodes,
        startIndex: startIndex,
        resume: resume,
        resolveSources: ((EpisodeUrl v) => (trackedResolve)(WebUrl(v))),
        pollSources: pollSources,
        showUrl: showUrl,
        showTitle: showTitle,
        cover: cover,
        coverHeaders: coverHeaders,
        loadingArtwork: loadingArtwork ?? listItem?.banner,
        loadingLogo: ImageUrl.fromNullable(startupLogo),
        category: category,
        availableCategories: availableCategories,
        malId: malId,
        scrobbleTitle: scrobbleTitle,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        imdbId: imdbId,
        synopsis: synopsis,
        year: year,
        cast: cast,
        showGenres: listItem?.genres ?? const [],
        showIsAdult: listItem?.isAdult ?? false,
        onLaunched: markLaunched,
      );
      if (!started && context.mounted) {
        dismissLoading?.call();
        await showTvPlaybackLoadError(
          context,
          failure:
              TvNativePlayer.lastFailure ??
              resolveFailure ??
              TvPlaybackLoadFailure(
                TvPlaybackLoadFailureKind.generic,
                mode: mode,
              ),
        );
        return outcomeFor(false);
      }
      // A fatal ExoPlayer error (stream resolved, but the player couldn't
      // decode/play it) — offer Try Next Source / Select Source / Close.
      // Only meaningful when the catalogue can sweep other sources (zm
      // metadata); for a direct source there's nothing else to try, so just
      // surface the generic error dialog.
      final errorCode = TvNativePlayer.lastPlaybackErrorCode;
      if (errorCode != null) {
        dismissLoading?.call();
        final isZm = (showUrl != null && ZmodeIds.isZ(WebUrl(showUrl)));
        // Replay the episode that failed — the viewer may have moved on from
        // the one this session opened on.
        final reported = TvNativePlayer.lastPlaybackErrorIndex;
        final failedIndex =
            reported != null && reported >= 0 && reported < episodes.length
            ? reported
            : startIndex;
        // The dead source has just been excluded for this episode by
        // TvNativePlayer._handlePlaybackError, so a re-resolve lands on a
        // different one. Walk on silently, the way the phone player does,
        // instead of making the viewer read a dialog and pick "Try Next
        // Source" for something the app can work out on its own. The dialog
        // is still there once the hops run out.
        if (isZm && sourceHop < kMaxTvSourceHops && context.mounted) {
          ErrorReporting.debug(
            '[tv-playback] playbackError · auto-hop '
            '${sourceHop + 1}/$kMaxTvSourceHops (code=$errorCode)',
          );
          final hopOutcome = await launchTvPlayback(
            context: context,
            sourceId: sourceId,
            episodes: episodes,
            startIndex: failedIndex,
            resume: resume,
            resolveSources: resolveSources,
            pollSources: pollSources,
            showUrl: showUrl,
            showTitle: showTitle,
            cover: cover,
            coverHeaders: coverHeaders,
            loadingArtwork: loadingArtwork,
            loadingLogo: loadingLogo,
            synopsis: synopsis,
            year: year,
            cast: cast,
            category: category,
            availableCategories: availableCategories,
            malId: malId,
            scrobbleTitle: scrobbleTitle,
            tmdbId: tmdbId,
            tmdbIsTv: tmdbIsTv,
            imdbId: imdbId,
            listItem: listItem,
            sourceHop: sourceHop + 1,
            onLaunched: markLaunched,
          );
          return launched ? PlaybackLaunchOutcome.launched : hopOutcome;
        }
        if (!isZm && context.mounted) {
          await showTvPlaybackLoadError(
            context,
            failure: TvPlaybackLoadFailure(
              TvPlaybackLoadFailureKind.generic,
              mode: mode,
            ),
          );
          return launched
              ? PlaybackLaunchOutcome.launched
              : PlaybackLaunchOutcome.failed;
        } else if (context.mounted) {
          final handled = await _handleTvPlaybackFailure(
            context,
            errorCode: errorCode,
            showTitle: showTitle ?? showUrl ?? sourceId,
            showUrl: showUrl,
            launchAgain: () => launchTvPlayback(
              context: context,
              sourceId: sourceId,
              episodes: episodes,
              startIndex: failedIndex,
              resume: resume,
              resolveSources: resolveSources,
              pollSources: pollSources,
              showUrl: showUrl,
              showTitle: showTitle,
              cover: cover,
              coverHeaders: coverHeaders,
              loadingArtwork: loadingArtwork,
              loadingLogo: loadingLogo,
              synopsis: synopsis,
              year: year,
              cast: cast,
              category: category,
              availableCategories: availableCategories,
              malId: malId,
              scrobbleTitle: scrobbleTitle,
              tmdbId: tmdbId,
              tmdbIsTv: tmdbIsTv,
              imdbId: imdbId,
              listItem: listItem,
              skipOverlay: true,
              // Still the same play: a fresh hop count would run
              // invalidateWinner and forget the dead sources just excluded,
              // so Try Next Source / Select Source got the same one back.
              sourceHop: sourceHop + 1,
              onLaunched: markLaunched,
            ),
          );
          // A handoff that already fired stays launched even if the
          // recovery dialog was then dismissed.
          return launched ? PlaybackLaunchOutcome.launched : handled;
        }
        return launched
            ? PlaybackLaunchOutcome.launched
            : PlaybackLaunchOutcome.failed;
      }
      return outcomeFor(started);
    }

    if (!context.mounted) return PlaybackLaunchOutcome.failed;

    final pushed = Navigator.of(context).pushTvPlayer<void>(TvPlayerRouteArgs(sourceId: sourceId, episodes: episodes, startIndex: startIndex, resume: resume, resolveSources: ((String v) => (trackedResolve)(WebUrl(v))), pollSources: (pollSources == null ? null : ((String v) => (pollSources)(EpisodeUrl(v)))), showUrl: showUrl, showTitle: showTitle, cover: cover, coverHeaders: coverHeaders, category: category, availableCategories: availableCategories, malId: malId, scrobbleTitle: scrobbleTitle, tmdbId: tmdbId, tmdbIsTv: tmdbIsTv, imdbId: imdbId, showGenres: listItem?.genres ?? const [], showIsAdult: listItem?.isAdult ?? false));
    // The route accepted the handoff; settle launched now, not
    // when the player route pops at session end.
    markLaunched();
    await pushed;
    return PlaybackLaunchOutcome.launched;
  } on NoSourceMatch catch (e) {
    ErrorReporting.debug('[tv-playback] launchTvPlayback · NoSourceMatch caught · $e');
    if (context.mounted) {
      await showTvPlaybackLoadError(
        context,
        failure: classifyPlaybackError(e, mode: mode),
      );
    }
    return PlaybackLaunchOutcome.failed;
  } on EpisodeNotAvailable catch (e) {
    ErrorReporting.debug(
      '[tv-playback] launchTvPlayback · EpisodeNotAvailable caught · $e',
    );
    if (context.mounted) {
      await showTvPlaybackLoadError(
        context,
        failure: classifyPlaybackError(e, mode: mode),
      );
    }
    return PlaybackLaunchOutcome.failed;
  } finally {
    dismissLoading?.call();
  }
}

/// Writes a resume mark at [position] for [episodeId] unless one exists, so
/// every TV player opens the episode there. Players read only the resume
/// store, so this is how a position known from the watch history reaches them.
Future<void> _seedResumeMark(
  ResumeStore resume, {
  required SourceId sourceId,
  required ShowId showId,
  required EpisodeId episodeId,
  required Duration position,
  required Duration duration,
}) async {
  final mark = resume.get(sourceId, showId, episodeId);
  if (mark != null) {
    // A hand-set "watched" stays as the viewer left it.
    if (mark.markedWatched) return;
    // Resume marks live on this device only; the watch history syncs. The
    // TV players write both at the same moment, so the history is never
    // older than this mark: when they differ, the episode was played on
    // another device (the phone) since, and the history has the newer spot.
    if ((mark.position - position).abs() < const Duration(seconds: 5)) return;
  }
  ErrorReporting.debug(
    '[tv-playback] seeding resume mark · $episodeId @ ${position.inSeconds}s '
    '(was ${mark?.position.inSeconds}s)',
  );
  await resume.save(sourceId, showId, episodeId, position, duration);
}

/// Handles a fatal playback error from the native player (the stream resolved
/// but ExoPlayer couldn't play it). Asks the user what to do:
///
///  - **Try Next Source**: re-runs resolution. The failed source was already
///    marked unhealthy + its winner cache invalidated by [TvNativePlayer], so
///    the re-resolve sweeps to the next candidate automatically.
///  - **Select Source**: opens the TV source picker; the picked source is made
///    the preferred one (via SourceMatcher), then playback re-launches.
///  - **Close**: just dismisses.
Future<PlaybackLaunchOutcome> _handleTvPlaybackFailure(
  BuildContext context, {
  required String errorCode,
  required String showTitle,
  required ShowUrl? showUrl,
  required Future<PlaybackLaunchOutcome> Function() launchAgain,
}) async {
  final action = await showTvPlaybackErrorDialog(
    context,
    errorCode: errorCode,
    showTitle: showTitle,
  );
  ErrorReporting.debug('[tv-playback] _handleTvPlaybackFailure · action=$action');
  switch (action) {
    case TvPlaybackErrorAction.tryNext:
      ErrorReporting.debug(
        '[tv-playback] _handleTvPlaybackFailure → relaunch (next source)',
      );
      return launchAgain();
    case TvPlaybackErrorAction.selectSource:
      if (!context.mounted) return PlaybackLaunchOutcome.failed;
      return _pickSourceAndRelaunch(context, showUrl, launchAgain);
    case TvPlaybackErrorAction.close:
      // The stream never played and the viewer closed the error
      // dialog: a failed launch, not a dismissed prompt. (The
      // caller overrides this to `launched` when a handoff had
      // already fired before the fatal error.)
      return PlaybackLaunchOutcome.failed;
  }
}

/// Opens the TV source picker; the picked source becomes the preferred one for
/// this kind (SourceMatcher), then playback re-launches so the resolver routes
/// through the user's choice. Dismissing the picker without a pick is
/// `cancelled`; a pick returns the relaunch's own outcome. The dialog
/// pops before the relaunched session ends, so the outcome is carried
/// out through a completer instead of returning early.
Future<PlaybackLaunchOutcome> _pickSourceAndRelaunch(
  BuildContext context,
  ShowUrl? showUrl,
  Future<PlaybackLaunchOutcome> Function() launchAgain,
) async {
  if (!context.mounted) return PlaybackLaunchOutcome.failed;
  final currentId = sl.isRegistered<SourceRepository>()
      ? sl<SourceRepository>().sourceId
      : '';
  var picked = false;
  final relaunched = Completer<PlaybackLaunchOutcome>();
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => TvSourcePicker(
      currentId: EntityId(currentId),
      onPick: (id) async {
        picked = true;
        try {
          // Make the picked source preferred for this title's kind so the
          // resolver ranks it first (the failed one is already dead).
          final c = showUrl != null ? ZmodeIds.parseShow(WebUrl(showUrl)) : null;
          if (c != null && sl.isRegistered<SourceMatcher>()) {
            await sl<SourceMatcher>().selectSource(c.kind, SourceId(id));
          }
          if (ctx.mounted) Navigator.of(ctx).pop();
          relaunched.complete(await launchAgain());
        } catch (e, stack) {
          if (!relaunched.isCompleted) relaunched.completeError(e, stack);
        }
      },
    ),
  );
  if (!picked) return PlaybackLaunchOutcome.cancelled;
  return relaunched.future;
}
