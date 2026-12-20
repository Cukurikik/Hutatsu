// ignore_for_file: close_sinks, cancel_subscriptions -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import '../../core/lifecycle/disposable_scope.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'seek_preview.dart';
import 'watch_page_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_watch_gestures.dart';
import 'player_watch_video.dart';
export 'player_watch_gestures.dart' show PlayerWatchPageStateGestures;
export 'player_watch_video.dart' show PlayerWatchPageStateVideo;
export 'player_watch_episodes.dart' show PlayerWatchPageStateEpisodes;
export 'player_watch_button.dart' show WatchPlayerButton;

/// Portrait watch page: the stable video surface on top, episode info below.
///
/// Owns NO playback decisions. Everything arrives as immutable data plus
/// callbacks; position ticks rebuild only the seek row, never the info below.
class PlayerWatchPage extends StatefulWidget {
  const PlayerWatchPage({
    super.key,
    required this.video,
    this.skipOverlay,
    this.nextUpOverlay,
    this.edgeToEdge = false,
    required this.header,
    this.coverHeaders,
    this.loading = false,
    this.loadingStatus,
    this.bufferingStream,
    this.initialBuffering = false,
    this.firstFrameStream,
    this.initialFirstFrame = 0,
    this.ambientFrameStream,
    this.ambientEnabled = true,
    required this.positionStream,
    required this.durationStream,
    required this.playingStream,
    required this.initialPlaying,
    required this.initialPosition,
    required this.initialDuration,
    required this.hasPrevious,
    this.nextThumb,
    this.nextLabel,
    this.nextTitle,
    required this.autoplay,
    required this.episodes,
    this.seasons,
    this.selectedSeason,
    this.onSelectSeason,
    this.serverName,
    this.coverUrl,
    required this.onTogglePlay,
    required this.onSeek,
    this.loadingOverlay,
    this.previewSource,
    this.onSeekBy,
    this.doubleTapSeconds = 10,
    this.onHoldSpeedChanged,
    required this.onPrevious,
    required this.onNext,
    required this.onFullscreen,
    this.onMinimize,
    this.startMinimized = false,
    this.minimizeRequests,
    required this.onBack,
    required this.onServer,
    required this.onAudio,
    required this.onSubtitles,
    required this.onMore,
    required this.onOpenEpisode,
    this.onSetWatched,
    this.onPlayMirror,
    this.downloadButton,
    this.isEpisodeWatched,
    required this.onComments,
    required this.onAutoplayChanged,
    this.isMovie = false,
  });

  /// Uses movie wording while retaining the playable rows and their actions.
  final bool isMovie;

  /// The one video surface, built by the parent. This page only sizes it.
  final Widget video;
  final Widget Function(bool controlsVisible)? skipOverlay;

  /// The Up Next pill, bottom-left over the video (null or empty most of the time).
  final Widget Function(bool controlsVisible)? nextUpOverlay;
  final bool edgeToEdge;
  final WatchPageHeader header;
  final Map<String, String>? coverHeaders;

  /// A resolve is in flight (episode switch or first load). The page stays —
  /// the spinner sits on the mini player instead of a black loader screen.
  final bool loading;
  final String? loadingStatus;
  final Stream<bool>? bufferingStream;
  final bool initialBuffering;

  /// First-frame signal (player width; null = latch off). While no frame has
  /// decoded, the startup artwork takes the place of transport controls.
  final Stream<int?>? firstFrameStream;
  final int initialFirstFrame;

  /// Live video frame for the ambient glow (see [ambientBackdrop]). Null
  /// stream = still art only.
  final Stream<Uint8List?>? ambientFrameStream;

  /// Off hides the glow entirely (also skips the cover-art sample below) —
  /// the "Ambient player screen" setting.
  final bool ambientEnabled;
  final Stream<Duration> positionStream;
  final Stream<Duration?> durationStream;
  final Stream<bool> playingStream;
  final bool initialPlaying;

  /// Last known values at handoff. The streams below don't replay, so without
  /// these a layout switch reads 00:00 until the next tick — or forever when
  /// paused.
  final Duration initialPosition;
  final Duration initialDuration;

  final bool hasPrevious;
  final ImageUrl? nextThumb;
  final String? nextLabel;
  final String? nextTitle;
  final bool autoplay;
  final List<WatchPageEpisode> episodes;

  /// Season chips above the list (detail-screen parity). Null/<=1 season
  /// hides the row; tapping filters the list in place, identity intact.
  final List<int>? seasons;
  final int? selectedSeason;
  final ValueChanged<int?>? onSelectSeason;

  final String? serverName;
  final ImageUrl? coverUrl;

  final VoidCallback onTogglePlay;
  final ValueChanged<Duration> onSeek;

  /// Startup loader (backdrop, logo, status) drawn over the video until its
  /// first frame lands.
  final Widget? loadingOverlay;

  /// Where scrub-preview frames come from; null when this source can't be
  /// previewed (TV, iOS, no url).
  final ({ResourceUri uri, Map<String, String>? headers, bool local})? Function()?
  previewSource;
  final ValueChanged<Duration>? onSeekBy;
  final int doubleTapSeconds;
  final ValueChanged<bool>? onHoldSpeedChanged;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onFullscreen;
  final VoidCallback? onMinimize;

  /// Opens already sitting in the mini player's spot and animates to full
  /// size, as when the mini player is tapped open.
  final bool startMinimized;

