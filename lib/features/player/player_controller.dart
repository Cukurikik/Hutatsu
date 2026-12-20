// ignore_for_file: close_sinks, cancel_subscriptions -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'player_controller_playback.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/tracker/simkl_playback_session.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/mpv_quality_preset.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/playback/skip_service.dart';
import '../../core/torrent/torrent_service.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/watch_history.dart';
import 'mpv_player_pool.dart';
import '../../core/zmode/playback_resolver.dart';
import '../watch_together/model/room_state.dart';
import 'player_lifecycle.dart';
import 'player_ab_repeat.dart';
import 'player_engine_fallback.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller_setup.dart';
import 'player_controller_sources.dart';
import 'player_controller_open.dart';
import 'player_controller_persist.dart';
export 'player_controller_setup.dart' show PlayerCubitSetup;
export 'player_controller_playback.dart' show PlayerCubitPlayback;
export 'player_controller_subtitles.dart' show PlayerCubitSubtitles;
export 'player_controller_sources.dart' show PlayerCubitSources;
export 'player_controller_open.dart' show PlayerCubitOpen;
export 'player_controller_failover.dart' show PlayerCubitFailover;
export 'player_controller_persist.dart' show PlayerCubitPersist;

/// The mpv video output (renderer) to create the player with, from the user's
/// Video renderer setting.
///
/// 'auto' is the default and reproduces the expression this replaced exactly —
/// gpu-next only while Anime4K is on, otherwise null so media_kit picks its own
/// default (gpu). So an install that never touches the setting behaves as
/// before. TV returns null either way; it plays through ExoPlayer, not mpv.
///
/// mpv can't switch `vo` on a live player, so this is read once per open — a
/// change only takes effect the next time the player is opened.
String? pcResolveVideoOutput() {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final identity = (store != null && store.isLoadedForCurrentUser)
      ? '${store.ownerKey}:${store.dataProfileId}'
      : null;
  return resolveVideoOutput(
    isTv: sl<AppMode>().isTv,
    choice: sl<PlaybackPrefs>().videoOutput,
    shaderStyle: effectiveMpvShaderStyle(
      prefs: sl<PlaybackPrefs>(),
      identity: identity,
      isKids: store?.activeProfile.isKids ?? false,
    ),
  );
}
/// The decoder to hand media_kit at VideoController creation — Apple only.
///
/// media_kit applies its OWN default when this is null, and on Apple that
/// default lands AFTER [configureMpv]'s write and replaces it, so the decoder
/// the user picked never reaches mpv. Passing it here makes our value the one
/// that gets applied.
///
/// Null everywhere else ON PURPOSE. Android's media_kit default is `auto-safe`
/// — and `no` when it detects an emulator, which is what keeps video working on
/// emulators. Overriding that would take the emulator fallback away, so Android
/// keeps exactly the behaviour it ships with today.
String? configHwdec() => currentDecoderPlatform == DecoderPlatform.apple
    ? sl<PlaybackPrefs>().hwdecValue
    : null;
/// Immutable view-state for the player screen: exactly the fields the UI
/// rebuilds on. These used to drive `notifyListeners()` on the old
/// `ChangeNotifier`; they are now emitted by [PlayerCubit].
///
/// Live playback values (position/playing/buffering/duration) are NOT here —
/// the screen still binds those directly off `player.stream.*` so the engine
/// behaviour is untouched.
class PlayerState extends Equatable {
  const PlayerState({
    this.loadingSources = false,
    this.error,
    this.sources = const [],
    this.active,
    this.qualities = const [],
    this.activeQuality,
    this.currentIndex = 0,
    this.tracks = const Tracks(),
    this.torrentPhase,
    this.loadingAddonSubtitles = false,
    this.addonSubtitlesChecked = false,
  });

  /// True while sources for the current episode are being resolved.
  final bool loadingSources;

  /// Non-null when sources couldn't be resolved/played (drives the retry UI).
  final String? error;

  /// Resolved sources for the current episode.
  final List<VideoSource> sources;

  /// The source currently opened in the engine.
  final VideoSource? active;

  /// HLS-master quality variants (empty unless a multi-variant master exists).
  final List<HlsVariant> qualities;

  /// Selected HLS variant; null = Auto (the adaptive master).
  final HlsVariant? activeQuality;

  /// Index into the episode list of the currently-open episode.
  final int currentIndex;

