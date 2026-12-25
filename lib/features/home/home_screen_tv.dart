import '../../core/metadata/streaming_service.dart';
import '../../core/zmode/metadata_provider_prefs.dart';
import 'cubit/home_rows_composer.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/app_mode.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/lifecycle/disposable_scope.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/ui/native_cover_provider.dart';
import '../../core/metadata/title_logo_service.dart';
import '../../core/mihon/mihon_extension_service.dart';
import '../../core/mangayomi/mangayomi_cloudflare.dart';
import '../../core/models/episode.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/tv_playback_helpers.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/app_intents/spotlight_index.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_repository.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';
import '../../core/tv/tv_art.dart';
import 'detail_handoff_banner.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_shell_tab_scope.dart';
import '../../core/tv/tv_rail_focus.dart';
import 'list_status_sheet.dart';
import '../../core/ui/media_info_sheet.dart';
import '../../core/mode/content_mode.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/ui/source_switcher.dart';
import '../player/tv_playback_launch.dart';
import '../sources/source_picker_row_actions.dart';
import 'home_screen.dart' show HomeLoadedEmptyView;
import '../../core/models/home_row.dart';
import 'because_you_feedback.dart';
import 'because_you_feedback_live.dart';
import 'because_you_row.dart';
import 'cubit/home_cubit.dart';
import 'streaming_service_open.dart';
import 'streaming_services_row.dart';
import 'home_catalogue_prefs.dart';
import 'source_catalogue_home_content.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../../core/ui/tv_rail.dart';
export '../../core/ui/tv_rail.dart' show TvRail, kTvHomeCardScale;
part 'home_screen_tv_continue.dart';
part 'home_screen_tv_backdrop.dart';
part 'home_screen_tv_screensaver.dart';

/// TV Home: the focused title's backdrop fills the screen with its logo, meta
/// line and synopsis top-left, and horizontal poster rails (one per section)
/// scroll below it. OK on a poster opens its details.
/// How the home rows scroll to follow focus: a fast start and a gentle stop,
/// so quick repeated presses glide instead of easing in again on every step.
const Curve _kRowGlide = Curves.easeOutCubic;

/// Duration of that scroll.
const Duration _kRowGlideTime = Duration(milliseconds: 260);

/// Home rows slide only when focus comes within about one poster of either
/// edge, so left and right walk the focus across what is on screen.
const double _kRowEdge = 124;

/// Siklus240: box watch_history bisa terbuka tipe dynamic/
/// Object?/Object jalur lain atau tipe asing - Hive.box<Map>
/// polos throw HiveError saat build body TV. Listenable lewat
/// tipe yang benar-benar terbuka (cermin continue_section
/// siklus126); asing/tertutup null (historyBody kosong,
/// fail-closed, zero-write, box asing utuh tanpa reopen).
ValueListenable<dynamic>? _watchHistoryListenable() {
  if (!Hive.isBoxOpen(WatchHistory.boxName)) return null;
  for (final open in <ValueListenable<dynamic> Function()>[
    () => Hive.box<Map>(WatchHistory.boxName).listenable(),
    () => Hive.box<dynamic>(WatchHistory.boxName).listenable(),
    () => Hive.box<Object?>(WatchHistory.boxName).listenable(),
    () => Hive.box<Object>(WatchHistory.boxName).listenable(),
  ]) {
    try {
      return open();
    } on HiveError {
      continue;
    }
  }
  return null;
}

class HomeScreenTv extends StatefulWidget {
  const HomeScreenTv({super.key});

  @override
  State<HomeScreenTv> createState() => _HomeScreenTvState();
}

class _HomeScreenTvState extends State<HomeScreenTv> {
  /// Per-title backdrop copy (genres, year, synopsis), cached as futures so
  /// moving focus back to a title never re-fetches it.
  final Map<String, Future<TvBackdropMeta?>> _metaCache = {};

  /// Busy/deadline/error guard for opening a streaming
  /// service catalogue from the rail (RB4 siklus 36).
  final _streamingOpener = StreamingServiceOpener();

  /// The focused title per catalogue pane, feeding each pane's backdrop.
  final Map<String, ValueNotifier<MediaItem?>> _focused = {};

  /// The focused-title notifier for [pane], made on first use.
  ValueNotifier<MediaItem?> _focusedFor(String pane) =>
      _focused.putIfAbsent(pane, () => ValueNotifier<MediaItem?>(null));

  /// Opens the full-screen backdrop screensaver after a long idle on Home.
  late final _screensaver = _TvScreensaverController(
    canStart: _screensaverMayStart,
    pool: _screensaverPool,
    metaOf: _backdropMeta,
    gateOpen: _screensaverGateOpen,
    closeSignals: () => [
      IncognitoMode.notifier,
      if (sl.isRegistered<ViewerProfileStore>()) ...[
        sl<ViewerProfileStore>().contextRevision,
        sl<ViewerProfileStore>().active,
      ],
    ],
  );

  /// Ambient artwork is room-visible, so its identity gate fails
  /// closed (T10): incognito, an unregistered profile store, or an
  /// identity that has not finished loading for the current account
  /// means no screensaver at all — the pool on disk may still belong
  /// to the previous identity, and incognito must not trigger the
  /// logo/genre metadata fetches a slide performs.
  bool _screensaverGateOpen() {
    if (IncognitoMode.on) return false;
    if (!sl.isRegistered<ViewerProfileStore>()) return false;
    return sl<ViewerProfileStore>().isLoadedForCurrentUser;
  }

  /// Home is the visible tab, nothing is pushed on top of it and the side
  /// menu is closed.
  bool _screensaverMayStart() {
    if (!mounted) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final scope = TvShellTabScope.maybeOf(context);
    final tab = scope?.activeIndex;
    if (tab != null && tab != TvShellTab.home) return false;
    if (scope?.menuOpen?.value ?? false) return false;
    return _screensaverGateOpen();
  }

