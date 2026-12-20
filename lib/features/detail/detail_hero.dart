// Hero header: backdrop, poster, trailer playback and the action buttons.
part of 'detail_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Hero — full-width backdrop with a portrait poster overlapping the bottom-right
// and a back arrow over the top-left.
// ─────────────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({
    required this.coverUrl,
    required this.coverHeaders,
    required this.hasCover,
    required this.trailerAllowed,
    this.trailer,
    this.collapsed = false,
    this.onTapFullscreen,
    this.tint,
    this.imageDecodeWidth = 800,
    this.imageTier = DetailImageTier.backdrop,
    this.pull,
    this.heroTag,
  });

  /// Shared-element tag pairing this backdrop with the tapped poster
  /// card (UR13). Null / policy-off / duplicate claim renders plain.
  final String? heroTag;

  /// How far the page is being pulled down past its top. The picture (and the
  /// trailer) zoom with it; the buttons on top do not.
  final ValueListenable<double>? pull;

  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final bool hasCover;
  final int imageDecodeWidth;

  /// Which cache/decode tier the cover belongs to: a wide backdrop or
  /// the poster fallback. Decides the disk tier and decode buckets.
  final DetailImageTier imageTier;

  /// The lookup is shared across rebuilds; only this hero listens to it.
  final Future<String?>? trailer;

  /// Sensitive-media gate for the trailer. False renders the cover
  /// branch with no player mounted at all (see
  /// [DetailGatedTrailerBackdrop]) — passing a null [trailer] to a
  /// FutureBuilder that already resolved would keep the stale snapshot
  /// and leave the player autoplaying under a closed gate.
  final bool trailerAllowed;

  /// True once the hero has scrolled past — the trailer pauses while collapsed.
  final bool collapsed;

  /// Opens the fullscreen trailer when the banner is tapped. Null disables it.
  final ValueChanged<String>? onTapFullscreen;

  /// Current adaptive background tint (null → flat theme background).
  final ValueListenable<Color?>? tint;

  /// The static cover backdrop — used as the base layer when there's no
  /// trailer, and as the placeholder/fallback underneath the player.
  Widget _coverBackdrop() =>
      SharedPoster(tag: heroTag, child: _coverArt());

  Widget _coverArt() {
    if (!hasCover) return ColoredBox(color: AppColors.surface2);
    // Aniyomi/Mihon path: when the x-ani-src / x-mihon-src marker is present,
    // fetch image bytes through the source's own OkHttpClient (which carries the
    // CF session) instead of CachedNetworkImage which cannot pass Cloudflare.
    final aniSrcId = coverHeaders?['x-ani-src'];
    final mihonSrcId = coverHeaders?['x-mihon-src'];
    final kotaSrcKey = coverHeaders?['x-kota-src'];
    if (aniSrcId != null || mihonSrcId != null || kotaSrcKey != null) {
      return Image(
        // Resize to the backdrop's memCacheWidth (matches the non-native path)
        // so a full-res cover doesn't sit in the image cache.
        image: ResizeImage(
          aniSrcId != null
              ? AniyomiImage(SourceNumericId(int.parse(aniSrcId)), WebUrl(coverUrl))
              : mihonSrcId != null
              ? MihonImage(SourceNumericId(int.parse(mihonSrcId)), WebUrl(coverUrl))
              : KotatsuImage(kotaSrcKey!, WebUrl(coverUrl)),
          width: imageDecodeWidth,
        ),
        fit: BoxFit.cover,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : ColoredBox(color: AppColors.surface2),
        errorBuilder: (context, error, stackTrace) =>
            ColoredBox(color: AppColors.surface2),
      );
    }
    return _FocusedCover(
      url: WebUrl(coverUrl),
      headers: coverHeaders,
      tier: imageTier,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Backdrop: autoplaying trailer once an id resolves, else the cover
        // image. The cover image always sits underneath as placeholder/fallback
        // so there's never a blank/black flash.
        DetailGatedTrailerBackdrop(
          allowed: trailerAllowed,
          trailer: trailer,
          // The backdrop is decoration: the title beside it is the
          // accessible name, so the art itself stays out of the
          // semantics tree instead of announcing as an unnamed image.
          cover: ExcludeSemantics(
            child: _Zoom(pull: pull, child: _coverBackdrop()),
          ),
          playerBuilder: (id) {
            if (defaultTargetPlatform == TargetPlatform.android) {
              return _NativeHeroTrailer(
                videoId: VideoId(id),
                collapsed: collapsed,
                onTapFullscreen: onTapFullscreen == null
                    ? null
                    : () => onTapFullscreen!(id),
                placeholder: _coverBackdrop(),
                pull: pull,
              );
            }
            return _HeroTrailer(
              videoId: VideoId(id),
              collapsed: collapsed,
              onTapFullscreen: onTapFullscreen == null
                  ? null
                  : () => onTapFullscreen!(id),
              placeholder: _coverBackdrop(),
              pull: pull,
            );
          },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Back chip — the same translucent circle as the top-right trailer controls
// ([_HeroCircleButton]), mirrored at the left edge. It brings its own
// background, so the hero needs no full-width top fade to stay readable.
// Shared by the real app bar and the opening preview (same widget, same
// spot) so the preview → body swap stays invisible.
// ─────────────────────────────────────────────────────────────────────────────

class _DetailBackButton extends StatelessWidget {
  const _DetailBackButton();

  @override
  Widget build(BuildContext context) {
    return _HeroCircleButton(
      icon: Icons.arrow_back_ios_new_rounded,
      onTap: () => Navigator.of(context).maybePop(),
      semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _HeroTrailer — the autoplaying, muted, looping trailer that becomes the hero
// backdrop once a YouTube id resolves (Netflix-style). The trailer is a DIRECT
// muxed stream (extracted by youtube_explode_dart) played natively via
// media_kit — NO iframe, NO YouTube chrome (no related-videos / endscreen /
// branding). The static cover image stays visible underneath until the first
// frame is painted, so there's never a blank/black flash; if extraction or
// playback fails we keep showing the cover.
//
// • Muted + autoplay + loops the single media + cover-fit (BoxFit.cover).
// • A bottom-left mute toggle (default muted); the choice survives pause/resume.
// • Pauses when [collapsed] (scrolled past) and on dispose; the Player is
//   created only once a stream URL resolves and is disposed in dispose().
// • Tapping the banner (outside the mute button) opens the fullscreen trailer.
// ─────────────────────────────────────────────────────────────────────────────

class _HeroTrailer extends StatefulWidget {
  const _HeroTrailer({
    required this.videoId,
    required this.collapsed,
    required this.placeholder,
    this.onTapFullscreen,
    this.pull,
  });

  final ValueListenable<double>? pull;

  final VideoId videoId;
  final bool collapsed;
  final Widget placeholder;
  final VoidCallback? onTapFullscreen;

  @override
  State<_HeroTrailer> createState() => _HeroTrailerState();
}

class _HeroTrailerState extends State<_HeroTrailer> with RouteAware {
  // Created lazily once a stream URL resolves — never before, so a failed
  // extraction never mounts an empty/black player.
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _completedSub;

  // Cross-fade the player in once it's actually playing so the cover never
  // blanks.
  bool _ready = false;
  // Extraction or playback failed → stay on the static cover.
  bool _errored = false;
  // Mute state — default muted; preserved across pause/resume.
  bool _muted = true;
  // User-facing play/pause intent (separate from the scroll-driven collapse
  // pause). Seeded from the "Autoplay trailer" setting: off → start paused.
  bool _paused = false;
  final TrailerRouteLifecycle _routeLifecycle = TrailerRouteLifecycle();
  PlayerLifecycleGate _playerLifecycle = PlayerLifecycleGate();
  final SerialQueue _playerTeardown = SerialQueue();
  WebUrl? _resolvedUrl;
  bool _resolvedUrlIsHd = false;

  @override
  void initState() {
    super.initState();
    _paused = !DataSaverPrefs.effectiveTrailerAutoplay(
      sl<PlaybackPrefs>().autoplayTrailer,
    );
    _resolveAndOpen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Listen for another screen covering/uncovering this page so the trailer
    // can pause instead of decoding video behind the player or a stacked title.
    final route = ModalRoute.of(context);
    if (route is PageRoute) appRouteObserver.subscribe(this, route);
  }

  // Another screen (the player, or a title tapped from this page) was pushed on
  // top — pause so a muted trailer isn't left decoding video out of sight.
  @override
  void didPushNext() {
    if (!_routeLifecycle.cover()) return;
    ErrorReporting.info(
      'covered trailer=${_player != null} ready=$_ready', context: 'detail-hero',
    );
    unawaited(_disposePlayer(waitForSurfaceFrame: true));
  }

  // Back on top — resume unless the user paused it, it's scrolled past, or it
  // failed. Mirrors the autostart gate so autoplay behaves exactly as before.
  @override
  void didPopNext() {
    if (!_routeLifecycle.uncover()) return;
    ErrorReporting.info(
      '[detail-hero] uncovered trailer=${_player != null} ready=$_ready '
      'paused=$_paused errored=$_errored',
    );
    _restoreTrailer();
  }

  /// Extract a stream for the banner and start it muted + looping. HD toggle on
  /// → the 1080p video-only stream (the banner is muted, so no audio track is
  /// needed); otherwise the light muxed 360p. Falls back to 360p if HD
  /// extraction fails. On any failure we flip [_errored] and the cover stays.
  Future<void> _resolveAndOpen() async {
    final svc = sl<TrailerService>();
    final hdUrl = sl<PlaybackPrefs>().trailerHd
        ? (await svc.streamUrlHd(YoutubeId(widget.videoId)))?.video
        : null;
    final url = hdUrl ?? await svc.streamUrl(YoutubeId(widget.videoId), low: true);
    if (!mounted) return;
    if (url == null || url.isEmpty) {
      setState(() => _errored = true);
      return;
    }
    _resolvedUrl = WebUrl(url);
    _resolvedUrlIsHd = hdUrl != null;
    if (_routeLifecycle.canCreatePlayer) {
      await _openResolvedUrl(WebUrl(url), usedHd: _resolvedUrlIsHd);
    }
  }

  Future<void> _openResolvedUrl(WebUrl url, {required bool usedHd}) async {
    await _playerTeardown.idle;
    await playerRouteTeardownBarrier.waitUntilIdle();
    if (!mounted || !_routeLifecycle.canCreatePlayer || _errored) return;
    final player = Player();
    final lifecycle = PlayerLifecycleGate();
    _playerLifecycle = lifecycle;
    final openToken = lifecycle.beginOpen();
    final controller = VideoController(player);
    _player = player;
    _videoController = controller;
    // Mount the Video widget NOW (build renders it once _videoController != null),
    // so media_kit's video output/texture exists BEFORE we play. Otherwise libmpv
    // (esp. on iOS) can sit paused until a relayout/tap and the trailer never
    // auto-starts — that was the "have to tap the banner to start it" bug.
    if (mounted && _routeLifecycle.canUpdateUi) setState(() {});

    // Reveal the player on the first "playing" event so we cross-fade in
    // rather than showing a black first frame.
    _playingSub = player.stream.playing.listen((playing) {
      if (!mounted || player != _player) return;
      if (playing && !_ready) setState(() => _ready = true);
    });
    // Belt-and-braces loop: also restart on completion (covers engines where
    // PlaylistMode.single doesn't auto-restart a single media).
    _completedSub = player.stream.completed.listen((done) {
      if (done &&
          mounted &&
          !widget.collapsed &&
          !_paused &&
          !_routeLifecycle.isCovered &&
          player == _player) {
        _player?.seek(Duration.zero);
        _player?.play();
      }
    });

    try {
      // Open WITHOUT relying solely on open(play:) — some engines/platforms
      // don't honor the autoplay flag until the first user interaction. Open
      // paused, then explicitly play() the moment the media is loaded and the
      // widget is still mounted, so the trailer starts on its own with no touch.
      await lifecycle.trackOpen(openToken, () async {
        await player.setVolume(_muted ? 0 : 100);
        // Loop the single trailer media (Netflix-style).
        await player.setPlaylistMode(PlaylistMode.single);
        await player.open(Media(url), play: false);
      });
      if (!mounted || player != _player || !lifecycle.canContinue(openToken)) {
        return;
      }
      // Autostart only when the hero is on-screen AND the user hasn't paused
      // (via the button or the "Autoplay trailer" setting being off). If it's
      // paused or already scrolled past, stay put — the play button and the
      // collapsed handler in didUpdateWidget start it later.
      if (!_paused &&
          !widget.collapsed &&
          !_routeLifecycle.isCovered &&
          player == _player) {
        await player.play();
        // Best-effort HD: 1080p is a throttled adaptive stream that can stall.
        // If it doesn't actually start rolling, swap to the reliable 360p muxed
        // stream so the banner never sits frozen on a single frame.
        if (usedHd) {
          unawaited(_fallBackIfHdStalls(player, lifecycle, openToken));
        }
      }
    } catch (_) {
      if (!mounted || player != _player) return;
      setState(() => _errored = true);
    }
  }

  /// Watchdog for the opt-in HD banner: if playback hasn't progressed within a
  /// few seconds (YouTube throttled the 1080p stream), re-open with the light
  /// 360p muxed stream. No-op if HD started fine.
  Future<void> _fallBackIfHdStalls(
    Player player,
    PlayerLifecycleGate lifecycle,
    int openToken,
  ) async {
    try {
      await player.stream.position
          .firstWhere((p) => p > Duration.zero)
          .timeout(const Duration(seconds: 7));
    } catch (_) {
      if (!mounted || player != _player) return;
      final low = await sl<TrailerService>().streamUrl(
        YoutubeId(widget.videoId),
        low: true,
      );
      if (!mounted || player != _player || low == null || low.isEmpty) return;
      try {
        await lifecycle.trackOpen(
          openToken,
          () => player.open(Media(low), play: false),
        );
        if (!_paused &&
            !widget.collapsed &&
            !_routeLifecycle.isCovered &&
            player == _player) {
          await player.play();
        }
      } catch (_) {
        /* leave the cover as the backdrop */
      }
    }
  }

  @override
  void didUpdateWidget(covariant _HeroTrailer old) {
    super.didUpdateWidget(old);
    // Re-resolve from scratch if the id changes (different title).
    if (old.videoId != widget.videoId) {
      _resolvedUrl = null;
      _resolvedUrlIsHd = false;
      unawaited(_disposePlayer());
      _ready = false;
      _errored = false;
      _resolveAndOpen();
    }
    // Pause when scrolled past the hero; resume when it's expanded again —
    // but never resume a trailer the user deliberately paused.
    if (widget.collapsed != old.collapsed && !_errored) {
      if (widget.collapsed) {
        _player?.pause();
      } else if (_player == null && _resolvedUrl != null) {
        unawaited(_openResolvedUrl(_resolvedUrl!, usedHd: _resolvedUrlIsHd));
      } else if (!_paused) {
        _player?.play();
      }
    }
  }

  Future<void> _toggleMute() async {
    final player = _player;
    if (player == null) return;
    final next = !_muted;
    await player.setVolume(next ? 0 : 100);
    if (!mounted) return;
    setState(() => _muted = next);
  }

  Future<void> _togglePlay() async {
    final player = _player;
    if (player == null) return;
    final next = !_paused;
    setState(() => _paused = next);
    if (next) {
      await player.pause();
    } else if (!widget.collapsed) {
      await player.play();
    }
  }

  Future<void> _disposePlayer({bool waitForSurfaceFrame = false}) {
    final player = _player;
    if (player == null) return _playerTeardown.idle;

    final lifecycle = _playerLifecycle;
    _playingSub?.cancel();
    _completedSub?.cancel();
    _playingSub = null;
    _completedSub = null;
    _videoController = null;
    _player = null;
    _ready = false;
    if (mounted && _routeLifecycle.canUpdateUi) setState(() {});
    ErrorReporting.info('retiring native trailer player', context: 'detail-hero');

    unawaited(_playerTeardown.run(() async {
      try {
        // Give Flutter one frame to unmount the Video texture before stopping
        // and disposing its native player.
        if (waitForSurfaceFrame && mounted) {
          await WidgetsBinding.instance.endOfFrame;
        }
        await lifecycle.close(
          stop: player.stop,
          dispose: () async {
            await player.dispose();
            ErrorReporting.info(
              'native trailer player retired', context: 'detail-hero',
            );
          },
        );
      } catch (error) {
        ErrorReporting.info(
          'player teardown failed: $error', context: 'detail-hero',
        );
      }
    }));
    return _playerTeardown.idle;
  }

  void _restoreTrailer() {
    if (widget.collapsed || _errored) return;
    if (_player == null && _resolvedUrl != null) {
      unawaited(_openResolvedUrl(_resolvedUrl!, usedHd: _resolvedUrlIsHd));
    } else if (!_paused) {
      _player?.play();
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _routeLifecycle.beginDispose();
    unawaited(_disposePlayer());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _videoController;
    final topInset = MediaQuery.of(context).padding.top;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Cover image underneath as placeholder + permanent fallback.
        ExcludeSemantics(
          child: _Zoom(pull: widget.pull, child: widget.placeholder),
        ),
        // The native player, cover-fitted to fill the hero. Faded in once it's
        // actually playing; hidden entirely if extraction/playback errored.
        if (controller != null && !_errored)
          Positioned.fill(
            child: _Zoom(
              pull: widget.pull,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: AnimatedOpacity(
                  opacity: _ready ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                  child: Video(
                    controller: controller,
                    controls: NoVideoControls,
                    fit: BoxFit.cover,
                    fill: Colors.transparent,
                  ),
                  ),
                ),
              ),
            ),
          ),
        // Tap anywhere on the banner (outside the mute button) → fullscreen.
        if (widget.onTapFullscreen != null)
          Positioned.fill(
            child: Semantics(
              button: true,
              label: context.l10n.detailTrailerFullscreen,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onTapFullscreen,
              ),
            ),
          ),
        // Controls — a horizontal row at top-right (clear of the top-left back
        // arrow and the bottom subtitles): play/pause then mute. Offset below
        // the status bar. Play/pause shows as soon as the player exists (so a
        // paused-start trailer can be started); mute only once it's actually
        // playing (mute is meaningless before that).
        if (controller != null && !_errored)
          Positioned(
            right: 14,
            top: topInset + 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeroCircleButton(
                  icon: _paused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  onTap: _togglePlay,
                  semanticLabel: _paused
                      ? context.l10n.detailPlayTrailer
                      : context.l10n.detailPauseTrailer,
                ),
                if (_ready) ...[
                  const SizedBox(width: 8),
                  _HeroCircleButton(
                    icon: _muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    onTap: _toggleMute,
                    semanticLabel: _muted
                        ? context.l10n.detailUnmute
                        : context.l10n.detailMute,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

// Small translucent circular icon button for the hero trailer controls
// (mute/unmute and play/pause).
class _HeroCircleButton extends StatelessWidget {
  const _HeroCircleButton({
    required this.icon,
    required this.onTap,
    this.semanticLabel,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    // The visible circle is 36dp, but the tap target is a full 48dp. Using an
    // opaque GestureDetector (NOT an InkWell, which defers hit-testing to its
    // painted child) so the whole 48dp square absorbs the tap — otherwise taps
    // in the ring around the icon fall through to the banner's fullscreen
    // gesture behind, which is what made the buttons feel unresponsive.
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              decoration: BoxDecoration(
                // Home top-bar circle over art, darkened from black 50%
                // to 62%: over a white backdrop the white icon was
                // 3.95:1, now 6.2:1 worst case.
                color: const Color(0x9E000000),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
              padding: const EdgeInsets.all(8),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-width WHITE Play button (black label) — Netflix-style. Rounded ~8.
// ─────────────────────────────────────────────────────────────────────────────

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.label,
    this.onPressed,
    this.icon = Icons.play_arrow_rounded,
    this.loading = false,
    this.pill = false,
  });
  final String label;
  final VoidCallback? onPressed;

  /// Fully rounded ends (phone). TV keeps the 8px corners it has always had.
  final bool pill;

  /// The episode list hasn't arrived yet. The button can't act, but dimming
  /// it would say "there is nothing to play" — which isn't known yet — so it
  /// keeps its normal look while the Episodes tab shows the skeleton.
  final bool loading;

  /// Reading types (manga/novel) show a book icon instead of the play glyph.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || loading ? 1.0 : 0.4,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(pill ? 26 : 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(pill ? 26 : 8),
            onTap: onPressed,
            child: ConstrainedBox(
              // At least the 52dp it has always been; grows instead of
              // clipping when the system text size is large. The label
              // ellipsises visually but its full text is the semantics
              // label either way.
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: Colors.black, size: 26),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.button.copyWith(color: Colors.black),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-width GRAY Download button (surface2, white label) — Netflix-style.
// Downloads aren't implemented yet, so it just snacks.
// ─────────────────────────────────────────────────────────────────────────────

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.iconOnly = false,
  });
  final String label;

  /// A round, icon-only button for the phone's Play row. The label becomes the
  /// tooltip / screen-reader name. TV keeps the full-width labelled button.
  final bool iconOnly;

  /// Null disables the button, dimmed the same way [_PlayButton] dims — the
  /// two sit stacked, so they have to read as disabled the same way.
  final VoidCallback? onPressed;

  /// See [_PlayButton.loading] — same rule, same reason.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (iconOnly) {
      return Semantics(
        button: true,
        enabled: onPressed != null,
        child: Opacity(
          opacity: onPressed != null || loading ? 1.0 : 0.4,
          child: Tooltip(
            message: label,
            // Home top-bar circle over art, black 62% like the hero
            // controls so the white glyph keeps its contrast on a
            // bright backdrop.
            child: Material(
              color: Colors.black.withValues(alpha: 0.62),
              shape: CircleBorder(
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                    Icons.file_download_outlined,
                    color: Colors.white,
                    size: 24,
                    semanticLabel: label,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed != null || loading ? 1.0 : 0.4,
        child: Material(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.file_download_outlined,
                      color: Colors.white,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.button.copyWith(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Zooms its child a little as the page is pulled down, from the middle.
/// Only the picture and video use it; the buttons over them stay full size.
class _Zoom extends StatelessWidget {
  const _Zoom({required this.pull, required this.child});

  final ValueListenable<double>? pull;
  final Widget child;

  /// Scale added per pixel pulled: a 160px pull zooms the picture 25%.
  static const double _perPx = 0.25 / 160;

  @override
  Widget build(BuildContext context) {
    final p = pull;
    if (p == null) return child;
    return ValueListenableBuilder<double>(
      valueListenable: p,
      builder: (context, pull, child) =>
          Transform.scale(scale: 1 + pull * _perPx, child: child),
      child: child,
    );
  }
}

/// The soft bottom edge of the banner.
///
/// It is drawn over the banner's CURRENT visible area, not inside the part that
/// scrolls away. While the banner shrinks the fade shrinks with it, so the
/// bottom edge of the picture (or playing trailer) is never a hard line.
/// Eight soft steps from clear to the page colour, fully solid before the very
/// bottom so no edge of the picture can show through.
class _HeroFade extends StatelessWidget {
  const _HeroFade({this.tint});

  /// The adaptive page colour, when that setting is on.
  final ValueListenable<Color?>? tint;

  static LinearGradient _gradient(Color page) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0.0, 0.14, 0.30, 0.46, 0.62, 0.78, 0.90, 1.0],
    colors: [
      for (final a in const [0.0, 0.04, 0.14, 0.34, 0.62, 0.86, 1.0, 1.0])
        page.withValues(alpha: a),
    ],
  );

  /// The fade, plus two solid rows of page colour at the very bottom. The
  /// picture's last pixel row can otherwise peek through as a faint line.
  static Widget _layer(Color page) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      DecoratedBox(decoration: BoxDecoration(gradient: _gradient(page))),
      // A soft shade across the top, like a status-bar scrim. Many trailers
      // carry their own black bars; this lets them melt into the top edge
      // instead of showing as a hard band behind the buttons.
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.3, 1.0],
            colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000)],
          ),
        ),
      ),
      // Two rows inside and two just past the banner's edge, so a row that is
      // only half covered by the picture can never show.
      Positioned(
        left: 0,
        right: 0,
        bottom: -2,
        height: 4,
        child: ColoredBox(color: page),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = tint;
    if (t == null) {
      return IgnorePointer(child: _layer(AppColors.bg));
    }
    return IgnorePointer(
      child: ValueListenableBuilder<Color?>(
        valueListenable: t,
        builder: (context, c, _) => TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: c ?? AppColors.bg),
          duration: detailAdaptiveColourDuration,
          curve: adaptiveColourCurve,
          builder: (context, page, _) => _layer(page ?? AppColors.bg),
        ),
      ),
    );
  }
}

/// The cover backdrop. A wide one in this tall hero is framed on where its
/// subject is rather than always the middle. The picture is never held back for
/// that (Detail opens over a preview showing the same picture, and a gap there
/// reads as a blink): it shows at once, framed from the cache when the focus is
/// known, and otherwise eases into its framing once that is worked out.
class _FocusedCover extends StatefulWidget {
  const _FocusedCover({
    required this.url,
    required this.headers,
    required this.tier,
  });

  final WebUrl url;
  final Map<String, String>? headers;
  final DetailImageTier tier;

  @override
  State<_FocusedCover> createState() => _FocusedCoverState();
}

class _FocusedCoverState extends State<_FocusedCover> {
  BackdropFocus? _focus;

  /// The hero's resting shape, kept from the first layout: the box grows and
  /// shrinks with a pull or a scroll, and neither the framing nor the decode
  /// size may follow that (a new size would decode the picture again).
  double _boxAspect = 0;
  int _decodeWidth = 0;
  int _decodeHeight = 0;

  /// True once any frame has shown. The blur placeholder is only for
  /// the first load; a later URL upgrade crossfades over the picture
  /// already on screen instead of covering it with blur.
  bool _hasShownFrame = false;

  @override
  void initState() {
    super.initState();
    _load(widget.url);
  }

  @override
  void didUpdateWidget(_FocusedCover old) {
    super.didUpdateWidget(old);
    if (old.tier != widget.tier) {
      // Poster fallback upgraded to a backdrop (or back): the decode
      // buckets differ, so the kept first-layout size would decode
      // the new tier at the old tier's width.
      _boxAspect = 0;
    }
    if (old.url != widget.url) _load(widget.url);
  }

  void _load(WebUrl url) {
    _focus = backdropFocusCached(url);
    if (_focus != null) return;
    backdropFocusFor(
      CachedNetworkImageProvider(
        url,
        headers: widget.headers,
        cacheManager: DetailImageCache.managerFor(widget.tier),
      ),
      key: url,
    ).then((focus) {
      if (!mounted || widget.url != url || focus == null) return;
      setState(() => _focus = focus);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (_boxAspect == 0 && c.maxHeight > 0) {
          _boxAspect = c.maxWidth / c.maxHeight;
          // Bucketed decode for this screen and tier, kept from the
          // first layout so pull/scroll never re-decodes at a new size.
          final decode = detailHeroDecodeSize(
            boxWidth: c.maxWidth,
            boxHeight: c.maxHeight,
            dpr: MediaQuery.devicePixelRatioOf(context),
            tier: widget.tier,
          );
          _decodeWidth = decode.width;
          _decodeHeight = decode.height;
        }
        final bias = _focus?.biasFor(_boxAspect) ?? 0.0;
        // Decoded to fit the hero in both directions, so a tall picture cannot
        // cost more than the hero itself needs.
        final image = ResizeImage(
          CachedNetworkImageProvider(
            widget.url,
            headers: widget.headers,
            cacheManager: DetailImageCache.managerFor(widget.tier),
          ),
          width: _decodeWidth,
          height: _decodeHeight,
          policy: ResizeImagePolicy.fit,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: AppColors.surface2),
            // The TMDB backdrop upgrade swaps the url in after the hero is
            // already showing AniList's banner — keep that on screen and
            // crossfade to the new one instead of dropping to the placeholder.
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(widget.url),
                tween: Tween<double>(end: bias),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder: (context, x, _) => Image(
                  image: image,
                  fit: BoxFit.cover,
                  alignment: Alignment(x, 0),
                  frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                    if (frame != null) _hasShownFrame = true;
                    if (wasSynchronouslyLoaded) return child;
                    if (frame == null && !_hasShownFrame) {
                      // First load: blurred tiny derivative in the
                      // hero's own geometry, not a flat colour block.
                      return DetailBlurPlaceholder(
                        url: widget.url,
                        tier: widget.tier,
                        headers: widget.headers,
                        alignment: Alignment(x, 0),
                      );
                    }
                    return AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      child: child,
                    );
                  },
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