  /// Available audio/sub/video tracks for the open media (driven by
  /// `player.stream.tracks`).
  final Tracks tracks;

  /// Non-null while a torrent source is being prepared — the human status to
  /// show as a buffering overlay ("Finding peers…", "Buffering 12%"). Null for
  /// every non-torrent source, so normal playback is unaffected.
  final String? torrentPhase;
  final bool loadingAddonSubtitles;
  final bool addonSubtitlesChecked;

  PlayerState copyWith({
    bool? loadingSources,
    String? Function()? error,
    List<VideoSource>? sources,
    VideoSource? Function()? active,
    List<HlsVariant>? qualities,
    HlsVariant? Function()? activeQuality,
    int? currentIndex,
    Tracks? tracks,
    String? Function()? torrentPhase,
    bool? loadingAddonSubtitles,
    bool? addonSubtitlesChecked,
  }) => PlayerState(
    loadingSources: loadingSources ?? this.loadingSources,
    error: error != null ? error() : this.error,
    sources: sources ?? this.sources,
    active: active != null ? active() : this.active,
    qualities: qualities ?? this.qualities,
    activeQuality: activeQuality != null ? activeQuality() : this.activeQuality,
    currentIndex: currentIndex ?? this.currentIndex,
    tracks: tracks ?? this.tracks,
    torrentPhase: torrentPhase != null ? torrentPhase() : this.torrentPhase,
    loadingAddonSubtitles: loadingAddonSubtitles ?? this.loadingAddonSubtitles,
    addonSubtitlesChecked: addonSubtitlesChecked ?? this.addonSubtitlesChecked,
  );

  @override
  List<Object?> get props => [
    loadingSources,
    error,
    sources,
    active,
    qualities,
    activeQuality,
    currentIndex,
    tracks,
    torrentPhase,
    loadingAddonSubtitles,
    addonSubtitlesChecked,
  ];
}
/// Pure merge core behind [PlayerCubit.mergeArrivedStreams], kept top-level
/// so it is unit-testable without a media_kit player (a [PlayerCubit] cannot
/// be constructed under `flutter test` — `Player()` needs native init).
///
/// [arrivals] is the cumulative known-streams list in final-list order (what
/// `PlaybackResolver.resolveProgressive` yields per event), NOT just the
/// delta: the merged list follows arrival order. Entries already open keep
/// their SAME objects — the Sources sheet marks the playing row by value
/// equality against `state.active`, and rebuilding those would drop the tick
/// (same invariant as `PlayerCubit.pollForMoreSources`). Duplicate URLs
/// collapse to their first arrival; open entries the arrivals omit are kept.
List<VideoSource> mergeArrivedSourceLists(
  List<VideoSource> current,
  List<VideoSource> arrivals,
) {
  // Identity is the WHOLE entry, not the URL.
  //
  // Keying on url alone quietly threw away real choices: two sources can hand
  // back one link under two different quality labels, and dropping the second
  // removed a quality the viewer could otherwise have picked. Everything that
  // makes an entry a distinct option is in the key, so a duplicate is only
  // collapsed when it really is the same option offered twice.
  String keyOf(VideoSource s) => [
    s.url,
    s.quality ?? '',
    s.container.name,
    s.kind.name,
    s.audioLang ?? '',
    s.subtitles.map((e) => '${e.lang}|${e.label}|${e.url}').join('\u0001'),
    (s.headers ?? const <String, String>{}).entries
        .map((e) => '${e.key}=${e.value}')
        .join('\u0001'),
  ].join('\u0000');

  // Prefer the object already in the list, so the Sources sheet's tick on the
  // playing row keeps matching by identity — that tick is why the
  // substitution exists at all.
  final existing = <String, VideoSource>{for (final s in current) keyOf(s): s};
  final seen = <String>{};
  final merged = <VideoSource>[];
  for (final s in arrivals) {
    final k = keyOf(s);
    if (!seen.add(k)) continue;
    merged.add(existing[k] ?? s);
  }
  // Anything already open that the newest list didn't repeat is KEPT, in the
  // position it already held — not appended at the end, which is what the old
  // url-keyed version did to every straggler.
  for (final s in current) {
    if (seen.add(keyOf(s))) merged.add(s);
  }
  return merged;
}
/// True when two source lists carry the same URLs in the same order — the
/// no-change check that lets [PlayerCubit.mergeArrivedStreams] skip a
/// pointless emit (and picker rebuild).
bool sameUrlOrder(List<VideoSource> a, List<VideoSource> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].url != b[i].url) return false;
  }
  return true;
}
/// Owns a media_kit [Player] for one watch session: opens a source with its
/// headers + subtitles, persists resume position, advances on completion, and
/// falls through to the next source if one fails to start (covers dead/DRM
/// sources).
class PlayerCubit extends Cubit<PlayerState> {
  // Penerusan member protected Cubit agar extension di library terpisah
  // bisa mengaksesnya (god-file ronde 4); perilaku identik.
  @override
  void emit(PlayerState state) => super.emit(state);

