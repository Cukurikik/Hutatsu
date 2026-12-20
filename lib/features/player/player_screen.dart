// ignore_for_file: close_sinks, cancel_subscriptions -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:floating/floating.dart';
import '../../core/di/injector.dart';
import 'phone_playback_launch.dart';
import 'player_engine_fallback.dart';
import '../../core/playback/playback_prefs.dart';
import 'player_lifecycle.dart';
import '../../core/models/episode.dart';
import '../../core/models/film.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/stremio/stremio_stream_mapping.dart';
import '../../core/playback/parental_guide_service.dart';
import '../../core/playback/watch_history.dart';
import '../../core/cast/cast_controller.dart';
import 'player_dart_cast_panel.dart';
import '../../core/cast/presentation_session.dart';
import '../watch_together/watch_together_controller.dart';
import '../../core/app_mode.dart';
import '../companion/remote_session.dart';
import 'player_controller.dart';
import 'gesture_math.dart';
import 'shader_presets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen_start.dart';
import 'player_screen_session.dart';
import 'player_screen_build.dart';
import 'player_screen_helpers.dart';
import 'player_screen_host.dart';
import 'player_screen_remote.dart';
export 'player_screen_start.dart' show PlayerScreenStateStart;
export 'player_screen_cast_pip.dart' show PlayerScreenStateCastPip;
export 'player_screen_session.dart' show PlayerScreenStateSession;
export 'player_screen_gestures.dart' show PlayerScreenStateGestures;
export 'player_screen_watch.dart' show PlayerScreenStateWatch;
export 'player_screen_sheets.dart' show PlayerScreenStateSheets;
export 'player_screen_loading.dart' show PlayerScreenStateLoading;
export 'player_screen_build.dart' show PlayerScreenStateBuild;
export 'player_screen_scaffold.dart' show PlayerScreenStateScaffold;
export 'player_screen_helpers.dart' show kHeaderForwardingPlayers, headerGatedButPlayerCant, rotationPresentation, initialPresentation, isLocalStreamUrl, isDashUrl, rateToRestoreAfterHold;
export 'player_seek_bar.dart' show PlayerSeekBar;
export 'player_controls_widgets.dart' show PlayerSegmentSkipButton;
export 'player_episodes_panel.dart' show stripEpisodePrefix;
export 'player_controls_overlay_bars.dart' show ControlsOverlayBars;
export 'player_sheets_audio.dart' show AudioSubsFocus, audioSubsColumns;
export 'player_sheets_online.dart' show showTranslateLanguageSheet, showOnlineSubtitleSheet, openSubtitleStyleSheet;

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.sourceId,
    required this.resume,
    required this.resolveSources,
    this.resolveDownloadedSources,
    this.localOnly = false,
    this.pollSources,
    this.episodes = const [],
    this.startIndex = 0,
    this.episodesResolver,
    this.resumeEpisodeId,
    this.resumeEpisodeNumber,
    this.resumePosition = Duration.zero,
    this.history,
    this.showTitle,
    this.showGenres = const [],
    this.showIsAdult = false,
    this.showDescription,
    this.cover,
    this.coverHeaders,
    this.loadingLogo,
    this.loadingBackdrop,
    this.showUrl,
    this.downloadShowId,
    this.category,
    this.malId,
    this.scrobbleTitle,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.peek = false,
    this.availableCategories = const [],
    this.joinRoomCode,
    this.playerOverride,
    this.initialSource,
    this.engineFallback,
    this.onEngineChange,
    this.engineRecovery = false,
    bool? isMovie,
  }) : psIsMovie = isMovie;

  /// A mirror picked from the episode list's long-press menu, opened instead
  /// of the adaptive default. One-shot: the cubit clears it after the first
  /// episode so nothing later is affected.
  final VideoSource? initialSource;
  final PlayerEngineFallback? engineFallback;
  final void Function(PlaybackEngine, PhonePlaybackFailure, Future<void>)?
  onEngineChange;
  final bool engineRecovery;

  /// Uses movie wording without changing the playable entries.
  final bool? psIsMovie;
  bool get isMovie =>
      psIsMovie ??
      isFilmContent(
        episodes: episodes,
        showTitle: showTitle,
        tmdbId: tmdbId,
        tmdbIsTv: tmdbIsTv,
        zmUrl: WebUrl.fromNullable(showUrl),
      );

  /// Set by the episode list's long-press sheet: play this one episode here,
  /// ignoring the Settings default. Empty string means the built-in player
  /// even when an external one is configured. Null keeps today's behaviour of
  /// reading [PlaybackPrefs.externalPlayerPackage].
  final String? playerOverride;

  final ShowId? downloadShowId;
  final SourceId sourceId;
  final ResumeStore resume;
  final Future<List<VideoSource>> Function(EpisodeUrl episodeUrl) resolveSources;

  /// Resolves a finished local download for an episode, if one exists.
  /// Checked before Z-mode's progressive online resolver.
  final Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
  resolveDownloadedSources;

  /// A Downloads-screen session must never substitute an online stream if its
  /// local file disappears between the tile check and player startup.
  final bool localOnly;

  /// Optional reader for links that finish resolving AFTER [resolveSources]
  /// returned. That call comes back on the first usable link so playback starts
  /// quickly, while the rest keep resolving natively instead of being cancelled;
  /// this is how the Sources sheet ends up complete without anything having
  /// waited. Null keeps the previous behaviour exactly.
  final Future<({List<VideoSource> sources, bool done})> Function(
    EpisodeUrl episodeUrl,
  )?
  pollSources;

  /// Either pass [episodes] directly, or an [episodesResolver] that the player
  /// awaits behind its branded loader (so navigation is instant — no blocking
  /// spinner before pushing). [resumeEpisodeId] picks the start index once
  /// resolved.
  final List<Episode> episodes;
  final int startIndex;
  final Future<List<Episode>> Function()? episodesResolver;
  final EpisodeId? resumeEpisodeId;

  /// Episode number of the entry being resumed, used to re-find the episode
  /// when [resumeEpisodeId] no longer matches (a provider regenerated the
  /// opaque episode id between sessions).
  final double? resumeEpisodeNumber;

  /// Position the Continue Watching entry recorded — a reliable fallback when
  /// the per-episode ResumeStore key no longer matches. Zero (the default) for
  /// fresh plays, which fall back to the normal ResumeStore lookup.
  final Duration resumePosition;

  // Optional show-context threaded into history (Continue Watching feed).
  final WatchHistory? history;
  final String? showTitle;

  /// Genre/adult evidence for the Live Activity proven-safe gate
  /// (ronde 72). Empty/false when the entry point has no such data —
  /// unknown stays generic on the Lock Screen, never guessed.
  final List<String> showGenres;
  final bool showIsAdult;
  final String? showDescription;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;
  final ImageUrl? loadingLogo;
  final ImageUrl? loadingBackdrop;
  final ShowUrl? showUrl;
  final String? category;

  /// MyAnimeList id (anime) for AniList auto-scrobble. Null = no scrobbling.
  final MalId? malId;

  /// Anime title used to resolve the AniList entry when [malId] is absent.
  /// Non-null only for anime.
  final String? scrobbleTitle;

  /// TMDB id (movies/series) for Simkl tracking; [tmdbIsTv] selects namespace.
  final TmdbId? tmdbId;
  final bool tmdbIsTv;

  /// Opened just to look, not as the current place — nothing is persisted.
  /// Passed straight through to the cubit, which owns every write.
  final bool peek;

  /// IMDb id (movies/series) for Simkl tracking when no TMDB id is exposed.
  final ImdbId? imdbId;

  /// Sub/Dub categories this title offers. When length <= 1 the player hides
  /// the Version (Sub/Dub) section. Switching re-resolves the current episode
  /// in the chosen language (see [PlayerCubit.switchCategory]).
  final List<String> availableCategories;

  /// When non-null the player auto-joins this Watch Together room code after
  /// the session is wired. Used by the Join-from-anywhere flow in the sheet.
  final String? joinRoomCode;

  /// Whether a launch with these fields goes to the paired TV ('Play on TV')
  /// instead of playing here: a phone with remote mode on and a live TV
  /// connection, and not a local or shared file (a 'local:' source), a
  /// downloaded/offline episode ([localOnly] or [downloaded]), an explicit
  /// mirror ([initialSource]) or player ([playerOverride]) choice, or a Watch
  /// Together launch (a room code to join, or already in a room as host or
  /// viewer). Those always play on the phone, as does every launch while no
  /// TV is connected. Shared with the detail screen so its link sheets step
  /// aside exactly when this screen sends the play to the TV.
  static bool sendsToTv({
    required SourceId sourceId,
    String? joinRoomCode,
    bool localOnly = false,
    bool downloaded = false,
    VideoSource? initialSource,
    String? playerOverride,
  }) =>
      (Platform.isAndroid || Platform.isIOS) &&
      !sl<AppMode>().isTv &&
      RemoteSession.instance.remoteMode &&
      RemoteSession.instance.connected &&
      initialSource == null &&
      playerOverride == null &&
      !sourceId.startsWith('local:') &&
      !localOnly &&
      !downloaded &&
      joinRoomCode == null &&
      sl<WatchTogetherController>().room == null;

  @override
  // Recovery keeps a stable host while replacing only the player session.
  // ignore: no_logic_in_create_state
  State<PlayerScreen> createState() {
    final preferred = stremioPlayerPackage(
      sourceId,
      initialSource,
      playerOverride ?? sl<PlaybackPrefs>().externalPlayerPackage,
    );
    // Not gated on autoPlayerFallback: a torrent must yield native→mpv even
    // with the toggle off (see tryOtherPlayer), and only this host actually
    // performs the swap via onEngineChange. Without it that handoff silently
    // no-ops — the native player closes and nothing replaces it.
    if (engineFallback == null &&
        Platform.isAndroid &&
        !sl<AppMode>().isTv &&
        (preferred.isEmpty || preferred == PlaybackPrefs.androidPlayerId)) {
      return PlayerEngineHostState();
    }
    return PlayerScreenState();
  }
}
class PlayerScreenState extends State<PlayerScreen> {
  // Penerusan member protected State agar extension di library terpisah
  // bisa mengaksesnya (god-file ronde 4); perilaku identik.
  @override
  BuildContext get context { final c = super.context; return c; }