  /// Notifies when something outside (system back) wants the page to
  /// minimize with the same morph as the back chevron.
  final Listenable? minimizeRequests;
  final VoidCallback onBack;
  final VoidCallback onServer;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback onMore;
  final ValueChanged<int> onOpenEpisode;
  final void Function(int, bool)? onSetWatched;
  final ValueChanged<int>? onPlayMirror;
  final Widget Function(WatchPageEpisode)? downloadButton;
  final bool Function(int)? isEpisodeWatched;
  final VoidCallback onComments;
  final ValueChanged<bool> onAutoplayChanged;

  @override
  State<PlayerWatchPage> createState() => PlayerWatchPageState();
}
enum WatchEpisodeAction { reverse, autoplay }
enum WatchRowAction { watched, mirror }
class PlayerWatchPageState extends State<PlayerWatchPage>
    with SingleTickerProviderStateMixin {
  // Subscription yang dipasang sekali di initState; scope membaca field
  // saat dispose, urutan cancel persis seperti daftar manual sebelumnya.
  final scope = DisposableScope(order: DisposableOrder.fifo);
  // Penerusan member protected State agar extension di library terpisah
  // bisa mengaksesnya (god-file ronde 4); perilaku identik.
  @override
  BuildContext get context { final c = super.context; return c; }

  @override
  bool get mounted { final m = super.mounted; return m; }

  @override
  PlayerWatchPage get widget { final w = super.widget; return w; }

  @override
  void setState(void Function() fn) => super.setState(fn);

  bool wpControlsVisible = true;
  bool expanded = false;
  Timer? videoTapTimer;
  Offset videoSwipeStart = Offset.zero;
  final rotationPull = ValueNotifier(0.0);
  /// 0 = full watch page, 1 = sitting in the mini player's spot. The finger
  /// drives it while pulling down; a spring finishes or reverses the move.
  final minimize = ValueNotifier(0.0);
  late final AnimationController settle;
  Rect videoRect = Rect.zero;
  Rect dockRect = Rect.zero;
  bool minimizing = false;
  Rect? restoreFrom;
  Timer? videoSeekTimer;
  Timer? videoFeedbackTimer;
  int lastVideoTapSide = 0;
  int pendingVideoSeek = 0;
  int videoSeekSide = 0;
  int videoSeekSeconds = 0;
  bool showAfterVideoTap = false;
  bool holdingSpeed = false;
  ValueChanged<bool>? heldSpeedCallback;
  late bool playing = widget.initialPlaying;
  StreamSubscription<bool>? playingSub;
  Timer? hideTimer;
  // Held locally while the finger is down, so the thumb follows it instead of
  // snapping back to the 4Hz sampled position (that was the lag), and so we
  // seek once on release rather than flooding mpv on every move.
  double? dragMs;
  SeekPreview? wpPreview;
  late final ScrollController scroll;
  final ValueNotifier<double> ambientOpacity = ValueNotifier(1);
  // House pattern (see PlayerSeekBar): the raw position stream fires ~once
  // per decoded frame, so a StreamBuilder on it rebuilds 60×/s. Sample to
  // ~4Hz — invisible for a creeping thumb, and scrubbing stays smooth
  // because it runs off the finger via onSeek, not this stream.
  // ponytail: same 250ms bucket the fixed seekbar uses, no new machinery.
  late final Stream<Duration> sampledPosition = widget.positionStream
      .map((p) => Duration(milliseconds: (p.inMilliseconds ~/ 250) * 250))
      .distinct()
      // Broadcast: the subtree can remount (miniplayer switches) and re-listen.
      .asBroadcastStream();
  /// Row keys by real episode index, so scroll-to-current and jump land
  /// on the right row in list and grid alike.
  final Map<int, GlobalKey> rowKeys = {};
  String lastFingerprint = '';
  /// Display state (season comes from the parent): range page, reversed
  /// order, grid vs list. All presentational — tapped rows always carry the
  /// real episode index, so playback never sees this.
  int range = 0;
  bool reversed = false;
  bool grid = false;
  late bool frameUp;
  StreamSubscription<int?>? frameSub;
  StreamSubscription<Uint8List?>? ambientSub;
  /// The wash colors sampled from the latest frame (or cover).
  Color glowTop = Colors.black;
  Color glowBottom = Colors.black;
  /// Bumps per accepted frame so the crossfade always has a new key.
  int glowRev = 0;
  @override
  void initState() {
    super.initState();
    initStateBody();
  }
  @override
  void dispose() {
    cancelVideoGestures();
    hideTimer?.cancel();
    scope.dispose();
    wpPreview?.dispose();
    scroll.dispose();
    ambientOpacity.dispose();
    rotationPull.dispose();
    widget.minimizeRequests?.removeListener(minimizeByTap);
    settle.dispose();
    minimize.dispose();
    super.dispose();
  }
  ImageUrl? sampledCover;
  static int luminance(Color c) =>
      ((c.r * 255).round() + (c.g * 255).round() + (c.b * 255).round()) ~/ 3;
  int? revealedIndex;
  int revealRequest = 0;
  @override
  void didUpdateWidget(PlayerWatchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((!oldWidget.loading && widget.loading) ||
        oldWidget.header.title != widget.header.title ||
        oldWidget.header.subtitle != widget.header.subtitle ||
        (oldWidget.onHoldSpeedChanged != null &&
            widget.onHoldSpeedChanged == null)) {
      cancelVideoGestures();
    }
    if (fingerprint(widget.episodes) != lastFingerprint) {
      lastFingerprint = fingerprint(widget.episodes);
      revealedIndex = null;
      revealRequest++;
    }
    scrollToCurrent();
    if (widget.coverUrl != oldWidget.coverUrl) {
      sampledCover = null;
      unawaited(sampleCoverArt());
    }
  }
  @override
  Widget build(BuildContext context) => buildBody(context);
}