  PlayerCubit({
    required this.sourceId,
    required this.episodes,
    required this.resume,
    required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
    resolveSources,
    Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
    resolveDownloadedSources,
    this.localOnly = false,
    Future<({List<VideoSource> sources, bool done})> Function(
      EpisodeUrl episodeUrl,
    )?
    pollSources,
    required Dio dio,
    this.history,
    this.showTitle,
    this.cover,
    this.coverHeaders,
    this.showUrl,
    this.category,
    this.malId,
    this.scrobbleTitle,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.peek = false,
    this.availableCategories = const [],
    this.initialResume = Duration.zero,
    this.initialSource,
    this.onDrmSource,
    this.onSourceFailure,
    this.engineFallback,
    this.forceInitialResume = false,
  }) : pcResolveSources = resolveSources,
       pcResolveDownloadedSources = resolveDownloadedSources,
       pcPollSources = pollSources,
       pcDio = dio,
       pcActiveCategory = category ?? 'sub',
       super(const PlayerState());
  final SourceId sourceId;
  // Mutable: switching Sub/Dub on a provider that separates the two by episode
  // DATA (not a /sub//dub/ URL segment) re-fetches the other category's episode
  // list and swaps it in (see [switchCategory]).
  List<Episode> episodes;
  final ResumeStore resume;
  final Future<List<VideoSource>> Function(EpisodeUrl episodeUrl) pcResolveSources;
  final Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
  pcResolveDownloadedSources;
  /// True only for the Downloads screen, where a missing local file is an
  /// error rather than a request to find an online substitute.
  final bool localOnly;
  /// Reads the links that have arrived since [pcResolveSources] returned.
  /// Optional — null keeps the previous behaviour exactly (one batch, no poll).
  ///
  /// The fast resolve returns on the first usable link so playback starts
  /// quickly, and the rest keep resolving natively instead of being cancelled.
  /// This picks those up so the Sources sheet ends up complete without the
  /// player having waited for them. `done` reports that no more are coming.
  final Future<({List<VideoSource> sources, bool done})> Function(
    EpisodeUrl episodeUrl,
  )?
  pcPollSources;
  final Dio pcDio;
  // Optional show-context for writing the Continue Watching history feed.
  final WatchHistory? history;
  final String? showTitle;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;
  final ShowUrl? showUrl;
  /// MyAnimeList id for the show (anime), when known. Drives AniList
  /// auto-scrobble: each episode is pushed once it crosses 92%.
  final MalId? malId;
  /// Anime title used to resolve the AniList entry when [malId] is absent (old
  /// provider / AllAnime). Non-null only for anime — gates scrobbling.
  final String? scrobbleTitle;
  /// TMDB id (movies/series) for Simkl tracking; [tmdbIsTv] selects namespace.
  final TmdbId? tmdbId;
  final bool tmdbIsTv;
  /// Opened as a look-ahead (or look-back) rather than as the current place:
  /// nothing is persisted. Guards [persist], which is the one funnel for the
  /// resume mark, the Continue Watching entry AND the tracker scrobble, plus
  /// [markWatching] so a peek can't flip the title to "watching" either.
  final bool peek;
  /// IMDb id (movies/series) for Simkl tracking when no TMDB id is exposed.
  final ImdbId? imdbId;
  /// Episode indices already scrobbled this session (fire once per episode).
  final Set<int> scrobbled = {};
  SimklPlaybackSession? simklPlayback;
  bool simklOpening = true;
  /// Called instead of opening a source in mpv when that source is DRM-encrypted
  /// (clearkey CENC/DASH). mpv can't decrypt DRM, so the host screen hands off to
  /// the ExoPlayer-backed [DrmPlayerScreen]. Null on screens with no handoff
  /// (e.g. watch-together), where a DRM source just fails as before.
  final void Function(VideoSource drm)? onDrmSource;
  final Future<bool> Function(VideoSource source, Duration position)?
  onSourceFailure;
  final PlayerEngineFallback? engineFallback;
  bool forceInitialResume;
  /// The category (sub/dub) the session launched in. The LIVE category (which
  /// the user can flip mid-session) is [pcActiveCategory] — `category` is just
  /// the launch value.
  final String? category;
  /// Sub/Dub categories this title offers (e.g. `['sub','dub']`). When length
  /// <= 1 the player treats the source as single-category (no Version switch).
  /// AllAnime sub/dub are DIFFERENT streams — switching re-resolves the OTHER
  /// category's URL for the current episode (see [pcEpisodeUrl]).
  final List<String> availableCategories;
  /// Fallback resume position from the launch site — the saved position of the
  /// Continue Watching entry the user tapped. Applied only on the first open
  /// and only when the [ResumeStore] lookup MISSES, which happens when a
  /// provider hands back a different opaque episode `data` id than the one we
  /// saved (so the per-episode key no longer matches and we'd start from 0
  /// despite knowing exactly where the user left off). Zeroed after use so
  /// later source/quality switches keep the live position instead.
  Duration initialResume;
  /// A mirror the user picked on the episode list, to open instead of the
  /// adaptive default. Cleared after the first open, so later episodes and
  /// source switches behave normally.
  ///
  /// Held as the source itself rather than a saved label. The label round-trip
  /// isn't reliable here: the player re-resolves after the pick, the fast path
  /// returns as soon as it has one usable link, and a mirror that was in the
  /// picker can be missing from that second list. The exact match then fails
  /// and [preferredSource]'s language fallback quietly opens a different
  /// server — picking vidplay and landing on vidstream.
  VideoSource? initialSource;
  /// Watch Together: `none` for all normal playback (the hooks below are inert).
  RoomRole roomRole = RoomRole.none;
  /// Host-mode only: notified on local play/pause/seek/episode so the room can
  /// broadcast. Null (and never set) outside a room — zero effect on normal use.
  void Function(String event, Duration pos)? onLocalPlayback;
  /// The currently-playing category. Re-resolving sources rewrites the
  /// episode URL's `/sub/` ↔ `/dub/` segment to this. Persisted per-title.
  String pcActiveCategory;
  // Only unused preparation is shared; every session owns and disposes its core.
  // libass is baked into the Player at creation: capture the value the
  // player was actually built with, so the overlay visibility and the
  // styled-subtitles toggle can tell "rendering styled now" apart from
  // "pref flipped, applies on reopen" instead of guessing from prefs.
  bool pcLibassAtCreation = false;
  late final Player player = () {
    pcLibassAtCreation = sl<PlaybackPrefs>().styledSubtitles;
    return sl<MpvPlayerPool>().acquire(libass: pcLibassAtCreation);
  }();

