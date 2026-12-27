import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/lifecycle/disposable_scope.dart';
import '../../core/metadata/streaming_service.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/mihon/mihon_extension_service.dart';
import '../../core/mode/content_mode.dart';
import '../../core/ui/nav_prefs.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/models/watch_status.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/notify/notification_service.dart';
import '../../core/notify/inbox_log.dart';
import '../../core/update/extension_auto_updater.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/mangayomi/mangayomi_cloudflare.dart';
import '../../core/models/episode.dart';
import '../../core/models/home_row.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/video_source.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/reading/read_history.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_repository.dart';
import '../../core/privacy/incognito_mode.dart';
import '../share/open_link_service.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_item_url.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../l10n/l10n.dart';
import '../announce/announcement_sheet.dart';
import '../reader/manga_reader_screen.dart';
import '../reader/novel_reader_screen.dart';
import '../update/update_dialog.dart';
import 'because_you_feedback.dart';
import 'because_you_feedback_live.dart';
import 'because_you_row.dart';
import 'continue_section.dart';
import 'detail_handoff_banner.dart';
import '../../core/ui/placement_slide.dart';
import 'my_list_screen.dart';
import 'tracker_continue_section.dart';
import '../../core/ui/banner_style.dart';
import '../../core/ui/featured_hero.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/ui/poster_palette.dart';
import 'metadata_switch_sheet.dart';
import 'home_banner_header.dart';
import 'home_catalogue_prefs.dart';
import 'home_rows_slivers.dart';
import 'source_catalogue_home_content.dart';
import 'list_status_sheet.dart';
import '../../core/ui/media_info_sheet.dart';
import '../../core/ui/row_skeleton.dart';
import '../auth/auth_cubit.dart';
import '../auth/reconnect.dart';
import '../player/player_screen.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/zmode_ids.dart';
import 'streaming_service_open.dart';
import 'streaming_services_row.dart';
import 'cubit/home_cubit.dart';
import 'cubit/home_rows_composer.dart';
import 'home_screen_tv.dart';
import 'cubit/tracker_home_rows.dart' show releasedCount;
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'home_empty_views.dart';
import 'home_featured_banner.dart';
import 'home_header.dart';
import 'home_section_row.dart';

export 'home_empty_views.dart' show HomeLoadedEmptyView, readerFor;
export 'home_header_actions.dart'
    show HomeDownloadsAction, HomeSearchAction, HomeSourceSwitcherSlot;

/// Provides the [HomeCubit] (which owns the three browse rows + the carousel's
/// trending source) and kicks off the first load. The view itself stays
/// Stateful for the per-item lazy hero-description cache and the navigation
/// helpers.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.isTabActive = true,
    this.activeDockTab,
    this.deferStartupPrompts = false,
    this.onBrowseSelected,
  });

  final bool isTabActive;
  final ValueListenable<DockTab>? activeDockTab;
  final bool deferStartupPrompts;

  /// The shell's answer to the BROWSE top-bar tab: switch to the Explore
  /// dock tab (the existing SearchScreen). Null when Home is used standalone
  /// — BROWSE then pushes SearchScreen instead.
  final VoidCallback? onBrowseSelected;

  @override
  Widget build(BuildContext context) {
    // Use the shared singleton so the splash can warm it before this mounts.
    return BlocProvider.value(
      value: sl<HomeCubit>(),
      child: _HomeView(
        isTabActive: isTabActive,
        activeDockTab: activeDockTab,
        deferStartupPrompts: deferStartupPrompts,
        onBrowseSelected: onBrowseSelected,
      ),
    );
  }
}

class _HomeView extends StatefulWidget {
  const _HomeView({
    required this.isTabActive,
    required this.activeDockTab,
    required this.deferStartupPrompts,
    required this.onBrowseSelected,
  });

  final bool isTabActive;
  final ValueListenable<DockTab>? activeDockTab;
  final bool deferStartupPrompts;
  final VoidCallback? onBrowseSelected;

  @override
  State<_HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<_HomeView> {
  final _repo = sl<CatalogueRepository>();
  final _myList = sl<MyListStore>();
  final _sourceCatalogueController = SourceCatalogueHomeController();
  StreamSubscription<ContentMode>? _sourceCatalogueModeSubscription;
  late final ValueNotifier<bool> _sourceCatalogueSelection;
  // Per-mode pick, loaded in initState (needs the cubit) and reloaded on
  // every mode switch — a single shared id is what made manga forget anime.
  SourceId? _sourceCatalogueSourceId;
  List<HomeSection> _sourceCatalogueSections = const [];
  bool _sourceCatalogueSelected = HomeCataloguePrefs.catalogueShown;

  /// Hero metadata cache: key = "sourceId:id". Futures are stored so they're
  /// never re-fetched on carousel rotation; pre-warmed when hero items load.
  final Map<String, Future<HeroMeta?>> _metaCache = {};
  bool _heroPrewarmed = false;
  bool _resumePrewarmed = false;
  bool _openingSourceCatalogueItem = false;

  /// Busy/deadline/error guard for opening a streaming
  /// service catalogue from the rail (RB4 siklus 36).
  final _streamingOpener = StreamingServiceOpener();

  /// Poster-tinted background colour for the hero-driven adaptive wash
  /// (null → normal theme background). Fed by [FeaturedHero.onArtColor].
  final ValueNotifier<Color?> _heroTint = ValueNotifier(null);

  /// Subscriptions, borrowed listeners and [_heroTint], released in the
  /// exact sequence the hand-written dispose used (FIFO). Cleanups are
  /// registered in dispose order; the mode subscription is created
  /// after the catalogue listeners, so its cleanup is a field-reading
  /// closure registered ahead of them.
  final _scope = DisposableScope(order: DisposableOrder.fifo);

  // Auto update-check runs at most once per app process (not on every rebuild
  // or tab revisit). Static so it survives this widget being recreated.
  static bool _updateChecked = false;
  final _launchCheckCancel = Completer<void>(); // dispose completes it, cancelling the launch-check timer

  /// Continue cards mid-dissolve (key → ghost entry), retained in the row
  /// until the ash finishes and [_commitContinueExit] removes them for real —
  /// same exiting-retention as My List's poster grid.
  final _exitingWatch = <String, HistoryEntry>{};
  final _exitingReading = <String, ReadEntry>{};

  /// Committed-but-unconfirmed continue removals (w:/r: prefixed ghost keys).
  /// The row hides these the instant the commit starts so the slot closes and
  /// neighbours glide right away — instead of waiting out the store write
  /// plus the cloud round-trip, which is the seconds-long gap. Same shape as
  /// My List's `_gone`.
  final _goneContinue = <String>{};
  final _pendingContinue = <String, Future<void> Function()>{};

  @override
  void initState() {
    super.initState();
    _listenForWidgetResume(); _scope.addDisposable(() { if (!_launchCheckCancel.isCompleted) _launchCheckCancel.complete(); });
    _scope.addDisposable(() => _sourceCatalogueModeSubscription?.cancel());
    _sourceCatalogueSelection = HomeCataloguePrefs.sourceSelection;
    _scope.addListener(
      _sourceCatalogueSelection,
      _onSourceCatalogueSelectionChanged,
    );
    _scope.addListener(HomeCataloguePrefs.revision, _onCatalogueRevision);
    _sourceCatalogueSourceId = SourceId.fromNullable(HomeCataloguePrefs.sourceIdFor(
      sl<ContentModeCubit>().state,
    ));
    _sourceCatalogueModeSubscription = sl<ContentModeCubit>().stream.listen((
      mode,
    ) {
      if (!mounted) return;
      if (_sourceCatalogueSelected) {
        // Reload THIS mode's saved source: the content widget resolves its
        // fallback from the id we hand it, so handing it the other mode's id
        // would persist a fallback over this mode's real pick.
        setState(() {
          _sourceCatalogueSourceId = SourceId.fromNullable(HomeCataloguePrefs.sourceIdFor(mode));
          _sourceCatalogueSections = const [];
        });
      }
    });
    _scope.addListener(ThemeController.revision, _onThemeRevision);
    _scope.addDisposable(_heroTint.dispose);
    // The splash usually pre-warms the rows; only fetch here if it didn't
    // (e.g. first run right after onboarding, or a source with no warm yet).
    // tvOS: provider JS loads AFTER the splash (runDeferredAppleTvBootTasks).
    // load() here races that step and wedges QuickJS on the first RootShell
    // frame — looks stuck on the splash after a cloud restore (onboarded=true
    // pushes Home immediately; fresh installs see Onboarding first and miss it).
    if (!isAppleTv) {
      final cubit = context.read<HomeCubit>();
      if (cubit.state is HomeInitial) cubit.load();
    }
    _maybeStartLaunchChecks();
  }

  @override
  void didUpdateWidget(covariant _HomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deferStartupPrompts && !widget.deferStartupPrompts) {
      _maybeStartLaunchChecks();
    }
  }

