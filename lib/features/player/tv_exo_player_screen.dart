import 'dart:async';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/skip_service.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/playback/tv_playback_tracker.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/lifecycle/disposable_scope.dart';
import 'tv_exo_controller.dart';
import 'tv_progressive_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_exo_load.dart';
import 'tv_exo_keys.dart';
import 'tv_exo_build.dart';
export 'tv_exo_load.dart' show TvExoPlayerScreenStateLoad;
export 'tv_exo_menu.dart' show TvExoPlayerScreenStateMenu;
export 'tv_exo_keys.dart' show TvExoPlayerScreenStateKeys;
export 'tv_exo_build.dart' show TvExoPlayerScreenStateBuild;
export 'tv_exo_controls.dart' show TvExoPlayerScreenStateControls;

/// TV ExoPlayer player (SP1a core: play/pause, D-pad seek, resume, next/prev).
/// Constructor mirrors PlayerScreen so the SP1d router can swap it in unchanged.
/// Reached only behind the EXO_SPIKE dev flag until SP1d.
class TvExoPlayerScreen extends StatefulWidget {
  const TvExoPlayerScreen({
    super.key,
    required this.sourceId,
    required this.resume,
    required this.resolveSources,
    this.pollSources,
    this.episodes = const [],
    this.startIndex = 0,
    this.showUrl,
    this.showTitle,
    this.cover,
    this.coverHeaders,
    this.category = 'sub',
    this.availableCategories = const [],
    this.malId,
    this.scrobbleTitle,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.showGenres = const [],
    this.showIsAdult = false,
  });

  final SourceId sourceId;
  final ResumeStore resume;
  final Future<List<VideoSource>> Function(EpisodeUrl episodeUrl) resolveSources;
  final Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? pollSources;
  final List<Episode> episodes;
  final int startIndex;
  final ShowUrl? showUrl;
  final String? showTitle;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;
  final String category;

  /// Categories the show actually offers ('sub'/'dub'), from the detail's
  /// sub/dub counts. Drives the Version toggle even when the current stream
  /// pool only resolved one kind (separate sub/dub episode lists).
  final List<String> availableCategories;
  final MalId? malId;
  final String? scrobbleTitle;
  final TmdbId? tmdbId;
  final bool tmdbIsTv;
  final ImdbId? imdbId;

  /// Catalogue genres / adult flag for the danmaku proven-safe gate.
  /// Empty/false (the default) is NOT proven safe: danmaku then needs
  /// the 18+ toggle, exactly like an unknown title on the phone.
  final List<String> showGenres;
  final bool showIsAdult;

  @override
  State<TvExoPlayerScreen> createState() => TvExoPlayerScreenState();
}
class TvExoPlayerScreenState extends State<TvExoPlayerScreen> {
  // Timer yang dibuat ulang selama hidup layar; scope membaca field saat
  // dispose, urutan cancel persis seperti daftar manual sebelumnya.
  final scope = DisposableScope(order: DisposableOrder.fifo);
  // Penerusan member protected State agar extension di library terpisah
  // bisa mengaksesnya (god-file ronde 4); perilaku identik.
  @override
  BuildContext get context { final c = super.context; return c; }

  @override
  bool get mounted { final m = super.mounted; return m; }

  @override
  TvExoPlayerScreen get widget { final w = super.widget; return w; }

  @override
  void setState(void Function() fn) => super.setState(fn);

  TvExoController? teC;
  // Mutable so a Sub/Dub switch can swap in the other category's episode list
  // (providers that ship separate lists per language). Seeded from the widget.
  late List<Episode> teEpisodes;
  int teIndex = 0;
  bool episodesEnriched = false;
  bool resolvingEpisode = false;
  bool resumeSeeked = false;
  String? error;
  int lastSavedMs = 0;
  int discordLastPos = 0;
  Timer? discordPauseTimer;
  bool discordPaused = false;
  final dio = NetworkClientProfile.unbounded.create();
  late String teCategory;
  late final sourceLookup = TvProgressiveSources(
    (url, _) => Stream.fromFuture(widget.resolveSources(EpisodeUrl(url))),
    poll: (url, _) => widget.pollSources!(EpisodeUrl(url)),
  );
  List<VideoSource> teSources = const [];
  VideoSource? activeSource;
  List<HlsVariant> qualities = const [];
  HlsVariant? activeQuality;
 // null = Auto
  int? seekTargetMs;
 // one-shot seek on next ready (resume OR source switch)
  bool menuOpen = false;
  /// Drill-in stack for the Settings side panel. Empty = root "Settings" page.
  final List<TvSettingsPage> menuStack = [];
  /// When true, the right-side panel is the Speed picker (opened from speed pill).
  bool speedMenuOpen = false;
  double speed = 1.0;
  // Focus for the player root (D-pad controls) and the up-next card. Overlays
  // (menu / search / up-next) must explicitly grab focus and hand it back here,
  // because the root Focus holds focus and `autofocus` can't steal it.
  final rootFocus = FocusNode(debugLabel: 'tvExoRoot');
  final upNextFocus = FocusNode(debugLabel: 'tvExoUpNext');
  Timer? menuHideTimer;
 // auto-hide the track menu after inactivity