  /// Whether THIS player renders styled (libass) subtitles. Touching
  /// [player] first forces the lazy creation that captures the flag.
  bool get libassRenderingLive {
    player;
    return pcLibassAtCreation;
  }
  final PlayerLifecycleGate lifecycle = PlayerLifecycleGate();
  Future<void>? pcNativeTeardown;
  late final VideoController videoController = VideoController(
    player,
    configuration: VideoControllerConfiguration(
      // Pin hardware decoding (media_kit's default, made explicit) — smoother
      // high-res playback + less battery/heat. media_kit auto-falls back to
      // software decode if the device can't hardware-decode a codec.
      enableHardwareAcceleration: true,
      // Apple only — see [configHwdec]. Null on Android, which keeps
      // media_kit's own default (and its emulator fallback) exactly as before.
      hwdec: configHwdec(),
      // Attach the Android render surface only once the video's dimensions are
      // known, so it isn't created then resized on the first frame — kills the
      // black-frame/resize hitch at playback start.
      androidAttachSurfaceAfterVideoParameters: true,
      // Render video through the older SurfaceTexture path instead of the newer
      // SurfaceProducer (the media_kit default). SurfaceProducer paces frames on
      // Flutter's own vsync loop, which pins the panel at the UI's max refresh
      // (120Hz) all through playback — the "fps lock" regression vs 1.8.0, which
      // predated SurfaceProducer. SurfaceTexture is producer-paced (mpv's real
      // frame timing), so the panel follows the video's fps again like 1.8.0.
      enableAndroidSurfaceProducer: false,
      // Route video enhancement (GLSL upscaling) through mpv's gpu-next renderer,
      // which maps to gpu-api=vulkan,opengl — far more efficient for shaders than
      // the default gpu (OpenGL) path, so upscaling stays smooth. ONLY when
      // enhancement is on (opt-in), so default playback is byte-identical. This
      // is creation-time (mpv can't switch vo live), so it's read here per open.
      vo: pcResolveVideoOutput(),
      // TV-ONLY: cap the video OUTPUT to 720p. On old TVs the frame is still
      // hardware-decoded, but the weak GPU chokes compositing a full 1080p/4K
      // texture every frame → visible playback lag. Capping the render size is
      // media_kit's documented performance lever ("substantial performance
      // improvements if a small width & height is specified"). Phones are
      // untouched — null keeps full-resolution output as before.
      width: sl<AppMode>().isTv ? 1280 : null,
      height: sl<AppMode>().isTv ? 720 : null,
    ),
  );
  /// Bumped whenever the subtitle style changes (or a source opens). The player
  /// screen listens to rebuild the Video's [SubtitleViewConfiguration] — media_kit
  /// renders text subs via a Flutter overlay, so styling lives there, NOT in
  /// mpv's sub-* properties.
  final ValueNotifier<int> subtitleStyleRev = ValueNotifier<int>(0);
  /// Brief user-facing status (e.g. "Switching server…") the player screen
  /// shows as a transient toast. Auto-clears after a couple of seconds.
  final ValueNotifier<String?> toast = ValueNotifier<String?>(null);
  Timer? toastTimer;
  /// One-shot mpv tuning, started on first access and awaited before every
  /// [open]. Must complete BEFORE `player.open` or its demuxer options (e.g.
  /// the HLS fake-extension relaxation) don't apply to the file being opened.
  late final Future<void> mpvConfigured = configureMpv();
  VideoSource?
  hlsMaster;
 // the HLS master among `sources` that the quality menu expands

