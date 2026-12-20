import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cue/cue.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/rendering.dart'
    show RenderRepaintBoundary, ScrollCacheExtent;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart' as preview;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/lifecycle/disposable_scope.dart';
import '../../core/async/serial_queue.dart';
import '../../core/zmode/metadata_provider_prefs.dart';
import '../../core/ui/adaptive_layout.dart';
import 'letterbox_detector.dart';
import '../../core/ui/backdrop_focus.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/ui/detail_prefs.dart';
import '../../core/ui/spoiler_shield.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/ui/poster_palette.dart';
import '../../core/ui/mobile_hero_art.dart';
import '../../core/ui/motion_system.dart';
import '../../core/ui/image_gallery.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/ui/tmdb_hero_banner.dart';
import 'detail_image_pipeline.dart';
import 'detail_metadata_provenance.dart';
import '../../core/models/film.dart';
import '../../core/zmode/metadata_filters.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/app_toast.dart';
import 'epub_export_sheet.dart';
import 'chapter_download_range_sheet.dart';
import 'chapter_download_selection.dart';
import '../../core/analytics/detail_funnel.dart';
import 'detail_batch_download_plan.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/metadata/title_logo_service.dart';
import '../../core/notify/subscription_store.dart';
import '../../core/download/chapter_download.dart';
import '../../core/download/chapter_download_store.dart';
import '../../core/download/chapter_downloader.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import 'episode_filter.dart';
import 'detail_bulk_mark.dart';
import '../player/player_lifecycle.dart';
import 'trailer_route_lifecycle.dart';
import 'detail_a11y.dart';
import 'detail_cast_relations.dart';
import 'detail_media_gallery.dart';
import 'detail_personal_section.dart';
import '../../core/models/media_item.dart';
import '../../core/models/media_extras.dart';
import 'title_search_popup.dart';
import '../../core/models/video_source.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/watch_status.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/list_status_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/ui/episode_player_sheet.dart';
import '../../core/tracker/airing_countdown.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/provider/js_call_scheduler.dart' show inProviderCaller;
import '../player/mpv_player_pool.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/trailer/trailer_service.dart';
import '../../core/zmode/match_store.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/aniyomi/aniyomi_image_provider.dart';
import '../../core/kotatsu/kotatsu_image_provider.dart';
import '../../core/mihon/mihon_image_provider.dart';
import '../../core/ui/route_observer.dart';
import '../../core/ui/states.dart';
import '../companion/remote_session.dart';
import 'cubit/detail_cubit.dart';
import 'detail_handoff_wiring.dart';
import 'detail_restoration_wiring.dart';
import 'wrong_title_sheet.dart';
import 'detail_release_schedule.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_episode_rows.dart';
import 'detail_hero_meta.dart';
import 'detail_episodes_header.dart';
import 'detail_source_label.dart';
import 'detail_status_views.dart';

import 'detail_download_actions.dart';
import 'detail_prefetch.dart';
import 'detail_episode_source_matrix.dart';
import 'detail_episode_source_section.dart';
import 'detail_subtitle_matrix.dart';
import 'detail_subtitle_section.dart';
import 'detail_playback_actions.dart';
import 'detail_player_picker.dart';
import 'detail_title_actions.dart';
import 'detail_details_tab.dart';
import 'detail_source_transparency.dart';
import 'detail_overview_tab.dart';
import 'detail_scroll_rhythm.dart';
import 'detail_tab_widgets.dart';
import 'detail_screen_tv.dart';
export 'detail_screen_tv.dart' show DetailScreenTv;
export 'detail_status_views.dart' show detailTitleSearchScreen;
part 'detail_hero.dart';
part 'detail_native_trailer.dart';
part 'detail_info.dart';
part 'detail_episodes.dart';
part 'detail_skeleton.dart';


class DetailScreen extends StatelessWidget {
  const DetailScreen({
    super.key,
    required this.item,
    this.prefer,
    this.initialTab = 0,
    this.initialSeason = 1,
    this.initialCategory,
    this.initialEpisodeId,
    this.initialEpisodeNumber,
    this.initialScrollFraction = 0,
  });
  final MediaItem item;

  /// Which page opens first: 0 Overview, 1 Episodes (or Chapters), 2 Comments.
  final int initialTab;

  /// Cross-device handoff restore position (season / sub-dub /
  /// selected episode / scroll). Defaults are a fresh open.
  final int initialSeason;
  final String? initialCategory;
  final String? initialEpisodeId;
  final double? initialEpisodeNumber;
  final double initialScrollFraction;

  /// Read this title from a specific metadata catalogue. Set when it was
  /// opened from a tracker that has one, so an AniList library entry shows
  /// AniList's page even when MyAnimeList is the app-wide choice.
  final PreferredProvider? prefer;

  /// Opens with a Cue spring while the lightweight tapped-title preview shows.
  static Route<void> route(
    MediaItem item, {
    PreferredProvider? prefer,
    RouteSettings? settings,
    int initialTab = 0,
    int initialSeason = 1,
    String? initialCategory,
    String? initialEpisodeId,
    double? initialEpisodeNumber,
    double initialScrollFraction = 0,
  }) => _CueDetailRoute(
    pageBuilder: (_, _, _) => DetailScreen(
      item: item,
      prefer: prefer,
      initialTab: initialTab,
      initialSeason: initialSeason,
      initialCategory: initialCategory,
      initialEpisodeId: initialEpisodeId,
      initialEpisodeNumber: initialEpisodeNumber,
      initialScrollFraction: initialScrollFraction,
    ),
    settings: settings,
  );

  @override
  Widget build(BuildContext context) {
    // Local state restoration: a plain reopen (process death,
    // rotation recreation, navigation away and back) resumes
    // the tab/season/category/episode/scroll this profile left
    // the title on. Any explicit initial* intent from the
    // caller wins wholesale; the gate inside is fail-closed
    // for Kids/incognito/guest. Restoration only seeds these
    // initial values — nothing auto-plays.
    final position = detailInitialPositionFor(
      item: item,
      explicitTab: initialTab,
      explicitSeason: initialSeason,
      explicitCategory: initialCategory,
      explicitEpisodeId: initialEpisodeId,
      explicitScrollFraction: initialScrollFraction,
    );
    return BlocProvider(
      create: (_) => DetailCubit(
        repo: sl<CatalogueRepository>(),
        url: item.url,
        sourceId: item.sourceId,
        prefs: sl<TitlePrefsStore>(),
        seedMalId: item.malId,
        seedType: item.type,
        seedIsAdult: item.isAdult,
        // An explicit preference (opened from a tracker) wins; otherwise a
        // saved title is READ from wherever it was saved, so the page and its
        // label agree instead of one naming AniList over MAL's data.
        prefer: prefer ?? detailPreferFromName(item.savedFrom),
        initialSeason: position.season,
        initialCategory: position.category,
      )..load(),
      child: _DetailView(
        item: item,
        prefer: prefer,
        initialTab: position.tab,
        initialSeason: position.season,
        initialCategory: position.category,
        initialEpisodeId: position.episodeId,
        initialEpisodeNumber: initialEpisodeNumber,
        initialScrollFraction: position.scrollFraction,
      ),
    );
  }
}