  @override
  bool get mounted { final m = super.mounted; return m; }

  @override
  PlayerScreen get widget { final w = super.widget; return w; }

  @override
  void setState(void Function() fn) => super.setState(fn);

  late final PlayerEngineFallback psEngineFallback =
      widget.engineFallback ?? PlayerEngineFallback();
  bool switchingEngine = false;
  Completer<void>? engineTeardown;
  PhonePlaybackFailure? nativeEngineFailure;
  late final PlayerCubit psC;
  final WatchTogetherController psRoom = sl<WatchTogetherController>();
  // Stored so we can remove it in dispose() — the singleton outlives this screen.
  late final VoidCallback roomListener;
  bool attached = false;
 // true only after wireRoom() runs

  // Position sampled down to whole seconds. The always-mounted Skip / Next-episode
  // pills only care about second-granularity, but the raw position stream fires
  // ~once per decoded frame — so a StreamBuilder on it rebuilt (and forced a
  // Flutter frame) every ~1/60s the whole time the video played, pinning the
  // panel at 60 even for 24fps video. Sampling to seconds lets Flutter fall back
  // to redrawing only when the video texture actually updates. Broadcast (mpv's
  // position stream is), so both pills can share this one subscription.
  late final Stream<Duration> positionBySecond = psC.player.stream.position
      .map((p) => Duration(seconds: p.inSeconds))
      .distinct();
  bool psControlsVisible = true;
  bool psHolding = false;
 // long-press 2x active