  final List<StreamSubscription> pcSubs = [];
  Duration lastPos = Duration.zero;
  Duration lastDur = Duration.zero;
  bool pcPlaying = true;
  int resumePauseEpoch = 0;
  // The resume position we still need to reach. Set when a resume mark is
  // applied on open and cleared once playback actually reaches it. While set, a
  // re-open (e.g. the default-quality switch that fires right after resume, when
  // lastPos has only crept to ~1s) must keep targeting it instead of dropping
  // back to the couple of seconds buffered so far — otherwise resume is lost.
  Duration pendingResume = Duration.zero;
  // Glitch guard: the last ACCEPTED position + its wall-clock, so we can reject
  // a spurious forward jump (some remote MP4s emit a garbage position mid-seek;
  // saving it corrupts the mark and makes the title un-resumable). Plus the time
  // of the last USER seek, which is a legitimate jump we must not reject.
  Duration goodPos = Duration.zero;
  int goodPosMs = 0;
  int userSeekMs = 0;
  int lastResumeSeekMs = 0;
 // throttle for the resume re-seek (anti-thrash)
  int lastHistoryMs = 0;
 // throttle: last wall-clock ms we wrote progress
  int pcGen = 0;
 // bumped per open; async continuations bail if superseded
  /// Live progressive subscription ([openProgressive]), so leaving the player
  /// or moving episodes drops late sweep events at the source. Null whenever
  /// no progressive Play is in flight.
  StreamIterator<ProgressiveResolve>? progressive;
  final Set<String> tried = {};
 // source URLs already attempted this episode