  /// The titles on the catalogue picked at the top (Anime, Movies & TV, the
  /// Source Catalogue or Stremio), each once. Catalogue sections
  /// ONLY: the synthetic "Because You…" rail is never added to
  /// sections and never read here, so personal picks (and the seed
  /// titles their reasons quote) cannot leak into the screensaver.
  List<MediaItem> _screensaverPool() {
    final List<HomeSection> rows;
    if (_sourceCatalogueSelected) {
      rows = _sourceCatalogueSections;
    } else {
      final cubit = context.read<HomeCubit>();
      rows =
          cubit.sectionsFor(ZModePrefs.streamKind) ??
          switch (cubit.state) {
            HomeInitial() || HomeLoading(previous: null) =>
              const <HomeSection>[],
            HomeLoading(previous: final previous?) => previous.sections,
            HomeLoaded(:final sections) => sections,
          };
    }
    // T10: ambient artwork is only ever safe artwork. Adult titles
    // never enter the pool — not behind the adult-metadata toggle,
    // not for an adult profile — because a screensaver is read by
    // whoever is in the room. An unreadable NSFW registry empties
    // the pool instead of guessing.
    final Set<SourceId> nsfwSourceIds;
    try {
      nsfwSourceIds = sl.isRegistered<ProviderRegistry>()
          ? sl<ProviderRegistry>().nsfwSourceIds()
          : const {};
    } catch (_) {
      return const [];
    }
    return tvScreensaverPoolFor(
      rows,
      nsfwSourceIds: nsfwSourceIds,
    );
  }

  bool _resuming = false;
  late final ValueNotifier<bool> _sourceCatalogueSelection;
  bool _sourceCatalogueSelected = false;
  SourceId? _sourceCatalogueSourceId;
  List<HomeSection> _sourceCatalogueSections = const [];
  final _sourceCatalogueController = SourceCatalogueHomeController();

  /// Stable identities so Anime ↔ Movie/TV swaps reuse the already-built
  /// 10-foot trees (hero + rails) instead of reconstructing them.
  final GlobalKey _animeCatalogKey = GlobalKey();
  final GlobalKey _movieCatalogKey = GlobalKey();

  /// tvOS: defer the Hive listenable until after the shell's first frame lands.
  bool _historyLive = !isAppleTv;