class _CueDetailRoute extends PageRouteBuilder<void>
    with CueModalRouteMixin<void> {
  _CueDetailRoute({required super.pageBuilder, super.settings})
    : super(
        transitionDuration: MotionDurations.detailPage,
        reverseTransitionDuration: MotionDurations.pageReverse,
        // A fade, not a slide: the page eases in over 350ms on a long soft
        // curve and leaves in 220ms. The curve is applied by the motion below,
        // so the animation value is already shaped when it reaches here.
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      );

  @override
  CueMotion get motion => const CueMotion.curved(
    MotionDurations.detailPage,
    curve: Cubic(0.5, 0, 0.14, 1),
  );

  @override
  CueMotion? get reverseMotion =>
      const CueMotion.easeIn(MotionDurations.pageReverse);

  @override
  AnimationStatusListener? get onAnimationStatusChanged => null;

  @override
  bool get hideOnPushNext => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// _DetailView — StatefulWidget for the scroll-driven app-bar title fade and the
// four-tab layout (Episodes / Cast / Relations / Details). The scroll position
// and TabController are pure UI state and stay widget-level; everything
// data-related (detail / category / season / desc-expand) lives in DetailCubit
// and is consumed via BlocBuilder below.
// ─────────────────────────────────────────────────────────────────────────────

class _DetailView extends StatefulWidget {
  const _DetailView({
    required this.item,
    this.prefer,
    this.initialTab = 0,
    this.initialSeason = 1,
    this.initialCategory,
    this.initialEpisodeId,
    this.initialEpisodeNumber,
    this.initialScrollFraction = 0,
  });
  final MediaItem item;
  final int initialTab;
  final int initialSeason;
  final String? initialCategory;
  final String? initialEpisodeId;
  final double? initialEpisodeNumber;
  final double initialScrollFraction;

  /// The catalogue this title was opened from, so the name matches the data.
  final PreferredProvider? prefer;

  @override
  State<_DetailView> createState() => _DetailViewState();
}

class _DetailViewState extends State<_DetailView>
    with TickerProviderStateMixin {
  /// Banner height: tall, scaling with the screen width (about 490px on a
  /// typical phone). Set from the screen size each time the page builds.
  double _heroHeight = 320;
  static double _heroFor(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final h = (size.width * 1.25).clamp(380.0, 560.0);
    if (!isTabletLayout(context)) {
      // Detail v2: cap the phone hero at half the screen height so the
      // title facts, Play/Download and the favourite action row all sit
      // on the first screen without scrolling, even on a short phone.
      return math.min(h, math.max(300.0, size.height * 0.5));
    }
    // Tablet: the same banner, but never taller than ~60% of the screen so
    // Play and the source row are still on screen without scrolling.
    if (isWideTabletLayout(context)) {
      // Wide: a shorter banner, so the buttons and the tabs start on screen.
      return (size.height * 0.45).clamp(300.0, 560.0);
    }
    return h.clamp(380.0, math.max(380.0, size.height * 0.6));
  }

  /// Tablet only. Below ~840dp wide: the same single column as the phone,
  /// centred at a readable width. Wider: everything shares one left edge (title
  /// on the banner, a left column of buttons, then the tabs and content across
  /// the width). A phone gets [slivers] back as is.
  List<Widget> _tabletSlivers(BuildContext context, List<Widget> slivers) {
    if (!isTabletLayout(context)) return slivers;
    if (isWideTabletLayout(context) && slivers.length >= 3) {
      // Wide: one left-aligned column of buttons under the banner, on the same
      // edge as the title above and the tabs below.
      final inset =
          wideSideInset(context) - 16; // the blocks carry their own 16
      return [
        for (var i = 0; i < slivers.length; i++)
          if (i > 0 &&
              i < slivers.length - 1 &&
              slivers[i] is SliverToBoxAdapter &&
              (slivers[i] as SliverToBoxAdapter).child != null)
            SliverToBoxAdapter(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 520 + inset),
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(start: inset),
                    child: (slivers[i] as SliverToBoxAdapter).child,
                  ),
                ),
              ),
            )
          else
            slivers[i],
      ];
    }
    return [
      for (final s in slivers)
        if (s is SliverToBoxAdapter && s.child != null)
          SliverToBoxAdapter(child: tabletColumn(context, s.child!))
        else
          s,
    ];
  }

  /// The tab pages as the NestedScrollView body.
  Widget _tabletBody(BuildContext context, Widget pages) {
    if (!isTabletLayout(context)) return pages;
    if (isWideTabletLayout(context)) {
      // The tabs' own 16 + this gives the same left edge as everything above.
      final w = MediaQuery.sizeOf(context).width;
      final side = math.max(0.0, (w - kWideContentWidth) / 2) + 16;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: pages,
      );
    }
    return tabletColumn(context, pages);
  }

  bool _showAppBarTitle = false;
  bool _hasEntered = false;
  Animation<double>? _routeAnimation;

  // Predictive prefetch for this visit: resume episode + the one after it
  // (video) or the next chapter (manga), behind the Kids/incognito/NSFW
  // gate, cancelled cleanly on close or gate close. See detail_prefetch.
  final DetailPrefetchCoordinator _prefetchCoordinator =
      DetailPrefetchCoordinator();

  /// Subtitle tracks already known per episode URL, captured from the
  /// resolves prefetch already ran (never a new fetch). Scoped to one
  /// title/source/category: a scope change or a gate flip clears it,
  /// so stale languages never outlive the source they came from.
  final Map<String, List<DetailSubtitleTrackRef>> _subtitleKnownTracks = {};

  /// Resolved stream sources already known per episode URL, captured
  /// from the same prefetch resolves (never a new fetch), for the
  /// episode x source availability matrix. Same scope and gate-flip
  /// clearing as [_subtitleKnownTracks].
  final Map<String, List<DetailEpisodeSourceRef>> _episodeKnownSources = {};
  String? _subtitleBasicScope;
  String? _subtitleKnownScope;
  bool _stremioSheetOpen = false;
  final Map<(String, String), Future<ReadEntry?>> _cloudReadHistoryLookups = {};
  final Set<(String, String)> _cloudReadHistoryChecked = {};

  /// How long the viewer must stay on the screen before a source resolve is
  /// started for them. Long enough that a back-and-forth browse never starts
  /// one, short enough that a viewer reading the page still gets the warm menu.
  static const Duration _prefetchStayDelay = Duration(milliseconds: 700);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (identical(animation, _routeAnimation)) return;
    _routeAnimation?.removeStatusListener(_onRouteStatusChanged);
    _routeAnimation = animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _hasEntered = true;
    } else {
      animation.addStatusListener(_onRouteStatusChanged);
    }
  }

  void _onRouteStatusChanged(AnimationStatus status) {
    if (status != AnimationStatus.completed || _hasEntered || !mounted) return;
    setState(() => _hasEntered = true);
  }

  /// Last cubit state seen in build, for the handoff publish on
  /// tab change / episode open / dispose (dispose cannot read
  /// the cubit from context safely).
  DetailState? _lastDetailState;
  Episode? _handoffEpisode;

  /// Profile active when this page opened; restoration saves
  /// are dropped if the profile changed underneath the page.
  final String? _restorationProfileId =
      detailRestorationGate()?.profileId;

  double get _scrollFraction {
    if (!_scrollController.hasClients) return 0;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return 0;
    return (_scrollController.offset / max).clamp(0.0, 1.0);
  }

  /// Publishes this Detail position for the viewer's other
  /// device over C5 sync and saves the same position locally
  /// for state restoration on this device. Both are
  /// fail-closed (Kids/incognito/guest/unloaded identity
  /// publish and save nothing).
  void _publishHandoff({Episode? episode}) {
    if (episode != null) _handoffEpisode = episode;
    final state = _lastDetailState;
    publishDetailHandoff(
      item: widget.item,
      detailIsAdult: state?.detail?.isAdult ?? false,
      tab: _tabController.index,
      season: state?.selectedSeason ?? widget.initialSeason,
      category: state?.category ?? widget.initialCategory ?? 'sub',
      scrollFraction: _scrollFraction,
      episode: _handoffEpisode,
    );
    _saveRestoration();
  }

  /// Local restore point only — no sync, no playback. Called
  /// on tab change, episode open, scroll end and dispose so
  /// process death mid-browse still resumes near the last
  /// settled position.
  void _saveRestoration() {
    final state = _lastDetailState;
    saveDetailRestoration(
      item: widget.item,
      detailIsAdult: state?.detail?.isAdult ?? false,
      tab: _tabController.index,
      season: state?.selectedSeason ?? widget.initialSeason,
      category: state?.category ?? widget.initialCategory ?? 'sub',
      scrollFraction: _scrollFraction,
      episode: _handoffEpisode,
      fallbackEpisodeId: widget.initialEpisodeId,
      expectedProfileId: _restorationProfileId,
    );
  }

  // Filler episode numbers (from Tenrai by MAL id), for the "Filler" badge in the
  // episode list. Fetched once per malId; empty for non-anime / unlisted shows.
  Set<int> _fillerEps = const {};
  int? _fillerForMal;
  void _ensureFiller(MalId? malId) {
    if (malId == _fillerForMal) return;
    _fillerForMal = malId;
    _fillerEps = malId == null
        ? const {}
        : FillerService.instance.peekCache(malId) ?? const {};
    if (malId == null) return;
    FillerService.instance.fillerEpisodes(malId).then((s) {
      if (mounted && _fillerForMal == malId && s.isNotEmpty) {
        setState(() => _fillerEps = s);
      }
    });
  }

  // Outer scroll position (the hero/header viewport). We listen to THIS instead
  // of a NotificationListener: the listener also fires for the inner TabBarView
  // lists (whose pixels start at 0), which flipped the title back OFF as soon as
  // you scrolled deeper into the episode list. NestedScrollView.controller drives
  // the OUTER viewport only, so its offset stays past the threshold once the hero
  // has collapsed — the title stays visible no matter how far the body scrolls.
  /// How far the page has been pulled down past its top, in px (0 at rest).
  /// The banner zooms with it, then eases back when the finger lifts.
  final ValueNotifier<double> _pull = ValueNotifier<double>(0);
  double _pullFrom = 0;
  late final AnimationController _pullBack =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 280),
      )..addListener(() {
        _pull.value =
            _pullFrom * (1 - Curves.easeOutCubic.transform(_pullBack.value));
      });

  static const double _maxPull = 160;

  bool _onScrollNotification(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is OverscrollNotification &&
        n.overscroll < 0 &&
        n.dragDetails != null) {
      // Pulling down while already at the top: the page does not move, the
      // banner grows instead. Halved, so it feels like pulling on rubber.
      _pullBack.stop();
      _pull.value = (_pull.value - n.overscroll * 0.55).clamp(0, _maxPull);
    } else if (n is ScrollEndNotification && _pull.value > 0) {
      _pullFrom = _pull.value;
      _pullBack.forward(from: 0);
    }
    if (n is ScrollEndNotification) {
      // Settled scroll is a restore point: process death
      // after this resumes here, not at the last tab change.
      _saveRestoration();
    }
    return false;
  }

  late final ScrollController _scrollController = ScrollController()
    ..addListener(_onScroll);

  late final TabController _tabController = TabController(
    animationDuration: Duration.zero,
    initialIndex: widget.initialTab.clamp(0, 2),
    length: 3,
    vsync: this,
  );

  // ── My List (status-organised library) ────────────────────────────────────
  final MyListStore _myList = sl<MyListStore>();
  final ListStatusStore _listStatus = sl<ListStatusStore>();
  late WatchStatus? _status = _listStatus.statusOf(widget.item);
  late bool _inMyList = _status != null || _myList.contains(widget.item);

  // ── Trailer (metadata-API lookup) ─────────────────────────────────────────
  // Resolved lazily once per detail load and cached so the hero player doesn't
  // refetch on every rebuild. Yields a YouTube id or null; once it resolves the
  // hero swaps its static cover backdrop for an autoplaying, muted, looping
  // player (Netflix-style).
  Future<String?>? _trailerFuture;

  /// Poster-tinted background colour for the adaptive wash (null → normal
  /// theme background). Extraction runs once per hero-art URL.
  final ValueNotifier<Color?> _tint = ValueNotifier(null);

  /// Every teardown step of this state, released in the exact
  /// sequence the hand-written dispose used (FIFO). Cleanups are
  /// registered in dispose order at the top of [initState]; steps
  /// over fields assigned later (timers, warmup pool, route
  /// animation) read the field when they run, and the two borrowed
  /// listeners register at their original point in [initState].
  final _scope = DisposableScope(order: DisposableOrder.fifo);
  ImageUrl? _tintUrl;

  /// Official TMDB title logo (null → plain text title). Resolved once per
  /// page when the Title artwork toggle is on; the service caches hits in
  /// memory + Hive, so repeat opens don't pop.
  ImageUrl? _logoUrl;

  /// TMDB backdrop for an AniList anime (keyed by item id), once resolved —
  /// AniList's own `bannerImage` is often missing or low-res. No entry keeps
  /// today's banner.
  final Map<String, String> _tmdbBanners = {};

  /// Fail-closed gate for adult trailer/gallery media (see
  /// detail_media_gallery.dart). Unregistered prefs/profile count as a
  /// closed gate, never as permission.
  bool _sensitiveMediaAllowed(MediaDetail detail) =>
      detailSensitiveMediaAllowedNow(
        isAdult: detail.isAdult || widget.item.isAdult,
      );

  /// Rebuilds gated media the moment a gate flips (incognito,
  /// adult-metadata toggle, profile switch/load) instead of at the next
  /// unrelated rebuild.
  Listenable get _mediaGateChanges => detailSensitiveMediaGateChanges();

  /// Resolve once; only the hero listens for the result. A closed gate
  /// never even asks the metadata APIs for an adult title's trailer.
  void _resolveTrailer(MediaDetail detail) {
    if (!_sensitiveMediaAllowed(detail)) return;
    _trailerFuture ??= sl<TrailerService>().youtubeId(
      title: detail.title,
      englishTitle: detail.englishTitle,
      type: detail.type,
      year: detail.year,
    );
  }

  /// The trailer lookup for a gated subtree builder. A gate flip only
  /// rebuilds those subtrees (AnimatedBuilder), not the parent build
  /// that normally calls [_resolveTrailer] — so resolving here is what
  /// makes a gate that opens after the page built (adult toggle turned
  /// on in Settings, incognito off, profile load landing) actually
  /// start the lookup instead of leaving button/autoplay absent until
  /// an unrelated parent rebuild. Idempotent via `??=` above.
  Future<String?>? _trailerFutureFor(MediaDetail detail) {
    _resolveTrailer(detail);
    return _trailerFuture;
  }

  @override
  void initState() {
    super.initState();
    _scope.addDisposable(
      () => _routeAnimation?.removeStatusListener(_onRouteStatusChanged),
    );
    _scope.addDisposable(() => _playerWarmupTimer?.cancel());
    _scope.addDisposable(() {
      final prepared = _playerWarmupPool;
      if (prepared != null) unawaited(prepared.clear());
    });
    // Leaving before the stay-delay elapsed: no viewer is here to warm a menu
    // for, so the pending resolve never starts.
    _scope.addDisposable(_prefetchCoordinator.cancel);
    // A gate flip AFTER the stay-delay fired (incognito on, profile
    // switch into Kids, an NSFW switch off) must cancel the plan and
    // drop its cache at once — not merely stop the next target while
    // the already-warmed entries stay consumable.
    void recheckPrefetchGate() {
      _prefetchCoordinator.recheckGate();
      // The same flip pulls the subtitle matrix: captured languages
      // came from speculative resolves the flip just cancelled, and a
      // new profile must not inherit the previous one's matrix.
      if (_subtitleKnownTracks.isNotEmpty ||
          _episodeKnownSources.isNotEmpty) {
        _subtitleKnownTracks.clear();
        _episodeKnownSources.clear();
        if (mounted) setState(() {});
      }
    }
    _scope.addListener(IncognitoMode.notifier, recheckPrefetchGate);
    _scope.addListener(PlaybackPrefs.nsfwSwitchChanges, recheckPrefetchGate);
    if (sl.isRegistered<ViewerProfileStore>()) {
      final profiles = sl<ViewerProfileStore>();
      _scope.addListener(profiles.active, recheckPrefetchGate);
      _scope.addListener(profiles.identityRevision, recheckPrefetchGate);
      _scope.addListener(profiles.contextRevision, recheckPrefetchGate);
    }
    // Back to generic "Browsing" when leaving the detail.
    _scope.addDisposable(() {
      if (sl.isRegistered<DiscordRpc>()) sl<DiscordRpc>().setBrowsing();
    });
    _scope.addDisposable(() => _pullBack.dispose());
    _scope.addDisposable(_pull.dispose);
    _scope.addDisposable(() => _scrollController.dispose());
    _scope.addListener(_tint, _onTintChanged);
    _scope.addListener(ThemeController.revision, _onThemeRevision);
    _scope.addDisposable(_tint.dispose);
    _scope.addDisposable(() => _tabController.dispose());
    void onTabChanged() {
      if (!_tabController.indexIsChanging) _publishHandoff();
    }

    _tabController.addListener(onTabChanged);
    _scope.addDisposable(
      () => _tabController.removeListener(onTabChanged),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _publishHandoff();
      final fraction = widget.initialScrollFraction;
      if (fraction > 0 && _scrollController.hasClients) {
        final max = _scrollController.position.maxScrollExtent;
        if (max > 0) _scrollController.jumpTo(max * fraction.clamp(0.0, 1.0));
      }
    });
    // The TV page looks up its own logo and a screen-sized backdrop. Running
    // these too made a TV decode the 4K TMDB original it never shows: about
    // two seconds of stalled frames and 33 MB of memory per title.
    if (!sl<AppMode>().isTv) {
      _loadLogo();
      _loadTmdbBanner();
    }
    _schedulePlayerWarmup();
    // Discord Rich Presence: "Looking at <title>" while this detail is open.
    // Phone remote: tell the paired TV which title the phone is looking at,
    // so it can show an "On your phone" banner. Best effort; errors ignored.
    final remote = RemoteSession.instance;
    if (remote.remoteMode && remote.connected) {
      unawaited(
        remote
            .command('browseStatus', {'title': widget.item.title})
            .catchError((_) => <String, dynamic>{}),
      );
    }
    if (sl.isRegistered<DiscordRpc>()) {
      sl<DiscordRpc>().setBrowsing(
        title: widget.item.title,
        posterUrl: widget.item.cover,
      );
    }
  }

  Timer? _playerWarmupTimer;
  MpvPlayerPool? _playerWarmupPool;

  void _schedulePlayerWarmup() {
    if (!sl.isRegistered<MpvPlayerPool>() ||
        sl<AppMode>().isTv ||
        widget.item.type == ProviderType.manga ||
        widget.item.type == ProviderType.novel) {
      return;
    }
    // Do not construct a native core during the detail-page transition.
    _playerWarmupTimer = Timer(_prefetchStayDelay, () {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route?.isCurrent != true ||
          (route?.animation != null &&
              route!.animation!.status != AnimationStatus.completed)) {
        return;
      }
      final prefs = sl<PlaybackPrefs>();
      if (prefs.externalPlayerPackage.isNotEmpty) return;
      _playerWarmupPool = sl<MpvPlayerPool>();
      _playerWarmupPool!.warmUp(libass: prefs.styledSubtitles);
    });
  }


  /// Artwork gallery (pub.dev Top10 #9): poster + banner enlarged with
  /// zoom/pan. Fail-closed — adult or unknown-status artwork needs a
  /// loaded non-Kids identity, incognito off, and an 18+ toggle on, and
  /// the open gallery closes itself if that gate flips.
  void _openArtworkGallery(MediaDetail detail, MediaItem item) {
    final images = dedupeGalleryImages(
      [
        detail.cover ?? item.cover,
        detail.banner ?? item.banner,
        item.landscapePoster,
      ],
      headers: detail.coverHeaders ?? item.coverHeaders,
    );
    if (images.isEmpty) return;
    final genres = [...detail.genres, ...item.genres];
    final isAdult =
        detail.isAdult || item.isAdult || genres.any(isAdultGenreName);
    final adultKnown = detail.adultFlagReported || genres.isNotEmpty;
    ImageGalleryGate gate() {
      final store = sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
      final prefs = sl<PlaybackPrefs>();
      return ImageGalleryGate(
        identityLoaded: store?.isLoadedForCurrentUser ?? false,
        isKids: store?.activeProfile.isKids ?? true,
        incognito: IncognitoMode.on,
        adultToggleOn: prefs.adultMetadata || prefs.nsfwSources,
      );
    }

    openImageGallery(
      context,
      images: images,
      title: detail.title,
      isAdult: isAdult,
      adultKnown: adultKnown,
      gate: gate(),
      gateListenable: Listenable.merge([
        IncognitoMode.notifier,
        PlaybackPrefs.nsfwSourcesChanges,
        if (sl.isRegistered<ViewerProfileStore>())
          sl<ViewerProfileStore>().active,
      ]),
      gateBuilder: gate,
    );
  }

  /// Repaint the pinned app bar in the new tint: it paints the same wash as the
  /// body, so the bar must follow the extracted colour to stay opaque.
  void _onTintChanged() {
    if (mounted) setState(() {});
  }

  /// Any theme change rebuilds: picks up the Title artwork toggle being
  /// flipped while this page is open (on → resolve the logo, off → text).
  void _onThemeRevision() {
    if (!mounted) return;
    if (!ThemeController.titleLogo) {
      if (_logoUrl != null) setState(() => _logoUrl = null);
      return;
    }
    if (_logoUrl == null) {
      _loadLogo();
    } else {
      setState(() {});
    }
  }

  /// Stremio title search stays in its addon catalogue.
  Future<void> _onTitleTap(String title) async {
    final req = await showTitleSearchPopup(context, title);
    if (!mounted || req == null) return;
    await Navigator.of(context).pushTitleSearch<void>(PageBuilderRouteArgs(builder: (_) => detailTitleSearchScreen(
          title: title,
          sourceId: widget.item.sourceId,
          choice: req,
        )));
  }

  /// Plain-text titles (the Title artwork toggle only swaps in a logo once
  /// one has actually resolved — and back to text if it fails to load).
  /// Display size, as in the owner design (logo artwork, else white 36pt).
  Widget _headerTitleText(String title) => Text(
    title,
    textAlign: TextAlign.center,
    style: AppText.heroTitle,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  );

  Widget _barTitleText(String title) => Text(
    title,
    style: AppText.headline,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );

  /// Best-effort TMDB title-logo lookup (no-op unless the toggle is on).
  /// Stays text until (and unless) a logo resolves; a genuine "no logo"
  /// simply never sets [_logoUrl].
  Future<void> _loadLogo({WebUrl? failedUrl}) async {
    if (!ThemeController.titleLogo) return;
    if (!sl.isRegistered<TitleLogoService>()) return;
    if (failedUrl != null && failedUrl != WebUrl.fromNullable(_logoUrl)) return;
    final item = widget.item;
    try {
      final service = sl<TitleLogoService>();
      final url = failedUrl == null
          ? await service.logoFor(item)
          : await service.fallbackFor(item, failedUrl);
      if (!mounted ||
          !ThemeController.titleLogo ||
          widget.item.id != item.id ||
          widget.item.sourceId != item.sourceId) {
        return;
      }
      if (_logoUrl != url && (url != null || failedUrl != null)) {
        setState(() => _logoUrl = ImageUrl.fromNullable(url));
      }
    } catch (e) {
      ErrorReporting.warning('logo resolve failed: $e', context: 'detail');
    }
  }

  /// Best-effort TMDB backdrop lookup for an AniList anime. No-op for every
  /// other provider — their own banner is already good.
  void _loadTmdbBanner() {
    final item = widget.item;
    loadTmdbBanners(
      [item],
      _tmdbBanners,
      context: context,
      mounted: () =>
          mounted &&
          widget.item.id == item.id &&
          widget.item.sourceId == item.sourceId,
      onResolved: (id, url) => setState(() => _tmdbBanners[id] = url),
    );
  }

  @override
  void dispose() {
    if (!sl<AppMode>().isTv) _publishHandoff();
    _scope.dispose();
    super.dispose();
  }

  /// Predictive warm for this title: the resume episode plus the ONE
  /// episode after it (video), or the ONE chapter after the reading
  /// resume point (manga). Bounded, background-lane, and gated
  /// fail-closed — Kids needs proven-safe, incognito warms nothing, an
  /// adult title needs its own ecosystem's NSFW switch, and a source
  /// in its fresh search-dead window is never probed on a guess (that
  /// window proves a hard search error only; a 429/blocked source
  /// reads as alive in the health store and is not skipped by it).
  ///
  /// Only starts after the viewer has demonstrably stayed on the page.
  /// Z Mode warms through the already-matched source ONLY, via the
  /// resolver's matched-only prefetch: an empty matched answer never
  /// falls back to an Auto Resolve sweep. The gate is re-read live
  /// when the stay-delay fires, before each target, and from the
  /// incognito/profile/NSFW listeners, so a flip at any point drops
  /// the plan and its cache; leaving the page does the same.
  void _scheduleDetailPrefetch(DetailPrefetchRequest request) {
    final item = widget.item;
    final detail = request.detail;
    final subtitleScope =
        '${item.sourceId}|${item.url}|${detail.sourceId}|'
        '${detail.type.name}|${request.category}';
    if (subtitleScope != _subtitleBasicScope) {
      _subtitleBasicScope = subtitleScope;
      _subtitleKnownScope = null;
      _subtitleKnownTracks.clear();
      _episodeKnownSources.clear();
    }
    if (item.sourceId == stremioSourceId) {
      _prefetchCoordinator.cancel();
      return;
    }
    final targets = detailPrefetchTargetIndices(
      episodes: detail.episodes,
      resumeIndex: request.resumeIndex,
      type: detail.type,
    );
    if (targets.isEmpty) {
      _prefetchCoordinator.cancel();
      return;
    }
    final isManga = detail.type == ProviderType.manga;
    final zMode = item.sourceId == ZmodeIds.sourceId;
    final matched = zMode && !isManga ? _zModeMatchedSource() : null;
    if (zMode && !isManga && matched == null) {
      _prefetchCoordinator.cancel();
      return;
    }
    // The detail's own source wins over the tapped item's: after an
    // in-page source switch the episode list is the new source's, and
    // warming it through the old source would resolve the wrong title.
    final detailSourceId =
        detail.sourceId.isNotEmpty && detail.sourceId != ZmodeIds.sourceId
        ? detail.sourceId
        : null;
    final effectiveSourceId = isManga
        ? (detailSourceId ?? item.sourceId)
        : (matched?.sourceId ?? detailSourceId ?? item.sourceId);
    if (effectiveSourceId == ZmodeIds.sourceId) {
      // Catalogue partial with no matched source yet: nothing known to
      // warm through. The matched detail landing reschedules.
      _prefetchCoordinator.cancel();
      return;
    }
    final targetEpisodes = [for (final i in targets) detail.episodes[i]];
    final effectiveScope = '$subtitleScope|$effectiveSourceId';
    if (effectiveScope != _subtitleKnownScope) {
      _subtitleKnownScope = effectiveScope;
      _subtitleKnownTracks.clear();
      _episodeKnownSources.clear();
    }
    final captureScope = effectiveScope;
    void captureSubtitleTracks(Episode episode, List<VideoSource> sources) {
      // Empty means the resolve found nothing playable: subtitle
      // languages stay unknown, never known-none.
      if (sources.isEmpty || !mounted) return;
      if (_subtitleKnownScope != captureScope) return;
      setState(() {
        _subtitleKnownTracks[episode.url] = detailSubtitleTracksOfSources(
          sources,
        );
        _episodeKnownSources[episode.url] =
            detailEpisodeSourceRefsOfSources(sources);
      });
    }

    bool gateOpen() {
      final prefs = sl.isRegistered<PlaybackPrefs>()
          ? sl<PlaybackPrefs>()
          : null;
      final health = sl.isRegistered<SourceHealthStore>()
          ? sl<SourceHealthStore>()
          : null;
      return detailPrefetchBlock(
            incognito: IncognitoMode.on,
            isKids: detailIsKidsProfile(),
            itemIsAdult: item.isAdult,
            detailIsAdult: detail.isAdult,
            genres: [...item.genres, ...detail.genres],
            ageRating: request.ageRating,
            // Per ecosystem, never an OR across switches: a metadata
            // title needs adultMetadata plus its resolving source's
            // switch, an Aniyomi source needs showNsfwAniyomi, every
            // other source needs nsfwSources. Fail closed when prefs
            // are unavailable: adult warms nothing.
            nsfwAllowed:
                prefs != null &&
                detailPrefetchNsfwAllowed(
                  titleIsMetadata: zMode,
                  effectiveSourceId: effectiveSourceId,
                  nsfwSources: prefs.nsfwSources,
                  adultMetadata: prefs.adultMetadata,
                  showNsfwAniyomi: prefs.showNsfwAniyomi,
                ),
            sourceSkippable:
                health?.isSkippable(EntityId(effectiveSourceId)) ?? false,
            dataSaver: DataSaverPrefs.enabled,
          ) ==
          DetailPrefetchBlock.none;
    }

    if (!gateOpen()) {
      _prefetchCoordinator.cancel();
      return;
    }
    _prefetchCoordinator.schedule(
      key:
          '${item.sourceId}|${item.url}|${request.category}|'
          '${detail.type.name}|$effectiveSourceId|'
          '${targetEpisodes.map((e) => e.url).join(',')}',
      delay: _prefetchStayDelay,
      stillAllowed: () => mounted && gateOpen(),
      run: (alive) async {
        bool live() => alive() && mounted && gateOpen();
        for (final episode in targetEpisodes) {
          if (!live()) return;
          if (isManga) {
            await ProviderManager.inBackground(
              () => inProviderCaller(
                () => sl<SourceRepository>().warmPages(
                  ChapterUrl(episode.url),
                  sourceId: effectiveSourceId,
                ),
                live,
              ),
            );
          } else if (zMode) {
            // Matched-only, fail-closed: the resolver warms exactly
            // the matched source and an empty answer stops there —
            // never an Auto Resolve sweep over every candidate.
            // Sequential: the next episode only warms if this one
            // settled and the viewer (and gate) are still here.
            if (!sl.isRegistered<PlaybackResolver>()) return;
            final sources = await ProviderManager.inBackground(
              () => inProviderCaller(
                () => sl<PlaybackResolver>().prefetchMatched(
                  EpisodeUrl(episode.url),
                  effectiveSourceId,
                  category: request.category,
                ),
                live,
              ),
            ).catchError((_) => <VideoSource>[]);
            if (live()) captureSubtitleTracks(episode, sources);
          } else {
            // One-shot 2-minute prefetch entry, awaited so the two
            // targets warm SEQUENTIALLY: the next guess only starts
            // once this one settled and the gate is still open. The
            // background lane serialises JS-provider calls behind the
            // viewer's taps, and a queued call is abandoned if the
            // viewer leaves.
            await ProviderManager.inBackground(
              () => inProviderCaller(
                () => sl<SourceRepository>().prefetchAndWait(
                  EpisodeUrl(episode.url),
                  sourceId: effectiveSourceId,
                ),
                live,
              ),
            ).catchError((_) {});
            // Read back what that warm already resolved — peek never
            // starts a new resolve — so the matrix can show this
            // episode's subtitle languages before Play.
            if (live() && sl.isRegistered<SourceRepository>()) {
              final sources = await sl<SourceRepository>()
                  .peekResolvedSources(
                    EpisodeUrl(episode.url),
                    sourceId: effectiveSourceId,
                  );
              if (sources != null && live()) {
                captureSubtitleTracks(episode, sources);
              }
            }
          }
        }
      },
      onCancel: () {
        for (final episode in targetEpisodes) {
          if (isManga) {
            if (!sl.isRegistered<SourceRepository>()) return;
            sl<SourceRepository>().forgetWarmedPages(
              ChapterUrl(episode.url),
              sourceId: effectiveSourceId,
            );
          } else if (zMode) {
            // The guess landed under the source's own episode URL
            // plus the winner map; only the resolver knows both keys.
            // Explicit Play cache for the same episode survives.
            if (!sl.isRegistered<PlaybackResolver>()) return;
            sl<PlaybackResolver>().cancelPrefetchedMatched(
              EpisodeUrl(episode.url),
              category: request.category,
              sourceId: effectiveSourceId,
            );
          } else {
            if (!sl.isRegistered<SourceRepository>()) return;
            sl<SourceRepository>().cancelPrefetch(
              EpisodeUrl(episode.url),
              sourceId: effectiveSourceId,
            );
          }
        }
      },
    );
  }

  /// The source already matched to this title, or null when none is — a local
  /// lookup, no network.
  SourceMatch? _zModeMatchedSource() {
    if (!sl.isRegistered<MatchStore>()) return null;
    final c = ZmodeIds.parseShow(widget.item.url);
    if (c == null) return null;
    return sl<MatchStore>().bestFor(c);
  }

  // ── Scroll-driven app-bar title fade. PRESERVED EFFECT — reads the outer
  // NestedScrollView offset (Sozo Read's pattern). The title fades in as the
  // hero scrolls past and STAYS in while the body scrolls. ──────────────────
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final shouldShow =
        _scrollController.offset > (_heroHeight - kToolbarHeight - 24);
    if (shouldShow != _showAppBarTitle) {
      setState(() => _showAppBarTitle = shouldShow);
    }
  }

  // Tracker-driven episode grey-out: the connected tracker's watched-episode
  // count, fetched once after the detail loads (null until then / no match).
  int? _trackerProgress;

  /// Whether any connected tracker has this title on a list. Drives the
  /// Tracking action's icon — separate from [_trackerProgress] because a title
  /// can be tracked at episode 0 (Planning), which is still "tracked".
  bool _tracked = false;

  /// Next episode to air, from the tracker entry fetched for progress. Null
  /// for a finished show, a movie, or a title with no tracker match — the row
  /// hides rather than claiming it doesn't know.
  int? _nextAiringEpisode;
  DateTime? _nextAiringAt;
  bool _trackerFetchStarted = false;
  bool get _subscribed =>
      sl<SubscriptionStore>().contains(widget.item.sourceId, widget.item.url);

  /// Every transient message on this screen. A toast rather than a SnackBar:
  /// the bar docks to the bottom edge under the floating dock, pushes the
  /// layout around, and one is still on screen while the next arrives.
  void _snack(String msg) {
    if (!mounted) return;
    showAppToast(context, msg);
  }

  // ── Extracted action groups (god-file split round 2) ─────────────────────
  // The title/player-picker/playback/download methods live in their own
  // libraries as action classes; these factories hand them the live state
  // (getters/setters/callbacks) and the thin wrappers below keep every
  // existing call site — and tear-off — exactly as it was.

  DetailTitleActions _titleActions() => DetailTitleActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: setState,
    itemOf: () => widget.item,
    myList: _myList,
    listStatus: _listStatus,
    status: () => _status,
    setStatus: (v) => _status = v,
    setInMyList: (v) => _inMyList = v,
    trackerProgress: () => _trackerProgress,
    setTrackerProgress: (v) => _trackerProgress = v,
    setTracked: (v) => _tracked = v,
    setNextAiringEpisode: (v) => _nextAiringEpisode = v,
    setNextAiringAt: (v) => _nextAiringAt = v,
    trackerFetchStarted: () => _trackerFetchStarted,
    setTrackerFetchStarted: (v) => _trackerFetchStarted = v,
    subscribed: () => _subscribed,
    snack: _snack,
  );

  DetailPlayerPickerActions _pickerActions() => DetailPlayerPickerActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: setState,
    itemOf: () => widget.item,
    snack: _snack,
    stremioSheetOpen: () => _stremioSheetOpen,
    setStremioSheetOpen: (v) => _stremioSheetOpen = v,
    openPlayer: _openPlayer,
    sweepForEpisode: (ep) => _playbackActions().sweepForEpisode(ep),
  );

  DetailPlaybackActions _playbackActions() => DetailPlaybackActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: setState,
    itemOf: () => widget.item,
    myList: _myList,
    listStatus: _listStatus,
    logoUrl: () => _logoUrl,
    pickStremioSource: (eps, i, detail) =>
        _pickerActions().pickStremioSource(eps, i, detail),
    pickMirror: (ep, label) => _pickerActions().pickMirror(ep, label),
    rememberPick: (picked) => _pickerActions().rememberPick(picked),
    sendsToTv: ({playerOverride, initialSource}) => _pickerActions()
        .sendsToTv(
          playerOverride: playerOverride,
          initialSource: initialSource,
        ),
    readingSourceIdOf: _readingSourceId,
    readResumeIndex: _readResumeIndex,
    loadCloudReadHistory: _loadCloudReadHistory,
    resumeIndex: _resumeIndex,
    hasVideoResume: (eps) => _downloadActions().hasVideoResume(eps),
    refreshAfterReading: _refreshAfterReading,
  );

  DetailDownloadActions _downloadActions() => DetailDownloadActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: setState,
    itemOf: () => widget.item,
    snack: _snack,
    trackerProgress: () => _trackerProgress,
    cloudReadHistoryLookups: _cloudReadHistoryLookups,
    cloudReadHistoryChecked: _cloudReadHistoryChecked,
  );

  Future<void> _openListSheet(MediaDetail detail) =>
      _titleActions().openListSheet(detail);

  void _maybeFetchTrackerProgress(MediaDetail detail) =>
      _titleActions().maybeFetchTrackerProgress(detail);

  bool _trackingAvailable(MediaDetail detail) =>
      _titleActions().trackingAvailable(detail);

  Future<void> _openTrackingSheet(MediaDetail detail) =>
      _titleActions().openTrackingSheet(detail);

  Future<void> _openRelation(MediaRelation r) =>
      _titleActions().openRelation(r);

  void _share(
    MediaDetail detail,
    String sourceName, {
    int? season,
    Episode? episode,
  }) => _titleActions().share(
    detail,
    sourceName,
    season: season,
    episode: episode,
  );

  Future<void> _openSourceSite() => _titleActions().openSourceSite();

  Future<void> _toggleSubscribe(MediaDetail detail) =>
      _titleActions().toggleSubscribe(detail);

  Future<void> _switchSource() => _pickerActions().switchSource();

  Future<void> _pickPlayerFor(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category,
  ) => _pickerActions().pickPlayerFor(episodes, index, detail, category);

  Future<void> _openPlayer(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    PlayerChoice? playerOverride,
    VideoSource? initialSource,
    DetailFunnelOrigin origin = DetailFunnelOrigin.detail,
    DetailFunnelAttempt? funnelAttempt,
  }) => _playbackActions().openPlayer(
    episodes,
    index,
    detail,
    category,
    playerOverride: playerOverride,
    initialSource: initialSource,
    origin: origin,
    funnelAttempt: funnelAttempt,
  );

  /// Push the in-app trailer player for a resolved YouTube
  /// id. The gate is re-checked at open time: an id resolved
  /// while it was open must not play after it closes.
  void _openTrailer(VideoId videoId, MediaDetail detail) {
    if (!_sensitiveMediaAllowed(detail)) return;
    _playbackActions().openTrailer(videoId);
  }

  String _downloadLabel(
    AppLocalizations l10n,
    List<Episode> seasonEps,
    bool hasMultipleSeasons,
    int currentSeason,
  ) => _downloadActions()
      .downloadLabel(l10n, seasonEps, hasMultipleSeasons, currentSeason);

  String? _filmMeta(MediaDetail detail) =>
      _downloadActions().filmMeta(detail);

  int _resumeIndex(List<Episode> eps) => _downloadActions().resumeIndex(eps);

  SourceId _readingSourceId(MediaDetail detail) =>
      _downloadActions().readingSourceId(detail);

  ({int index, bool hasResume}) _readResumeIndex(
    List<Episode> chapters, {
    required SourceId sourceId,
  }) => _downloadActions().readResumeIndex(chapters, sourceId: sourceId);

  Future<ReadEntry?> _loadCloudReadHistory(SourceId sourceId) =>
      _downloadActions().loadCloudReadHistory(sourceId);

  Future<void> _openDownloadSheet({
    required MediaDetail detail,
    required String category,
    required Map<int, List<Episode>> episodesBySeason,
    required int initialSeason,
  }) => _downloadActions().openDownloadSheet(
    detail: detail,
    category: category,
    episodesBySeason: episodesBySeason,
    initialSeason: initialSeason,
  );

  Future<void> _downloadSingle(
    Episode ep,
    MediaDetail detail,
    String category,
  ) => _downloadActions().downloadSingle(ep, detail, category);

  Future<void> _downloadChapter(Episode ep, MediaDetail detail) =>
      _downloadActions().downloadChapter(ep, detail);

  Future<void> _downloadChapters(List<Episode> eps, MediaDetail detail) =>
      _downloadActions().downloadChapters(eps, detail);

  /// instead of silently doing nothing.
  /// Re-read the chapter list's state after the reader closes.
  ///
  /// [ReadStore] is a plain Hive box with no change notification, and the push
  /// below was fire-and-forget, so a chapter finished in the reader stayed
  /// un-dimmed until something else happened to rebuild this screen — leaving
  /// on the app and coming back showed it correctly, which is what made it
  /// look like the read was not being saved. It always was.
  ///
  /// Deliberately scoped to the READER only. The video player push has the
  /// same shape, but episodes read their state from [ResumeStore] through a
  /// different path; changing that is a separate job and not worth risking
  /// here.
  void _refreshAfterReading(Object? _) {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => detailProfileAware(_buildDetail);

  Widget _buildDetail(BuildContext context) {
    if (detailKidsClassification(
          isKids: detailIsKidsProfile(),
          itemIsAdult: widget.item.isAdult,
          detailIsAdult: false,
          genres: widget.item.genres,
        ) ==
        DetailKidsClassification.blocked) {
      _prefetchCoordinator.cancel();
      return const DetailKidsBlocked();
    }
    if (sl<AppMode>().isTv) {
      return DetailScreenTv(
        item: widget.item,
        initialTab: widget.initialTab,
        initialSeason: widget.initialSeason,
        initialCategory: widget.initialCategory,
        initialEpisodeId: widget.initialEpisodeId,
      initialEpisodeNumber: widget.initialEpisodeNumber,
        subtitleKnownTracks: _subtitleKnownTracks,
        episodeKnownSources: _episodeKnownSources,
        onDetailPrefetch: Platform.isAndroid
            ? _scheduleDetailPrefetch
            : null,
        // TV Kids-blocked (detail/badge evidence) must cancel the
        // coordinator the parent owns, cache included.
        onPrefetchCancel: _prefetchCoordinator.cancel,
      );
    }
    _heroHeight = _heroFor(context);
    // Kids + no classification evidence yet: a neutral loader, never
    // the tapped art/title, until the detail proves the title safe.
    if (detailKidsClassification(
          isKids: detailIsKidsProfile(),
          itemIsAdult: widget.item.isAdult,
          detailIsAdult: false,
          genres: widget.item.genres,
        ) ==
        DetailKidsClassification.unknown) {
      final pending = context.read<DetailCubit>().state;
      if (pending is DetailFailureState) {
        // Error before classification: blocked, never the opening
        // preview's art/title flash.
        _prefetchCoordinator.cancel();
        return const DetailKidsBlocked();
      }
      if (pending.detail == null) {
        return const DetailLoading();
      }
    }
    if (!_hasEntered) {
      final opening = context.read<DetailCubit>().state;
      if (opening is DetailLoadingState) {
        return const DetailLoading();
      }
      // The preview draws the tapped art and title; an adult detail that
      // already landed must not flash through it in a Kids profile.
      final openingDetail = opening.detail;
      if (openingDetail != null &&
          detailBlockedForKids(
            isKids: detailIsKidsProfile(),
            itemIsAdult: widget.item.isAdult,
            detailIsAdult: openingDetail.isAdult,
            genres: [...widget.item.genres, ...openingDetail.genres],
            ageRating: opening.badges?.ageRating,
          )) {
        _prefetchCoordinator.cancel();
        return const DetailKidsBlocked();
      }
      return _DetailOpeningPreview(item: widget.item, heroHeight: _heroHeight);
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          // Adaptive colour: poster-tinted wash behind the scroll view, only
          // while the setting is on. The NestedScrollView's own background is
          // transparent, so the tint shows through the body; the pinned bars
          // paint that same tint themselves so content never shows through.
          if (ThemeController.adaptiveColour)
            PosterTintLayer(
              notifier: _tint,
              duration: detailAdaptiveColourDuration,
            ),
          Material(
            type: MaterialType.transparency,
            child: BlocListener<DetailCubit, DetailState>(
              // Detail funnel entry stage: first loaded page (or a
              // load failure) per attempt. Closed-enum only; the
              // gate inside DetailFunnel decides whether anything
              // is emitted at all.
              listenWhen: (prev, curr) =>
                  prev is DetailLoadingState &&
                  curr is! DetailLoadingState,
              listener: (context, state) {
                DetailFunnel.recordDetail(
                  action: DetailFunnelAction.view,
                  outcome: state is DetailContentState
                      ? DetailFunnelOutcome.success
                      : DetailFunnelOutcome.failure,
                  type: state.detail?.type ?? widget.item.type,
                  surface: DetailFunnelSurface.phone,
                  origin: DetailFunnelOrigin.detail,
                );
              },
              child: BlocBuilder<DetailCubit, DetailState>(
              builder: (context, state) {
                _lastDetailState = state;
                // Loading and loaded are two different screens; crossfade
                // between them so the page never blinks from one to the other.
                // Everything after loading shares one key, so ordinary updates
                // (cast arriving, a source switch) do not replay the fade.
                Widget phase() {
                  if (state is DetailLoadingState) {
                    // Nothing is shown until there is something real to show:
                    // the whole screen is the page colour and one centred loader.
                    return const DetailLoading();
                  }
                  // A Cloudflare challenge blocks the page whether the
                  // load failed outright or a refresh of landed content
                  // hit it — the solve view wins over both.
                  final cloudflareUrl = state.cloudflareUrl;
                  if (cloudflareUrl != null) {
                    return DetailCloudflareBlocked(
                      url: WebUrl(cloudflareUrl),
                      isMangayomi:
                          widget.item.sourceId.startsWith('mg:') ||
                          (state.detail?.sourceId.startsWith('mg:') ?? false),
                    );
                  }
                  if (state is DetailFailureState) {
                    // The row you tapped already carried a title and a cover, so a
                    // failed fetch does not have to blank the page — keep what we
                    // have and say what is missing over it. A rate limit especially:
                    // it passes on its own, and the wait is the useful part.
                    final fallback = _detailFromItem(widget.item);
                    if (fallback != null) {
                      return Stack(
                        children: [
                          _buildBody(
                            context,
                            state,
                            fallback,
                            sourceMetadataReady: false,
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LoadFailureBanner(
                              service: detailSourceLabel(
                                widget.item.sourceId,
                                url: widget.item.url,
                                savedFrom: widget.item.savedFrom,
                              ),
                              // Same distinction Home draws: a metadata catalogue and
                              // an installed source fail alike but read differently.
                              isMetadataProvider:
                                  widget.item.sourceId == ZmodeIds.sourceId,
                              error: state.error,
                            ),
                          ),
                        ],
                      );
                    }
                    // Offline is not the title failing: saying "failed to load this
                    // title" over a dropped connection sends people hunting a
                    // problem that isn't there.
                    final offline = state.error == 'offline';
                    return EmptyState(
                      icon: offline
                          ? Icons.wifi_off_rounded
                          : Icons.error_outline,
                      message: offline
                          ? '${context.l10n.offlineTitle}\n${context.l10n.offlineBody}'
                          : _limitSeconds(state.error) != null
                          ? context.l10n.providerNeedsBreatherBody(
                              _limitSeconds(state.error)!,
                            )
                          : context.l10n.failedToLoadThisTitle,
                    );
                  }
                  return _buildBody(
                    context,
                    state,
                    (state as DetailContentState).detail,
                  );
                }

                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(state is DetailLoadingState),
                    child: phase(),
                  ),
                );
              },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Seconds left on a rate limit, or null when [error] is anything else.
  static int? _limitSeconds(String? error) =>
      error != null && error.startsWith('rate_limited:')
      ? int.tryParse(error.substring('rate_limited:'.length))
      : null;

  /// A page built from the row that was tapped, so a failed fetch keeps the
  /// cover and title instead of blanking. Null when the item itself is too
  /// thin to render anything worth keeping.
  MediaDetail? _detailFromItem(MediaItem item) {
    if (item.title.isEmpty) return null;
    return MediaDetail(
      id: item.id,
      title: item.title,
      englishTitle: item.englishTitle,
      cover: item.cover,
      coverHeaders: item.coverHeaders,
      banner: item.banner,
      url: item.url,
      type: item.type,
      sourceId: item.sourceId,
      malId: item.malId,
      tmdbId: item.tmdbId,
      tmdbIsTv: item.tmdbIsTv,
      genres: item.genres,
      isAdult: item.isAdult,
      adultFlagReported: item.isAdult,
      // The row's explicit year, so the fallback page (and a save
      // from it) does not lose what the catalogue already stated.
      year: validReleaseYear(item.releaseYear)?.toString(),
    );
  }

  Widget _buildBody(
    BuildContext context,
    DetailState state,
    MediaDetail detail, {
    bool sourceMetadataReady = true,
  }) {
    if (detailBlockedForKids(
      isKids: detailIsKidsProfile(),
      itemIsAdult: widget.item.isAdult,
      detailIsAdult: detail.isAdult,
      genres: [...widget.item.genres, ...detail.genres],
      ageRating: state.badges?.ageRating,
    )) {
      _prefetchCoordinator.cancel();
      return const DetailKidsBlocked();
    }
    final item = widget.item;
    final logoUrl = _logoUrl;
    final cubit = context.read<DetailCubit>();
    final category = state.category;
    final selectedSeason = state.selectedSeason;
    final eps = detail.episodes;
    final store = sl<ResumeStore>();
    // Manga/novel: no player, no sub/dub, no video downloads — drives the
    // Play→Read relabel and hides the download affordances below.
    final isReading =
        detail.type == ProviderType.novel || detail.type == ProviderType.manga;
    // Kick the (cached, once-per-malId) filler lookup for the "Filler" badge.
    _ensureFiller(detail.malId ?? item.malId);
    // Kick the (once-per-detail) tracker-progress lookup for grey-out.
    _maybeFetchTrackerProgress(detail);

    // Resume / play button logic. Local playback first; else fall back to the
    // tracker's watched count (see _resumeTarget). Local case is unchanged.
    // Reading titles use their OWN progress store instead — _resumeTarget's
    // ResumeStore never carries a mark for a chapter, so it would always
    // (harmlessly but wrongly) say "start over"; its result is unused on
    // the reading path, so don't pay its full-list store scan there
    // either. On the video path one scan yields the resume target AND
    // hasAnyMark (previously up to three full-list scans per rebuild).
    final resumeScan = isReading
        ? null
        : _downloadActions().resumeTargetWithMark(eps);
    final readingSourceId = _readingSourceId(detail);
    if (isReading) unawaited(_loadCloudReadHistory(SourceId(readingSourceId)));
    final readResume = isReading
        ? _readResumeIndex(eps, sourceId: SourceId(readingSourceId))
        : null;
    final resumeIdx = isReading ? readResume!.index : resumeScan!.index;
    // Predictive warm (resume + next episode, or next chapter for manga),
    // gated and cancelled by the coordinator; novel plans are empty.
    if (eps.isNotEmpty) {
      _scheduleDetailPrefetch(
        DetailPrefetchRequest(
          detail: detail,
          resumeIndex: resumeIdx,
          category: category,
          ageRating: state.badges?.ageRating,
        ),
      );
    }
    final hasAnyMark =
        resumeScan?.hasAnyMark ??
        eps.any(
          (e) =>
              store.get(item.sourceId, ShowId(item.url), EpisodeId(e.id)) !=
              null,
        );
    final episodeNum = eps.isNotEmpty
        ? (eps[resumeIdx].number?.toInt() ?? resumeIdx + 1)
        : 1;
    final buttonLabel = isReading
        ? (readResume!.hasResume
              ? context.l10n.continueLabel
              : context.l10n.read)
        : (resumeScan!.hasResume
              ? (detail.isFilm
                    ? context.l10n.continueLabel
                    : context.l10n.continueEpisode(episodeNum))
              : context.l10n.play);

    // AniList anime: the TMDB backdrop we've resolved, if any, over AniList's
    // own (often missing/low-res) banner. Every other provider is unchanged.
    final banner = detail.type == ProviderType.anime
        ? (_tmdbBanners[widget.item.id] ?? detail.banner ?? item.banner)
        : (detail.banner ?? item.banner);

    // The plain backdrop first, as on Home: the title is drawn over it, so a
    // picture with the title printed in would show it twice. A poster only when
    // there is no backdrop.
    final heroBackdrop = banner ?? item.landscapePoster;
    final heroIsBackdrop = heroBackdrop?.trim().isNotEmpty == true;
    final heroTier = heroIsBackdrop
        ? DetailImageTier.backdrop
        : DetailImageTier.poster;
    // Ask for the derivative this screen needs instead of TMDB
    // `original` on every phone; decode is bucketed in the hero.
    final heroSize = MediaQuery.sizeOf(context);
    final coverUrl = detailHeroArtUrl(
      homeHeroArt(detail.cover ?? item.cover, ImageUrl.fromNullable(heroBackdrop)) ?? '',
      boxWidth: heroSize.width,
      boxHeight: _heroHeight,
      dpr: MediaQuery.devicePixelRatioOf(context),
      tier: heroTier,
    );
    final coverHeaders = detail.coverHeaders ?? item.coverHeaders;
    final hasCover = coverUrl.isNotEmpty;

    final tintPoster = (detail.cover ?? item.cover)?.trim();
    final tintBackdrop = banner?.trim();
    final tintArt = adaptiveArtUrl(ImageUrl.fromNullable(tintPoster), ImageUrl.fromNullable(tintBackdrop));
    if ((ThemeController.adaptiveColour ||
            (ThemeController.posterAccent && !sl<AppMode>().isTv)) &&
        tintArt != null &&
        _tintUrl != tintArt) {
      _tintUrl = ImageUrl(tintArt);
      final sampleArt = adaptiveSampleUrl(
        WebUrl(tintArt),
        backdrop:
            (tintPoster == null || tintPoster.isEmpty) &&
            tintBackdrop != null &&
            tintBackdrop.isNotEmpty,
      );
      unawaited(
        extractAdaptiveColor(ImageUrl(sampleArt), coverHeaders).then((c) {
          if (!mounted || _tintUrl != tintArt) return;
          _tint.value = !ThemeController.adaptiveColour || c == null
              ? null
              : tintFromDominant(c, blend: adaptiveColourBlend);
          ThemeController.applyPosterArtwork(c, isTv: sl<AppMode>().isTv);
        }),
      );
    }

    // The hero handles the lookup result without rebuilding the page.
    _resolveTrailer(detail);

    // Season data. PRESERVED.
    final seasonSet = seasonsOf(eps);
    final hasMultipleSeasons = seasonSet.length > 1;
    final currentSeason = hasMultipleSeasons
        ? (seasonSet.contains(selectedSeason)
              ? selectedSeason
              : seasonSet.first)
        : 1;
    final seasonEps = hasMultipleSeasons
        ? episodesInSeason(eps, currentSeason)
        : eps;

    // Episodes grouped by season for the download sheet's season chips.
    final episodesBySeason = <int, List<Episode>>{};
    if (hasMultipleSeasons) {
      for (final e in eps) {
        (episodesBySeason[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
      }
    } else {
      episodesBySeason[1] = eps;
    }

    // ── Status label (used by the Details tab) ────────────────
    final statusStr = statusLabel(detail.status);

    // ── Download button label: "Download S{season}:E{n}" when we can derive
    // the first episode of the current season, else a plain "Download". ──────
    final downloadLabel = detail.isFilm
        ? context.l10n.download
        : _downloadLabel(
            context.l10n,
            seasonEps,
            hasMultipleSeasons,
            currentSeason,
          );

    // Friendly provider name + its origin repo, so the user can tell which repo
    // a source came from. JS providers live in the registry; CloudStream sources
    // live in the CS manager — without the CS lookup this fell back to the raw
    // sourceId ("cs:Provider@31@tag"), leaking the file-id suffix.
    final sourceName = detailSourceLabel(
      item.sourceId,
      url: item.url,
      prefer: widget.prefer ?? detailPreferFromName(item.savedFrom),
      savedFrom: item.savedFrom,
    );

    // The title (or logo) and up to three genres. Drawn ON the banner, over
    // its fade, so the picture runs under the title.
    final wide = isWideTabletLayout(context);
    final Widget titleBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        // Tapping the title opens the search popup (Cue pop-in):
        // pre-filled query, "Search" or "Search all sources". The
        // semantics label is the title itself, so it is still announced
        // when logo artwork replaces the text; the visual subtree is
        // excluded to avoid announcing it twice.
        Semantics(
          button: true,
          header: true,
          label: detail.title,
          hint: context.l10n.search,
          onTap: () => _onTitleTap(detail.title),
          child: ExcludeSemantics(
            child: GestureDetector(
              onTap: () => _onTitleTap(detail.title),
          // Official title logo when the toggle resolved one —
          // grows in smoothly instead of shoving Play down.
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: wide
                ? AlignmentDirectional.topStart
                : Alignment.topCenter,
            child: _logoUrl != null
                // Compact natural-size box (never full-width), centred.
                ? ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: 72,
                      maxWidth: 260,
                    ),
                    child: CachedNetworkImage(
                      imageUrl: logoUrl!,
                      fit: BoxFit.contain,
                      // CachedNetworkImage takes a physical Alignment:
                      // resolve the start edge from Directionality.
                      alignment: wide
                          ? (Directionality.of(context) == TextDirection.rtl
                                ? Alignment.centerRight
                                : Alignment.centerLeft)
                          : Alignment.center,
                      fadeInDuration: const Duration(milliseconds: 250),
                      errorWidget: (_, _, _) => _headerTitleText(detail.title),
                      errorListener: widget.item.sourceId == stremioSourceId
                          ? (_) => _loadLogo(failedUrl: WebUrl(logoUrl))
                          : null,
                    ),
                  )
                : _headerTitleText(detail.title),
              ),
            ),
          ),
        ),
        // Rating, year, genres and badges on the banner itself (Detail
        // v2 hero), with honest unknowns instead of silent gaps. The
        // AnimatedSize keeps the late-arriving IMDb/age badges from
        // shoving Play down in one jump.
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: wide ? Alignment.topLeft : Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DetailHeroMeta(
              imdbRating: state.badges?.imdbRating,
              score: detail.score,
              year: detail.year,
              genres: detail.genres,
              ageRating: state.badges?.ageRating,
              quality: item.quality,
              isAdult: detail.isAdult || item.isAdult,
              centered: !wide,
            ),
          ),
        ),
      ],
    );

    // Built once here; _tabletBody decides how it is wrapped (phone: as is).
    final detailPages = _FadePages(
      controller: _tabController,
      children: [
        // ── Overview: cast, seasons/relations and details as rows ───────────
        // Cast/characters + relations are sensitive metadata on an adult
        // title (photos, related adult titles, person pages): the same
        // fail-closed gate as trailer/gallery hides the rows live when it
        // closes, and opens are re-checked at tap time. Non-adult titles
        // are unaffected. Rows are cleaned/deduped/ordered by
        // detail_cast_relations.dart.
        AnimatedBuilder(
          animation: _mediaGateChanges,
          builder: (context, _) {
            final allowed = _sensitiveMediaAllowed(detail);
            return OverviewTab(
              // Cast and relations arrive on their own request, after the
              // page is already up — and before the source resolve has
              // even started.
              loading:
                  allowed && (state.extrasLoading || state.episodesLoading),
              cast: allowed
                  ? detailCastCleaned(
                      state.cast.isNotEmpty
                          ? state.cast
                          : [
                              for (final n in detail.cast)
                                CastMember(name: n),
                            ],
                    )
                  : const [],
              onOpenPerson: (ref) {
                if (!_sensitiveMediaAllowed(detail)) return;
                Navigator.of(context).pushPerson<void>(
                  PersonRouteArgs(
                    person: ref,
                    sourceId: widget.item.sourceId,
                  ),
                );
              },
              relations: allowed
                  ? detailRelationsCleaned(state.relations)
                  : const [],
              seasons: allowed ? state.seasons : const [],
              onOpenRelation: (r) {
                if (_sensitiveMediaAllowed(detail)) _openRelation(r);
              },
              synopsis: gatedDetailSynopsis(item, detail),
              synopsisStarted: hasAnyMark,
              genres: detail.genres,
              year: detail.year,
              runtimeMins: detail.durationMins,
              badges: allowed ? state.badges : null,
              onRetryExtras: allowed ? cubit.retryExtras : null,
              extrasMissing:
                  state.cast.isEmpty &&
                  state.relations.isEmpty &&
                  state.seasons.isEmpty,
              score: detail.score,
              // Tappable only on a metadata title, same rule the old
              // Details tab used.
              onGenre: detail.sourceId == ZmodeIds.sourceId
                  ? (g) => detailBrowseBy(context, MetaFilters(genres: [g]))
                  : null,
              castLabel: isReading
                  ? context.l10n.characters
                  : context.l10n.cast,
              sourceTransparency: isReading
                  ? null
                  : DetailSourceTransparency(
                      item: item,
                      detail: detail,
                      episode: eps.isEmpty ? null : eps[resumeIdx],
                      category: category,
                    ),
              releaseSchedule: DetailReleaseScheduleSection(
                detail: detail,
                itemTitle: widget.item.title,
                sourceId: widget.item.sourceId,
                url: widget.item.url,
                isAdult: detail.isAdult || widget.item.isAdult,
              ),
              personalSection: DetailPersonalSection(
                item: widget.item,
                isAdult: detail.isAdult || widget.item.isAdult,
                episodes: eps,
                isReading: isReading,
              ),
              details: DetailsTab(
                sourceName: sourceName,
                statusStr: statusStr,
                reading: isReading,
                genres: detail.genres,
                studios: detail.studios,
                episodeCount: eps.length,
                isMovie: detail.isFilm,
                year: detail.year,
                description: gatedDetailSynopsis(item, detail),
                detail: detail,
                item: item,
                embedded: true,
              ),
            );
          },
        ),
        // ── Episodes ──────────────────────────────────────────────────────
        _EpisodesTab(
          loading: state.episodesLoading,
          versionPicker: showSubDubFor(detail)
              ? SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    backgroundColor: AppColors.surface2,
                    foregroundColor: AppColors.textSecondary,
                    selectedBackgroundColor: AppColors.accentSoft,
                    selectedForegroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.hairline),
                    textStyle: AppText.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    minimumSize: const Size(36, 28),
                  ),
                  segments: [
                    ButtonSegment(value: 'sub', label: Text(context.l10n.sub)),
                    ButtonSegment(value: 'dub', label: Text(context.l10n.dub)),
                  ],
                  selected: {category},
                  onSelectionChanged: (selection) =>
                      changeDetailEpisodeVersion(context, selection.single),
                )
              : null,
          eps: eps,
          seasonEps: seasonEps,
          fillerEps: _fillerEps,
          hasMultipleSeasons: hasMultipleSeasons,
          seasonSet: seasonSet,
          currentSeason: currentSeason,
          onSelectSeason: cubit.selectSeason,
          coverUrl: ImageUrl(coverUrl),
          coverHeaders: coverHeaders,
          sourceId: item.sourceId,
          // Downloads name the source that has the files; progress above
          // stays on the canonical id.
          downloadSourceId: detail.sourceId.isNotEmpty
              ? detail.sourceId
              : item.sourceId,
          showId: ShowId(item.id),
          showUrl: ShowUrl(item.url),
          resumeIndex: _resumeIndex,
          hasAnyMark: hasAnyMark,
          // Same scan, handed down so rows never rescan per row. Only
          // set when a local mark exists, which is exactly when the
          // scan index equals resumeIndex(eps).
          resumeAt: (resumeScan?.hasAnyMark ?? false)
              ? resumeScan!.index
              : null,
          trackerProgress: _trackerProgress,
          nextAiringEpisode: _nextAiringEpisode,
          nextAiringAt: _nextAiringAt,
          initialHighlightEpisodeId: widget.initialEpisodeId,
          initialHighlightEpisodeNumber: widget.initialEpisodeNumber,
          initialHighlightSeason: widget.initialSeason,
          onOpen: (fullIndex) {
            if (fullIndex >= 0 && fullIndex < eps.length) {
              _publishHandoff(episode: eps[fullIndex]);
            }
            _openPlayer(
              eps,
              fullIndex,
              detail,
              category,
              origin: DetailFunnelOrigin.episode,
            );
          },
          // Reading has no player to pick, but it does have the marking
          // rows — gating the whole menu on the player is what hid them.
          onEpisodeMenu: (fullIndex) =>
              _pickPlayerFor(eps, fullIndex, detail, category),
          onRefresh: cubit.refresh,
          onDownload: (ep) => isReading
              ? _downloadChapter(ep, detail)
              : _downloadSingle(ep, detail, category),
          onDownloadMany: isReading
              ? (eps) => _downloadChapters(eps, detail)
              : null,
          // One tracker write for the highest bulk-marked episode/chapter,
          // same fan-out as the long-press mark. Fire-and-forget: the local
          // marks are already saved and painted.
          onBulkMarked: (ep) =>
              unawaited(scrobbleManualMark(item: item, ep: ep, detail: detail)),
          resumeChapter: readResume == null || eps.isEmpty
              ? null
              : eps[readResume.index],
          // Only a catalogue title has another source to fall back on.
          onSwitchSource: ZmodeIds.isZ(item.url) ? _switchSource : null,
          isReading: isReading,
          subtitleKnownTracks: _subtitleKnownTracks,
          episodeKnownSources: _episodeKnownSources,
          subtitleCategory: category,
          subtitleGateInputs: DetailSubtitleGateInputs(
            itemIsAdult: item.isAdult,
            detailIsAdult: detail.isAdult,
            genres: [...item.genres, ...detail.genres],
            ageRating: state.badges?.ageRating,
            effectiveSourceId:
                detail.sourceId.isNotEmpty &&
                    detail.sourceId != ZmodeIds.sourceId
                ? detail.sourceId
                : (_zModeMatchedSource()?.sourceId ?? item.sourceId),
            titleIsMetadata: item.sourceId == ZmodeIds.sourceId,
            isReading: isReading,
          ),
          canBookmarkChapters: detail.type == ProviderType.manga,
          filmMeta: _filmMeta(detail),
          filmTitle: detail.title,
          hasScheduledVideos: detail.hasScheduledVideos,
          isAdultTitle: detail.isAdult || widget.item.isAdult,
        ),
        // ── Comments: not built yet ─────────────────────────────────────────
        detailEmptyTab(Icons.forum_outlined, context.l10n.watchComingSoon),
      ],
    );

    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      // The banner does the stretching, so the stock overscroll glow stays off.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
        child: ValueListenableBuilder<double>(
          valueListenable: _pull,
          builder: (context, pull, _) => NestedScrollView(
            controller: _scrollController,
            headerSliverBuilder: (context, _) => _tabletSlivers(context, [
              // ── 1. Hero: backdrop + overlapping poster + status/total ──────────
              SliverAppBar(
                // Pulled down: the banner gets taller and everything under it is
                // pushed down with it, so the whole page stretches.
                expandedHeight: _heroHeight + pull,
                pinned: true,
                // iOS-style chip with its own background (no top fade needed).
                // Padded to sit 14px off the edge, mirroring the top-right
                // trailer controls.
                leadingWidth: 62,
                leading: const Padding(
                  padding: EdgeInsets.only(left: 14),
                  child: _DetailBackButton(),
                ),
                // Opaque while adaptive colour is on, painted in the same wash as the
                // body, so the pinned bar hides scrolled content instead of letting
                // it show through (a transparent bar read as an unfinished page).
                // Flat theme bg otherwise, exactly as before.
                backgroundColor: ThemeController.adaptiveColour
                    ? (_tint.value ?? AppColors.bg)
                    : AppColors.bg,
                surfaceTintColor: Colors.transparent,
                shadowColor: Colors.transparent,
                centerTitle: true,
                titleSpacing: 0,
                // As wide as the back button, so the title sits in the middle of
                // the whole screen and not just of the space after the button.
                actions: const [SizedBox(width: 62)],
                // PRESERVED EFFECT: title fades in once the hero scrolls past.
                title: ExcludeSemantics(
                  excluding: !_showAppBarTitle,
                  child: AnimatedOpacity(
                    opacity: _showAppBarTitle ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    // Mini title logo in the collapsed bar; plain text
                    // until (and unless) one resolves. Either way the
                    // spoken name is the title, announced once.
                    child: Semantics(
                      header: true,
                      label: detail.title,
                      child: ExcludeSemantics(
                        child: _logoUrl != null
                      ? Align(
                          alignment: Alignment.center,
                          child: CachedNetworkImage(
                            imageUrl: logoUrl!,
                            height: 24,
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            fadeInDuration: const Duration(milliseconds: 250),
                            errorWidget: (_, _, _) =>
                                _barTitleText(detail.title),
                              errorListener:
                                  widget.item.sourceId == stremioSourceId
                                  ? (_) =>
                                        _loadLogo(failedUrl: WebUrl(logoUrl))
                                  : null,
                            ),
                          )
                        : _barTitleText(detail.title),
                      ),
                    ),
                  ),
                ),
                flexibleSpace: LayoutBuilder(
                  builder: (context, box) {
                    // 1 while the banner is fully open, 0 once it is the thin bar.
                    final topPad = MediaQuery.paddingOf(context).top;
                    final min = kToolbarHeight + topPad;
                    final max = _heroHeight + topPad;
                    final open = ((box.maxHeight - min) / (max - min)).clamp(
                      0.0,
                      1.0,
                    );
                    return Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        FlexibleSpaceBar(
                          // Scroll parallax is decorative repaint: off on
                          // weak TV / reduced motion (MotionPolicy).
                          collapseMode: MotionPolicy.of(context).parallaxAllowed
                              ? CollapseMode.parallax
                              : CollapseMode.none,
                          background: RepaintBoundary(
                            child: AnimatedBuilder(
                              animation: _mediaGateChanges,
                              builder: (context, _) => _Hero(
                                heroTag: posterHeroTagForItem(item),
                              coverUrl: ImageUrl(coverUrl),
                              imageTier: heroTier,
                              // Native-source covers decode at the same
                              // bucketed width the cached path uses.
                              imageDecodeWidth: detailHeroDecodeSize(
                                boxWidth: heroSize.width,
                                boxHeight: _heroHeight,
                                dpr: MediaQuery.devicePixelRatioOf(context),
                                tier: heroTier,
                              ).width,
                              coverHeaders: coverHeaders,
                              hasCover: hasCover,
                              tint: ThemeController.adaptiveColour
                                  ? _tint
                                  : null,
                              trailer: _trailerFutureFor(detail),
                              trailerAllowed: _sensitiveMediaAllowed(detail),
                              // Pause the trailer once the hero has scrolled past (reuses
                              // the same signal that fades in the app-bar title).
                              collapsed: _showAppBarTitle,
                              onTapFullscreen: (String v) => _openTrailer(VideoId(v), detail),
                              pull: _pull,
                              ),
                            ),
                          ),
                        ),
                        // Over the CURRENT visible banner, so its bottom edge is
                        // always faded into the page, even while it collapses.
                        Positioned.fill(
                          child: _HeroFade(
                            tint: ThemeController.adaptiveColour ? _tint : null,
                          ),
                        ),
                        // Title and genres on the banner. They fade away as the
                        // banner closes up into the top bar.
                        Positioned.fill(
                          // Once fully faded the collapsed bar's title
                          // speaks instead; never both at once.
                          child: ExcludeSemantics(
                            excluding: open <= 0.35,
                            child: Opacity(
                              opacity: ((open - 0.35) / 0.45).clamp(0.0, 1.0),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  wide ? wideSideInset(context) : 16,
                                  0,
                                  16,
                                  wide ? 20 : 10,
                                ),
                                child: OverflowBox(
                                  alignment: wide
                                      ? Alignment.bottomLeft
                                      : Alignment.bottomCenter,
                                  minHeight: 0,
                                  maxHeight: 400,
                                  child: titleBlock,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Artwork gallery: enlarge poster/banner with
                        // zoom/pan. Fades with the title block and stops
                        // taking taps once the hero has collapsed.
                        Positioned(
                          right: wide ? wideSideInset(context) : 8,
                          bottom: wide ? 20 : 10,
                          child: Opacity(
                            opacity: ((open - 0.35) / 0.45).clamp(0.0, 1.0),
                            child: IgnorePointer(
                              ignoring: open < 0.8,
                              child: _HeroCircleButton(
                                icon: Icons.photo_library_outlined,
                                onTap: () =>
                                    _openArtworkGallery(detail, item),
                                semanticLabel: 'Gallery',
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // ── 3. White Play + gray Download buttons (full-width, stacked) ─────
              // (The hero banner autoplays the trailer; tap it for fullscreen.)
              //
              // Each button carries its own 16px side padding (rather than one
              // Padding wrapping the whole Column) so the Z Mode selector below
              // can sit as a plain last child: it already supplies its own 16px
              // side padding (it's normally a top-level sliver child), and a
              // shared wrapper would double that indent.
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: _PlayButton(
                              pill: true,
                              loading: state.episodesLoading,
                              label: buttonLabel,
                              icon: isReading
                                  ? Icons.menu_book_rounded
                                  : Icons.play_arrow_rounded,
                              onPressed: eps.isNotEmpty
                                  ? () => _openPlayer(
                                      eps,
                                      resumeIdx,
                                      detail,
                                      category,
                                      origin: DetailFunnelOrigin.hero,
                                    )
                                  : null,
                            ),
                          ),
                          // Reading downloads are out of scope for this plan.
                          if (!isReading) ...[
                            const SizedBox(width: 10),
                            _DownloadButton(
                              iconOnly: true,
                              // Gated exactly like Play: with no episodes there is
                              // nothing to download, and leaving it live on a title
                              // no source matched just moves the dead end one tap
                              // later.
                              loading: state.episodesLoading,
                              label: downloadLabel,
                              onPressed: eps.isEmpty
                                  ? null
                                  : () => _openDownloadSheet(
                                      detail: detail,
                                      category: category,
                                      episodesBySeason: episodesBySeason,
                                      initialSeason: currentSeason,
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Z Mode: matched source + "Wrong title?", kept with the
                    // actions it controls instead of under the synopsis.
                    // The first frame may be built from the tapped catalogue card,
                    // which has no synonyms/native title. Don't start a canonical
                    // source search until full metadata arrives: resolve() shares
                    // in-flight work by title id, so an early search would make the
                    // later alias-aware lookup reuse the incomplete one.
                    // Same late-arrival growth as the meta line above.
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      alignment: Alignment.topCenter,
                      child:
                          sourceMetadataReady && ZmodeIds.isZ(widget.item.url)
                          ? MatchLine(
                              canonical: ZmodeIds.parseShow(widget.item.url)!,
                              title: detail.title,
                              altTitle: detail.englishTitle,
                              malId: detail.malId,
                              metadataAliases: [
                                if (detail.englishTitle != null)
                                  detail.englishTitle!,
                                if (detail.nativeTitle != null)
                                  detail.nativeTitle!,
                                ...detail.synonyms,
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),

              // ── 6. Icon-over-label action row (My List / Trailer / Share / Web) ─
              // "Trailer" is a CloudStream-style result action (recloudstream's
              // result fragment exposes a Trailer button); it opens the fullscreen
              // TrailerScreen and only appears once a trailer id has resolved.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                  // Scrolls sideways instead of overflowing when many
                  // actions meet a large system text size; identical
                  // space-around layout while everything fits.
                  child: LayoutBuilder(
                    builder: (context, box) => DetailHorizontalFade(
                      child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: box.maxWidth),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                      _IconAction(
                        icon: _inMyList
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        active: _inMyList,
                        // Reading-aware: a manga on your list is "Reading", not
                        // "Watching". Display only — the stored status is still
                        // WatchStatus.watching, so My List and the trackers are
                        // untouched, and reading:false returns the plain label
                        // unchanged for anime.
                        label: _status == null
                            ? context.l10n.myList
                            : shortLabelFor(_status!, reading: isReading),
                        tooltip: _inMyList
                            ? context.l10n.changeStatus
                            : context.l10n.addToMyList,
                        toggleable: true,
                        onTap: () => _openListSheet(detail),
                      ),
                      if (Platform.isAndroid &&
                          (_subscribed ||
                              (!state.episodesLoading && eps.isNotEmpty)))
                        _IconAction(
                          icon: _subscribed
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_none_rounded,
                          active: _subscribed,
                          label: context.l10n.notify,
                          tooltip: _subscribed
                              ? context.l10n.stopAlerts
                              : (isReading
                                    ? context.l10n.notifyOnNewChapters
                                    : context.l10n.notifyOnNewEpisodes),
                          toggleable: true,
                          onTap: () => _toggleSubscribe(detail),
                        ),
                      if (_trackingAvailable(detail))
                        _IconAction(
                          icon: _tracked
                              ? Icons.published_with_changes_rounded
                              : Icons.sync_rounded,
                          active: _tracked,
                          label: context.l10n.tracking,
                          tooltip: _tracked
                              ? context.l10n.trackedEditStatusScoreProgress
                              : context.l10n.syncStatusScoreProgress,
                          toggleable: true,
                          onTap: () => _openTrackingSheet(detail),
                        ),
                      AnimatedBuilder(
                        animation: _mediaGateChanges,
                        builder: (context, _) =>
                            !_sensitiveMediaAllowed(detail)
                            ? const SizedBox.shrink()
                            : FutureBuilder<String?>(
                                future: _trailerFutureFor(detail),
                                builder: (context, snapshot) {
                                  final id = detailTrailerId(snapshot.data);
                                  if (id == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return _IconAction(
                                    icon: Icons.movie_outlined,
                                    label: context.l10n.trailer,
                                    tooltip: context.l10n.trailer,
                                    onTap: () =>
                                        _openTrailer(VideoId(id), detail),
                                  );
                                },
                              ),
                      ),
                      _IconAction(
                        icon: Icons.ios_share_rounded,
                        label: context.l10n.share,
                        tooltip: context.l10n.share,
                        onTap: () => _share(
                          detail,
                          sourceName,
                          season: currentSeason,
                          // Pin the share to the episode Continue
                          // would open (chapter for reading);
                          // a film has no episode to pin.
                          episode: (!detail.isFilm && eps.isNotEmpty)
                              ? eps[resumeIdx]
                              : null,
                        ),
                      ),
                      _IconAction(
                        icon: Icons.public_rounded,
                        label: context.l10n.web,
                        tooltip: context.l10n.openSourceSite,
                        onTap: _openSourceSite,
                      ),
                      // Novel only — a manga chapter is images, not text, and
                      // there's nothing to put in an EPUB.
                      if (detail.type == ProviderType.novel)
                        _IconAction(
                          icon: Icons.output,
                          label: context.l10n.epub,
                          tooltip: context.l10n.exportAsEpub,
                          onTap: () => showEpubExportSheet(
                            context,
                            sourceId: detail.sourceId.isNotEmpty
                                ? detail.sourceId
                                : item.sourceId,
                            showTitle: detail.title,
                            chapters: eps,
                          ),
                        ),
                          ],
                        ),
                      ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── 6b. Artwork gallery: poster/backdrop already on the page,
              // tap to view fullscreen with pinch zoom. Adult art is hidden
              // entirely while any sensitive-media gate is closed.
              SliverToBoxAdapter(
                child: AnimatedBuilder(
                  animation: _mediaGateChanges,
                  builder: (context, _) => _sensitiveMediaAllowed(detail)
                      ? DetailGallerySection(
                          art: detailGalleryArt(
                            poster: (detail.cover ?? item.cover)?.toString(),
                            backdrop: (banner ?? item.landscapePoster)
                                ?.toString(),
                          ),
                          headers: coverHeaders,
                          canOpen: () => _sensitiveMediaAllowed(detail),
                          gateChanges: _mediaGateChanges,
                        )
                      : const SizedBox.shrink(),
                ),
              ),

              // ── 7. Pinned tab bar ───────────────────────────────────────────────
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabBarDelegate(
                  _ChipTabs(
                    controller: _tabController,
                    labels: [
                      context.l10n.overview,
                      isReading
                          ? context.l10n.chapters
                          : (detail.isFilm
                                ? context.l10n.movie
                                : context.l10n.episodes),
                    ],
                    trailingLabel: context.l10n.watchComments,
                    trailingIcon: Icons.forum_outlined,
                  ),
                  tint: ThemeController.adaptiveColour ? _tint : null,
                ),
              ),
            ]),
            body: _tabletBody(context, detailPages),
          ),
        ),
      ),
    );
  }
}