  /// How many times this episode has given up on a SOURCE (not a mirror) and
  /// swept for another. Each hop is a real scrape, so it is bounded: a library
  /// where nothing plays should say so rather than walk thirty sources one
  /// dead link at a time. Reset per episode.
  int sourceHops = 0;
  static const int maxSourceHops = 3;
  bool recovering = false;
  // True once the current source has actually produced playback (position
  // advanced). libmpv emits transient "connection"/"failed to open" warnings
  // mid-stream (HLS segment blips, a failed subtitle track) even while video +
  // audio play fine — once a source is playing we must NOT treat those as a
  // reason to cycle sources (which spuriously showed "No source could be
  // played" over working playback and broke the watch-progress scrobble).
  bool startedThisSource = false;
  /// True while the open source is a local file (download). Read by
  /// [tryNextSource]; set on every [open].
  bool openedLocalFile = false;
  bool softwareDecodeRetried = false;
  bool softwareDecodeRetryInProgress = false;
  int? softwareDecodeRetryGeneration;
  String? softwareDecodeRetryError;
  bool softwareDecoderFallbackActive = false;
  /// True once ANY source has actually produced picture in this player
  /// session, unlike [startedThisSource] which resets on every source switch.
  ///
  /// Read by [PlayerScreen] to tell the two failures apart: nothing ever
  /// played (the episode is a dead end — hand the viewer back to Detail with
  /// an answer) versus playback died partway (they are watching something;
  /// keep them here with the in-place error and Retry).
  bool pcEverStarted = false;
  // Mid-playback stalls never switch sources (CloudStream-like: buffering just
  // buffers, the user picks). Only the never-started backstop below fails over,
  // so one dead link on open doesn't strand playback.
  /// Alternate audio tracks parsed out of the master we trimmed, so the player
  /// can attach one on demand instead of mpv probing every one up front.
  List<HlsAudioRendition> audioRenditions = const [];
  /// The one rendition written into the trimmed master — mpv already lists it,
  /// so it must not also appear as an attachable track.
  ResourceUri? keptAudioUri;
  // Streams served by a local proxy (127.0.0.1 — Aniyomi's Cloudflare video
  // proxy) buffer on seek while the proxy re-fetches segments; that's expected,
  // not a dead source.
  bool isProxiedStream = false;
  // Start watchdog for a DIRECT Aniyomi source: a Cloudflare-walled stream fails
  // to start without emitting a clean mpv error (it just hangs), so the normal
  // error-based failover never fires. If a direct Aniyomi source hasn't started
  // within ~10s we fail over — pickDefault then auto-selects the higher-ranked
  // "· proxy" version of the same quality. Aniyomi-only + direct-only, so
  // CloudStream / JS / torrent sources are completely unaffected.
  Timer? startTimer;
  // Never-started watchdog (all sources): a dead playlist mpv retries without
  // erroring, so without this nothing ever fires and the spinner sits forever.
  // 30s (generous: normal starts take seconds), cancelled by the first frame.
  Timer? neverStartedTimer;
  // Fired once per session: mark the anime CURRENT on AniList as soon as
  // playback starts (so "started watching" shows immediately, not only after
  // an episode crosses the 92% scrobble threshold).
  bool markedWatching = false;
  bool defaultRateApplied = false;
 // default speed applied once per session
  bool libassNoticeShown =
      false;
 // libass "disable if no subs" hint shown once
  Timer? discordPauseTimer;
  bool discordPaused = false;
  // Extract-once guard (static: shared across player instances this session).
  static bool subFontsExtracted = false;
  /// A channel count out of whatever text we were handed.
  ///
  /// mpv answers `demux-channels` with a layout name when it knows one and
  /// with "unknown2" / "unknown6" when it only knows how many there are — so
  /// the digits are the reliable part, and printing the raw value put
  /// "unknown6" on screen. A playlist's CHANNELS is a bare count already.
  static int? channelCount(String? raw) {
    final v = raw?.trim().toLowerCase();
    if (v == null || v.isEmpty) return null;
    if (v.startsWith('mono')) return 1;
    if (v.startsWith('stereo')) return 2;
    // "5.1" and "7.1" are counts written as a layout; take the leading number
    // of full-range channels and add the low-frequency one.
    final surround = RegExp(r'^(\d+)\.(\d+)').firstMatch(v);
    if (surround != null) {
      return int.parse(surround.group(1)!) + int.parse(surround.group(2)!);
    }
    final digits = RegExp(r'(\d+)').firstMatch(v);
    return digits == null ? null : int.tryParse(digits.group(1)!);
  }
  static String? channelLabel(int? count) => switch (count) {
    null || 0 => null,
    1 => 'Mono',
    2 => 'Stereo',
    6 => '5.1',
    8 => '7.1',
    _ => '$count ch',
  };
  VideoTrack? pcSelectedVideoTrack;
  /// How a remembered audio track is written down: `language|title`.
  ///
  /// It used to be the language alone, which cannot tell two tracks apart
  /// when they share one — a file with "English TrueHD Atmos 7.1" and
  /// "English Dolby Digital 5.1" saved "en" for both, and reopening it
  /// restored whichever came first rather than the one that was picked.
  ///
  /// Both halves are kept because each fails differently. The title
  /// identifies the exact track but is a release's own wording, so the next
  /// episode may not carry it; the language always matches something but not
  /// necessarily the right thing. Written together, the reader can try the
  /// precise one and fall back to the loose one.
  ///
  /// A key with no bar in it is one of the old language-only ones, and still
  /// reads correctly — see [wantedAudio].
  static String audioPrefKey(String? language, String? title, EntityId id) {
    final lang = language?.trim() ?? '';
    final name = title?.trim() ?? '';
    return (lang.isEmpty && name.isEmpty) ? id : '$lang|$name';
  }
  /// The two halves of [audioPrefKey], lowercased, for matching.
  static ({String lang, String title}) wantedAudio(String stored) {
    final bar = stored.indexOf('|');
    if (bar < 0) return (lang: stored.toLowerCase(), title: '');
    return (
      lang: stored.substring(0, bar).trim().toLowerCase(),
      title: stored.substring(bar + 1).trim().toLowerCase(),
    );
  }
  bool audioApplied = false;
  bool manualSubtitleSelection = false;
  int subtitleChoiceRevision = 0;
  VideoSource? stremioSubtitleSource;
  /// url → local temp path for a downloaded soft-sub, so re-applying the same
  /// sub (the tracks-stream re-arm) doesn't re-download it. Cleared per episode.
  final Map<String, String> localSubCache = {};
  bool subApplied = false;
 // remembered-subtitle restored for this episode
  bool autoSubDlTried =
      false;
 // keyless auto-download fired at most once/episode
  SubtitleTrackId? wantedSubId;
 // id/url of the subtitle we intend to keep selected
  bool subReadyReapplied =
      false;
 // re-asserted the sub pref once at STATE_READY
  bool autoTranslateTried = false;
 // auto-translate fired at most once/episode
  int lastSubDriftCheckMs = 0;
  // Online subtitle search/download is wired in the player UI via
  // SubtitleSearchService (OpenSubtitles); results apply through
  // setSubtitleFromFile. Full subtitle styling + delay/sync are handled above.