  /// Borrowed listeners, the screensaver and the lazily created
  /// per-pane notifiers, released in the exact sequence the
  /// hand-written dispose used (FIFO).
  final _scope = DisposableScope(order: DisposableOrder.fifo);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _screensaver.attach(context);
    });
    _sourceCatalogueSelected = HomeCataloguePrefs.catalogueShown;
    _sourceCatalogueSourceId = SourceId.fromNullable(HomeCataloguePrefs.sourceIdFor(
      sl<ContentModeCubit>().state,
    ));
    _sourceCatalogueSelection = HomeCataloguePrefs.sourceSelection;
    _scope.addListener(
      _sourceCatalogueSelection,
      _onSourceCatalogueSelectionChanged,
    );
    _scope.addListener(HomeCataloguePrefs.revision, _onCatalogueRevision);
    _scope.addDisposable(() => _screensaver.detach());
    _scope.addDisposable(() {
      for (final notifier in _focused.values) {
        notifier.dispose();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (isAppleTv) setState(() => _historyLive = true);
      final cubit = context.read<HomeCubit>();
      if (cubit.state is HomeInitial) {
        cubit.load();
      }
      if (ZModePrefs.enabled && sl.isRegistered<MetadataRepository>()) {
        cubit.primeStreamKindCacheFromMetadata();
        cubit.applyMetadataCacheIfEmpty();
      }
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  void _onSourceCatalogueSelectionChanged() {
    _refreshCatalogueSelection();
  }

  void _onCatalogueRevision() {
    _refreshCatalogueSelection();
  }

  void _refreshCatalogueSelection() {
    if (!mounted) return;
    final selected = HomeCataloguePrefs.catalogueShown;
    final sourceId = HomeCataloguePrefs.sourceIdFor(
      sl<ContentModeCubit>().state,
    );
    if (selected == _sourceCatalogueSelected &&
        sourceId == _sourceCatalogueSourceId) {
      return;
    }
    setState(() {
      _sourceCatalogueSelected = selected;
      _sourceCatalogueSections = const [];
      _sourceCatalogueSourceId = SourceId.fromNullable(sourceId);
      if (selected && sourceId == null) {
        final activeId = context.read<ActiveSourceCubit>().state;
        if (sl.isRegistered<SourceRepository>() &&
            sl<SourceRepository>().loadedSources.any(
              (source) => source.id == activeId,
            )) {
          _sourceCatalogueSourceId = SourceId(activeId);
        }
      }
    });
  }

  Future<void> _selectCatalogueTab({
    StreamKind? kind,
    HomeCatalogueKind catalogue = HomeCatalogueKind.metadata,
  }) async {
    if (kind != null) await ZModePrefs.setStreamKind(kind);
    await HomeCataloguePrefs.setCatalogue(
      sl<ContentModeCubit>().state,
      catalogue,
    );
  }

  void _selectHomeCatalogueSource(SourceId sourceId) {
    final mode = sl<ContentModeCubit>().state;
    if (sourceId == _sourceCatalogueSourceId &&
        sourceId == HomeCataloguePrefs.sourceIdFor(mode)) {
      return;
    }
    setState(() {
      _sourceCatalogueSourceId = sourceId;
      _sourceCatalogueSections = const [];
    });
    unawaited(HomeCataloguePrefs.setSourceIdFor(mode, EntityId(sourceId)));
  }

  void _setSourceCatalogueSections(List<HomeSection> sections) {
    if (!mounted || !_sourceCatalogueSelected) return;
    setState(() => _sourceCatalogueSections = sections);
  }

  List<MediaItem> get _sourceCatalogueHeroItems {
    final sections = _sourceCatalogueSections;
    if (sections.isEmpty) return const [];
    if (_sourceCatalogueSourceId == 'stremio') {
      return stremioHeroItems(sections);
    }
    for (final section in sections) {
      if (section.title.startsWith('Trending')) return section.items;
    }
    return sections.first.items;
  }

  Widget _homeCatalogueToolbar() {
    final sourceId = _sourceCatalogueSourceId;
    final sourceIsAvailable =
        sourceId != null &&
        sl.isRegistered<SourceRepository>() &&
        sl<SourceRepository>().loadedSources.any(
          (source) => source.id == EntityId(sourceId),
        );
    final showSource =
        _sourceCatalogueSelected &&
        sourceIsAvailable &&
        !HomeCataloguePrefs.stremioSelected;
    Widget tab(String label, String key, bool selected, VoidCallback onTap) =>
        TvFocusable(
          key: ValueKey(key),
          onTap: onTap,
          waitForKeyUp: true,
          variant: TvFocusVariant.float,
          scale: 1.04,
          borderRadius: 18,
          semanticLabel: label,
          builder: (focused) => Container(
            key: selected ? const ValueKey('tv-home-selected-chip') : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: selected || focused ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected || focused
                    ? Colors.black
                    : Colors.white.withValues(alpha: 0.78),
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
    // Small pills in the top-right corner, on a dark glass strip so they
    // stay readable over any backdrop without covering the title art.
    return ValueListenableBuilder<int>(
      valueListenable: ZModePrefs.revision,
      builder: (context, _, _) => Padding(
        padding: const EdgeInsets.only(left: 12, right: 28),
        child: SizedBox(
          key: const ValueKey('tv-home-header'),
          height: 40,
          // Shrinks a touch instead of overflowing on narrower TVs.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showSource) ...[
                  const Text(
                    'Source · ',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  SourceSwitcher(
                    currentId: EntityId(sourceId),
                    onChanged: ((EntityId v) => (_selectHomeCatalogueSource)(SourceId(v))),
                    trailingBuilder: (id) => SourcePickerRowActions(
                      sourceId: SourceId(id),
                      onCloudflareSolved: (solvedId) async {
                        if (!mounted || solvedId != _sourceCatalogueSourceId) {
                          return;
                        }
                        await _sourceCatalogueController.refresh();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        tab(
                          'Anime',
                          'tv-home-tab-anime',
                          !_sourceCatalogueSelected &&
                              ZModePrefs.streamKind == StreamKind.anime,
                          () => unawaited(
                            _selectCatalogueTab(kind: StreamKind.anime),
                          ),
                        ),
                        tab(
                          'Movies & TV',
                          'tv-home-tab-movie',
                          !_sourceCatalogueSelected &&
                              ZModePrefs.streamKind == StreamKind.movie,
                          () => unawaited(
                            _selectCatalogueTab(kind: StreamKind.movie),
                          ),
                        ),
                        tab(
                          'Source Catalogue',
                          'tv-home-tab-source',
                          _sourceCatalogueSelected &&
                              !HomeCataloguePrefs.stremioSelected,
                          () => unawaited(
                            _selectCatalogueTab(
                              catalogue: HomeCatalogueKind.source,
                            ),
                          ),
                        ),
                        tab(
                          'Stremio',
                          'tv-home-tab-stremio',
                          HomeCataloguePrefs.stremioSelected,
                          () => unawaited(
                            _selectCatalogueTab(
                              catalogue: HomeCatalogueKind.stremio,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The home's top strip: the catalogue pills, right-aligned.
  Widget _homeHeader() => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _homeCatalogueToolbar(),
    ),
  );

  // ── Navigation helpers ────────────────────────────────────────────────────

  /// Open the Detail screen — mirrors phone's _HomeViewState._openDetail.
  void _openDetail(MediaItem item) {
    Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: item));
  }

  void _openSourceCatalogueDetail(MediaItem item) {
    unawaited(() async {
      final target = await sourceCatalogueTargetFor(item);
      if (mounted) _openDetail(target);
    }());
  }

  /// Begin playback from scratch — mirrors phone's _HomeViewState._playFeatured.
  /// TV uses the native ExoPlayer player, which takes an episode LIST (not a
  /// resolver), so resolve the episodes first, then open it.
  Future<void> _play(MediaItem item) async {
    ErrorReporting.debug(
      '[tv-home] _play · sourceId=${item.sourceId} '
      'url=${item.url} title=${item.title}',
    );
    final category =
        sl<TitlePrefsStore>().category(item.sourceId, ShowUrl(item.url)) ??
        sl<PlaybackPrefs>().defaultCategory;
    List<Episode> episodes;
    try {
      episodes = await sl<CatalogueRepository>().episodes(
        item.url,
        category: category,
        sourceId: item.sourceId,
      );
    } catch (_) {
      episodes = const [];
    }
    if (!mounted || episodes.isEmpty) return;
    resolveSources(String u) => sl<CatalogueRepository>().sources(
      EpisodeUrl(u),
      sourceId: item.sourceId,
      fast: true,
    );
    await launchTvPlayback(
      context: context,
      sourceId: item.sourceId,
      episodes: episodes,
      startIndex: 0,
      resume: sl<ResumeStore>(),
      resolveSources: resolveSources,
      pollSources: (url) async =>
          (await sl<CatalogueRepository>().polledSources(
            url,
            sourceId: item.sourceId,
          )).sources,
      showUrl: ShowUrl(item.url),
      showTitle: item.title,
      cover: item.cover,
      coverHeaders: item.coverHeaders,
      category: category,
      availableCategories: [
        if ((item.subCount ?? 0) > 0) 'sub',
        if ((item.dubCount ?? 0) > 0) 'dub',
      ],
      malId: item.malId,
      scrobbleTitle: item.type == ProviderType.anime ? item.title : null,
      tmdbId: item.tmdbId,
      tmdbIsTv: item.tmdbIsTv,
      imdbId: item.imdbId,
      listItem: item,
    );
    if (mounted) setState(() {});
  }

  /// Resume a Continue Watching entry — resolve its episodes, then open the
  /// ExoPlayer player at the saved episode (it seeks to the stored position on
  /// load via ResumeStore).
  Future<void> _resume(HistoryEntry e) async {
    if (_resuming) return;
    _resuming = true;
    try {
      await _resumeOnce(e);
    } finally {
      _resuming = false;
    }
  }

  Future<void> _resumeOnce(HistoryEntry e) async {
    ErrorReporting.debug(
      '[tv-home] _resume · sourceId=${e.sourceId} '
      'showUrl=${e.showUrl} episodeId=${e.episodeId}',
    );
    // On TV the QuickJS runtime is empty at boot (loadAll is skipped), so use
    // the source-aware loader: it loads JS providers and leaves native sources
    // to their own managers.
    // Metadata pseudo-sources (zm) don't live in the runtime — they resolve
    // through CatalogueRouter → PlaybackResolver, so skip the check for them.
    if (e.sourceId != ZmodeIds.sourceId &&
        !await sl<SourceRepository>().ensureSourceLoaded(e.sourceId)) {
      ErrorReporting.debug('_resume · source load FAILED for ${e.sourceId}', context: 'tv-home');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not load ${e.sourceId} — skipping resume'),
          ),
        );
      }
      return;
    }
    // The sub/dub the viewer picked for this show, else the Default audio
    // setting. The history entry only says which version was watched last, so
    // using it kept a show on sub after Default audio was changed to Dub.
    final picked = sl.isRegistered<TitlePrefsStore>()
        ? sl<TitlePrefsStore>().category(e.sourceId, ShowUrl(e.showUrl))
        : null;
    final category =
        picked ??
        (sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().defaultCategory
            : e.category);
    List<Episode> episodes;
    try {
      ErrorReporting.debug('_resume · fetching episodes ...', context: 'tv-home');
      episodes = await sl<CatalogueRepository>().episodes(
        WebUrl(e.showUrl),
        category: category,
        sourceId: e.sourceId,
      );
      ErrorReporting.debug(
        '_resume · episodes fetched · count=${episodes.length}', context: 'tv-home',
      );
    } catch (err, st) {
      ErrorReporting.debug('_resume · episodes FETCH FAILED · $err\n$st', context: 'tv-home');
      episodes = const [];
    }
    if (!mounted || episodes.isEmpty) {
      ErrorReporting.debug(
        '[tv-home] _resume · aborting · mounted=$mounted '
        'episodesEmpty=${episodes.isEmpty}',
      );
      return;
    }
    var idx = episodes.indexWhere((ep) => ep.id == EntityId(e.episodeId));
    // Episode ids differ between sub and dub (and between catalogue refreshes
    // on some sources), so an id miss used to drop the viewer on episode 1 at
    // 0:00. Fall back to the episode number before giving up.
    // Only a number that appears once: sources that restart numbering each
    // season would otherwise send the viewer to season 1's episode N.
    if (idx < 0 && e.episodeNumber != null) {
      final hits = [
        for (var j = 0; j < episodes.length; j++)
          if (episodes[j].number == e.episodeNumber) j,
      ];
      if (hits.length == 1) idx = hits.first;
    }
    ErrorReporting.debug(
      '[tv-home] _resume · episodeId=${e.episodeId} '
      'matchedIdx=$idx episodeCount=${episodes.length}',
    );
    final matched = idx >= 0;
    if (idx < 0) idx = 0;
    resolveSources(String u) =>
        sl<CatalogueRepository>().sources(EpisodeUrl(u), sourceId: e.sourceId, fast: true);
    ErrorReporting.debug(
      '[tv-home] _resume · launching playback · idx=$idx '
      'showTitle=${e.showTitle}',
    );
    await launchTvPlayback(
      context: context,
      sourceId: e.sourceId,
      episodes: episodes,
      startIndex: idx,
      resume: sl<ResumeStore>(),
      resolveSources: resolveSources,
      pollSources: (url) async =>
          (await sl<CatalogueRepository>().polledSources(
            url,
            sourceId: e.sourceId,
          )).sources,
      showUrl: ShowUrl(e.showUrl),
      showTitle: e.showTitle,
      cover: e.cover,
      coverHeaders: e.coverHeaders,
      category: category,
      malId: e.malId,
      scrobbleTitle: e.malId != null ? e.showTitle : null,
      skipOverlay: true, // source already worked — skip the "Finding…" cover
      // The history entry is where the viewer actually stopped; the player
      // only finds it on its own when the episode id still matches.
      startPosition: matched && !e.finished ? e.position : null,
      startDuration: e.duration,
      listItem: mediaItemForPlayback(
        sourceId: e.sourceId,
        showUrl: ShowUrl(e.showUrl),
        showTitle: e.showTitle,
        cover: e.cover,
        coverHeaders: e.coverHeaders,
        malId: e.malId,
      ),
    );
    ErrorReporting.debug('_resume · launch complete', context: 'tv-home');
    if (mounted) setState(() {});
  }

  // ── Hero helpers ──────────────────────────────────────────────────────────

  /// True if [m] is in the user's My List. Returns false when the store is
  /// unavailable (e.g. test environments where sl is not configured).
  bool _inList(MediaItem m) {
    try {
      return sl<MyListStore>().contains(m);
    } catch (_) {
      return false;
    }
  }

  /// Genres, year and synopsis for the backdrop, fetched once per title.
  ///
  /// Only metadata (`zm://`) titles are looked up, and only up to the
  /// catalogue's first answer: the source match that [MetadataRepository]
  /// runs after it is abandoned, so focusing a poster never scrapes a source.
  /// Source rows show what the row item already carries.
  Future<TvBackdropMeta?> _backdropMeta(MediaItem m) =>
      _metaCache.putIfAbsent('${m.sourceId}:${m.id}', () {
        if (!ZmodeIds.isZ(m.url) || !sl.isRegistered<MetadataRepository>()) {
          return Future.value(TvBackdropMeta(genres: m.genres));
        }
        TvBackdropMeta of(MediaDetail d) => TvBackdropMeta(
          genres: d.genres,
          year: d.year,
          description: d.description,
        );
        final done = Completer<TvBackdropMeta?>();
        unawaited(
          sl<MetadataRepository>()
              .detail(
                m.url,
                onPartial: (d) {
                  if (!done.isCompleted) done.complete(of(d));
                },
                abandoned: () => done.isCompleted,
              )
              .then((d) {
                if (!done.isCompleted) done.complete(of(d));
              })
              .catchError((Object _) {
                if (!done.isCompleted) done.complete(null);
              }),
        );
        return done.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () => null,
        );
      });

  /// Open the full-grid "See All" view of a browse row.
  /// to the TV variant when [AppMode.isTv]; a paginable row (Aniyomi
  /// popular/latest, CloudStream mainPage) carries a `more` descriptor that
  /// drives infinite scroll, everything else stays a fixed list.
  void _openSeeAll(HomeSection section, {bool sourceCatalogue = false}) {
    Navigator.of(context).pushSeeAll<void>(SeeAllRouteArgs(title: section.title, items: section.items, onTap: sourceCatalogue ? _openSourceCatalogueDetail : _openDetail, onLongPress: _showInfo, onLoadMore: // Pagination isn't part of CatalogueRepository — go to whichever
// repository owns the row: metadata providers stamp the Z Mode
// source id, everything else is a real source.
section.more == null
              ? null
              : (page) => section.more!.sourceId == ZmodeIds.sourceId
                    ? sl<MetadataRepository>().browseMore(section.more!, page)
                    : sl<SourceRepository>().browseMore(section.more!, page))).then((_) {
      if (mounted) setState(() {});
    });
  }

  String _typeLabel(AppLocalizations l10n, ProviderType t) =>
      t == ProviderType.movie ? l10n.movieLabel : l10n.anime;

  Future<MediaDetail?> _detailOf(WebUrl url, SourceId sourceId) async {
    try {
      return await sl<CatalogueRepository>().detail(url, sourceId: sourceId);
    } catch (_) {
      return null;
    }
  }

  /// Netflix-style long-press info card for a browse-row item — same sheet the
  /// phone home opens on long-press. Held OK on [TvFocusable] is the TV path.
  /// [pick] is set only from the "Because You…" rail (UX11):
  /// reason + "less like this" while the feedback gate allows
  /// it; Kids / identity-not-loaded gets the plain sheet.
  void _showInfo(MediaItem item, {BecauseYouPick? pick}) {
    final showReason =
        pick != null &&
        becauseYouFeedbackModeNow() != BecauseYouFeedbackMode.blocked;
    showMediaInfoSheet(
      context,
      title: item.title,
      englishTitle: item.englishTitle,
      cover: item.cover,
      headers: item.coverHeaders,
      typeLabel: _typeLabel(context.l10n, item.type),
      subCount: item.subCount,
      dubCount: item.dubCount,
      detail: _detailOf(item.url, item.sourceId),
      inMyList: _inList(item),
      onPlay: () => _play(item),
      onOpenDetail: () => _openDetail(item),
      onToggleMyList: () async {
        await showListStatusSheet(
          context,
          item: item,
          onChanged: () {
            if (mounted) setState(() {});
          },
        );
        return _inList(item);
      },
      reasonText: showReason
          ? becauseYouReasonText(context, pick.reason)
          : null,
      lessLikeLabel: showReason
          ? context.l10n.becauseYouLessLikeThis
          : null,
      onLessLikeThis: showReason
          ? () => _lessLikeThis(item, becauseYouFeedbackProfileId())
          : null,
    );
  }

  /// UX11: record the rejection (gate re-read at write time
  /// inside), then confirm. The store's revision bump
  /// re-merges Home behind the sheet.
  Future<void> _lessLikeThis(MediaItem item, ProfileId? profileId) async {
    final recorded = await recordBecauseYouLessLikeThis(
      item,
      expectedProfileId: profileId,
    );
    if (!recorded || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.becauseYouLessLikeThisDone)),
    );
  }

  void _showBecauseYouInfo(List<BecauseYouPick> picks, MediaItem item) {
    BecauseYouPick? pick;
    for (final p in picks) {
      if (p.item.sourceId == item.sourceId && p.item.id == item.id) {
        pick = p;
        break;
      }
    }
    _showInfo(item, pick: pick);
  }

  /// Long-press info card for a Continue Watching item — Resume + Remove + My
  /// List, matching the phone home continue long-press.
  void _showContinueInfo(HistoryEntry e) {
    final stub = MediaItem(
      id: EntityId(e.showId),
      title: e.showTitle,
      cover: e.cover,
      coverHeaders: e.coverHeaders,
      url: WebUrl(e.showUrl),
      type: ProviderType.anime,
      sourceId: e.sourceId,
    );
    final pct = (e.progress * 100).round();
    showMediaInfoSheet(
      context,
      title: e.showTitle,
      cover: e.cover,
      headers: e.coverHeaders,
      detail: _detailOf(WebUrl(e.showUrl), e.sourceId),
      inMyList: _inList(stub),
      playLabel: context.l10n.resume,
      progress: e.progress,
      progressLabel: e.episodeNumber != null
          ? context.l10n.episodeWatchedPct(e.episodeNumber!.toInt(), pct)
          : context.l10n.percentWatched(pct),
      onPlay: () => _resume(e),
      onOpenDetail: () => _openDetail(stub),
      onToggleMyList: () async {
        await showListStatusSheet(
          context,
          item: stub,
          onChanged: () {
            if (mounted) setState(() {});
          },
        );
        return _inList(stub);
      },
      onRemoveFromContinue: () async {
        try {
          await sl<WatchHistory>().remove(e.sourceId, ShowId(e.showId));
        } catch (_) {
          ErrorReporting.showError("Couldn't remove from Continue Watching");
          return;
        }
        if (mounted) setState(() {});
      },
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HomeCubit>().state;
    // Ronde 23: destructure the sealed phase once; a refresh keeps the
    // previous load's sections and failure flags on screen.
    final (sections, offline, cloudflareUrl) = switch (state) {
      HomeInitial() => (const <HomeSection>[], false, null),
      HomeLoading(previous: final previous?) => (
        previous.sections,
        previous.offline,
        previous.cloudflareUrl,
      ),
      HomeLoading() => (const <HomeSection>[], false, null),
      HomeLoaded() => (state.sections, state.offline, state.cloudflareUrl),
    };
    // HomeInitial is a load still owed: the pane shows its
    // loading surface, not a blank grid with nothing to focus.
    final loading = state.isLoading;

    // Nothing installed for this mode. The phone shows _NoSourcesGuide here;
    // TV used to fall through and render an empty scroll view — a blank pane
    // with no hint, which is what every new user sees now that the app ships
    // no sources of its own. Give it the same guide plus a focusable CTA, so
    // the D-pad has somewhere to land instead of nowhere.
    // Fail open when the cubit isn't wired up (widget tests pump this screen
    // with only Home/Auth registered) — same reasoning as `hasSourcesFor`,
    // which returns true on error so a half-initialised app never shows a
    // false "no sources" screen. Production always has it.
    final mode = sl.isRegistered<ContentModeCubit>()
        ? sl<ContentModeCubit>().state
        : null;
    ErrorReporting.debug(
      '[tv-home] build · mode=$mode zMode=${ZModePrefs.enabled} '
      'sections=${sections.length} '
        'loading=$loading',
    );
    // Metadata-first Home browse doesn't require installed extensions. Match
    // mobile: only show the no-sources guide in source-only mode (tests).
    if (mode != null && !ZModePrefs.enabled && !hasSourcesFor(mode)) {
      ErrorReporting.debug(
        '[tv-home] build → _TvNoSourcesGuide '
        '(zMode=false, hasSourcesFor($mode)=false)',
      );
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: _TvNoSourcesGuide(mode: mode),
      );
    }

    final repo = sl<CatalogueRepository>();
    final cubit = context.read<HomeCubit>();
    final loadedEmpty = cubit.showsEmptyHome;
    final activeId = context.watch<ActiveSourceCubit>().state;
    final noSourceForMode = ZModePrefs.enabled
        ? false
        : switch (mode) {
            ContentMode.manga => !sourceIdMatchesContentMode(
              SourceId(activeId),
              ContentMode.manga,
            ),
            ContentMode.novel => !sourceIdMatchesContentMode(
              SourceId(activeId),
              ContentMode.novel,
            ),
            ContentMode.anime => false,
            null => false,
          };

    ErrorReporting.debug(
      '[tv-home] build · activeSource=$activeId '
      'loadedEmpty=$loadedEmpty noSourceForMode=$noSourceForMode',
    );

    if (!_sourceCatalogueSelected && (noSourceForMode || loadedEmpty)) {
      ErrorReporting.debug(
        '[tv-home] build → HomeLoadedEmptyView '
        '(noSourceForMode=$noSourceForMode loadedEmpty=$loadedEmpty '
        'offline=$offline)',
      );
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: HomeLoadedEmptyView(
          offline: offline,
          mode: mode ?? ContentMode.anime,
          sourceName: repo.displayName(repo.sourceId),
          onRetry: () => context.read<HomeCubit>().load(reset: true),
          onInstallSources: () => Navigator.of(context).pushProvidersHub<void>(),
          cloudflareUrl: cloudflareUrl,
          onSolveCloudflare: cloudflareUrl == null
              ? null
              : () async {
                  // Native-extension Cloudflare solve — same path as phone Home.
                  if (repo.sourceId.startsWith('mg:')) {
                    await MangayomiCloudflare.solve(WebUrl(cloudflareUrl));
                  } else {
                    await MihonExtensionService.solveCloudflare(
                      WebUrl(cloudflareUrl),
                    );
                  }
                  if (context.mounted) {
                    context.read<HomeCubit>().load(reset: true);
                  }
                },
        ),
      );
    }

    Widget historyBody(List<HistoryEntry> history) {
      if (_sourceCatalogueSelected) {
        return _sourceCatalogueScroll(history, mode ?? ContentMode.anime);
      }
      // Rebuild when rows arrive — NOT when Anime ↔ Movie/TV flips. The dual
      // host listens to [ZModePrefs.revision] itself and only toggles Offstage.
      return ValueListenableBuilder<int>(
        valueListenable: context.read<HomeCubit>().streamCatalogRevision,
        builder: (context, _, _) {
          final cubit = context.read<HomeCubit>();
          final animeRows = cubit.sectionsFor(StreamKind.anime);
          final movieRows = cubit.sectionsFor(StreamKind.movie);
          final haveBoth = animeRows != null && movieRows != null;
          if (haveBoth) {
            return _TvDualCatalogHost(
              animeKey: _animeCatalogKey,
              movieKey: _movieCatalogKey,
              animeSections: animeRows,
              movieSections: movieRows,
              history: history,
              loading: loading,
              buildCatalog: _catalogScroll,
            );
          }
          return ValueListenableBuilder<int>(
            valueListenable: ZModePrefs.revision,
            builder: (context, _, _) {
              final kind = ZModePrefs.streamKind;
              final rows = cubit.sectionsFor(kind) ?? sections;
              // Filter Continue Watching to match the active stream kind.
              // isRegistered, not a bare sl<>: this builds in shells and tests
              // where the registry isn't up, and an unguarded lookup throws
              // inside the builder — the whole rail then renders as nothing.
              final registry = sl.isRegistered<ProviderRegistry>()
                  ? sl<ProviderRegistry>()
                  : null;
              final filteredHistory = registry == null
                  ? history
                  : history.where((e) {
                      final type = registry.typeOf(e.sourceId);
                      return kind == StreamKind.anime
                          ? type != 'movie'
                          : type == 'movie';
                    }).toList();
              return _catalogScroll(
                rows,
                filteredHistory,
                loading: loading,
                autofocus: true,
                active: true,
                kind: kind,
              );
            },
          );
        },
      );
    }

    final historyListenable = _historyLive
        ? _watchHistoryListenable()
        : null;
    final body = historyListenable != null
        ? ValueListenableBuilder<dynamic>(
            valueListenable: historyListenable,
            builder: (context, _, _) =>
                historyBody(sl<WatchHistory>().recent()),
          )
        : historyBody(const <HistoryEntry>[]);
    return Scaffold(backgroundColor: AppColors.bg, body: body);
  }

  /// Whether the streaming rail belongs on this TV home.
  ///
  /// TMDB only — the rail's cards page through the ACTIVE video catalogue, and
  /// Simkl cannot answer a `wp:` row, so on a Simkl layout every logo would
  /// open an empty grid. Same rule the phone uses, read from the same prefs.
  bool get _streamingRailApplies {
    final prefs = sl.isRegistered<MetadataProviderPrefs>()
        ? sl<MetadataProviderPrefs>()
        : null;
    return streamingRailForLayout(
      layoutKeyFor(
        sourceId: SourceId(''),
        zModeOn: true,
        browseKind: ZKind.movie,
        simklPreferred: prefs?.video == VideoProvider.simkl,
      ),
    );
  }

  void _showStreamingOpenError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
  }

  /// Open one service's catalogue, straight to the paginated grid — the rail
  /// already IS the service picker. Shared opener (RB4 siklus 36):
  /// busy across fetch+push, 30s deadline, honest error instead of
  /// the old silent catch -> empty grid. Phone twin, same helper.
  Future<void> _openStreamingService(StreamingService s) {
    final repo = sl<MetadataRepository>();
    final navigator = Navigator.of(context);
    return _streamingOpener.open(
      service: s,
      fetchFirst: (more) => repo.browseMore(more, 1),
      push: (first, more) => navigator.pushSeeAllTv<void>(
        SeeAllTvRouteArgs(
          title: s.name,
          items: first,
          onTap: (m) =>
              navigator.pushDetail<void>(DetailRouteArgs(item: m)),
          onLoadMore: (page) => repo.browseMore(more, page),
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) => repo.streamingServicePage(
            ProviderId(s.id),
            query: query,
            filters: filters,
            page: page,
          ),
        ),
      ),
      showError: _showStreamingOpenError,
      isMounted: () => mounted,
    );
  }

  void _openStreamingServices() => Navigator.of(context).pushStreamingServicesTv<void>();

  Widget _catalogScroll(
    List<HomeSection> sections,
    List<HistoryEntry> history, {
    required bool loading,
    required bool autofocus,
    required bool active,
    required StreamKind kind,
  }) {
    final focused = _focusedFor(kind.name);
    // Taste picks for this pane, ranked on-device from the sections
    // already loaded. Injected as a synthetic rail below — never
    // added to [sections], so the screensaver/backdrop pool (which
    // reads sections) cannot leak personal picks, and the reason
    // text is the same one phone shows.
    final becausePicks = context.read<HomeCubit>().becauseYouPicksForTv(
      sections,
      kind,
    );
    final becauseSection = becausePicks.isEmpty
        ? null
        : HomeSection(
            title: context.l10n.becauseYou,
            items: [for (final pick in becausePicks) pick.item],
          );
    final becauseReasons = {
      for (final pick in becausePicks)
        pick.item: becauseYouReasonText(context, pick.reason),
    };
    return TvBackdropStage(
      focused: focused,
      fallback: _firstTitle(sections, history),
      active: active,
      metaOf: _backdropMeta,
      header: _homeHeader(),
      rows: CustomScrollView(
        clipBehavior: Clip.none,
        // About a screen of rows is kept built above and below the visible
        // ones, so Up / Down always finds the next row ready.
        scrollCacheExtent: const ScrollCacheExtent.viewport(1),
        slivers: [
          const SliverToBoxAdapter(
            child: DetailHandoffBanner(isTv: true),
          ),
          if (history.isNotEmpty)
            SliverToBoxAdapter(
              child: _TvContinueRail(
                history: history,
                onResume: _resume,
                onLongPress: _showContinueInfo,
                firstAutofocus: autofocus && !loading,
                focusScrollAlignment: 0,
                focusScrollCurve: _kRowGlide,
                focusScrollDuration: _kRowGlideTime,
                focusScrollEdgeMargin: _kRowEdge,
                onFocusEntry: (e) => focused.value = _historyItem(e),
              ),
            ),
          // The streaming-service rail, under Continue Watching exactly as on
          // phone. Movie/TV pane only, and only on a TMDB layout: the cards
          // page through the active video catalogue, and Simkl cannot answer a
          // `wp:` row — on Simkl every logo would open an empty grid.
          if (kind == StreamKind.movie && _streamingRailApplies)
            SliverToBoxAdapter(
              child: StreamingServicesRow(
                homeStyle: true,
                focusScrollCurve: _kRowGlide,
                focusScrollDuration: _kRowGlideTime,
                onOpen: _openStreamingService,
                onSeeAll: _openStreamingServices,
                firstAutofocus: autofocus && history.isEmpty && !loading,
              ),
            ),
          if (becauseSection != null)
            SliverToBoxAdapter(
              child: KeyedSubtree(
                key: PageStorageKey<String>('tv-home-because-you-${kind.name}'),
                child: TvRail(
                  section: becauseSection,
                  onTap: _openDetail,
                  onLongPress: (item) =>
                      _showBecauseYouInfo(becausePicks, item),
                  onSeeAll: () => _openSeeAll(becauseSection),
                  focusScrollAlignment: 0,
                  focusScrollCurve: _kRowGlide,
                  focusScrollDuration: _kRowGlideTime,
                  focusScrollEdgeMargin: _kRowEdge,
                  plainPosters: true,
                  subtitleOf: (item) => becauseReasons[item],
                  onFocusItem: (item) => focused.value = item,
                  firstAutofocus:
                      autofocus &&
                      history.isEmpty &&
                      !(kind == StreamKind.movie && _streamingRailApplies) &&
                      !loading,
                ),
              ),
            ),
          // Built as they come near the screen: every row used to be built
          // at once, poster cards and all, even a dozen rows down the page.
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => KeyedSubtree(
                // A row rebuilt after scrolling away keeps its place.
                key: PageStorageKey<String>(
                  'tv-home-row-${kind.name}-$i-${sections[i].title}',
                ),
                child: TvRail(
                  section: sections[i],
                  onTap: _openDetail,
                  onLongPress: _showInfo,
                  onSeeAll: () => _openSeeAll(sections[i]),
                  focusScrollAlignment: 0,
                  focusScrollCurve: _kRowGlide,
                  focusScrollDuration: _kRowGlideTime,
                  focusScrollEdgeMargin: _kRowEdge,
                  plainPosters: true,
                  onFocusItem: (item) => focused.value = item,
                  firstAutofocus:
                      autofocus &&
                      history.isEmpty &&
                      becauseSection == null &&
                      !(kind == StreamKind.movie && _streamingRailApplies) &&
                      i == 0 &&
                      !loading,
                ),
              ),
              childCount: sections.length,
            ),
          ),
          // Room under the last row so it can pin to the top like the others.
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.sizeOf(context).height * 0.36),
          ),
        ],
      ),
    );
  }

  /// The title the backdrop shows before anything is focused: the first
  /// Continue Watching entry, else the first poster on the page.
  MediaItem? _firstTitle(
    List<HomeSection> sections,
    List<HistoryEntry> history,
  ) {
    if (history.isNotEmpty) return _historyItem(history.first);
    for (final s in sections) {
      if (s.items.isNotEmpty) return s.items.first;
    }
    return null;
  }

  /// A Continue Watching entry as a [MediaItem], for the backdrop.
  MediaItem? _historyItem(HistoryEntry e) => mediaItemForPlayback(
    sourceId: e.sourceId,
    showUrl: ShowUrl(e.showUrl),
    showTitle: e.showTitle,
    cover: e.cover,
    coverHeaders: e.coverHeaders,
    malId: e.malId,
  );

  /// The Source Catalogue's rows under the focus-following backdrop.
  Widget _sourceCatalogueScroll(List<HistoryEntry> history, ContentMode mode) {
    final focused = _focusedFor('source');
    final firstItems = _sourceCatalogueHeroItems;
    Widget sourceCatalogueContent(ContentMode contentMode) =>
        SourceCatalogueHomeContent(
          controller: _sourceCatalogueController,
          initialSourceId: SourceId.fromNullable(HomeCataloguePrefs.sourceIdFor(contentMode)),
          mode: contentMode,
          onSourceSelected: (sourceId) {
            _sourceCatalogueSourceId = SourceId(sourceId);
            if (HomeCataloguePrefs.sourceIdFor(contentMode) == null) {
              unawaited(
                HomeCataloguePrefs.setSourceIdFor(contentMode, EntityId(sourceId)),
              );
            }
          },
          onSectionsChanged: _setSourceCatalogueSections,
          showSourcePicker: false,
          sectionBuilder: (section) => TvRail(
            section: section,
            onTap: _openSourceCatalogueDetail,
            onLongPress: _showInfo,
            onSeeAll: () => _openSeeAll(section, sourceCatalogue: true),
            focusScrollAlignment: 0,
            focusScrollCurve: _kRowGlide,
            focusScrollDuration: _kRowGlideTime,
            focusScrollEdgeMargin: _kRowEdge,
            plainPosters: true,
            onFocusItem: (item) => focused.value = item,
          ),
        );

    final content = sl.isRegistered<ContentModeCubit>()
        ? BlocBuilder<ContentModeCubit, ContentMode>(
            bloc: sl<ContentModeCubit>(),
            builder: (context, currentMode) =>
                sourceCatalogueContent(currentMode),
          )
        : sourceCatalogueContent(mode);

    return TvBackdropStage(
      focused: focused,
      fallback: history.isNotEmpty
          ? _historyItem(history.first)
          : (firstItems.isEmpty ? null : firstItems.first),
      active: true,
      metaOf: _backdropMeta,
      header: _homeHeader(),
      rows: CustomScrollView(
        clipBehavior: Clip.none,
        slivers: [
          const SliverToBoxAdapter(
            child: DetailHandoffBanner(isTv: true),
          ),
          if (history.isNotEmpty)
            SliverToBoxAdapter(
              child: _TvContinueRail(
                history: history,
                onResume: _resume,
                onLongPress: _showContinueInfo,
                firstAutofocus: true,
                focusScrollAlignment: 0,
                focusScrollCurve: _kRowGlide,
                focusScrollDuration: _kRowGlideTime,
                focusScrollEdgeMargin: _kRowEdge,
                onFocusEntry: (e) => focused.value = _historyItem(e),
              ),
            ),
          SliverToBoxAdapter(child: content),
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.sizeOf(context).height * 0.36),
          ),
        ],
      ),
    );
  }
}