  /// The speed to go back to when a hold ends. Captured at the start of the
  /// hold, because the release used to pass a literal 1.0 — so holding for a
  /// second silently threw away a speed the viewer had picked by hand.
  double rateBeforeHold = 1.0;
  Timer? hideTimer;
  // Double-tap seek indicator (accumulates on rapid taps, shows a running total).
  Timer? seekLabelTimer;
  int seekAccum = 0;
 // accumulated seconds in the current burst
  int seekSide = 0;
 // -1 = left/rewind, +1 = right/forward, 0 = hidden
  int seekTick = 0;
 // bumps each tap → re-keys the indicator so it replays
  // The real seek is debounced: rapid taps bump the indicator instantly but the
  // player only jumps once, after tapping stops — one smooth jump instead of a
  // buffer-stutter per tap. Signed pending seconds, not yet applied.
  Timer? seekDebounceTimer;
  int pendingSeek = 0;
  // Tap-zone burst tracking. The side zones used to hand double-tap-seek to
  // GestureDetector.onDoubleTapDown, but that recognizer holds the gesture
  // arena for kDoubleTapTimeout (300ms) on every FIRST tap — so a plain tap on
  // the left/right third sat there for 300ms before the controls showed or hid,
  // while the centre third (tap-only) and the locked screen resolved on lift.
  // A tap that looks ignored gets retried, and the retry landed inside that
  // window and became a seek, so the controls never toggled at all. Spotting
  // the double tap here instead keeps the arena free — see [tapZone] for how
  // hide and show are split so a seek never flashes the bars.
  static const Duration tapBurstWindow = Duration(milliseconds: 280);
  DateTime? lastZoneTapAt;
  int lastZoneTapSide = 0;
 // -1 = left, 0 = centre, +1 = right
  int zoneTapCount = 0;
 // taps so far in the current burst
  Timer? showTimer;
 // queued reveal, dropped if the tap turns into a seek