  // Netflix-style focusable control row (Episodes / Audio & Subs / Next). Nodes
  // are persisted so ◀▶ moves deterministically and ▼ can drop focus into the
  // row from the root; while a row button holds focus the 5s auto-hide is
  // paused so the buttons can't vanish under the user.
  final List<FocusNode> rowFocusNodes = List.generate(
    4,
    (i) => FocusNode(debugLabel: 'tvExoRow$i'),
  );
  bool controlRowFocused = false;

  // Danmaku overlay feeds: the Exo controller exposes ValueNotifiers,
  // the shared overlay takes streams. Forwarded in onViewCreated;
  // broadcast so a remounted overlay can resubscribe.
  final danmakuPosition = StreamController<Duration>.broadcast();
  final danmakuPlaying = StreamController<bool>.broadcast();
  bool episodesOpen = false;
 // the episode-picker overlay
  int teEpisodeRangeIndex = 0;
 // 50-ep chunk in the picker
  // Its own scope so the picker can grab D-pad focus off the root (the root
  // holds focus and a child's autofocus can't steal it — same reason the track
  // menu uses a scope).
  final episodesScope = FocusScopeNode(debugLabel: 'tvExoEpisodes');
  final selectedRangeFocus = FocusNode(debugLabel: 'tvExoSelectedRange');
  final currentEpisodeFocus = FocusNode(debugLabel: 'tvExoCurrentEpisode');
  bool subApplied = false;
 // one-shot preferred-language per (re)load
  bool subDownloadTried = false;
 // one auto-download attempt per episode
  final subDownloads = <TvSubtitleConfig>[];
 // sourced-in during playback
  String? stagedFontPath;
  String stagedFontFamily = '';
  List<SubtitleSearchResult>? searchResults;
  List<SkipInterval> teSkips = const [];
  bool skipsFetched = false;
  /// Interval starts (ms) already auto-skipped for the current episode.
  final Set<int> autoSkipped = <int>{};
  late final TvPlaybackTracker tracker;
  TorrentId? torrentId;
  String? torrentPhase;
 // non-null while a torrent is resolving
  int loadGen = 0;
 // bumped per open; guards stale async torrent resolves
  int? upNextCountdown;
  Timer? upNextTimer;
  bool controlsVisible = true;
 // bottom controls; auto-hide after inactivity
  Timer? controlsHideTimer;
  /// Touch-dragging the seek slider — keep chrome up and drive the thumb locally.
  bool scrubbing = false;
  int? scrubMs;
  bool holdingSpeed = false;
 // D-pad RIGHT held → temporary 2× (YouTube-style)

  /// Filler episode NUMBERS from Tenrai (same as phone player). Empty until
  /// fetched / for non-anime. Drives auto-skip and FILLER badges.
  final ValueNotifier<Set<int>> teFillerEps = ValueNotifier(const {});
  // One remote Back press can arrive TWICE: the overlay's key handler closes
  // it on key-DOWN, then the press still falls through as a route pop, whose
  // ladder — seeing the overlay already closed — would eat the NEXT rung and
  // hide the controls too (menu closes AND controls vanish in one press; with
  // video black that reads as "the app went blank"). Stamp overlay closes and
  // ignore the controls-hide rung briefly after one.
  int lastOverlayCloseMs = 0;
  /// Whether the current Back press already did its one action on key-DOWN
  /// (hide controls / overlay just closed). When false, the press's key-UP
  /// performs the exit pop — see the goBack rung in [onKey].
  bool backPressConsumed = true;
  @override
  void initState() {
    super.initState();
    scope.addDisposable(() => menuHideTimer?.cancel());
    scope.addDisposable(() => controlsHideTimer?.cancel());
    scope.addDisposable(() => discordPauseTimer?.cancel());
    // cancel directly — cancelUpNext setStates/refocuses
    scope.addDisposable(() => upNextTimer?.cancel());
    teEpisodes = widget.episodes;
    teIndex = teEpisodes.isEmpty
        ? 0
        : widget.startIndex.clamp(0, teEpisodes.length - 1);
    teCategory = widget.category;
    tracker = TvPlaybackTracker(
      malId: widget.malId,
      scrobbleTitle: widget.scrobbleTitle,
      tmdbId: widget.tmdbId,
      tmdbIsTv: widget.tmdbIsTv,
      imdbId: widget.imdbId,
    );
    // Keep the screen awake during playback (mirrors the phone player) so TV
    // devices don't drop into a screensaver/daydream mid-episode. Gated by the
    // same user pref; released in dispose().
    if (sl<PlaybackPrefs>().keepScreenOn) WakelockPlus.enable();
    ensureFiller();
  }
  bool loadErrorDialogOpen = false;
  /// The rendition the user pinned, or null while ExoPlayer is adapting freely.
  TrackId? activeVideoTrackId;
  @override
  void dispose() {
    disposeBody();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => buildBody(context);
}
/// Drill-in pages for the Flutter TV Settings side panel.
enum TvSettingsPage {
  root,
  servers,
  quality,
  audio,
  subs,
  captionStyle,
  captionSize,
  captionColor,
  captionEdge,
  captionBg,
  captionFont,
  captionPos,
  volume,
}