/// TV twin of the phone's `_NoSourcesGuide` — shown when nothing is installed
/// for the current mode. Same wording, sized for a 10-foot screen, and its
/// button is a [TvFocusable] with autofocus so the D-pad lands on it instead of
/// on an empty screen with nothing to reach.
typedef _TvCatalogBuilder =
    Widget Function(
      List<HomeSection> sections,
      List<HistoryEntry> history, {
      required bool loading,
      required bool autofocus,
      required bool active,
      required StreamKind kind,
    });

/// Keeps both 10-foot catalogues mounted and swaps visibility without
/// rebuilding hero + rails on every Anime ↔ Movie/TV flip.
class _TvDualCatalogHost extends StatefulWidget {
  const _TvDualCatalogHost({
    required this.animeKey,
    required this.movieKey,
    required this.animeSections,
    required this.movieSections,
    required this.history,
    required this.loading,
    required this.buildCatalog,
  });

  final GlobalKey animeKey;
  final GlobalKey movieKey;
  final List<HomeSection> animeSections;
  final List<HomeSection> movieSections;
  final List<HistoryEntry> history;
  final bool loading;
  final _TvCatalogBuilder buildCatalog;

  @override
  State<_TvDualCatalogHost> createState() => _TvDualCatalogHostState();
}