  // ── Pinch-to-zoom (continuous, CloudStream-style: 1×–4×, pan + snap-back) ──
  // Driven by a passive Listener watching raw pointers (NOT a scale recognizer),
  // so the existing 1-finger brightness/volume/scrub gestures stay untouched —
  // a 2-finger pinch just sets pinching, which those handlers bail on.
  double psZoom = 1.0;
 // current video zoom (1.0 = fit-to-screen)
  Offset zoomPan = Offset.zero;
 // pan offset while zoomed in
  int zoomIndex = -1;
 // episode this zoom belongs to (reset on episode change)
  bool pinching = false;
 // 2 fingers down → suppress the 1-finger swipes
  double? fullscreenExitStartY;
  final fullscreenRotationPull = ValueNotifier(0.0);
  final Map<int, Offset> pointers = {};
 // live pointers tracked for the pinch
  double pinchBaseDist = 0;
 // finger spread when the pinch started
  double pinchBaseZoom = 1.0;
  Offset pinchBaseFocal = Offset.zero;
  Offset pinchBasePan = Offset.zero;
  // Duration tracked off the stream so the slider has a max even before
  // a position event arrives.
  Duration psDuration = Duration.zero;
  // User's preferred double-tap seek step (±5/10/15/30s), read once at session
  // start. Backed by PlaybackPrefs.doubleTapSeconds.
  final int seekSeconds = sl<PlaybackPrefs>().doubleTapSeconds;
  // ── Brightness / volume swipe gestures ──────────────────────────────────
  final bool gesturesEnabled = sl<PlaybackPrefs>().gestureControls;
  // Horizontal drag-to-seek. Its own switch, not part of [gesturesEnabled],
  // which only ever meant the vertical brightness/volume swipes.
  final bool swipeSeekEnabled = sl<PlaybackPrefs>().swipeSeek;
  // Custom gesture layout (T1), read once like the switches above: which
  // side is brightness, whether each side is live, and how far a swipe
  // travels. Defaults reproduce the shipped gestures exactly.
  final bool brightnessGestureEnabled =
      sl<PlaybackPrefs>().brightnessGesture;
  final bool volumeGestureEnabled = sl<PlaybackPrefs>().volumeGesture;
  final bool gestureSwapSides = sl<PlaybackPrefs>().gestureSwapSides;
  final GestureSensitivity gestureSensitivity = GestureSensitivity.parse(
    sl<PlaybackPrefs>().gestureSensitivity,
  );
  bool dragGestureActive = false;
  // the current vertical drag passed every gate (master/side/lock)
  final bool holdSpeedEnabled = sl<PlaybackPrefs>().holdSpeed;
  bool skipIntroEnabled = sl<PlaybackPrefs>().skipIntro;
  // Fields for the in-player info overlay (read once). Shown on demand via the
  // ⓘ button in the top bar, NOT auto with the controls.
  final List<String> infoFields = sl<PlaybackPrefs>().playerInfoFields;
  bool infoPanelOpen = false;
  bool flashing = false;
 // brief white flash on screenshot capture
  // Always-on plain-text quality label (top-right), independent of the ⓘ panel.
  final bool alwaysShowQuality = sl<PlaybackPrefs>().alwaysShowQuality;
  // MegaSkip — manual jump-forward button (Aniyomi-style). Read once at open
  // (the player is recreated per session, like the other prefs above).
  bool psMegaSkipEnabled = sl<PlaybackPrefs>().megaSkip;
  int psMegaSkipSeconds = sl<PlaybackPrefs>().megaSkipSeconds;
  bool megaFlash = false;
 // brief "+Ns" flash shown right after a MegaSkip tap
  Timer? megaFlashTimer;
  bool dragIsBrightness = false;
 // left half = brightness, right half = volume
  double dragValue = 0;
 // running 0..1 value during a vertical drag
  int lastHudPct = -1;
 // last HUD %, to haptic-tick when crossing a landmark
  // HUD shown while adjusting (Netflix-style brightness/volume indicator).
  bool hudVisible = false;
  double hudValue = 0;
  bool hudIsBrightness = false;
  Timer? hudTimer;
  // ── Lock / zoom / drag-seek / up-next ─────────────────────────────────────
  bool locked = false;
 // controls + gestures disabled
  // Aspect cycle: Fit (contain) → Fill (cover) → Stretch (fill).
  static const List<(BoxFit, String)> fits = [
    (BoxFit.contain, 'Fit'),
    (BoxFit.cover, 'Fill'),
    (BoxFit.fill, 'Stretch'),
  ];
  int fitIndex = 0;
  // Horizontal drag-to-seek.
  bool hSeeking = false;
  Duration hSeekStart = Duration.zero;
  Duration hSeekTarget = Duration.zero;
  // "Up next" auto-advance card.
  Timer? upNextTimer;
  int upNextLeft = 0;
  bool upNext = false;
  // Up Next pill: shows when the credits start, counts down, then plays the
  // next episode. Separate from the card above, which still covers an episode
  // that ends without it (dismissed, or the setting off).
  StreamSubscription<Duration>? pillPosSub;
  Timer? pillTimer;
  final ValueNotifier<int> pillRemainingMs = ValueNotifier<int>(0);
  int pillTotalMs = 6000;
  int pillEndAtMs = 0;
  int pillIndex = -1;
  int pillDismissedIndex = -1;
  bool pillShown = false;
  /// The card was opened by tapping Next (not by the credits): it ignores
  /// pause and the credits position, and cancelling it does not stop the
  /// end-of-episode card.
  bool pillManual = false;
  // Sleep timer.
  Timer? sleepTimer;
  bool psSleepActive = false;
 // a timer or end-of-episode stop is armed
  bool sleepEndOfEpisode = false;
  bool sleepCloseApp = false;
 // when it fires, exit the app (not just pause)

