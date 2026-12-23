import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/trailer/trailer_service.dart';
import '../../core/ui/brand_loader.dart';

import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Fullscreen in-app trailer playback. Extracts a direct muxed stream for the
/// YouTube id (via [TrailerService.streamUrl]) and plays it natively with
/// media_kit — NO iframe, NO YouTube chrome (related videos / endscreen /
/// branding). Unmuted, with standard scrub/play-pause controls and a close
/// button. The id is resolved upstream by [TrailerService] (AniList for anime,
/// TMDB for movies/TV).
/// Test seams for [TrailerScreen]: resolve/open a trailer stream without
/// the extractor service or a native player.
typedef TrailerResolve = Future<String?> Function();
typedef TrailerResolveHd = Future<({String video, String audio})?> Function();
typedef TrailerOpen = Future<void> Function(String url);

class TrailerScreen extends StatefulWidget {
  const TrailerScreen({
    super.key,
    required this.videoId,
    this.loadTimeout = const Duration(seconds: 30),
    this.resolve,
    this.resolveHd,
    this.openStream,
    this.hdEnabled,
    this.stageBuilder,
  });
  final VideoId videoId;

  /// Deadline for resolving and for opening a stream. Extraction or open
  /// hanging past it lands on the failed state with Retry instead of a
  /// loading spinner forever. Injectable for tests.
  final Duration loadTimeout;
  final TrailerResolve? resolve;
  final TrailerResolveHd? resolveHd;
  final TrailerOpen? openStream;
  final bool? hdEnabled;
  final WidgetBuilder? stageBuilder;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  // Created lazily so a resolve failure (or a test seam) never needs a
  // native player at all.
  Player? _player;
  VideoController? _controller;
  Player get _ensurePlayer => _player ??= Player();
  VideoController get _ensureController =>
      _controller ??= VideoController(_ensurePlayer);

  // null = resolving; true = a stream is open; false = extraction failed.
  bool? _resolved;

  // Guards a stale attempt (Retry tapped, or the screen left) from
  // overwriting the state of the attempt that replaced it.
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _resolveAndOpen();
  }

  void _retry() {
    setState(() => _resolved = null);
    _resolveAndOpen();
  }

  Future<void> _resolveAndOpen() async {
    final attempt = ++_attempt;
    bool stale() => !mounted || attempt != _attempt;
    final svc = widget.resolve == null && widget.resolveHd == null
        ? sl<TrailerService>()
        : null;
    // HD path (opt-in): 1080p video + a separate audio stream attached as an
    // external track. Falls through to the light muxed stream if HD extraction
    // or playback setup fails, so the trailer still plays.
    final hdEnabled = widget.hdEnabled ?? sl<PlaybackPrefs>().trailerHd;
    if (hdEnabled) {
      try {
        final hd = await (widget.resolveHd ??
                () => svc!.streamUrlHd(YoutubeId(widget.videoId)))()
            .timeout(widget.loadTimeout);
        if (stale()) return;
        if (hd != null && await _openHd(hd)) return;
        if (stale()) return;
      } catch (_) {
        // HD extraction threw or hung past the deadline: fall through to
        // the muxed stream instead of spinning forever.
        if (stale()) return;
      }
    }
    try {
      final url = await (widget.resolve ??
              () => svc!.streamUrl(YoutubeId(widget.videoId), low: false))()
          .timeout(widget.loadTimeout);
      if (stale()) return;
      if (url == null || url.isEmpty) {
        setState(() => _resolved = false);
        return;
      }
      await (widget.openStream ??
              (u) => _ensurePlayer.open(Media(u)))(url)
          .timeout(widget.loadTimeout);
      if (stale()) return;
      setState(() => _resolved = true);
    } catch (_) {
      // Extractor threw, resolve/open hung past the deadline, or the
      // player refused the stream: honest failure with Retry, never a
      // permanent loading spinner or an unhandled async error.
      if (stale()) return;
      setState(() => _resolved = false);
    }
  }

  /// Opens a HD video stream and attaches its separate audio stream. Returns
  /// true on success; false lets the caller fall back to the muxed stream.
  ///
  /// 1080p comes only as adaptive streams, which YouTube throttles — sometimes
  /// to a dead stall. So we require *real* playback (the position advancing)
  /// within a deadline; if it doesn't start, we bail to the reliable 360p muxed
  /// stream rather than freeze on a spinner forever.
  Future<bool> _openHd(({String video, String audio}) hd) async {
    final open = widget.openStream;
    if (open != null) {
      try {
        await open(hd.video).timeout(widget.loadTimeout);
        if (!mounted) return true;
        setState(() => _resolved = true);
        return true;
      } catch (_) {
        return false;
      }
    }
    try {
      Future<void> setup() async {
        await _ensurePlayer.open(Media(hd.video)); // unmuted, autoplay
        final p = _ensurePlayer.platform;
        if (p is NativePlayer) {
          // mpv: load the audio-only stream as an external track and select it.
          try {
            await p.command(['audio-add', hd.audio, 'select']);
          } catch (_) {/* audio failing shouldn't sink the HD attempt */}
        }
        // Throttled 1080p stalls here — position never leaves zero.
        await _ensurePlayer.stream.position.firstWhere((pos) => pos > Duration.zero);
      }

      await setup().timeout(const Duration(seconds: 8));
      if (!mounted) return true;
      setState(() => _resolved = true);
      return true;
    } catch (_) {
      return false; // stalled/failed → caller falls back to 360p muxed
    }
  }

  @override
  void dispose() {
    _attempt++;
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(child: _content()),
            // Close button over the top-left.
            Positioned(
              top: 4,
              left: 4,
              child: Material(
                color: Colors.black.withValues(alpha: 0.45),
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textPrimary,
                  ),
                  tooltip: context.l10n.close,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    switch (_resolved) {
      case null:
        return BrandLoader(label: context.l10n.loadingTrailer);
      case false:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.movie_filter_outlined,
              color: AppColors.textSecondary,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(context.l10n.trailerUnavailable, style: AppText.body),
            const SizedBox(height: 16),
            TextButton(
              key: const ValueKey('trailer-retry'),
              onPressed: _retry,
              child: Text(context.l10n.retry),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(context.l10n.close),
            ),
          ],
        );
      case true:
        // Standard adaptive controls (scrub / play-pause) over a 16:9 stage;
        // landscape-friendly. NO YouTube chrome.
        final stage = widget.stageBuilder;
        if (stage != null) return stage(context);
        return AspectRatio(
          aspectRatio: 16 / 9,
          child: Video(
            controller: _ensureController,
            controls: AdaptiveVideoControls,
            fit: BoxFit.contain,
          ),
        );
    }
  }
}