  void _maybeStartLaunchChecks() {
    if (widget.deferStartupPrompts || _updateChecked || isAppleTv) return;
    _updateChecked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await maybeShowUpdateDialog(context, cancelSignal: _launchCheckCancel.future);
      if (mounted) await maybeShowAnnouncement(context);
    });
    _checkSourceUpdates();
  }

  Future<void> _commitContinueExit(String key) async {
    final watch = _exitingWatch.remove(key);
    final reading = _exitingReading.remove(key);
    final goneKey = watch != null
        ? 'w::$key'
        : reading != null
        ? 'r::$key'
        : null;
    Future<void> commit() async {
      if (watch != null) {
        await sl<WatchHistory>().remove(watch.sourceId, ShowId(watch.showId));
      } else if (reading != null) {
        await sl<ReadHistory>().remove(reading.sourceId, ShowId(reading.showId));
      }
    }

    if (goneKey == null) return;
    if (_pendingContinue.containsKey(goneKey)) {
      await _pendingContinue[goneKey]!();
      return;
    }
    // Hide the slot NOW and glide shut while the store (and the cloud
    // round-trip inside the commit) catch up — never after. The rebuild is
    // deferred a frame: committing from an unmount-phase dispose (screen
    // popped as the ash ended) must not setState synchronously.
    _pendingContinue[goneKey] = commit;
    _goneContinue.add(goneKey);
    safeRebuild(this);
    try {
      await commit();
    } catch (_) {
      _goneContinue.remove(goneKey);
      _pendingContinue.remove(goneKey);
      if (!mounted) return;
      safeRebuild(this);
      ErrorReporting.showError(
        reading != null
            ? "Couldn't remove from Continue Reading"
            : "Couldn't remove from Continue Watching",
      );
      return;
    }
    _pendingContinue.remove(goneKey);
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  void _onThemeRevision() {
    if (mounted) setState(() {});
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
      _sourceCatalogueSourceId = SourceId.fromNullable(sourceId);
      _sourceCatalogueSections = const [];
      if (selected && sourceId == null) {
        _sourceCatalogueSourceId = SourceId(sl<ActiveSourceCubit>().state);
      }
    });
  }

  Future<void> _openHomeCataloguePicker() async {
    final selection = await showMetadataSwitchSheet(
      context,
      sourceCatalogueSelected: HomeCataloguePrefs.sourceSelected,
      stremioCatalogueSelected: HomeCataloguePrefs.stremioSelected,
    );
    if (!mounted || selection == null) return;
    final mode = sl<ContentModeCubit>().state;
    final kind = switch (selection) {
      HomeCatalogueSelection.metadata => HomeCatalogueKind.metadata,
      HomeCatalogueSelection.source => HomeCatalogueKind.source,
      HomeCatalogueSelection.stremio => HomeCatalogueKind.stremio,
    };
    if (kind == HomeCataloguePrefs.catalogueKind) return;
    await HomeCataloguePrefs.setCatalogue(mode, kind);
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

  /// Best-effort, non-blocking check for CloudStream source updates on launch.
  /// READ-ONLY (re-fetches catalogs, downloads nothing); posts a notification
  /// when updates exist and the user left that toggle on. Deferred a few seconds
  /// so it never competes with first content load, and fully guarded so it can
  /// NEVER affect startup or playback.
  Future<void> _checkSourceUpdates() async {
    final prefs = sl<PlaybackPrefs>();
    // Ronde 55: with the auto-update toggle OFF, boot fetches
    // NOTHING. The old path checked CloudStream + Aniyomi repos
    // on every launch (no throttle) just to post an "updates
    // available" notification; that network traffic now happens
    // only behind the owner's explicit auto-update opt-in, at
    // most once a day, and only for repos carrying installed
    // extensions of the active profile.
    if (!prefs.autoUpdateExtensions) return;
    await Future<void>.delayed(const Duration(seconds: 4));
    if (!mounted || !prefs.autoUpdateExtensions) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    const dayMs = 24 * 60 * 60 * 1000;
    if (now - prefs.lastExtensionUpdateMs < dayMs) return;
    // Throttle is written BEFORE the run so a crash mid-run
    // cannot turn into a fetch loop on every boot.
    await prefs.setLastExtensionUpdateMs(now);
    final updated = await ExtensionAutoUpdater.run(
      shouldContinue: () => prefs.autoUpdateExtensions,
    );
    // UX4: the outcome also lands in the notification inbox, so
    // it can be found after the tray message is swiped away.
    // Deferred trust confirmations are recorded too — they need
    // a decision in Sources. Gated inside InboxLog.
    if (sl.isRegistered<InboxLog>()) {
      await sl<InboxLog>().recordExtensionsUpdated(
        eventKey: 'auto-update|$now',
        updated: updated,
        deferred: ExtensionAutoUpdater.deferredTrustCount,
      );
    }
    if (!mounted) return;
    if (updated > 0) {
      final title = context.l10n.extensionsUpdated;
      await NotificationService.instance.showMessage(
        id: EntityNumericId(779100),
        title: title,
        body:
            '$updated extension${updated == 1 ? '' : 's'} updated to the latest version.',
      );
    }
  }

  /// Genres + episode count for the hero banner (lazily fetched, cached).
  ///
  /// Settles on the FIRST of two answers: the partial a metadata title hands
  /// over once its catalogue has replied, or the finished detail. A metadata
  /// title's `detail()` also pairs the title with an installed source before
  /// it returns, and that pairing searches every installed source in turn —
  /// one report spent 18 seconds on a title no source carried, with the
  /// banner's caption blank the whole time and the carousel rotating on. The
  /// caption is genres, a count and a year; the catalogue supplies all three
  /// up front, and the source is only needed for episode *urls*, which the
  /// banner never reads. Once that partial result arrives, the unused source
  /// match is abandoned so Home cannot keep provider work running underneath
  /// a detail screen.
  ///
  /// A source-backed title never calls `onPartial` — it has nothing to search
  /// for — and completes on the second branch exactly as it always did.
  Future<HeroMeta?> _heroMeta(MediaItem m) =>
      _metaCache.putIfAbsent('${m.sourceId}:${m.id}', () async {
        final first = Completer<MediaDetail?>();
        void settle(MediaDetail? d) {
          if (!first.isCompleted) first.complete(d);
        }

        // _detailOf swallows its errors, so this always settles.
        unawaited(
          _detailOf(
            m.url,
            m.sourceId,
            onPartial: settle,
            abandoned: () => first.isCompleted,
          ).then(settle),
        );
        final d = await first.future;
        if (d == null) return null;
        return HeroMeta(
          genres: d.genres,
          episodeCount: d.episodes.length,
          year: d.year,
        );
      });

  /// Warm ONLY the first hero's metadata (the slide shown first). The rest load
  /// lazily, one at a time, as the carousel rotates — each via the hero's own
  /// `FutureBuilder` on [_heroMeta] (cached). Firing ALL of them up front fired
  /// one `detail()` per hero AT ONCE; for a heavy CloudStream source (e.g.
  /// MovieBox) those N concurrent `load()`s saturated the read pool and froze
  /// the UI thread → ANR. One-at-a-time on rotation is fine even for MovieBox.
  /// Resolve the stream for the top Continue Watching row before it is tapped.
  ///
  /// It is the most-tapped thing on Home, and the caches that make a resolve
  /// instant live in memory only — so the first play after opening the app
  /// always paid full price (7.3s median across 139 plays on 2.2.0, 20s at
  /// p90). The episode url is already on the history row, so this costs one
  /// resolve and no source search.
  ///
  /// Only the first row: warming the whole rail would fire a resolve per show
  /// for shows nobody asked for. Fire-and-forget, after the frame, so it never
  /// competes with Home rendering — and a failure just means Play does the
  /// work itself, as before.
  void _prewarmResume() {
    if (_resumePrewarmed) return;
    _resumePrewarmed = true;
    final rows = sl<WatchHistory>().all();
    if (rows.isEmpty) return;
    final e = rows.first;
    if (e.episodeUrl.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ProviderManager.inBackground(() {
        // Z Mode's source id is only a catalogue pseudo-id. Use the actual
        // source remembered for this title and stop there: a speculative
        // startup warm must never turn into an Auto Resolve sweep.
        if (e.sourceId == ZmodeIds.sourceId) {
          if (!sl.isRegistered<PlaybackResolver>()) {
            return Future.value(<VideoSource>[]);
          }
          return sl<PlaybackResolver>().prewarmRememberedSource(EpisodeUrl(e.episodeUrl));
        }
        return _repo.sources(EpisodeUrl(e.episodeUrl), sourceId: e.sourceId, fast: true);
      }).catchError((_) => <VideoSource>[]);
    });
  }

  void _prewarmHeroMeta(List<MediaItem> items) {
    if (_heroPrewarmed || items.isEmpty) return;
    _heroPrewarmed = true;
    _prewarmResume();
    _heroMeta(items.first);
  }

  void _openDetail(MediaItem item) {
    // Only rebuild Home if this visit actually changed My List — Continue
    // Watching/Reading rows already listen to their Hive boxes, so a blanket
    // setState made every back-press rebuild the whole page for nothing.
    final listRev = _myList.revision.value;
    Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: item)).then((_) {
      if (mounted && _myList.revision.value != listRev) setState(() {});
    });
  }

  Future<void> _withSourceCatalogueItem(
    MediaItem item,
    FutureOr<void> Function(MediaItem) action,
  ) async {
    if (_openingSourceCatalogueItem) return;
    _openingSourceCatalogueItem = true;
    try {
      final target = await sourceCatalogueTargetFor(item);
      if (mounted) await action(target);
    } finally {
      _openingSourceCatalogueItem = false;
    }
  }

  void _openSourceCatalogueDetail(MediaItem item) {
    unawaited(_withSourceCatalogueItem(item, _openDetail));
  }

  void _showSourceCatalogueInfo(MediaItem item) {
    unawaited(_withSourceCatalogueItem(item, _showInfo));
  }

  String _typeLabel(ProviderType t) =>
      t == ProviderType.movie ? 'Movie' : 'Anime';

  Future<MediaDetail?> _detailOf(
    WebUrl url,
    SourceId sourceId, {
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    try {
      return await _repo.detail(
        url,
        sourceId: sourceId,
        onPartial: onPartial,
        abandoned: abandoned,
      );
    } catch (_) {
      return null;
    }
  }

  /// Netflix-style long-press info card for a browse-row item.
  /// [pick] is set only from the "Because You…" rail (UX11):
  /// the sheet then quotes the pick's real reason and offers
  /// "less like this" — but only while the feedback gate
  /// allows it. Kids / identity-not-loaded falls back to the
  /// plain sheet: no reason, no action, no write.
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
      typeLabel: _typeLabel(item.type),
      subCount: item.subCount,
      dubCount: item.dubCount,
      detail: _detailOf(item.url, item.sourceId),
      inMyList: _myList.contains(item),
      onPlay: () => _playFeatured(item),
      onOpenDetail: () => _openDetail(item),
      onToggleMyList: () async {
        await showListStatusSheet(
          context,
          item: item,
          onChanged: () {
            if (mounted) setState(() {});
          },
        );
        return _myList.contains(item);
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
  /// inside), then confirm. The revision bump inside the
  /// store re-merges Home, so the title leaves the rail and
  /// its genres are demoted on the very next paint.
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
    final pick = picks
        .where(
          (p) =>
              p.item.sourceId == item.sourceId && p.item.id == item.id,
        )
        .firstOrNull;
    _showInfo(item, pick: pick);
  }

  /// Long-press info card for a Continue Watching item — adds Resume + Remove.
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
      inMyList: _myList.contains(stub),
      playLabel: 'Resume',
      progress: e.progress,
      progressLabel: e.episodeNumber != null
          ? 'Episode ${e.episodeNumber!.toInt()} · $pct% watched'
          : '$pct% watched',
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
        return _myList.contains(stub);
      },
      onRemoveFromContinue: () {
        // The sheet already popped: hold the card as a ghost so the ash
        // plays in place, then commit the removal when it finishes.
        final key = watchGhostKey(e);
        if (_exitingWatch.containsKey(key)) return;
        _exitingWatch[key] = e;
        if (mounted) setState(() {});
      },
    );
  }

  /// Long-press info card for a Continue Reading item — the manga/novel twin of
  /// [_showContinueInfo]: Read + Remove + My List, backed by [ReadHistory].
  void _showContinueReadingInfo(ReadEntry e) {
    final showUrl = e.detailUrl;
    final stub = MediaItem(
      id: EntityId(e.showId),
      title: e.title,
      cover: e.cover,
      url: showUrl,
      type: e.type,
      sourceId: e.sourceId,
    );
    final pct = e.total > 0 ? ((e.pos / e.total) * 100).round() : 0;
    final progress = e.total > 0 ? (e.pos / e.total).clamp(0.0, 1.0) : 0.0;
    showMediaInfoSheet(
      context,
      title: e.title,
      cover: e.cover,
      detail: _detailOf(showUrl, e.sourceId),
      inMyList: _myList.contains(stub),
      playLabel: 'Read',
      progress: progress,
      progressLabel: e.chapterNumber != null
          ? 'Chapter ${e.chapterNumber!.toInt()} · $pct% read'
          : '$pct% read',
      onPlay: () => _resumeReading(e),
      onOpenDetail: () => _openDetail(stub),
      onToggleMyList: () async {
        await showListStatusSheet(
          context,
          item: stub,
          onChanged: () {
            if (mounted) setState(() {});
          },
        );
        return _myList.contains(stub);
      },
      onRemoveFromContinue: () {
        final key = readGhostKey(e);
        if (_exitingReading.containsKey(key)) return;
        _exitingReading[key] = e;
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _playFeatured(MediaItem item) async {
    // Manga/novel: the hero's primary action says "Read", so it must not drop
    // into the video player. Route to the title instead — Detail owns the real
    // Read button, which resolves the chapter list, picks up the saved reading
    // position and routes manga vs novel to the right reader. Duplicating that
    // here would mean re-implementing chapter resolution on Home.
    if (sl<ContentModeCubit>().state.isReading) {
      _openDetail(item);
      return;
    }
    // A metadata title only plays once a source has been paired with it. If
    // that pairing isn't known yet, go to Detail rather than into the player:
    // Detail resolves it, and when nothing matches it says so (dimmed Play,
    // "No episodes available from this source", Wrong title?). Pushing the
    // player instead just spins and fails, and that got more likely once one
    // declared source replaced the search-every-source sweep.
    //
    // `saved` is a synchronous store read, so a title you have opened before
    // still plays instantly — only the unknown ones take the detour.
    if (ZmodeIds.isZ(item.url)) {
      final c = ZmodeIds.parseShow(item.url);
      if (c == null || sl<SourceMatcher>().saved(c) == null) {
        _openDetail(item);
        return;
      }
    }
    // Fresh play: prefer a saved per-title sub/dub choice, else the global
    // default category, else 'sub'.
    final category =
        sl<TitlePrefsStore>().category(item.sourceId, ShowUrl(item.url)) ??
        sl<PlaybackPrefs>().defaultCategory;
    // Instant nav — the player resolves the episode list behind its loader.
    await Navigator.of(context).pushPlayer<void>(PlayerRouteArgs(builder: (_) => PlayerScreen(
          sourceId: item.sourceId,
          episodesResolver: () =>
              _repo.episodes(item.url, sourceId: item.sourceId),
          resume: sl<ResumeStore>(),
          resolveSources: (u) =>
              _repo.sources(u, sourceId: item.sourceId, fast: true),
          history: sl<WatchHistory>(),
          showTitle: item.title,
          loadingLogo: item.titleLogo,
          loadingBackdrop: item.banner,
          cover: item.cover,
          coverHeaders: item.coverHeaders,
          showUrl: ShowUrl(item.url),
          downloadShowId: ShowId(item.id),
          category: category,
          malId: item.malId,
          scrobbleTitle: item.type == ProviderType.anime ? item.title : null,
          tmdbId: item.tmdbId,
          tmdbIsTv: item.tmdbIsTv,
        ), nativeHandoff: _nativePlayerHandoff));
    if (mounted) setState(() {});
  }

  /// True when PlayerScreen will hand off to the native ExoPlayer activity.
  /// The route must then paint nothing (like Detail's handoff) so the grey
  /// loading skeleton never flashes before the Activity takes over. No seed
  /// or override here, so the choice is exactly [PlaybackPrefs]'s package.
  bool get _nativePlayerHandoff =>
      Platform.isAndroid &&
      sl<PlaybackPrefs>().externalPlayerPackage ==
          PlaybackPrefs.androidPlayerId;

  // The Continue Watching widget opens hutatsu://resume?s=<source>&id=<show>.
  // Handled here only to match the named entry in the ACTIVE
  // profile's history; the tap then runs the same gated
  // resolve as the bare hutatsu://continue link (fresh
  // classification, gate snapshot, adult switch, NSFW-flagged
  // source veto, Detail fallback) — never Home's own in-app
  // card resume, because a titled link proves nothing: a stale
  // widget snapshot or another app can forge one naming an
  // adult entry while its switch is off.
  static bool _widgetInitialHandled = false;
  static WebUrl? _lastWidgetLink;
  static DateTime _lastWidgetAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _listenForWidgetResume() {
    if (!Platform.isAndroid) return;
    final links = AppLinks();
    // Owned by the scope from here; no field needs to hold it.
    _scope.addSubscription(
      links.uriLinkStream.listen(_onWidgetLink, onError: (_) {}),
    );
    // The launch link is remembered by the plugin and would be handed to every
    // Home that gets rebuilt later (profile or mode switch), resuming again.
    if (_widgetInitialHandled) return;
    _widgetInitialHandled = true;
    links
        .getInitialLink()
        .then((u) {
          if (u != null) _onWidgetLink(u);
        })
        .catchError((_) {});
  }

  void _onWidgetLink(Uri uri) {
    if (uri.scheme != 'hutatsu' || uri.host != 'resume' || !mounted) return;
    // The launch link can arrive on both the stream and getInitialLink.
    final now = DateTime.now();
    if (_lastWidgetLink == '$uri' &&
        now.difference(_lastWidgetAt) < const Duration(seconds: 3)) {
      return;
    }
    _lastWidgetLink = WebUrl('$uri');
    _lastWidgetAt = now;
    // Same fail-closed gate as the Siri/widget continue link:
    // a titled widget snapshot can outlive the profile that
    // produced it (incognito on, identity still loading), and
    // its tap must not autoplay the previous identity's title.
    // The toast names no title.
    final widgetGateBlocked =
        IncognitoMode.on ||
        !sl.isRegistered<ViewerProfileStore>() ||
        !sl<ViewerProfileStore>().isLoadedForCurrentUser ||
        // No gated resolve available: fail closed, naming nothing.
        !sl.isRegistered<OpenLinkService>();
    if (widgetGateBlocked) {
      ErrorReporting.showError(context.l10n.siriNothingToContinue);
      return;
    }
    final source = uri.queryParameters['s'];
    final show = uri.queryParameters['id'];
    final entry = sl<WatchHistory>()
        .all()
        .where((e) => e.sourceId == source && e.showId == show)
        .firstOrNull;
    if (entry != null) sl<OpenLinkService>().openContinueEntry(entry);
  }

  /// Resume from Continue Watching. Navigates to the player INSTANTLY; the
  /// player resolves the episode list behind its own branded loader (no blocking
  /// pre-navigation spinner).
  Future<void> _resume(HistoryEntry e) async {
    await Navigator.of(context).pushPlayer<void>(PlayerRouteArgs(builder: (_) => PlayerScreen(
          sourceId: e.sourceId,
          episodesResolver: () => _repo.episodes(
            WebUrl(e.showUrl),
            category: e.category,
            sourceId: e.sourceId,
          ),
          resumeEpisodeId: EpisodeId(e.episodeId),
          resumeEpisodeNumber: e.episodeNumber,
          resumePosition: e.position,
          resume: sl<ResumeStore>(),
          resolveSources: (u) =>
              _repo.sources(u, sourceId: e.sourceId, fast: true),
          history: sl<WatchHistory>(),
          showTitle: e.showTitle,
          cover: e.cover,
          coverHeaders: e.coverHeaders,
          showUrl: ShowUrl(e.showUrl),
          category: e.category,
          malId: e.malId,
          scrobbleTitle: e.malId != null ? e.showTitle : null,
        ), nativeHandoff: _nativePlayerHandoff));
    if (mounted) setState(() {});
  }

  /// Resume from Continue Reading. [ReadEntry] only carries the last-read
  /// CHAPTER's own url (not the show's page url — unlike [HistoryEntry],
  /// which has both), so this can't re-resolve the show's full chapter list
  /// up front the way [_resume] does for video. It reopens exactly that one
  /// chapter at its saved scroll position (restored by the reader itself via
  /// ReadStore) and passes `resolveChapters: true` — the reader fetches the
  /// full list itself in the background and lights up prev/next once it
  /// lands, without touching the chapter already on screen.
  ///
  /// Routes to [MangaReaderScreen] or [NovelReaderScreen] by [ReadEntry.type]
  /// — see [readerFor]. [ReadEntry] has no malId of its own (it's populated
  /// from the tapped MediaItem/detail at read-start, same as WatchHistory's
  /// scrobbleTitle path), so a resumed session still can't scrobble; that's
  /// an existing gap, not something this resume path can close on its own.
  Future<void> _resumeReading(ReadEntry e) async {
    final chapter = Episode(
      id: EntityId(e.chapterId),
      title: e.chapterNumber != null
          ? 'Chapter ${e.chapterNumber!.toInt()}'
          : 'Chapter',
      number: e.chapterNumber,
      url: WebUrl(e.chapterUrl),
    );
    await Navigator.of(context).pushReader<void>(PageBuilderRouteArgs(builder: (_) => readerFor(e, chapter)));
    if (mounted) setState(() {});
  }

  /// Row entrance is now handled per-item by [RevealItem] (the cascade
  /// cascade). This wrapper used to fade the whole row in, which MASKED that
  /// cascade — so it's now a passthrough, kept only so its call sites are
  /// untouched. Returns [child] unchanged.
  void _openBrowse() {
    final go = widget.onBrowseSelected;
    if (go != null) return go();
    Navigator.of(context).pushSearch<void>(SearchRouteArgs(fixedSourceId: _sourceCatalogueSelected
              ? _sourceCatalogueSourceId
              : null));
  }
  void _clearHeroTintSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _heroTint.value = null;
    });
  }

  /// The banner for [bannerId], with the same items and the same callbacks
  /// whichever one is showing.
  /// Wiring for the extracted home widgets (god-file split round 1).
  Widget _featuredBannerWidget(
    BannerId bannerId,
    List<MediaItem> heroItems,
    bool isActive,
  ) =>
      HomeFeaturedBanner(
        bannerId: bannerId,
        heroItems: heroItems,
        isActive: isActive,
        sourceCatalogueSelected: _sourceCatalogueSelected,
        heroTint: _heroTint,
        myList: _myList,
        heroMeta: _heroMeta,
        playFeatured: _playFeatured,
        openDetail: _openDetail,
        openSourceCatalogueDetail: _openSourceCatalogueDetail,
        withSourceCatalogueItem: _withSourceCatalogueItem,
        clearHeroTintSoon: _clearHeroTintSoon,
        onListChanged: () {
          if (mounted) setState(() {});
        },
      );

  Widget _sectionRowWidget(HomeSection section,
          {bool sourceCatalogue = false}) =>
      HomeSectionRow(
        section: section,
        sourceCatalogue: sourceCatalogue,
        openDetail: _openDetail,
        openSourceCatalogueDetail: _openSourceCatalogueDetail,
        showInfo: _showInfo,
        showSourceCatalogueInfo: _showSourceCatalogueInfo,
        openSeeAll: _openSeeAll,
      );

  Widget _headerWidget({bool edgeBanner = false}) => HomeHeader(
        edgeBanner: edgeBanner,
        sourceCatalogueSelected: _sourceCatalogueSelected,
        sourceCatalogueSourceId: _sourceCatalogueSourceId,
        sourceCatalogueController: _sourceCatalogueController,
        onOpenCataloguePicker: _openHomeCataloguePicker,
        onSelectCatalogueSource: _selectHomeCatalogueSource,
        onBrowse: _openBrowse,
        isMounted: () => mounted,
      );

  void _showStreamingOpenError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
  }

  // Shared opener (RB4 siklus 36): busy across fetch+push,
  // 30s deadline, honest error instead of the old silent
  // catch -> empty grid. TV twin calls the same helper.
  Future<void> _openStreamingService(StreamingService s) {
    final repo = sl<MetadataRepository>();
    final navigator = Navigator.of(context);
    return _streamingOpener.open(
      service: s,
      fetchFirst: (more) => repo.browseMore(more, 1),
      push: (first, more) => navigator.pushSeeAll<void>(
        SeeAllRouteArgs(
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

  /// One row of the merged home arrangement, as a sliver. Every [HomeRow]
  /// type maps to the widget that already renders that shape — the sealed
  /// switch makes a future row type a compile error here instead of a silent
  /// gap, and the local row reuses [ContinueSection] itself so its reactive
  /// Hive/mode behaviour is identical wherever the user drags it.
  Widget _homeRowSliver(HomeRow row) => row is LocalContinueHomeRow
      ? ContinueSection(
          onResume: _resume,
          onLongPress: _showContinueInfo,
          onSeeAll: _openHistory,
          onResumeReading: _resumeReading,
          onLongPressReading: _showContinueReadingInfo,
          exitingIds: {...(_exitingWatch.keys).map(EntityId.new), ...(_exitingReading.keys).map(EntityId.new)},
          ghostWatch: _exitingWatch.values.toList(),
          ghostReading: _exitingReading.values.toList(),
          hiddenIds: (_goneContinue).map(EntityId.new).toSet(),
          pendingIds: (_pendingContinue.keys.toSet()).map(EntityId.new).toSet(),
          onExited: _commitContinueExit,
        )
      : SliverToBoxAdapter(child: _homeRowContent(row));

  Widget _homeRowContent(HomeRow row) => switch (row) {
    LocalContinueHomeRow() => throw StateError(
      'Continue is rendered as a sliver',
    ),
    StreamingServicesHomeRow() => StreamingServicesRow(
      onOpen: _openStreamingService,
      onSeeAll: () => Navigator.of(context).pushStreamingServices<void>(),
    ),
    ProviderHomeRow(:final section) => _sectionRowWidget(section),
    PersonalGenreHomeRow(:final genres, :final items) => _sectionRowWidget(
      HomeSection(title: genres.join(' - '), items: items),
    ),
    BecauseYouHomeRow(:final picks) => BecauseYouRow(
      picks: picks,
      onTap: _openDetail,
      onLongPress: (item) => _showBecauseYouInfo(picks, item),
      onSeeAll: () => _openSeeAll(
        HomeSection(
          title: context.l10n.becauseYou,
          items: [for (final pick in picks) pick.item],
        ),
      ),
    ),
    TrackerContinueHomeRow(:final items, :final trackerName) =>
      TrackerContinueSection(
        items: items,
        trackerName: trackerName,
        onOpen: _openTrackerEntry,
        onSeeAll: () => _openTrackerList(trackerName, WatchStatus.watching),
        onLongPress: _showTrackerInfo,
      ),
    NewEpisodesHomeRow(:final items, :final trackerName) => NewEpisodesSection(
      items: items,
      trackerName: trackerName,
      onOpen: _openTrackerEntry,
      onSeeAll: () => _openNewEpisodes(items),
      onLongPress: _showTrackerInfo,
    ),
    TrackerListHomeRow(:final status, :final items, :final trackerName) =>
      TrackerListSection(
        status: status,
        items: items,
        trackerName: trackerName,
        onOpen: _openTrackerEntry,
        onSeeAll: () => _openTrackerList(trackerName, status),
        onLongPress: _showTrackerInfo,
      ),
  };

  List<Widget> _sourceCatalogueHomeSlivers(List<HomeRow> rows) {
    final slivers = <Widget>[];
    var insertedCatalogue = false;
    void insertCatalogue() {
      if (insertedCatalogue) return;
      insertedCatalogue = true;
      slivers.add(_sourceCatalogueHomeSliver());
    }

    for (final row in rows) {
      // Only the selected source contributes catalogue rows. Keep the local
      // Continue row, but do not mix AniList/MAL tracker rows into this view.
      if (row is ProviderHomeRow || row is StreamingServicesHomeRow) {
        insertCatalogue();
      } else if (row is LocalContinueHomeRow) {
        slivers.add(_homeRowSliver(row));
      }
    }
    if (!insertedCatalogue) insertCatalogue();
    return slivers;
  }

  Widget _sourceCatalogueHomeSliver() {
    return BlocBuilder<ContentModeCubit, ContentMode>(
      bloc: sl<ContentModeCubit>(),
      builder: (context, mode) => SourceCatalogueHomeContent(
        sliver: true,
        controller: _sourceCatalogueController,
        // Fresh prefs read, not the field: the cubit emits before our stream
        // listener refreshes the field, and handing the content a stale
        // (other-mode) id here is exactly what persisted fallbacks over picks.
        initialSourceId: SourceId.fromNullable(HomeCataloguePrefs.sourceIdFor(mode)),
        onSourceSelected: (sourceId) {
          _sourceCatalogueSourceId = SourceId(sourceId);
          if (HomeCataloguePrefs.sourceIdFor(mode) == null) {
            unawaited(HomeCataloguePrefs.setSourceIdFor(mode, EntityId(sourceId)));
          }
        },
        onSectionsChanged: _setSourceCatalogueSections,
        sectionBuilder: (section) =>
            _sectionRowWidget(section, sourceCatalogue: true),
        showSourcePicker: false,
        mode: mode,
      ),
    );
  }

  /// "See all" on New Episodes: the same entries as a grid, keeping the count
  /// badge so the reason each one is here survives the jump.
  ///
  /// A fixed list, not a paginated one — this row is computed from the library
  /// already in hand, so there is no next page to ask anyone for.
  void _openNewEpisodes(List<TrackerListItem> items) {
    final waiting = {
      for (final e in items) e.item.id: releasedCount(e) - (e.progress ?? 0),
    };
    Navigator.of(context).pushSeeAll<void>(SeeAllRouteArgs(title: context.l10n.homeRowNewEpisodes, items: [for (final e in items) e.item], onTap: _openTrackerItem, tagsFor: (item) => ['+${waiting[item.id] ?? 0}']));
  }

  /// "See all" on a tracker row: that tracker's whole library, opened on the
  /// tab the row came from.
  ///
  /// Reuses [MyListScreen] rather than a thinner grid, the same way the lists
  /// hub does — statuses, custom lists, sort and filter all keep working, and
  /// a purpose-built screen would have quietly lost them.
  void _openTrackerList(String trackerName, WatchStatus status) {
    if (!sl.isRegistered<TrackerHub>()) return;
    Tracker? tracker;
    for (final t in sl<TrackerHub>().trackers) {
      if (t.displayName == trackerName) tracker = t;
    }
    if (tracker == null) return;
    Navigator.of(context).pushMyList<void>(MyListRouteArgs(initialTracker: tracker, initialKind: // The row was built for the mode Home is in, so the library has to
// open on the same kind rather than following the app afterwards.
sl<ContentModeCubit>().state, initialStatus: status));
  }

  /// Open a tracker entry from the home rows. The stub carries no provider,
  /// but it carries the id the metadata catalogue is keyed by, so a tap opens
  /// its Detail page directly; an entry with no id falls back to a search for
  /// its own title — the same open path My List uses.
  void _openTrackerEntry(TrackerListItem entry) => _openTrackerItem(entry.item);

  /// The info sheet for a tracker row, the same one every other poster on Home
  /// opens on a long-press. Re-keyed first so the sheet can look the title up
  /// in the catalogue — a raw stub carries no resolvable url.
  void _showTrackerInfo(TrackerListItem entry) =>
      _showInfo(playableTrackerItem(entry.item) ?? entry.item);

  /// The same open, from a bare item — the See All grid hands back MediaItems.
  void _openTrackerItem(MediaItem item) {
    final playable = playableTrackerItem(item);
    if (playable != null) {
      _openDetail(playable);
      return;
    }
    Navigator.of(context).pushSearch<void>(SearchRouteArgs(initialQuery: item.title));
  }

  /// Open the full history screen ("See all"). Lands on the tab matching the
  /// current content mode — the [ContentMode] enum is ordered anime/manga/novel,
  /// the same order as the History tabs — so reading modes open on Manga/Novel.
  void _openHistory() {
    Navigator.of(context).pushHistory<void>(HistoryRouteArgs(initialIndex: sl<ContentModeCubit>().state.index)).then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Open the full-grid "See All" view of a browse row.
  void _openSeeAll(HomeSection section, {bool sourceCatalogue = false}) {
    Navigator.of(context).pushSeeAll<void>(SeeAllRouteArgs(title: section.title, items: section.items, lazyFixedList: section.more == null && section.lazyFallback, onTap: sourceCatalogue ? _openSourceCatalogueDetail : _openDetail, onLongPress: sourceCatalogue ? _showSourceCatalogueInfo : _showInfo, onLoadMore: // Only paginable rows carry a `more` descriptor; everything else
// stays a fixed list. Pagination isn't part of CatalogueRepository,
// so go to whichever repository owns the row: the metadata providers
// stamp the Z Mode source id, everything else is a real source.
section.more == null
              ? null
              // Compare the source id, NOT ZmodeIds.isZ — that tests a zm://
              // URL, and a sourceId is never one, so every metadata row would
              // have been sent to the source repository instead.
              : (page) => section.more!.sourceId == ZmodeIds.sourceId
                    ? sl<MetadataRepository>().browseMore(section.more!, page)
                    : sl<SourceRepository>().browseMore(section.more!, page))).then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Shown at the top of Home when the session lapsed — cloud sync is silently
  /// off until the user reconnects. Tapping re-authenticates in place (no logout
  /// / no wipe) and then refreshes Home to surface the freshly-synced rows.
  Widget _reconnectBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final ok = await showReconnectDialog(context) ?? false;
            if (ok && mounted) context.read<HomeCubit>().load();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  Icons.sync_problem_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.reconnectToSync, style: AppText.body),
                      Text(
                        'Your session expired — tap to sign in and sync your library.',
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (sl<AppMode>().isTv) return const HomeScreenTv();
    // Local Continue Watching/Reading stays visible signed out; cloud sync
    // still needs an account.
    final authState = context.watch<AuthCubit>().state;
    final loggedIn = authState.isLoggedIn;
    // Session lapsed (logged-in from cache only) → cloud sync is silently off.
    final needsReconnect = loggedIn && authState.needsReconnect;

    return BlocListener<ActiveSourceCubit, String>(
      listenWhen: (prev, curr) => prev != curr,
      listener: (context, _) {
        if (!mounted) return;
        _metaCache.clear();
        _heroPrewarmed = false;
        // reset:true clears the old source's rows so the switch is visible
        // immediately (skeletons), even if the new source's home is slow.
        context.read<HomeCubit>().load(reset: true);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        // Extend content behind the status bar; the floating header handles
        // its own SafeArea(bottom: false).
        body: Stack(
          children: [
            // Adaptive colour: poster-tinted wash behind everything, only
            // while the setting is on (Theme & colour → Adaptive colour).
            if (ThemeController.adaptiveColour)
              PosterTintLayer(notifier: _heroTint),
            RefreshIndicator(
              color: AppColors.accent,
              onRefresh: () {
                // Pull-to-refresh is the user saying "try again", so it also
                // re-tests a session the startup check only assumed was dead
                // (the "Reconnect to sync" banner). force: it must not sit out
                // the cool-off when someone deliberately pulled.
                if (sl.isRegistered<AuthCubit>()) {
                  unawaited(sl<AuthCubit>().revalidateIfFlagged(force: true));
                }
                if (_sourceCatalogueSelected) {
                  return _sourceCatalogueController.refresh();
                }
                return context.read<HomeCubit>().load();
              },
              child: BlocBuilder<HomeCubit, HomeState>(
                builder: (context, state) {
                  // Ronde 23: the sealed phase decides what is on screen.
                  // A refresh keeps the previous load's sections/rows and
                  // failure flags; only a finished empty load shows the
                  // empty view.
                  final (
                    sections,
                    rows,
                    offline,
                    rateLimitedSeconds,
                    cloudflareUrl,
                    loadedEmpty,
                  ) = switch (state) {
                    HomeInitial() => (
                      const <HomeSection>[],
                      null,
                      false,
                      null,
                      null,
                      false,
                    ),
                    HomeLoading(previous: final previous?) => (
                      previous.sections,
                      previous.rows,
                      previous.offline,
                      previous.rateLimitedSeconds,
                      previous.cloudflareUrl,
                      false,
                    ),
                    HomeLoading() => (
                      const <HomeSection>[],
                      null,
                      false,
                      null,
                      null,
                      false,
                    ),
                    HomeLoaded() => (
                      state.sections,
                      state.rows,
                      state.offline,
                      state.rateLimitedSeconds,
                      state.cloudflareUrl,
                      state.sections.isEmpty,
                    ),
                  };
                  // Skeletons while a load is owed/running with no
                  // rows to keep — HomeInitial included, so the
                  // first frame is never a blank pane.
                  final showSkeletons = state.showsSkeleton;
                  // Which sections render as rows (the phone drops a
                  // non-repeating first section so the hero isn't duplicated
                  // right below itself) is decided by the cubit's merge now —
                  // providerRowSections in home_rows_composer.dart, moved
                  // verbatim from here. This build only branches on whether a
                  // load finished at all.
                  // showSkeletons / loadedEmpty come from the phase
                  // above: skeletons while a load with nothing to show
                  // is owed or runs; the empty view when a load finished with no
                  // rows — almost always a dead/blocked site (or a
                  // search-only source), shown instead of a blank screen.
                  // Manga/novel with nothing installed: the mode-switch fallback
                  // sets a matching source when one exists, so a reading mode
                  // still on a non-matching (usually stale anime) active id means
                  // nothing's installed for it — show the install guide and drop
                  // the leaking anime rows/hero. Cheap DI-free prefix check, so
                  // it's safe to run every build (unlike categorizedSources()).
                  // Anime's own zero-source case (skipped setup) has no source to
                  // load and flows through `loadedEmpty` → HomeLoadedEmptyView.
                  // Z Mode manga/novel rows come from AniList, not an installed
                  // `mihon:`/`lnr:` source, so the active-source prefix check
                  // would wrongly call a fetch that just succeeded "no sources".
                  final activeId = context.read<ActiveSourceCubit>().state;
                  final noSourceForMode =
                      _sourceCatalogueSelected || ZModePrefs.enabled
                      ? false
                      : switch (sl<ContentModeCubit>().state) {
                          ContentMode.manga => !sourceIdMatchesContentMode(
                            SourceId(activeId),
                            ContentMode.manga,
                          ),
                          ContentMode.novel => !sourceIdMatchesContentMode(
                            SourceId(activeId),
                            ContentMode.novel,
                          ),
                          ContentMode.anime => false,
                        };
                  return CustomScrollView(
                    slivers: [
                      // ── Hero + floating header (first sliver) ─────────────────
                      SliverToBoxAdapter(
                        child: Builder(
                          builder: (context) {
                            final heroItems = _sourceCatalogueSelected
                                ? _sourceCatalogueHeroItems
                                : state.heroItems;
                            final hasHero = heroItems.isNotEmpty;
                            if (hasHero) _prewarmHeroMeta(heroItems);
                            // No hero (loading / empty / no source): clear any
                            // wash left over from the last poster.
                            if (!hasHero || noSourceForMode) {
                              _clearHeroTintSoon();
                            }

                            return HomeBannerHeader(
                              bannerStyle: BannerStyle.current,
                              hasHero: hasHero && !noSourceForMode,
                              loading:
                                  showSkeletons &&
                                  !noSourceForMode &&
                                  !_sourceCatalogueSelected,
                              bannerBuilder: (bannerId) {
                                final activeDockTab = widget.activeDockTab;
                                if (activeDockTab == null) {
                                  return _featuredBannerWidget(
                                    bannerId,
                                    heroItems,
                                    widget.isTabActive,
                                  );
                                }
                                return ValueListenableBuilder<DockTab>(
                                  valueListenable: activeDockTab,
                                  builder: (_, tab, _) => _featuredBannerWidget(
                                    bannerId,
                                    heroItems,
                                    tab == DockTab.home,
                                  ),
                                );
                              },
                              headerBuilder: (edgeBanner) =>
                                  _headerWidget(edgeBanner: edgeBanner),
                            );
                          },
                        ),
                      ),

                      // ── Reconnect banner (session lapsed → sync is off) ───────
                      if (needsReconnect)
                        SliverToBoxAdapter(child: _reconnectBanner()),

                      // ── Cross-device Detail handoff offer ────────────────
                      // Renders nothing unless the other device published
                      // a position for this profile and the gate is open.
                      const SliverToBoxAdapter(
                        child: DetailHandoffBanner(),
                      ),

                      // ── The arrangement ─────────────────────────────────────
                      // state.rows is the merged view of this load: the local
                      // Continue row, the tracker rows the user enabled, and the
                      // provider sections, in the saved order (Settings →
                      // Interface → Appearance → Home rows). ContinueSection renders wherever
                      // the layout puts it — the same widgets as before, just
                      // arranged. Before the first merge lands (rows null), the
                      // ContinueSection keeps its old spot above the skeletons
                      // so the loading screen is exactly today's.
                      if (rows case final rows?)
                        if (_sourceCatalogueSelected)
                          ..._sourceCatalogueHomeSlivers(rows)
                        else
                          ...homeRowsSlivers(
                            rows,
                            rowBuilder: _homeRowContent,
                            continueBuilder: () =>
                                _homeRowSliver(const LocalContinueHomeRow()),
                          )
                      else ...[
                        ContinueSection(
                          onResume: _resume,
                          onLongPress: _showContinueInfo,
                          onSeeAll: _openHistory,
                          onResumeReading: _resumeReading,
                          onLongPressReading: _showContinueReadingInfo,
                          exitingIds: {
                            ...(_exitingWatch.keys).map(EntityId.new),
                            ...(_exitingReading.keys).map(EntityId.new),
                          },
                          ghostWatch: _exitingWatch.values.toList(),
                          ghostReading: _exitingReading.values.toList(),
                          hiddenIds: (_goneContinue).map(EntityId.new).toSet(),
                          pendingIds: (_pendingContinue.keys.toSet()).map(EntityId.new).toSet(),
                          onExited: _commitContinueExit,
                        ),
                        if (_sourceCatalogueSelected)
                          _sourceCatalogueHomeSliver(),
                      ],

                      // ── Skeletons while the first load runs / empty states ───
                      // The provider rows themselves are part of state.rows
                      // above; this branch only owns the loading placeholders
                      // and the "nothing came back" views.
                      if (!_sourceCatalogueSelected &&
                          showSkeletons &&
                          !noSourceForMode)
                        ...List.generate(
                          3,
                          (_) => const SliverToBoxAdapter(child: RowSkeleton()),
                        )
                      else if (!_sourceCatalogueSelected &&
                          (noSourceForMode || loadedEmpty))
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: HomeLoadedEmptyView(
                            offline: offline,
                            mode: sl<ContentModeCubit>().state,
                            // Name whatever ACTUALLY answered: in Z Mode the
                            // rows come from AniList/MAL/TMDB/Simkl, not the
                            // active source, so blaming the source was simply
                            // pointing at the wrong thing. The router hands
                            // back the right name in either mode.
                            sourceName: _repo.displayName(_repo.sourceId),
                            // A metadata catalogue, not an installed source —
                            // the "switch source at the top" advice does not
                            // apply to it.
                            isMetadataProvider:
                                _repo.sourceId == ZmodeIds.sourceId,
                            rateLimitedSeconds: rateLimitedSeconds,
                            onRetry: () =>
                                context.read<HomeCubit>().load(reset: true),
                            // No-source guide points at the Providers hub (all
                            // ecosystems); the source-returned-nothing case
                            // (_SourceUnavailable) keeps its retry.
                            onInstallSources: () => Navigator.of(context).pushProvidersHub<void>(),
                            // Cloudflare-blocked source: solve, then reload after
                            // the user closes the WebView.
                            cloudflareUrl: cloudflareUrl,
                            onSolveCloudflare: cloudflareUrl == null
                                ? null
                                : () async {
                                    if (_repo.sourceId.startsWith('mg:')) {
                                      await MangayomiCloudflare.solve(
                                        WebUrl(cloudflareUrl),
                                      );
                                    } else {
                                      await MihonExtensionService.solveCloudflare(
                                        WebUrl(cloudflareUrl),
                                      );
                                    }
                                    if (context.mounted) {
                                      context.read<HomeCubit>().load(
                                        reset: true,
                                      );
                                    }
                                  },
                          ),
                        ),

                      // ── Bottom padding ────────────────────────────────────────
                      // Clear the floating glass dock: MediaQuery's
                      // bottom padding already folds in the dock slot
                      // (shell extendBody), but exactly flush — the
                      // last poster row sat against/under the glass
                      // (owner vc23956). +24 breathing room so the
                      // final row scrolls fully clear of the nav.
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: MediaQuery.paddingOf(context).bottom + 24,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