  /// When the running sleep timer fires; null when none. Reported to the
  /// phone remote.
  DateTime? sleepEndsAt;
  bool chatOpen = false;
 // in-room chat panel visible

  // ── Chromecast ────────────────────────────────────────────────────────────
  CastState prevCastState = CastState.unavailable;
  // Soft-sub the user picked for the receiver. Null = no captions on the TV.
  Subtitle? castSubtitle;
  // Additional pure-Dart cast path panel state, kept across panel
  // open/close so a live session stays controllable. Disconnected
  // and disposed with the player (no orphan session/proxy).
  DartCastPanelController? dartCastPanel;
  // TV bar visibility — only used when [AppMode.isTv] is true.
  // Stored here so [PopScope] can gate it at the Scaffold level.
  bool tvBarVisible = true;
  bool ready = false;
 // the player session (cubit) is built
  /// Remote mode is on: show the 'Play on TV' form instead of a player.
  bool remotePlayback = false;
  /// An openFromPhone request to the TV is in flight.
  bool sendingToTv = false;
  /// Why the last send to the TV failed, shown on the 'Play on TV' form.
  String? remoteError;
  /// Phone-remote hook for this screen's mpv player, registered on Android TV
  /// when the in-app player starts.
  ScreenRemotePlayer? remoteHook;
  PlayerRouteTeardownLease? routeTeardownLease;
  // Set when a Watch Together join can't resolve the room's source on this
  // device — show a clear message instead of silently bouncing to a portrait
  // home screen.
  String? psLoadError;
  // Android uses its activity window. iOS uses the mpv video texture.
  // `floating` powers the manual button + the status poll; auto-PiP-on-leave is
  // done natively (MainActivity) because the plugin's OnLeavePiP only works on
  // Android 12+ and silently no-ops on older devices.
  final Floating floating = Floating();
  static const MethodChannel pipChannel = MethodChannel('hutatsu/pip');
  static const iosPipChannel = MethodChannel('hutatsu/ios_pip');
  bool pipSupported = false;
 // device supports PiP + we're on Android
  bool psInPip = false;
  // Satu pemilik sesi presentasi (fullscreen/PiP/mini/cast): transisi,
  // gate, dan routing transport diputuskan di sini, bukan per permukaan.
  final PresentationSessionOwner presentationOwner =
      PresentationSessionOwner();
 // currently rendering inside the PiP window
  StreamSubscription<PiPStatus>? pipSub;
  StreamSubscription<bool>? iosPipPlaying;
  // Playing / video-size listeners that keep the PiP window's buttons and
  // aspect ratio current. PiP-only — they don't feed anything else.
  final List<StreamSubscription<dynamic>> pipStateSubs = [];
  /// Set while the dead-end dialog is up, so a stream of error states can't
  /// stack a second copy of it.
  bool handlingDeadEnd = false;
  @override
  void initState() {
    super.initState();
    // Refresh the "enhancement shaders downloaded?" flag so the in-player picker
    // gates correctly (they're fetched on demand from Settings). Fire-and-forget.
    unawaited(ShaderPresets.refreshDownloaded());
    // Downloads always pass resolveDownloadedSources (even with an online
    // fallback, when localOnly is false), so it marks a downloaded launch.
    if (PlayerScreen.sendsToTv(
      sourceId: widget.sourceId,
      joinRoomCode: widget.joinRoomCode,
      localOnly: widget.localOnly,
      downloaded: widget.resolveDownloadedSources != null,
      initialSource: widget.initialSource,
      playerOverride: widget.playerOverride,
    )) {
      remotePlayback = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => sendRemotePlayback(),
      );
      return;
    }
    startLocalPlayback();
  }
  /// Watching upright (the ⟳ button). Starts from the saved Default
  /// orientation — landscape unless the user picked otherwise.
  bool psPortraitMode = sl<PlaybackPrefs>().playerOrientation == 'portrait';
  /// The saved orientation selects the opening layout; Auto follows rotation.
  PlayerPresentation psPresentation = PlayerPresentation.fullscreen;
  /// Season filter for the watch-page episode list. Null = all seasons; a
  /// new episode resets it so the list always opens on what is playing.
  int? watchSeason;
  /// Live frames for the watch-page ambient glow. Sampled slowly from the
  /// playing texture (a blurred backdrop needs no frame rate), only while
  /// the page is visible, never in background.
  Timer? ambientTimer;
  final StreamController<Uint8List?> ambientFrames =
      StreamController<Uint8List?>.broadcast();
  /// Set once a glow color is up. A paused frame never changes, so there is
  /// nothing new to sample — sampling only runs while the picture moves.
  bool ambientGlowReady = false;
  /// Permanent give-up kept killing the glow when the player was just slow
  /// to produce its first frame. Now misses only back the sampler off for
  /// a minute instead — slow sources still get their glow eventually.
  int ambientSkip = 0;
  int ambientMisses = 0;
  int ambientEp = -1;
  /// Physical orientation the last presentation decision was made for. Manual
  /// switches record it so the sensor hook below doesn't flip straight back.
  Orientation? lastOrientation;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The remote 'Play on TV' form stays portrait with no player behind it.
    if (remotePlayback || !watchPageEnabled || docked) return;
    final current = MediaQuery.orientationOf(context);
    if (lastOrientation == null) {
      applyInitialPresentation(current);
      return;
    }
    final next = rotationPresentation(
      last: lastOrientation,
      current: current,
      presentation: psPresentation,
      portraitFullscreen: isPortraitFullscreen,
    );
    lastOrientation = current;
    if (next == PlayerPresentation.watchPage) {
      enterWatchPage(fromRotation: true);
    } else if (next == PlayerPresentation.fullscreen) {
      psEnterFullscreen(fromRotation: true);
    }
  }
  /// Follow the device sensor instead of locking, when the saved default is
  /// 'system'. The ⟳ button still locks to one side for the session.
  StreamSubscription<dynamic>? orientationTurns;
  bool followSensor = sl<PlaybackPrefs>().playerOrientation == 'system';
  static const MethodChannel deviceChannel = MethodChannel(
    'com.hutatsu.app/device',
  );
  /// Prevents the initial orientation request from being applied twice.
  bool orientationApplied = false;
  bool docked = false;
  /// Set while the page reopens from the mini player so it can animate out
  /// of the dock; cleared after that first frame.
  bool restoredFromDock = false;
  /// Back asks the watch page to minimize with its own morph.
  final psMinimizeRequests = ValueNotifier<int>(0);
  StreamSubscription<bool>? completedSub;
  // Wake-lock bound to playback: screen stays on while playing OR buffering and
  // is released on pause, so a paused-and-forgotten player lets the screen time
  // out instead of burning battery at full brightness. Mirrors CloudStream.
  StreamSubscription<bool>? playingSub;
  // Content-warnings card: asked for once per episode, when its first frame is up.
  StreamSubscription<int?>? guideSub;
  List<ParentalWarning> guide = const [];
  int guideKey = 0;
  int guideForIndex = -1;
  StreamSubscription<bool>? bufferingSub;
  // Per-instance wake-lock token (P6): this screen releases only its
  // own hold, never a reader/other player stacked with it.
  final Object wakelockOwner = Object();
  // A DRM (clearkey CENC/DASH) source can't play in mpv, so the controller calls
  // this instead of opening it: open the ExoPlayer-backed [DrmPlayerScreen] (which
  // does clearkey natively) for this episode's sources, then leave this
  // never-played mpv screen. mpv itself is untouched — it just never opens a DRM url.
  bool drmHandedOff = false;
  // Last back press for the "double back to exit" close mode.
  DateTime? lastBackPress;
  @override
  void dispose() {
    disposeBody();
    super.dispose();
  }
  /// Height of the strip left to the system at the top of the player, so a
  /// pull-down there opens the notification shade rather than dragging
  /// brightness or volume.
  static const double kEdgeBand = 48;
  static String fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }
  // ── Portrait watch page ────────────────────────────────────────────────

  /// Key of the show the lazy description fetch was requested for. Entries
  /// without a detail snapshot enrich once per show, lazily, and never delay
  /// playback: a new show (or a changed key) re-arms, anything else reuses.
  String? descKey;
  String? enrichedDescription;
  EntityId? resolvedWatchDownloadId;
  bool watchDownloadPending = false;
  /// Short label for the in-player decoder button.
  static String shortDecoder(String mode) => switch (mode) {
    'direct' => 'HW',
    'sw' => 'SW',
    'auto' => 'AUTO',
    _ => 'HW+', // copy
  };
  double? lastCacheBytes;
  DateTime? lastCacheAt;
  @override
  Widget build(BuildContext context) => buildBody(context);
}