  /// The message for a sweep that ended with nothing playable.
  ///
  /// [settled] is what to say when every source genuinely answered. When some
  /// of them did NOT — timed out, cooling off, waiting on a Cloudflare check —
  /// that verdict isn't ours to give: the episode may well be there on a
  /// source we never really asked. So say what happened instead, on the second
  /// line the error view already renders under the headline.
  static String sweepError(String settled, List<SweepOutcome> outcomes) {
    final why = sweepFailureDetail(outcomes);
    if (why == null) return settled;
    return "Couldn't check every source\n$why";
  }
  /// A selected source is intentionally the only one checked. Tell the viewer
  /// whether it missed or could not be checked, and how to request a sweep.
  static String selectedSourceError(
    String sourceName,
    String settled,
    List<SweepOutcome> outcomes,
  ) {
    final why = sweepFailureDetail(outcomes);
    return [
      if (why == null) settled else "Couldn't resolve from $sourceName\n$why",
      'Choose Auto Resolve to check other sources.',
    ].join('\n');
  }
  /// The item whose label-resolution is closest to [wanted]. Inputs are sorted
  /// high→low, so a strict `<` keeps the HIGHER option on a tie.
  static T? nearestByRes<T>(
    List<T> items,
    String? Function(T) labelOf,
    int wanted,
  ) {
    T? best;
    var bestDiff = 1 << 30;
    for (final it in items) {
      final px = resolutionPx(labelOf(it));
      if (px == null) continue;
      final d = (px - wanted).abs();
      if (d < bestDiff) {
        bestDiff = d;
        best = it;
      }
    }
    return best;
  }
  // Language tokens used to re-match a remembered source across re-resolves
  // (URLs/sizes change, but the language usually persists in the label).
  static const List<String> langTokens = [
    'hindi',
    'english',
    'tamil',
    'telugu',
    'malayalam',
    'kannada',
    'bengali',
    'marathi',
    'punjabi',
    'japanese',
    'korean',
    'dual',
    'multi',
    'org',
  ];
  static String? langOf(String label) {
    final l = label.toLowerCase();
    for (final t in langTokens) {
      if (l.contains(t)) return t;
    }
    return null;
  }
  // Quality means renditions of the stream that's playing — the HLS ladder
  // above, or the tracks mpv found inside it ([mediaVideoTracks]). It used to
  // ALSO list the distinct quality labels across every resolved source, but
  // those are separate files on separate servers: picking one swapped the
  // stream, its audio and its subtitles for whichever mirror happened to carry
  // that label. Choosing between mirrors is what the Sources sheet is for.

