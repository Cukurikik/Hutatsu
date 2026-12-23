// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/repository/catalogue_repository.dart';
import 'phone_playback_launch.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/download_record.dart';
import '../../core/download/episode_download_icon.dart';
import '../../core/download/episode_download_source_sheet.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/tv_track_helpers.dart' show tvEpisodeUrl;
import '../../core/ui/episode_player_sheet.dart' show showMirrorSheet;
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import 'stremio_episode_links_sheet.dart';
import '../../core/ui/app_toast.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/theme/app_colors.dart';
import '../../core/models/episode_season.dart' show seasonOf, seasonsOf;
import '../../core/app_mode.dart';
import 'player_controller.dart';
import 'player_v2_sheets.dart';
import 'player_watch_page.dart';
import 'watch_page_motion.dart';
import 'watch_page_info.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'player_sheets_audio.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'danmaku_import_picker.dart';
import 'episode_sources_loading_dialog.dart';
import 'danmaku_local_import.dart';
import 'player_sheets_color.dart';
import 'ass_live_apply.dart';
import 'player_sheets_delay.dart' show trackLabel, titlesSaySomething;
import 'tv_audio_track_menu.dart';

extension PlayerScreenStateSheets on PlayerScreenState {
  Future<void> setWatchEpisodeWatched(int index, bool watched) async {
    if (index < 0 || index >= psC.episodes.length) return;
    final ep = psC.episodes[index];
    try {
      await widget.resume.setWatched(
        widget.sourceId,
        ShowId(widget.showUrl ?? widget.sourceId),
        EpisodeId(ep.id),
        watched: watched,
      );
      if (!mounted) return;
      setState(() {});
      showAppToast(
        context,
        watched ? context.l10n.markedAsWatched : context.l10n.markedUnwatched,
      );
      if (watched) {
        unawaited(
          phoneScrobbleOnLaunch(
            episode: ep,
            episodes: psC.episodes,
            malId: widget.malId,
            scrobbleTitle: widget.scrobbleTitle ?? widget.showTitle,
            tmdbId: widget.tmdbId,
            tmdbIsTv: widget.tmdbIsTv,
            imdbId: widget.imdbId,
            auto: false,
          ),
        );
      }
    } catch (_) {
      if (mounted) showAppToast(context, 'Could not update watched status');
    }
  }
  Future<void> playWatchEpisodeMirror(int index) async {
    if (index < 0 || index >= psC.episodes.length || psC.isClosed) return;
    final ep = psC.episodes[index];
    final playingIndex = psC.state.currentIndex;
    // Stremio titles keep their own links sheet.
    if (widget.sourceId == stremioSourceId &&
        StremioRef.isRef(ep.url) &&
        sl.isRegistered<StremioManager>()) {
      final manager = sl<StremioManager>();
      final ref = StremioRef.parse(ep.url);
      if (!manager.canOpen(ref)) return;
      final stremioPick = await showStremioEpisodeLinksSheet(
        context,
        manager: manager,
        ref: ref,
        title: ep.title.isEmpty ? (widget.showTitle ?? '') : ep.title,
      );
      if (stremioPick == null ||
          !mounted ||
          psC.isClosed ||
          psC.state.currentIndex != playingIndex) {
        return;
      }
      await applyMirrorPick(index, ep, stremioPick);
      return;
    }
    final url = psC.categories.length > 1
        ? tvEpisodeUrl(ep.url, psC.activeCategory)
        : ep.url;
    final navigator = Navigator.of(context, rootNavigator: true);
    final loading = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => EpisodeSourcesLoadingDialog(
        onCancel: () => Navigator.of(dialogContext).maybePop(),
      ),
    );
    var done = false;
    var canceled = false;
    unawaited(
      navigator.push(loading).then((_) {
        if (!done) canceled = true;
      }),
    );
    List<VideoSource> sources;
    try {
      // Deadline: a hanging source must not trap the user on the
      // loading dialog forever (P0 RB4 isi ulang 6); timeout falls
      // into the same empty-sources toast as a failed resolve.
      sources = await (sl.isRegistered<CatalogueRepository>()
              ? sl<CatalogueRepository>().sources(
                  EpisodeUrl(url),
                  sourceId: widget.sourceId,
                  fast: false,
                )
              : widget.resolveSources(EpisodeUrl(url)))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      sources = const [];
    } finally {
      if (!loading.isActive) canceled = true;
      done = true;
      if (loading.isActive) navigator.removeRoute(loading);
    }
    if (!mounted ||
        canceled ||
        psC.isClosed ||
        psC.state.currentIndex != playingIndex) {
      return;
    }
    if (sources.isEmpty) {
      showAppToast(context, context.l10n.noSourcesFoundForThisEpisode);
      return;
    }
    final picked = await showMirrorSheet(
      context,
      episodeLabel: ep.title,
      sources: sources,
    );
    if (picked == null ||
        !mounted ||
        psC.isClosed ||
        psC.state.currentIndex != playingIndex) {
      return;
    }
    await applyMirrorPick(index, ep, picked);
  }
  Future<void> applyMirrorPick(
    int index,
    Episode ep,
    VideoSource picked,
  ) async {
    if (index == psC.state.currentIndex) {
      await psC.switchSource(picked);
    } else {
      setState(() => watchSeason = seasonOf(ep));
      await psC.openEpisode(index, sourceOverride: picked);
    }
  }
  Future<void> downloadWatchEpisode(int index) async {
    if (watchDownloadPending ||
        index < 0 ||
        index >= psC.episodes.length ||
        widget.localOnly ||
        (widget.showUrl?.isEmpty ?? true)) {
      return;
    }
    watchDownloadPending = true;
    try {
      final manager = sl<DownloadManager>();
      final episode = psC.episodes[index];
      final category = psC.activeCategory;
      final episodeId = episode.id;
      final downloadShowId = await resolveEpisodeDownloadShowId(
        sourceId: widget.sourceId,
        showUrl: widget.showUrl!,
        knownId: EntityId.fromNullable(widget.downloadShowId ?? resolvedWatchDownloadId),
        downloads: manager.all,
        loadShowId: () async => (await sl<CatalogueRepository>().detail(
          WebUrl(widget.showUrl!),
          sourceId: widget.sourceId,
        )).id,
      );
      if (!mounted) return;
      setState(() => resolvedWatchDownloadId = EntityId(downloadShowId));
      final record = manager.recordFor(
        widget.sourceId,
        ShowId(downloadShowId),
        EpisodeId(episodeId),
      );
      if (record != null &&
          {
            DownloadStatus.downloading,
            DownloadStatus.paused,
            DownloadStatus.queued,
            DownloadStatus.resolving,
          }.contains(record.status)) {
        EpisodeDownloadIcon.showDownloadMenu(context, manager, record);
        return;
      }
      final choice = await showModalBottomSheet<SingleEpisodeDownloadChoice>(
        context: context,
        backgroundColor: AppColors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => EpisodeDownloadSourceSheet(
          title: episode.title,
          episode: episode,
          category: category,
          availableCategories: psC.categories,
          resolveEpisodes: (cut) async {
            final episodes = await sl<CatalogueRepository>().episodes(
              WebUrl(widget.showUrl ?? widget.sourceId),
              sourceId: widget.sourceId,
              category: cut,
            );
            return {
              for (final season
                  in episodes.map((ep) => seasonOf(ep) ?? 1).toSet())
                season: episodes
                    .where((ep) => (seasonOf(ep) ?? 1) == season)
                    .toList(),
            };
          },
          resolve: (ep) => sl.isRegistered<CatalogueRepository>()
              ? sl<CatalogueRepository>().sources(
                  EpisodeUrl(ep.url),
                  sourceId: widget.sourceId,
                  fast: false,
                )
              : widget.resolveSources(EpisodeUrl(ep.url)),
        ),
      );
      if (choice == null || !mounted) return;
      await manager.enqueueSource(
        sourceId: widget.sourceId,
        showId: ShowId(downloadShowId),
        showTitle: widget.showTitle ?? '',
        cover: widget.cover,
        coverHeaders: widget.coverHeaders,
        showUrl: ShowUrl(widget.showUrl ?? widget.sourceId),
        category: choice.category,
        episode: choice.episode,
        source: choice.chosen,
        qualityLabel: choice.chosen.quality ?? 'auto',
        fallbacks: choice.all,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        malId: widget.malId,
      );
      if (mounted) showAppToast(context, context.l10n.addedToDownloads);
    } catch (_) {
      if (mounted) {
        showAppToast(context, context.l10n.couldntLoadDownloadOptions);
      }
    } finally {
      watchDownloadPending = false;
    }
  }
  Widget buildWatchPage(PlayerState state) {
    final prefs = sl<PlaybackPrefs>();
    maybeEnrichDescription();
    final header = resolveWatchPageHeader(
      episode: psC.currentEpisode,
      showTitle: widget.showTitle,
      showDescription: widget.showDescription ?? enrichedDescription,
      isMovie: widget.isMovie,
    );
    final seasonSet = seasonsOf(psC.episodes);
    final seasons = seasonSet.length > 1 ? (seasonSet.toList()..sort()) : null;
    final nextIdx = upNextIndex();
    Episode? next;
    if (nextIdx != null &&
        nextIdx >= 0 &&
        nextIdx < psC.episodes.length &&
        nextIdx != state.currentIndex) {
      next = psC.episodes[nextIdx];
    }
    final nextNum = next == null ? null : episodeNumberInt(next);
    return PlayerWatchPage(
      video: buildVideoSurface(),
      skipOverlay: state.loadingSources || state.torrentPhase != null
          ? null
          : (controlsVisible) => StreamBuilder<Duration>(
              stream: positionBySecond,
              initialData: psC.player.state.position,
              builder: (context, snap) =>
                  skipButtonFor(
                    snap.data ?? Duration.zero,
                    controlsVisible: controlsVisible,
                  ) ??
                  const SizedBox.shrink(),
            ),
      nextUpOverlay: (_) => pillShown && !upNext && !locked
          ? buildNextUpPill()
          : const SizedBox.shrink(),
      edgeToEdge: prefs.portraitVideoEdgeToEdge,
      header: header,
      isMovie: widget.isMovie,
      coverHeaders: widget.coverHeaders,
      coverUrl: ImageUrl.fromNullable((psC.currentEpisode.thumbnail?.trim().isNotEmpty ?? false)
          ? psC.currentEpisode.thumbnail!.trim()
          : widget.cover),
      loading: state.loadingSources || state.torrentPhase != null,
      loadingStatus: state.torrentPhase,
      bufferingStream: psC.player.stream.buffering,
      initialBuffering: psC.player.state.buffering,
      firstFrameStream: psC.player.stream.width,
      initialFirstFrame: psC.player.state.width ?? 0,
      ambientFrameStream: ambientFrames.stream,
      ambientEnabled: sl<PlaybackPrefs>().ambientPlayer,
      positionStream: psC.player.stream.position,
      loadingOverlay: loadingBackdropBody(
        state.torrentPhase ??
            (state.loadingSources ? 'Finding streams…' : 'Starting playback…'),
        thumb: psC.currentEpisode.thumbnail,
      ),
      previewSource: () {
        final uri = psC.previewUri;
        if (uri == null) return null;
        if (psC.isLocalMedia) {
          return (uri: uri, headers: psC.previewHeaders, local: true);
        }
        final online =
            Platform.isAndroid &&
            !sl<AppMode>().isTv &&
            (uri.startsWith('http'));
        return online
            ? (uri: uri, headers: psC.previewHeaders, local: false)
            : null;
      },
      durationStream: psC.player.stream.duration,
      playingStream: psC.player.stream.playing,
      initialPlaying: psC.player.state.playing,
      initialPosition: psC.player.state.position,
      initialDuration: psC.player.state.duration,
      hasPrevious: state.currentIndex > 0,
      nextThumb: ImageUrl.fromNullable((next?.thumbnail?.trim().isNotEmpty ?? false)
          ? next!.thumbnail!.trim()
          : null),
      nextLabel: next == null || nextNum == null
          ? null
          : (next.season != null ? 'S${next.season} E$nextNum' : 'E$nextNum'),
      nextTitle: next == null
          ? null
          : (episodeDisplayTitle(next, number: nextNum) ??
                (nextNum != null ? 'Episode $nextNum' : next.title)),
      autoplay: prefs.autoplayNext,
      episodes: watchPageEpisodes(
        episodes: psC.episodes,
        currentIndex: state.currentIndex,
        isMovie: widget.isMovie,
        showTitle: widget.showTitle,
        coverFallback: widget.cover,
        season: watchSeason ?? seasonOf(psC.currentEpisode),
        isWatched: (ep) =>
            widget.resume
                .get(widget.sourceId, ShowId(widget.showUrl ?? widget.sourceId), EpisodeId(ep.id))
                ?.finished ??
            false,
      ),
      seasons: seasons,
      selectedSeason:
          watchSeason ?? seasonOf(psC.currentEpisode) ?? seasons?.first,
      onSelectSeason: (s) => setState(() => watchSeason = s),
      serverName: psC.state.active?.label,
      onTogglePlay: psC.togglePlay,
      onSeek: (d) => psC.player.seek(d),
      onSeekBy: locked ? null : psC.seekBy,
      doubleTapSeconds: seekSeconds,
      onHoldSpeedChanged: !holdSpeedEnabled || locked
          ? null
          : (holding) {
              if (psC.isClosed) return;
              if (holding) {
                rateBeforeHold = rateToRestoreAfterHold(psC.player.state.rate);
                psC.setRate(2.0);
              } else {
                psC.setRate(rateBeforeHold);
              }
            },
      onPrevious: () => psC.playPrevious(),
      onNext: onNextTap,
      onFullscreen: psEnterFullscreen,
      onMinimize: minimizeAction == null
          ? null
          // With animations off nothing carried the card to the dock, so the
          // mini player keeps its first-frame wait.
          : () => psMinimize(morphed: !MediaQuery.disableAnimationsOf(context)),
      startMinimized: restoredFromDock,
      minimizeRequests: psMinimizeRequests,
      onBack: minimizeAction ?? handleCloseRequest,
      onServer: openSourceSheet,
      onAudio: () => openAudioSubsSheet(focus: AudioSubsFocus.audio),
      onSubtitles: () => openAudioSubsSheet(focus: AudioSubsFocus.subtitles),
      onMore: openWatchMorePanel,
      onSetWatched: setWatchEpisodeWatched,
      onPlayMirror: widget.localOnly ? null : playWatchEpisodeMirror,
      downloadButton:
          widget.localOnly ||
              (widget.showUrl?.isEmpty ?? true) ||
              !sl.isRegistered<DownloadManager>()
          ? null
          : (ep) => EpisodeDownloadIcon(
              sourceId: widget.sourceId,
              showId:
                  ShowId(widget.downloadShowId ??
                  resolvedWatchDownloadId ??
                  widget.showUrl ??
                  widget.sourceId),
              episodeId: EpisodeId(psC.episodes[ep.index].id),
              onTap: () => downloadWatchEpisode(ep.index),
            ),
      isEpisodeWatched: watchEpisodeWatched,
      onOpenEpisode: (i) {
        setState(() => watchSeason = seasonOf(psC.episodes[i]));
        psC.openEpisode(i);
      },
      onComments: openComingSoonSheet,
      onAutoplayChanged: setAutoplayNext,
    );
  }
  // ── Sheets ──────────────────────────────────────────────────────────────

  Future<T?> sheet<T>(Widget child) {
    final portraitMotion =
        psPresentation == PlayerPresentation.watchPage &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      sheetAnimationStyle:
          portraitMotion && MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) {
        final surface = SheetSurface(
          child: SafeArea(top: false, child: child),
        );
        return portraitMotion ? WatchPageMenuEntrance(child: surface) : surface;
      },
    );
  }
  void openSpeedSheet() {
    // Chips for the presets plus a fine slider (Player v2): chips keep the
    // one-tap path, the slider covers 0.25×–3× in 0.05× steps and applies
    // on release. The sheet stays open for the slider so the effect on the
    // picture is visible while choosing; a chip tap closes as before.
    sheet<void>(
      SpeedSheet(
        currentRate: psC.player.state.rate,
        onSelect: (rate) {
          Navigator.pop(context);
          psC.setRateRemembered(rate);
          bumpControls();
        },
        onFineSelect: (rate) {
          psC.setRateRemembered(rate);
          bumpControls();
        },
      ),
    );
  }
  void openEqSheet() {
    sheet<void>(
      EqSheet(
        initialGains: psC.eqGains,
        initialEnabled: psC.eqEnabled,
        onBand: (band, gain) => psC.setEqBand(band, gain),
        onPreset: psC.setEqPreset,
        onEnabled: psC.setEqEnabled,
      ),
    );
    bumpControls();
  }
  void openAbRepeatSheet() {
    sheet<void>(
      AbRepeatSheet(
        abRepeat: psC.abRepeat,
        onCycle: () {
          psC.cycleAbRepeat();
          bumpControls();
        },
      ),
    );
    bumpControls();
  }
  /// In-player decoder switch (top-right). Applies LIVE — mpv re-inits the
  /// decoder in place, so a stuttering/green/black stream can be fixed without
  /// leaving the video.
  void openDecoderSheet() {
    const modes = [
      ('copy', 'Hardware+ (recommended)'),
      ('direct', 'Hardware (faster)'),
      ('sw', 'Software (most compatible)'),
      ('auto', 'Auto'),
    ];
    final current = psC.decoderMode;
    sheet<void>(
      SheetColumn(
        header: context.l10n.videoDecoder,
        children: [
          for (final (mode, label) in modes)
            SheetRow(
              label: label,
              active: current == mode,
              onTap: () {
                Navigator.pop(context);
                psC.setDecoder(mode);
                bumpControls();
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
    );
  }
  /// Netflix-style combined Audio | Subtitles panel (two columns, live
  /// selection without closing). Portrait chips pass [focus] to open on one
  /// column; fullscreen passes nothing and keeps the pair.
  void openAudioSubsSheet({bool castMode = false, AudioSubsFocus? focus}) {
    // TV: the phone touch sheet has no autofocus and two InkWell
    // columns a remote cannot reliably drive, so audio tracks were
    // effectively unreachable. Give TV the D-pad panel instead (the
    // ExoPlayer TV path already has one). Cast keeps the sheet: its
    // soft-sub picking is touch-oriented and TV cast is not a path.
    if (sl<AppMode>().isTv && !castMode) {
      openTvAudioSubsMenu();
      return;
    }
    final portraitMotion =
        psPresentation == PlayerPresentation.watchPage &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      sheetAnimationStyle:
          portraitMotion && MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) {
        final surface = SheetSurface(
          blur: true,
          opacity: 0.82,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: SafeArea(
            top: false,
            child: AudioSubsSheet(
              controller: psC,
              focus: focus,
              onInteract: bumpControls,
              castMode: castMode,
              onSoftSubPicked: (s) => castSubtitle = s,
              onSubtitlesOff: () => castSubtitle = null,
              onAfterChange: () {
                unawaited(maybeRecast());
              },
              onLoadFile: () {
                Navigator.pop(context);
                loadSubtitleFromFile();
              },
              onImportDanmaku: castMode
                  ? null
                  : () {
                      Navigator.pop(context);
                      openDanmakuImportPicker();
                    },
              onSearchOnline: () {
                Navigator.pop(context);
                openOnlineSubtitleSheet();
              },
              onTranslate: () {
                Navigator.pop(context);
                openTranslateSheet();
              },
            ),
          ),
        );
        return portraitMotion ? WatchPageMenuEntrance(child: surface) : surface;
      },
    );
  }
  /// D-pad Audio/Subtitles panel for the media_kit TV player.
  void openTvAudioSubsMenu() {
    final c = psC;
    final audioId = c.player.state.track.audio.id;
    final subId = c.player.state.track.subtitle.id;
    final tracks = c.mediaAudioTracks;
    final embedded = c.mediaSubtitleTracks;
    void close() {
      if (mounted) Navigator.of(context).pop();
      bumpControls();
    }

    showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (_) => TvAudioSubsMenu(
        title: 'Audio & subs',
        onClose: close,
        onInteract: bumpControls,
        sections: tvAudioSubsSections(
          audioTitle: context.l10n.audio,
          subtitlesTitle: context.l10n.subtitles,
          defaultLabel: context.l10n.defaultLabel,
          offLabel: context.l10n.off,
          categories: [
            if (c.categories.length > 1)
              for (final cat in c.categories)
                (
                  label: cat.toUpperCase(),
                  selected: c.activeCategory == cat,
                  onSelect: () {
                    close();
                    unawaited(c.switchCategory(cat));
                  },
                ),
          ],
          audioTracks: [
            for (final (i, t) in tracks.indexed)
              TvTrackChoice(
                label: trackLabel(
                  t.title,
                  t.language,
                  '${context.l10n.audio} ${i + 1}',
                  titleSaysSomething: titlesSaySomething(
                    tracks.map((e) => e.title),
                  ),
                ),
                detail: c.audioDetail(t),
                selected: audioId == t.id,
                onSelect: () {
                  close();
                  unawaited(c.setAudioTrack(t));
                },
              ),
          ],
          subtitleTracks: [
            for (final t in embedded)
              TvTrackChoice(
                label: trackLabel(
                  t.title,
                  t.language,
                  t.id,
                  titleSaysSomething: titlesSaySomething(
                    embedded.map((e) => e.title),
                  ),
                ),
                selected: subId == t.id,
                onSelect: () {
                  close();
                  unawaited(c.setSubtitle(t));
                },
              ),
            for (final s in c.softSubs)
              TvTrackChoice(
                label: s.label ?? s.lang,
                detail: s.providerName,
                selected: c.isSoftSubtitleSelected(s, EntityId(subId)),
                onSelect: () {
                  close();
                  unawaited(c.setSoftSub(s));
                },
              ),
          ],
          subtitlesOff: subId == 'no',
          onSubtitlesOff: () {
            close();
            unawaited(c.subtitlesOff());
          },
        ),
      ),
    );
  }

  /// Adopt an applied .ass/.ssa file's own style live (prefs + push to
  /// mpv/overlay now, no reopen). Fail-closed gate inside; a non-ASS
  /// path or closed gate is a silent no-op and the track still loads.
  Future<void> applyAssLive(String path) async {
    await applyAssStyleLive(
      path: path,
      prefs: sl<PlaybackPrefs>(),
      writeAllowed: assStyleWriteAllowedNow,
      onApplied: () => psC.applySubtitleStyle(),
    );
  }

  // ── Translate the active subtitle into a chosen language ──────────────────
  void openTranslateSheet() {
    final pref = sl<PlaybackPrefs>().translateSubtitleTo;
    sheet<void>(
      SheetColumn(
        header: context.l10n.translateSubtitlesTo,
        children: [
          for (final lang in kSubtitleLanguages)
            SheetRow(
              label: lang.name,
              active: lang.iso1 == pref,
              onTap: () {
                Navigator.pop(context);
                sl<PlaybackPrefs>().setTranslateSubtitleTo(lang.iso1);
                psC.translateCurrentSub(lang.iso1);
                bumpControls();
              },
            ),
        ],
      ),
    );
  }
  /// UI picker impor danmaku lokal (fail-closed): gate dibaca segar
  /// dari identitas profil + incognito + toggle NSFW 18+; opt-in dan
  /// pengakuan hak diisi sheet per pembukaan, default mati. Berkas
  /// tidak diunggah/dipersist; overlay membaca sesi bersama.
  void openDanmakuImportPicker() {
    final index = psC.state.currentIndex;
    final episodeId =
        index >= 0 && index < psC.episodes.length
            ? psC.episodes[index].id
            : 'unknown';
    final profiles =
        sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null;
    DanmakuImportGateContext gate() => DanmakuImportGateContext(
      identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
      isKidsProfile: profiles?.activeProfile.isKids ?? true,
      incognito: IncognitoMode.on,
      contentProvenSafe: false,
      adultToggleEnabled:
          sl.isRegistered<PlaybackPrefs>() &&
          sl<PlaybackPrefs>().nsfwSources,
    );
    sheet<void>(
      DanmakuImportPickerSheet(
        episodeKey: danmakuEpisodeKey(
          sourceId: widget.sourceId,
          showUrl: widget.showUrl,
          episodeId: episodeId,
        ),
        ownerKey: profiles?.torrentIdentity ?? '',
        gateProvider: gate,
        gateListenable: Listenable.merge(<Listenable?>[
          IncognitoMode.notifier,
          PlaybackPrefs.nsfwSourcesChanges,
          profiles?.revision,
        ]),
        onImported: (_) => bumpControls(),
        onCleared: bumpControls,
      ),
    );
  }
  Future<void> loadSubtitleFromFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['srt', 'vtt', 'ass', 'ssa', 'sub'],
      );
      final path = file?.path;
      if (path != null) {
        await psC.setSubtitleFromFile(path);
        await applyAssLive(path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.couldNotLoadSubtitle(e.toString())),
          ),
        );
      }
    }
    bumpControls();
  }
  /// Online subtitle search (OpenSubtitles). Prefills with the show title and,
  /// on tap, downloads the chosen subtitle then applies it to the player.
  void openOnlineSubtitleSheet() {
    final initialQuery = (widget.showTitle?.trim().isNotEmpty ?? false)
        ? widget.showTitle!.trim()
        : (widget.scrobbleTitle?.trim() ?? '');
    showOnlineSubtitleSheet(
      context,
      initialQuery: initialQuery,
      imdbId: widget.imdbId,
      tmdbId: widget.tmdbId,
      onApply: (path) async {
        await psC.setSubtitleFromFile(path);
        await applyAssLive(path);
        bumpControls();
      },
    );
  }
}
