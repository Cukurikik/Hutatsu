// God-file ronde 4: bagian dari PlayerWatchPageState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import '../../core/theme/app_text.dart';
import '../../core/models/episode_filter.dart';
import 'episode_player_route.dart';
import 'in_app_mini_player.dart';
import 'seek_preview.dart';
import 'watch_page_info.dart';
import 'watch_page_motion.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_watch_page.dart';

extension PlayerWatchPageStateGestures on PlayerWatchPageState {
  void startPreview() {
    final src = widget.previewSource?.call();
    if (src == null) return;
    if (wpPreview?.uri != src.uri) {
      wpPreview?.dispose();
      wpPreview = SeekPreview(
        uri: src.uri,
        headers: src.headers,
        local: src.local,
      );
    }
  }
  GlobalKey rowKey(int index) => rowKeys.putIfAbsent(index, GlobalKey.new);
  void initStateBody() {
    scope.addDisposable(() => playingSub?.cancel());
    scope.addDisposable(() => frameSub?.cancel());
    scope.addDisposable(() => ambientSub?.cancel());
    settle = AnimationController.unbounded(vsync: this)
      ..addListener(() => minimize.value = settle.value.clamp(0.0, 1.0));
    widget.minimizeRequests?.addListener(minimizeByTap);
    if (widget.startMinimized) {
      restoreFrom = lastDockedRect;
      minimize.value = 1;
      minimizing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) finishMinimize(0);
      });
    }
    scroll = ScrollController()..addListener(fadeAmbient);
    frameUp = widget.firstFrameStream == null || widget.initialFirstFrame > 0;
    frameSub = widget.firstFrameStream?.listen((w) {
      if (!mounted || frameUp || (w ?? 0) <= 0) return;
      setState(() => frameUp = true);
    });
    if (widget.ambientEnabled) {
      ambientSub = widget.ambientFrameStream?.listen((bytes) {
        if (!mounted || bytes == null || bytes.isEmpty) return;
        unawaited(applyAmbientBytes(bytes));
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scrollToCurrent();
      if (widget.ambientEnabled) {
        sampledCover = null;
        unawaited(sampleCoverArt());
      }
    });
    playingSub = widget.playingStream.listen((p) {
      if (!mounted || p == playing) return;
      setState(() => playing = p);
      if (p) {
        armHide();
      } else {
        hideTimer?.cancel();
        setState(() => wpControlsVisible = true);
      }
    });
    armHide();
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollToCurrent());
  }
  /// Decodes one grab tiny and keeps its mood color. Decoding small keeps
  /// this cheap; a corrupt read never swaps the glow out.
  Future<void> applyAmbientBytes(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width;
      final h = img.height;
      img.dispose();
      if (data == null || !mounted) return;
      final c = ambientGlowColor(data, w, h);
      if (!mounted) return;
      // A near-black grab on top of an existing glow adds nothing — a
      // paused black frame must not paint the wash away.
      final lum = PlayerWatchPageState.luminance(c.top) + PlayerWatchPageState.luminance(c.bottom);
      if (lum < 28 && glowRev > 0) return;
      setState(() {
        glowTop = c.top;
        glowBottom = c.bottom;
        glowRev++;
      });
    } catch (_) {
      // Undecodable grab — keep the previous glow.
    }
  }
  /// Seeds the wash from the cover art so the page glows before (or without)
  /// any live frame. Runs once per cover; live frames always win afterwards.
  Future<void> sampleCoverArt() async {
    final cover = (widget.coverUrl ?? '').trim();
    if (cover.isEmpty || !mounted || sampledCover == cover) return;
    sampledCover = ImageUrl(cover);
    final revAtRequest = glowRev;
    try {
      final client = HttpClient();
      try {
        final req = await client.getUrl(Uri.parse(cover));
        widget.coverHeaders?.forEach(req.headers.set);
        final resp = await req.close().timeout(const Duration(seconds: 8));
        if (resp.statusCode != HttpStatus.ok) return;
        final bytes = await resp
            .fold<BytesBuilder>(BytesBuilder(), (b, d) => b..add(d))
            .then((b) => b.takeBytes());
        if (!mounted || widget.coverUrl != cover || glowRev != revAtRequest) {
          return;
        }
        await applyAmbientBytes(bytes);
      } finally {
        client.close();
      }
    } catch (_) {
      // Offline cover, bad headers — the page stays on plain black.
    }
  }
  void fadeAmbient() {
    ambientOpacity.value = (1 - scroll.offset / 180).clamp(0.0, 1.0);
  }
  /// Display order after the reverse toggle.
  List<WatchPageEpisode> get ordered =>
      reversed ? widget.episodes.reversed.toList() : widget.episodes;
  int get rangeCount => episodeRangeCount(ordered.length);
  /// Visible page: the current range slice of the display order.
  List<WatchPageEpisode> get paged {
    final d = ordered;
    if (d.length <= kEpisodeRangeChunk) return d;
    final s = episodeRangeSlice(range.clamp(0, rangeCount - 1), d.length);
    return d.sublist(s.start, s.end);
  }
  String rangeLabel(int i) {
    final s = episodeRangeSlice(i, ordered.length);
    return '${s.start + 1}\u2013${s.end}';
  }
  String fingerprint(List<WatchPageEpisode> eps) =>
      '${eps.length}:${eps.isEmpty ? -1 : eps.first.index}'
      ':${eps.isEmpty ? -1 : eps.last.index}';
  /// Materialize the target within its page before scrolling it into view.
  void revealEp(int realIndex, {bool force = false}) {
    if (!force && revealedIndex == realIndex) return;
    final at = ordered.indexWhere((e) => e.index == realIndex);
    if (at < 0) return;
    final want = at ~/ kEpisodeRangeChunk;
    if (want != range) setState(() => range = want);
    revealedIndex = realIndex;
    final request = ++revealRequest;
    void seek(int step) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || request != revealRequest || !scroll.hasClients) {
          return;
        }
        final ctx = rowKey(realIndex).currentContext;
        if (ctx != null) {
          unawaited(
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 250),
              alignment: 0.3,
            ),
          );
          return;
        }
        if (step > paged.length + 1) return;
        final position = scroll.position;
        final next = step == 0
            ? 0.0
            : (position.pixels + position.viewportDimension * 0.75).clamp(
                0.0,
                position.maxScrollExtent,
              );
        if (step > 0 && next == position.pixels) return;
        scroll.jumpTo(next);
        seek(step + 1);
        WidgetsBinding.instance.scheduleFrame();
      });
    }

    seek(0);
  }
  void scrollToCurrent() {
    final cur = ordered.where((e) => e.current);
    if (cur.isEmpty) return;
    revealEp(cur.first.index);
  }
  void armHide() {
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && playing) setState(() => wpControlsVisible = false);
    });
  }
  void poke() {
    if (wpControlsVisible) {
      hideTimer?.cancel();
      setState(() => wpControlsVisible = false);
    } else {
      setState(() => wpControlsVisible = true);
      if (playing) armHide();
    }
  }
  void flushVideoSeek() {
    videoSeekTimer?.cancel();
    final seconds = pendingVideoSeek;
    pendingVideoSeek = 0;
    if (mounted && !widget.loading && seconds != 0) {
      widget.onSeekBy?.call(Duration(seconds: seconds));
    }
  }
  void tapVideo(TapUpDetails details, double width) {
    if (widget.onSeekBy == null || widget.loading || !frameUp) {
      poke();
      return;
    }
    final side = details.localPosition.dx < width / 3
        ? -1
        : details.localPosition.dx > width * 2 / 3
        ? 1
        : 0;
    final repeated =
        side != 0 &&
        lastVideoTapSide == side &&
        (videoTapTimer?.isActive ?? false);
    videoTapTimer?.cancel();
    lastVideoTapSide = side;
    if (side == 0) {
      showAfterVideoTap = false;
      poke();
      return;
    }
    if (repeated) {
      showAfterVideoTap = false;
      if (videoSeekSide != side) {
        flushVideoSeek();
        videoSeekSeconds = 0;
      }
      videoSeekSide = side;
      videoSeekSeconds += widget.doubleTapSeconds;
      pendingVideoSeek += side * widget.doubleTapSeconds;
      videoSeekTimer?.cancel();
      videoSeekTimer = Timer(
        const Duration(milliseconds: 350),
        flushVideoSeek,
      );
      videoFeedbackTimer?.cancel();
      videoFeedbackTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) {
          setState(() {
            videoSeekSide = 0;
            videoSeekSeconds = 0;
          });
        }
      });
      setState(() {});
    } else {
      showAfterVideoTap = !wpControlsVisible;
      if (wpControlsVisible) poke();
    }
    videoTapTimer = Timer(const Duration(milliseconds: 280), () {
      lastVideoTapSide = 0;
      if (mounted && showAfterVideoTap && !wpControlsVisible) poke();
      showAfterVideoTap = false;
    });
  }
  void startSpeedHold() {
    if (widget.loading || !frameUp || widget.onHoldSpeedChanged == null) {
      return;
    }
    videoTapTimer?.cancel();
    lastVideoTapSide = 0;
    showAfterVideoTap = false;
    heldSpeedCallback = widget.onHoldSpeedChanged;
    heldSpeedCallback!(true);
    setState(() => holdingSpeed = true);
  }
  void endSpeedHold({bool rebuild = true}) {
    if (!holdingSpeed) return;
    holdingSpeed = false;
    heldSpeedCallback?.call(false);
    heldSpeedCallback = null;
    if (rebuild && mounted) setState(() {});
  }
  void cancelVideoGestures() {
    videoTapTimer?.cancel();
    videoSeekTimer?.cancel();
    videoFeedbackTimer?.cancel();
    lastVideoTapSide = 0;
    pendingVideoSeek = 0;
    videoSeekSide = 0;
    videoSeekSeconds = 0;
    showAfterVideoTap = false;
    endSpeedHold(rebuild: false);
  }
  Widget videoGestureLabel(String text, {bool speed = false}) => DecoratedBox(
    decoration: BoxDecoration(
      color: speed ? Colors.black.withValues(alpha: 0.5) : Colors.black54,
      borderRadius: BorderRadius.circular(speed ? 13 : 14),
    ),
    child: Padding(
      padding: speed
          ? const EdgeInsets.fromLTRB(10, 6, 12, 6)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (speed) ...[
            const Icon(
              Icons.fast_forward_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: AppText.caption.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: speed ? 13.5 : null,
              height: speed ? 1.1 : null,
              letterSpacing: speed ? 0.3 : null,
            ),
          ),
        ],
      ),
    ),
  );
  Widget buildBody(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final sideInset = widget.edgeToEdge ? 0.0 : 12.0;
    final w = size.width - padding.horizontal - 2 * sideInset;
    final videoH = (w * 9 / 16).clamp(0.0, size.height * 0.38);
    videoRect = Rect.fromLTWH(
      padding.left + sideInset,
      padding.top + 4,
      w,
      videoH,
    );
    dockRect =
        restoreFrom ??
        defaultDockRect(
          size,
          padding,
          rtl: Directionality.of(context) == TextDirection.rtl,
          keyboard: MediaQuery.viewInsetsOf(context).bottom,
        );
    return ValueListenableBuilder<double>(
      valueListenable: minimize,
      child: wpInfo(),
      builder: (context, p, info) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // The page's black fades away so the screen underneath shows.
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: 1 - p)),
              ),
            ),
            // Everything but the video fades out and slides away first.
            Opacity(
              opacity: (1 - p * 3).clamp(0.0, 1.0),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: padding.top + videoH + 4,
                    child: Stack(children: [ambientBackdrop()]),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        SizedBox(height: videoH + 4),
                        Expanded(
                          child: IgnorePointer(
                            ignoring: p > 0,
                            child: Transform.translate(
                              offset: Offset(0, p * 80),
                              child: info,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topLeft,
                child: morphing(
                  p,
                  padding,
                  sideInset,
                  wpVideo(videoH, sideInset),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  /// Moves the video card along a straight line to the mini player's spot,
  /// shrinking as it goes. [p] is the 0..1 progress of that move.
  Widget morphing(
    double p,
    EdgeInsets padding,
    double sideInset,
    Widget child,
  ) {
    // Always wrapped (identity at 0) so the video never remounts mid-drag.
    final scale = ui.lerpDouble(1, dockRect.width / videoRect.width, p)!;
    final at = Offset.lerp(videoRect.topLeft, dockRect.topLeft, p)!;
    // The box scales about its own top-left; the card sits (sideInset, 4)
    // inside it.
    final box = Offset(padding.left, padding.top);
    final shift = at - (box + Offset(sideInset, 4) * scale);
    return Transform.translate(
      offset: shift,
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        child: child,
      ),
    );
  }
  // ── Video ────────────────────────────────────────────────────────────────

  /// Both glows fade with scrolling; the lower one ends below Comments.
  Widget ambientBackdrop({bool belowVideo = false}) {
    if (!widget.ambientEnabled || glowRev <= 0) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: ValueListenableBuilder<double>(
          valueListenable: ambientOpacity,
          builder: (context, opacity, child) => Opacity(
            key: ValueKey(
              belowVideo ? 'ambient-info-opacity' : 'ambient-video-opacity',
            ),
            opacity: opacity,
            child: child,
          ),
          child: RepaintBoundary(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 900),
              child: SizedBox.expand(
                key: ValueKey<int>(glowRev),
                child: DecoratedBox(
                  key: ValueKey(belowVideo ? 'ambient-info' : 'ambient-video'),
                  decoration: BoxDecoration(
                    gradient: belowVideo
                        ? LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, 0.35, 1],
                            colors: [
                              glowBottom.withValues(alpha: 0.65),
                              glowBottom.withValues(alpha: 0.35),
                              glowBottom.withValues(alpha: 0),
                            ],
                          )
                        : RadialGradient(
                            center: Alignment.bottomCenter,
                            radius: 1.4,
                            colors: [
                              glowBottom.withValues(alpha: 0.65),
                              glowTop.withValues(alpha: 0.25),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  /// Transparent scrims keep the controls legible on bright frames.
  Widget wpVideo(double h, double sideInset) => GestureDetector(
    dragStartBehavior: DragStartBehavior.down,
    onVerticalDragStart: (details) {
      videoTapTimer?.cancel();
      videoSwipeStart = details.globalPosition;
      // Grabbing the card mid-spring hands control back to the finger.
      if (minimizing) settle.stop();
    },
    onVerticalDragUpdate: (details) {
      final movement = videoSwipeStart - details.globalPosition;
      final vertical = movement.dy.abs() > movement.dx.abs();
      final down = vertical && movement.dy < 0 && widget.onMinimize != null;
      rotationPull.value = vertical && movement.dy > 0 ? -movement.dy : 0;
      if (down) {
        setMinimizing(true);
        minimize.value = (-movement.dy / minimizeTravel).clamp(0.0, 1.0);
      } else if (minimizing) {
        minimize.value = 0;
      }
    },
    onVerticalDragCancel: () {
      rotationPull.value = 0;
      if (minimizing) finishMinimize(0);
    },
    onVerticalDragEnd: (details) {
      final movement = videoSwipeStart - details.globalPosition;
      rotationPull.value = 0;
      final vertical = movement.dy.abs() > movement.dx.abs();
      final velocity = details.primaryVelocity ?? 0;
      if (minimizing) {
        // Past a quarter of the way, or flicked down, it finishes; flicking
        // back up cancels even a long pull.
        final commit =
            velocity > 800 || (velocity > -800 && minimize.value >= .25);
        finishMinimize(commit ? velocity : velocity, commit: commit);
        return;
      }
      if (movement.dy.abs() < watchPageRotationSwipeDistance || !vertical) {
        return;
      }
      if (movement.dy > 0) widget.onFullscreen();
    },
    child: WatchPageRotationPreview(
      pull: rotationPull,
      child: videoCard(h, sideInset),
    ),
  );
  double get minimizeTravel => math.max(1.0, dockRect.top - videoRect.top);
  /// Lets the screen underneath show while the card is away from the top.
  void setMinimizing(bool value) {
    if (minimizing == value) return;
    minimizing = value;
    final route = ModalRoute.of(context);
    if (route is EpisodePlayerRoute) route.setSeeThrough(value);
  }
  /// Springs the morph to the mini player ([commit]) or back to full size.
  void finishMinimize(double velocity, {bool commit = false}) {
    final from = minimize.value;
    final target = commit ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      minimize.value = target;
      settled(commit);
      return;
    }
    settle.value = from;
    settle
        .animateWith(
          SpringSimulation(
            SpringDescription.withDampingRatio(
              mass: 1,
              stiffness: 320,
              ratio: 1,
            ),
            from,
            target,
            velocity / minimizeTravel,
          ),
        )
        .whenComplete(() {
          if (mounted) settled(commit);
        });
  }
}