class _TvDualCatalogHostState extends State<_TvDualCatalogHost> {
  /// Autofocus only on the first paint — not on every Anime ↔ Movie/TV swap
  /// (re-autofocus was walking the full 10-foot tree and freezing the UI).
  bool _firstBuild = true;

  @override
  void initState() {
    super.initState();
    ZModePrefs.revision.addListener(_onStreamKind);
  }

  @override
  void dispose() {
    ZModePrefs.revision.removeListener(_onStreamKind);
    super.dispose();
  }

  void _onStreamKind() {
    if (!mounted) return;
    setState(() {});
  }

  Widget _pane({
    required StreamKind kind,
    required GlobalKey key,
    required List<HomeSection> rows,
  }) {
    final visible = ZModePrefs.streamKind == kind;
    final grantAutofocus = visible && _firstBuild;
    // Filter Continue Watching to match this pane's stream kind so anime
    // titles don't appear on the Movie/TV page and vice-versa.
    // Same isRegistered guard as the rail above.
    final registry = sl.isRegistered<ProviderRegistry>()
        ? sl<ProviderRegistry>()
        : null;
    final filteredHistory = registry == null
        ? widget.history
        : widget.history.where((e) {
            final type = registry.typeOf(e.sourceId);
            return kind == StreamKind.anime ? type != 'movie' : type == 'movie';
          }).toList();
    return Offstage(
      offstage: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: KeyedSubtree(
          key: key,
          child: RepaintBoundary(
            child: widget.buildCatalog(
              rows,
              filteredHistory,
              loading: visible && widget.loading,
              autofocus: grantAutofocus,
              active: visible,
              kind: kind,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stack = Stack(
      key: const ValueKey('tv-home-dual-catalog'),
      fit: StackFit.expand,
      // Let each pane's backdrop bleed into the shell's overscan padding.
      clipBehavior: Clip.none,
      children: [
        _pane(
          kind: StreamKind.anime,
          key: widget.animeKey,
          rows: widget.animeSections,
        ),
        _pane(
          kind: StreamKind.movie,
          key: widget.movieKey,
          rows: widget.movieSections,
        ),
      ],
    );
    _firstBuild = false;
    return stack;
  }
}

class _TvNoSourcesGuide extends StatelessWidget {
  const _TvNoSourcesGuide({required this.mode});

  final ContentMode mode;

  @override
  Widget build(BuildContext context) {
    final (icon, _) = switch (mode) {
      ContentMode.anime => (Icons.live_tv_rounded, 'shows'),
      ContentMode.manga => (Icons.auto_stories_rounded, 'manga'),
      ContentMode.novel => (Icons.menu_book_rounded, 'novels'),
    };
    final l10n = context.l10n;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 54, color: AppColors.accent),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.noModeSourcesYet(contentModeLabel(l10n, mode)),
            textAlign: TextAlign.center,
            style: AppText.headline.copyWith(fontSize: 26),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.addSourceFromProvidersHint(contentModeContentNoun(l10n, mode)),
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 30),
          TvFocusable(
            autofocus: true,
            onTap: () => Navigator.of(context).pushBrowseSources<void>(),
            // ExcludeFocus so the D-pad stops on the TvFocusable itself, not on
            // the button inside it — same reason the TV onboarding buttons do.
            child: ExcludeFocus(
              child: SizedBox(
                height: 56,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushBrowseSources<void>(),
                  icon: const Icon(Icons.add_rounded, size: 22),
                  label: Text(l10n.browseSources),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                    textStyle: AppText.button.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