  // Active torrent stream (Phase 1: one at a time). Null for normal playback.
  TorrentId? activeTorrentId;
  StreamSubscription<TorrentProgress>? torrentSub;
  /// Errors about the things AROUND the video rather than the video itself:
  /// a missing output device, a failed subtitle track, a filter this mpv
  /// build wasn't compiled with (dynaudnorm on some Android builds — mpv
  /// plays on fine without it). None mean the stream is unplayable, and
  /// cycling sources would not fix any of them.
  static bool isHarmlessPlaybackError(String message) {
    const harmless = [
      'audio device',
      'audio output',
      'subtitle',
      'sub file',
      'fontconfig',
      'libass',
      'ffmpeg-fallback',
      'dynaudnorm',
      'equalizer',
    ];
    return harmless.any(message.toLowerCase().contains);
  }
  /// Filler episode numbers from Tenrai. Source flags are available immediately.
  final ValueNotifier<Set<int>> fillerEpisodes = ValueNotifier(const {});
  // ── Accurate skip times (AniSkip, anime only) ─────────────────────────────
  List<SkipInterval> pcSkips = const [];
  int skipsForIndex = -1;
  // Next-episode prefetch fires once per current episode, near the end, so the
  // following episode's stream is already resolved when binge-advancing. Tracks
  // the index it fired for so it re-arms whenever the episode/index changes.
  int prefetchedNextForIndex = -1;
  /// The episode the viewer tapped Next on: its next-episode prefetch runs on
  /// the next position tick instead of waiting for 85%. Tied to the index, so
  /// it can't carry over to another episode.
  int prefetchNextForIdx = -1;
  /// Interval starts (ms) already auto-skipped for the current episode.
  final Set<int> autoSkipped = <int>{};
  // ── Player v2 (phone): A–B repeat + audio EQ session state ───────────────
  /// A–B repeat range, session-only and bound to one episode index.
  final ValueNotifier<AbRepeat> abRepeat = ValueNotifier(AbRepeat.off);
  /// Session EQ override: set when the user changes EQ in a Kids/incognito
  /// session (applied live, never persisted) or after an equalizer error
  /// forced it off. Null = read the persisted prefs.
  List<double>? eqSessionGains;
  bool? eqSessionEnabled;
  // ── Subtitle / audio sync (delay offsets, applied via mpv) ────────────────
  Duration subtitleDelay = Duration.zero;
  Duration audioDelay = Duration.zero;
  // Aniyomi-style two-tap subtitle sync. Kept on the controller (not the sheet)
  // so a capture survives closing the sheet — the user taps "Voice heard", shuts
  // the sheet to watch, then reopens to tap "Subtitle seen". Playback position
  // (ms) at each tap; the applied delay adjustment is voice − text.
  int? subSyncVoiceMs;
  int? subSyncTextMs;
  /// Convert a `#RRGGBBAA` (or `#RRGGBB`) hex string into mpv's alpha-first
  /// `#AARRGGBB` form. Returns null on a malformed/empty value so the caller
  /// can fall back to the legacy token.
  static String? mpvColor(String hex) {
    final h = hex.replaceFirst('#', '').trim();
    if (h.length == 6) return '#FF${h.toUpperCase()}';
    if (h.length == 8) {
      final rgb = h.substring(0, 6);
      final a = h.substring(6, 8);
      return '#${a.toUpperCase()}${rgb.toUpperCase()}';
    }
    return null;
  }
  /// Two-digit hex (00–FF) for an opacity in 0–1, for mpv's alpha-first colour.
  static String alphaHex(double opacity) {
    final v = (opacity.clamp(0.0, 1.0) * 255).round();
    return v.toRadixString(16).padLeft(2, '0').toUpperCase();
  }
  @override
  Future<void> close() {
    closeBody();
    return super.close();
  }
  // Tetap di badan kelas (bukan extension) agar fake test yang
  // implements PlayerCubit bisa meng-override-nya.
  void seekTo(Duration d) {
    if (isRoomViewer) return;
    pendingResume = Duration.zero; // user took control → drop the resume floor
    markUserSeek(d);
    player.seek(d);
    if (roomRole == RoomRole.host) onLocalPlayback?.call('seek', d);
  }
  /// The media URL a second, hidden player opens to generate scrub previews.
  ResourceUri? get previewUri => ResourceUri.fromNullable(state.active?.url);
}
