// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/di/injector.dart';
import '../../core/playback/filler_service.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/playback/playback_prefs.dart';
import 'subtitle_style.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/ios_edge_policy.dart';
import 'player_controller.dart';
import 'parental_guide_card.dart';
import 'shader_presets.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'player_controls_overlay.dart';
import 'danmaku_player_overlay.dart';
import 'danmaku_provider.dart';
import '../../core/models/episode_season.dart' show seasonOf;
import '../../core/live_activity/local_live_activity.dart'
    show provenSafeTitle;
import 'player_episodes_panel.dart';
import 'player_sheets_color.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/cast/cast_controller.dart';
import 'danmaku_cast_sync.dart';
import 'danmaku_import_overlay.dart';
import 'danmaku_import_picker.dart';
import 'danmaku_local_import.dart';

extension PlayerScreenStateWatch on PlayerScreenState {
  // ── Anime4K enhancement (real-time GLSL upscaler) ─────────────────────────
  void openEnhanceSheet() {
    // Shaders are downloaded on demand from Settings; if they aren't on disk
    // yet, point the user there instead of showing an inert list.
    if (!ShaderPresets.downloaded) {
      sheet<void>(
        SheetColumn(
          header: context.l10n.anime4kEnhancement,
          children: [
            SheetRow(
              label: context.l10n.downloadInSettings,
              subtitle: context.l10n.getTheAnime4KShaders06MBThenTurnItOn,
              active: false,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      );
      return;
    }
    final prefs = sl<PlaybackPrefs>();
    final currentStyle = prefs.videoShaderStyle;
    final currentTier = prefs.videoShaderTier;
    sheet<void>(
      SheetColumn(
        header: context.l10n.anime4kEnhancement,
        children: [
          for (final s in ShaderPresets.styles)
            SheetRow(
              label: s.label,
              subtitle: s.description,
              active: s.id == currentStyle,
              onTap: () {
                Navigator.pop(context);
                psC.setShaderStyle(s.id);
                if (mounted) setState(() {}); // refresh the More icon state
                bumpControls();
              },
            ),
          // GPU tier — how heavy the upscaler runs. Shown with what each does.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              context.l10n.gpuTIER,
              style: AppText.caption.copyWith(
                color: AppColors.textTertiary,
                letterSpacing: 1.2,
              ),
            ),
          ),
          for (final t in ShaderPresets.tiers)
            SheetRow(
              label: ShaderPresets.tierLabel(t),
              subtitle: ShaderPresets.tierDescription(t),
              active: t == currentTier,
              onTap: () {
                Navigator.pop(context);
                psC.setShaderTier(t);
                if (mounted) setState(() {});
                bumpControls();
              },
            ),
        ],
      ),
    );
  }
  // ── Colour adjustment (mpv equalizer sliders + quick presets) ─────────────
  void openColorProfileSheet() {
    sheet<void>(ColorSheet(controller: psC, onInteract: bumpControls));
  }
  // ── Episodes picker — slides in from the right (CloudStream-style) ─────────
  void openEpisodesPanel() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Episodes',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, _, _) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: EpisodesPanel(
          episodes: psC.episodes,
          currentIndex: psC.state.currentIndex,
          cover: widget.cover,
          coverHeaders: widget.coverHeaders,
          fillerEps: psC.fillerEpisodes.value,
          onSelect: (i) {
            Navigator.pop(ctx);
            if (i != psC.state.currentIndex) psC.openEpisode(i);
            bumpControls();
          },
        ),
      ),
      transitionBuilder: (ctx, anim, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }
  // ── Sleep timer ───────────────────────────────────────────────────────────
  void openSleepSheet() {
    void choose(Duration? d, {bool endOfEpisode = false}) {
      Navigator.pop(context);
      setSleep(d, endOfEpisode: endOfEpisode);
    }

    sheet<void>(
      StatefulBuilder(
        builder: (context, setSheet) => SheetColumn(
          header: context.l10n.sleepTimer,
          children: [
            SheetRow(
              label: context.l10n.off,
              active: !psSleepActive,
              onTap: () => choose(null),
            ),
            for (final m in const [5, 15, 30, 45, 60])
              SheetRow(
                label: context.l10n.timerMinutes(m),
                active: false,
                onTap: () => choose(Duration(minutes: m)),
              ),
            SheetRow(
              label: context.l10n.endOfEpisode,
              active: sleepEndOfEpisode,
              onTap: () => choose(null, endOfEpisode: true),
            ),
            SheetRow(
              label: context.l10n.closeAppWhenTimerEnds,
              subtitle: context.l10n.exitTheAppToSaveBattery,
              active: false,
              toggleValue: sleepCloseApp,
              onTap: () => setSheet(() => sleepCloseApp = !sleepCloseApp),
            ),
          ],
        ),
      ),
    );
  }
  void setSleep(Duration? d, {bool endOfEpisode = false}) {
    sleepTimer?.cancel();
    setState(() {
      sleepEndOfEpisode = endOfEpisode;
      psSleepActive = endOfEpisode || d != null;
    });
    sleepEndsAt = d == null ? null : DateTime.now().add(d);
    if (d != null) {
      sleepTimer = Timer(d, () {
        sleepEndsAt = null;
        if (!mounted) return;
        psC.player.pause();
        setState(() => psSleepActive = false);
        if (sleepCloseApp) SystemNavigator.pop(); // exit the app
      });
    }
    // Confirm what was armed — otherwise there's no sign the timer is on.
    final msg = endOfEpisode
        ? 'Sleep timer: end of this episode'
        : d != null
        ? 'Sleep timer set for ${d.inMinutes} min'
              '${sleepCloseApp ? ' · closes the app' : ''}'
        : 'Sleep timer off';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
    bumpControls();
  }
  /// The one stable video surface: the live texture plus the poster that
  /// covers it until the first frame decodes. Shared by fullscreen and the
  /// portrait watch page — the [Video] widget re-attaches to the same
  /// controller, so switching layouts never re-opens the stream.
  Widget buildVideoSurface() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // The video. NoVideoControls disables media_kit's built-in
        // controls (which include their own buffering spinner + gestures)
        // so only our custom controls show — fixes the duplicate
        // spinner / double controls.
        Center(
          child: ValueListenableBuilder<int>(
            valueListenable: psC.subtitleStyleRev,
            builder: (context, _, _) => Transform.translate(
              // Pinch-zoom: scale about centre, then pan. Overflow is
              // clipped by the Stack so a zoomed frame crops to screen.
              offset: zoomPan,
              child: Transform.scale(
                scale: psZoom,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Video(
                      controller: psC.videoController,
                      controls: NoVideoControls,
                      fit: PlayerScreenState.fits[fitIndex].$1,
                      subtitleViewConfiguration:
                          const SubtitleViewConfiguration(visible: false),
                    ),
                    // Overlay only when THIS player is not rendering
                    // libass itself. Keying off the pref instead made a
                    // mid-episode toggle double-render (libass player +
                    // overlay) or vanish subtitles (plain player, pref
                    // on) until reopen.
                    if (!psC.libassRenderingLive)
                      StreamBuilder<List<String>>(
                        stream: psC.player.stream.subtitle,
                        initialData: psC.player.state.subtitle,
                        builder: (context, snapshot) {
                          final prefs = sl<PlaybackPrefs>();
                          return PositionedSubtitle(
                            text: (snapshot.data ?? const <String>[])
                                .where((line) => line.trim().isNotEmpty)
                                .join('\n'),
                            position: prefs.subtitlePosition,
                            style: buildSubtitleTextStyle(
                              prefs,
                              fontSize: 32 * prefs.subtitleScale,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Danmaku layer over the video, under the loading backdrop and
        // controls. Default OFF/opt-in and fail-closed gated inside
        // PlayerDanmakuOverlay; with no danmaku source provider yet it
        // renders nothing until a feed exists and the user opts in.
        // (Merge gelombang5: wiring dipindah dari player_screen.dart
        // monolit lama ke buildVideoSurface hasil god-file split.)
        Positioned.fill(
          child: PlayerDanmakuOverlay(
            playingStream: psC.player.stream.playing,
            initialPlaying: psC.player.state.playing,
            positionStream: psC.player.stream.position,
            initialPosition: psC.player.state.position,
            provenSafeContent: provenSafeTitle(
              genres: widget.showGenres,
              isAdult: widget.showIsAdult,
            ),
            request: DanmakuRequest(
              sourceId: psC.playingSourceId,
              episodeId: EpisodeId(psC.currentEpisode.id),
              episodeUrl: psC.currentEpisodeUrl,
              showUrl: widget.showUrl,
              showTitle: widget.showTitle,
              episodeNumber: psC.currentEpisode.number,
              season: psC.currentEpisode.season ?? seasonOf(psC.currentEpisode),
              category: psC.activeCategory,
              malId: widget.malId,
              tmdbId: widget.tmdbId,
              tmdbIsTv: widget.tmdbIsTv,
              imdbId: widget.imdbId,
            ),
          ),
        ),
        // Komentar danmaku impor lokal user (fail-closed): di atas
        // video, di bawah poster loading/kontrol. Gate tertutup =
        // nol komentar; registry provider tetap kosong, nol jaringan.
        Positioned.fill(child: buildDanmakuImportOverlay()),

        Positioned.fill(
          child: PlayerDanmakuOverlay(
            playingStream: psC.player.stream.playing,
            initialPlaying: psC.player.state.playing,
            positionStream: psC.player.stream.position,
            initialPosition: psC.player.state.position,
            provenSafeContent: provenSafeTitle(
              genres: widget.showGenres,
              isAdult: widget.showIsAdult,
            ),
            request: DanmakuRequest(
              sourceId: psC.playingSourceId,
              episodeId: EpisodeId(psC.currentEpisode.id),
              episodeUrl: psC.currentEpisodeUrl,
              showUrl: widget.showUrl,
              showTitle: widget.showTitle,
              episodeNumber: psC.currentEpisode.number,
              season: psC.currentEpisode.season ?? seasonOf(psC.currentEpisode),
              category: psC.activeCategory,
              malId: widget.malId,
              tmdbId: widget.tmdbId,
              tmdbIsTv: widget.tmdbIsTv,
              imdbId: widget.imdbId,
            ),
          ),
        ),
        Positioned.fill(
          child: StreamBuilder<int?>(
            stream: psC.player.stream.width,
            initialData: psC.player.state.width,
            builder: (context, snap) {
              if ((snap.data ?? 0) > 0) return const SizedBox.shrink();
              return IgnorePointer(
                child: loadingBackdropBody(
                  psC.state.torrentPhase ??
                      (psC.state.loadingSources
                          ? 'Finding streams…'
                          : 'Starting playback…'),
                  thumb: psC.currentEpisode.thumbnail,
                ),
              );
            },
          ),
        ),
        if (guide.isNotEmpty)
          // Lines up with the back arrow (32 margin + 12 icon padding). Sits
          // under the title block while the controls are up, and floats to the
          // corner once they hide.
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            // Portrait card: the surface already starts below the status bar and
            // its back button is a 32px circle at 6 (arrow glyph at 13), so use
            // card-relative offsets there.
            top:
                watchPageEnabled &&
                    psPresentation == PlayerPresentation.watchPage
                ? (psControlsVisible ? 46 : 12)
                : MediaQuery.paddingOf(context).top +
                      (psControlsVisible ? 68 : 24),
            left:
                watchPageEnabled &&
                    psPresentation == PlayerPresentation.watchPage
                ? 13
                : 44,
            child: IgnorePointer(
              child: ParentalGuideCard(
                key: ValueKey(guideKey),
                warnings: guide,
                onDone: () {
                  if (mounted) setState(() => guide = const []);
                },
              ),
            ),
          ),
      ],
    );
  }
  /// Overlay danmaku impor lokal dengan gate/pemilik/episode dibaca
  /// segar tiap build: identitas termuat + bukan Anak + incognito
  /// mati + toggle 18+ (berkas user tidak pernah terbukti aman),
  /// digabung opt-in + pengakuan hak tercatat di sesi impor.
  Widget buildDanmakuImportOverlay() {
    ViewerProfileStore? profiles() =>
        sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    String episodeKey() {
      final index = psC.state.currentIndex;
      final episodeId =
          index >= 0 && index < psC.episodes.length
          ? psC.episodes[index].id
          : 'unknown';
      return danmakuEpisodeKey(
        sourceId: widget.sourceId,
        showUrl: widget.showUrl,
        episodeId: episodeId,
      );
    }

    DanmakuImportGateContext gateContext() {
      final store = profiles();
      return DanmakuImportGateContext(
        identityLoaded: store?.isLoadedForCurrentUser ?? false,
        isKidsProfile: store?.activeProfile.isKids ?? true,
        incognito: IncognitoMode.on,
        contentProvenSafe: false,
        adultToggleEnabled:
            sl.isRegistered<PlaybackPrefs>() &&
            sl<PlaybackPrefs>().nsfwSources,
      );
    }

    CastController? cast() =>
        sl.isRegistered<CastController>() ? sl<CastController>() : null;
    return DanmakuImportOverlay(
      episodeKeyProvider: episodeKey,
      ownerKeyProvider: () => profiles()?.torrentIdentity ?? '',
      gateProvider: gateContext,
      gateListenable: Listenable.merge(<Listenable?>[
        IncognitoMode.notifier,
        PlaybackPrefs.nsfwSourcesChanges,
        profiles()?.revision,
      ]),
      positionStream: psC.player.stream.position,
      initialPosition: psC.player.state.position,
      // Saat cast aktif player lokal di-pause: jam danmaku mengikuti
      // receiver (interpolasi + anti-burst + fail-closed di
      // DanmakuCastClock), bukan posisi lokal yang beku. Gate
      // snapshot memakai sumber yang sama dengan gate overlay;
      // opt-in + pengakuan hak tetap dari sesi impor tercatat.
      castListenable: cast(),
      castSnapshotProvider: () {
        final ctrl = cast();
        if (ctrl == null) return null;
        final gate = gateContext();
        final session = DanmakuImportSession.shared;
        return DanmakuCastSnapshot(
          episodeKey: episodeKey(),
          ownerKey: profiles()?.torrentIdentity ?? '',
          gateOpen:
              gate.identityLoaded &&
              !gate.isKidsProfile &&
              !gate.incognito &&
              session.optInEnabled &&
              session.rightsAcknowledged &&
              gate.adultToggleEnabled,
          connected: ctrl.state == CastState.connected,
          connecting: ctrl.state == CastState.connecting,
          position: ctrl.position,
          duration: ctrl.duration,
          playing: ctrl.isPlaying,
          playerState: ctrl.playerState,
          idleReason: ctrl.idleReason,
          loadError: ctrl.loadError,
        );
      },
    );
  }
  Widget buildUpNextCard() {
    final nextIdx = psC.state.currentIndex + 1;
    final next = nextIdx < psC.episodes.length ? psC.episodes[nextIdx] : null;
    final epNum = next?.number?.toInt() ?? (nextIdx + 1);
    final name = next?.title.trim() ?? '';
    final hasName = name.isNotEmpty && name.toLowerCase() != 'episode $epNum';
    // Thumbnail for the up-next episode (falls back to the show cover).
    final img = (next?.thumbnail?.trim().isNotEmpty ?? false)
        ? next!.thumbnail!.trim()
        : (widget.cover ?? '');
    return Align(
      alignment: const Alignment(0.95, 0.7),
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline, width: 0.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (img.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: img,
                    httpHeaders: widget.coverHeaders,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => Container(color: AppColors.textPrimary.withValues(alpha: 0.1)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              'Up next in $upNextLeft',
              style: AppText.caption.copyWith(color: AppColors.textPrimary.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 4),
            Text(
              hasName ? 'E$epNum · $name' : 'Episode $epNum',
              style: AppText.headline.copyWith(color: AppColors.textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: playUpNext,
                    child: Container(
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            color: AppColors.textPrimary,
                            size: 20,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Play now',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: context.l10n.dismiss,
                  child: GestureDetector(
                    onTap: dismissUpNext,
                    child: Container(
                      height: 38,
                      width: 38,
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  // Compact "Next Episode" pill shown bottom-right during the last ~75s, so the
  // user can advance manually before the auto "Up next" card kicks in. This is a
  // manual action, so it ignores the autoplayNext pref.
  Widget buildOutroNextButton() {
    if (!psC.hasPlayableNext) return const SizedBox.shrink();
    return StreamBuilder<Duration>(
      stream: positionBySecond,
      builder: (context, snap) {
        final pos = snap.data ?? Duration.zero;
        final dur = psC.player.state.duration;
        final remaining = dur - pos;
        final show =
            dur > Duration.zero && remaining <= const Duration(seconds: 75);
        if (!show) return const SizedBox.shrink();
        final safe = MediaQuery.paddingOf(context);
        return Positioned(
          bottom: floatingEdgeOffset(base: 16, padding: safe.bottom),
          right: floatingEdgeOffset(base: 16, padding: safe.right),
          child: GestureDetector(
            onTap: onNextTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.hairline, width: 0.5),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.skip_next, color: AppColors.textPrimary, size: 20),
                  SizedBox(width: 6),
                  Text(
                    'Next Episode',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
  /// Show synopsis for entries that arrived without one (anything but Details
  /// and offline downloads). Fire-and-forget with arrival guards: a changed
  /// show, a disposed screen, or a failed fetch just leaves the section
  /// hidden — the title and episodes were already on screen.
  void maybeEnrichDescription() {
    if (widget.localOnly) return;
    final url = widget.showUrl?.trim() ?? '';
    if (url.isEmpty) return;
    if ((widget.showDescription?.trim().isNotEmpty ?? false)) return;
    final key = '${widget.sourceId}::$url';
    if (descKey == key) return;
    descKey = key;
    final requestedKey = key;
    unawaited(
      sl<CatalogueRepository>()
          .detail(WebUrl(url), sourceId: widget.sourceId)
          .then((d) {
            if (!mounted || descKey != requestedKey) return;
            final desc = d.description?.trim() ?? '';
            if (desc.isEmpty || enrichedDescription == desc) return;
            setState(() => enrichedDescription = desc);
          })
          .catchError((_) {}),
    );
  }
  /// The autoplay target under the same rule the Next button and autoplay use
  /// (auto-skip filler when that pref is on). Null = no next episode.
  int? upNextIndex() => nextAutoplayIndex(
    currentIndex: psC.state.currentIndex,
    episodes: psC.episodes,
    fillerEps: psC.fillerEpisodes.value,
    autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
  );
  void openComingSoonSheet() {
    sheet<void>(
      SheetSurface(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: AppColors.accent,
                  size: 28,
                ),
                const SizedBox(height: 12),
                Text(
                  context.l10n.watchComments,
                  style: AppText.title.copyWith(color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.watchComingSoon,
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Future<void> setAutoplayNext(bool value) async {
    await sl<PlaybackPrefs>().setAutoplayNext(value);
    if (mounted) setState(() {});
  }
  void openWatchMorePanel() {
    ControlsOverlay.showPlayerMorePanel(
      context: context,
      animatePortraitEntrance: true,
      onFullscreen: () => psEnterFullscreen(portrait: true),
      onInteract: bumpControls,
      decoderLabel: PlayerScreenState.shortDecoder(psC.decoderMode),
      enhanceActive: sl<PlaybackPrefs>().videoShaderStyle != 'off',
      onDecoder: openDecoderSheet,
      onEnhance: openEnhanceSheet,
      onColorProfile: openColorProfileSheet,
      onScreenshot: captureScreenshot,
      sleepActive: psSleepActive,
      onSleep: openSleepSheet,
      onMinimize: minimizeAction,
      onPip: pipSupported ? enterPip : null,
      onSwitchPlayer: canSwitchToNative ? switchToNativePlayer : null,
      ambientActive: sl<PlaybackPrefs>().ambientPlayer,
      onAmbientToggle: toggleAmbientPlayer,
      onEq: openEqSheet,
      eqActive: psC.eqEnabled,
      onAbRepeat: openAbRepeatSheet,
      abRepeatActive: psC.abRepeat.value.isActive,
      onDartCast: openDartCastPanel,
    );
  }
  /// Flips the "Ambient player screen" setting from the player's own More
  /// sheet — same pref both engines read, so Settings stays in sync too.
  Future<void> toggleAmbientPlayer() async {
    final next = !sl<PlaybackPrefs>().ambientPlayer;
    await sl<PlaybackPrefs>().setAmbientPlayer(next);
    if (next) {
      startAmbientSampler();
    } else {
      stopAmbientSampler();
    }
    if (mounted) setState(() {});
  }
  /// Portrait watch page: the stable surface on top, episode info below.
  /// Rebuilt from cubit state, so episode changes refresh the header and
  /// Up-next — but position ticks never reach here (they stay inside the
  /// seek row's own StreamBuilders).
  bool watchEpisodeWatched(int index) =>
      index >= 0 &&
      index < psC.episodes.length &&
      (widget.resume
              .get(
                widget.sourceId,
                ShowId(widget.showUrl ?? widget.sourceId),
                EpisodeId(psC.episodes[index].id),
              )
              ?.finished ??
          false);
}
