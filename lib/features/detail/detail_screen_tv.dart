part of 'detail_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DetailScreenTv — the TV detail page, laid out like the TV home.
//
// The title's art fills the screen. The first screen holds its logo, the
// Play / Download / My List / Tracking / search actions, the synopsis and
// the facts; scrolling down brings the episode chips and a row of episode
// cards, then the cast and the related titles as rows. D-pad moves focus
// between them and the page and rows scroll to keep it in view.
//
// Rendered in place of [_DetailView] when [AppMode.isTv] is true (gated at the
// top of [_DetailViewState.build]). Reads [DetailCubit] from context — the same
// [BlocProvider] created by [DetailScreen.build] covers both paths; no second
// cubit is created.
// ─────────────────────────────────────────────────────────────────────────────

class DetailScreenTv extends StatefulWidget {
  const DetailScreenTv({
    super.key,
    required this.item,
    this.onPrefetchEpisode,
    this.initialTab = 0,
    this.initialSeason = 1,
    this.initialCategory,
    this.initialEpisodeId,
  });
  final MediaItem item;
  final ValueChanged<String>? onPrefetchEpisode;

  /// Cross-device handoff restore position. Phone tab 1
  /// (Episodes/Chapters) maps to the TV episodes section;
  /// season/category/episode ride the cubit seed and the
  /// publish below.
  final int initialTab;
  final int initialSeason;
  final String? initialCategory;
  final String? initialEpisodeId;

  @override
  State<DetailScreenTv> createState() => _DetailScreenTvState();
}

class _DetailScreenTvState extends State<DetailScreenTv> {
  // Episode search. The query is typed in a DIALOG (opened from the left-pane
  // button) rather than an inline TextField: a focused TextField eats the
  // D-pad arrows for cursor movement, so an inline field TRAPS focus — the
  // tester literally needed a mouse to escape it. A dialog auto-opens the
  // leanback keyboard, applies on Done/submit, and hands focus back cleanly.
  String _epQuery = '';

  DetailState? _lastDetailState;
  Episode? _handoffEpisode;

  /// Publishes this Detail position for the viewer's other
  /// device over C5 sync (fail-closed in the service). TV
  /// section 0 is Episodes, spelled as phone tab 1.
  void _publishHandoff({Episode? episode}) {
    if (episode != null) _handoffEpisode = episode;
    final state = _lastDetailState;
    publishDetailHandoff(
      item: widget.item,
      detailIsAdult: state?.detail?.isAdult ?? false,
      tab: _section == 0 ? 1 : 0,
      season: state?.selectedSeason ?? widget.initialSeason,
      category: state?.category ?? widget.initialCategory ?? 'sub',
      scrollFraction: 0,
      episode: _handoffEpisode,
    );
  }

  // Filler episode numbers (from Tenrai by MAL id), for the "FILLER" badge —
  // mirrors phone [_DetailViewState._fillerEps].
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

  Future<void> _openEpisodeSearch() async {
    final ctrl = TextEditingController(text: _epQuery);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(ctx.l10n.searchEpisodes),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: AppText.body,
          cursorColor: AppColors.accent,
          decoration: InputDecoration(
            hintText: ctx.l10n.titleOrEpisodeNumber,
            hintStyle: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
          onSubmitted: (q) => Navigator.pop(ctx, q),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            child: Text(ctx.l10n.clear),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: TextButton.styleFrom(foregroundColor: AppColors.accent),
            child: Text(ctx.l10n.search),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null || !mounted) return; // dismissed — keep current query
    setState(() => _epQuery = result.trim());
  }

  // ── My List / status ──────────────────────────────────────────────────────
  final MyListStore _myList = sl<MyListStore>();
  final ListStatusStore _listStatus = sl<ListStatusStore>();
  late WatchStatus? _status;
  late bool _inMyList;

  /// Which section the pills below the first screen show (0 = episodes,
  /// then cast and relations when the title has them).
  int _section = 0;

  /// Whether the personal section was open/selected at the last
  /// build. When its gate closes while it is selected, the section
  /// list shrinks and the AnimatedSwitcher would otherwise fade
  /// the private notes out over 300 ms; that switch is cut to an
  /// instant swap instead.
  bool _personalGateWasOpen = false;
  bool _personalSectionWasSelected = false;

  /// The first screen as last built, and what it was built from. When cast
  /// or relations arrive the page rebuilds; if nothing the first screen
  /// shows has changed, this same widget is reused and its part of the
  /// tree is skipped instead of being built again.
  Widget? _heroCache;
  List<Object?>? _heroInputs;

  /// Keeps the backdrop the same widget from the loading screen into the
  /// loaded page, so its art doesn't load or fade in twice.
  final GlobalKey _backdropKey = GlobalKey(debugLabel: 'tv-detail-backdrop');

  /// Scrolls the whole page; the backdrop darkens as it moves down. Moves
  /// keep their speed when a new press arrives, so fast Up / Down glides.
  final ScrollController _page = TvSmoothScrollController();

  /// Focus area of the first screen (actions, source match line).
  final FocusScopeNode _heroScope = FocusScopeNode(
    debugLabel: 'tv-detail-hero',
  );

  /// Focus area of the rows below (episodes, cast, related).
  final FocusScopeNode _rowsScope = FocusScopeNode(
    debugLabel: 'tv-detail-rows',
  );

  /// Focus of the Details section at the bottom of the page.
  final FocusNode _detailsFocus = FocusNode(debugLabel: 'tv-detail-details');

  /// "Show more" under the synopsis: moves focus to the Details section,
  /// which scrolls the page down to the full text.
  void _showDetails() => _detailsFocus.requestFocus();

  /// The card in the open section (episodes, cast, relations) that last had
  /// focus, so Up from Details goes back to it.
  FocusNode? _lastSectionFocus;

  /// Wraps the open section's cards, to tell when focus is among them.
  final FocusNode _sectionBody = FocusNode(
    debugLabel: 'tv-detail-section-body',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Remembers each card focused inside the open section.
  void _trackSectionFocus() {
    final pf = FocusManager.instance.primaryFocus;
    if (pf != null && pf.ancestors.contains(_sectionBody)) {
      _lastSectionFocus = pf;
    }
  }

  /// Up from the top of Details: back to the card focus came from.
  bool _upFromDetails() {
    final node = _lastSectionFocus;
    if (node == null || node.context == null || !node.canRequestFocus) {
      return false;
    }
    node.requestFocus();
    return true;
  }

  /// In the first screen: Left / Right stay among its buttons (they used to
  /// jump to a row below when nothing was beside them) and Down past the
  /// last button enters the rows where focus last was.
  KeyEventResult _onHeroKey(FocusNode _, KeyEvent event) {
    if (!event.isDownOrRepeat) {
      return KeyEventResult.ignored;
    }
    final direction = event.direction;
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return KeyEventResult.ignored;
    if (direction == TraversalDirection.left ||
        direction == TraversalDirection.right) {
      from.focusInDirection(direction!);
      return KeyEventResult.handled;
    }
    if (direction == TraversalDirection.down) {
      if (!from.focusInDirection(TraversalDirection.down)) {
        (_rowsScope.focusedChild ??
                _rowsScope.traversalDescendants
                    .where((n) => n.canRequestFocus)
                    .firstOrNull)
            ?.requestFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// In the rows: Up from the top row goes back to the button in the first
  /// screen that had focus (Play when the page opened).
  KeyEventResult _onRowsKey(FocusNode _, KeyEvent event) {
    if (!event.isDownOrRepeat) {
      return KeyEventResult.ignored;
    }
    if (event.direction != TraversalDirection.up) {
      return KeyEventResult.ignored;
    }
    final from = FocusManager.instance.primaryFocus;
    if (from != null && !from.focusInDirection(TraversalDirection.up)) {
      (_heroScope.focusedChild ??
              _heroScope.traversalDescendants
                  .where((n) => n.canRequestFocus)
                  .firstOrNull)
          ?.requestFocus();
    }
    return KeyEventResult.handled;
  }

  /// Swallows remote Back KeyUp so it cannot land on Home and re-open this
  /// title (same leak class as [TvExoPlayerScreen]'s deferred back handling).
  bool _backKeyConsumed = false;

  KeyEventResult _onRootBackKey(FocusNode _, KeyEvent event) {
    if (!event.isBack) {
      return KeyEventResult.ignored;
    }
    if (event.isDown) {
      _backKeyConsumed = false;
      return KeyEventResult.handled;
    }
    if (event.isUp) {
      if (!_backKeyConsumed) {
        _backKeyConsumed = true;
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  /// Cast/relations gate flips (incognito, adult-metadata toggle, profile
  /// switch) rebuild the page so adult rows hide/show live, like phone.
  late final Listenable _gateChanges = detailSensitiveMediaGateChanges();

  void _onGateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _gateChanges.addListener(_onGateChanged);
    FocusManager.instance.addListener(_trackSectionFocus);
    _status = _listStatus.statusOf(widget.item);
    _inMyList = _status != null || _myList.contains(widget.item);
    if (sl.isRegistered<DiscordRpc>()) {
      sl<DiscordRpc>().setBrowsing(
        title: widget.item.title,
        posterUrl: widget.item.cover,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishHandoff();
    });
  }

  @override
  void dispose() {
    _publishHandoff();
    _gateChanges.removeListener(_onGateChanged);
    if (sl.isRegistered<DiscordRpc>()) sl<DiscordRpc>().setBrowsing();
    _page.dispose();
    _heroScope.dispose();
    _rowsScope.dispose();
    _detailsFocus.dispose();
    FocusManager.instance.removeListener(_trackSectionFocus);
    _sectionBody.dispose();
    super.dispose();
  }

  /// The newest watch-history entry for this show. Resume marks are keyed by
  /// this exact entry and episode id, so a show watched from another My List
  /// entry, another source or the other audio version has none here; the
  /// history still knows where the viewer stopped.
  HistoryEntry? _history;

  /// Whether [_history] was saved by this very entry (same source + show).
  bool _historySameEntry = false;

  /// The MAL id [_history] was looked up for, and whether it must be read
  /// again (a play just ended). Reading the history walks every row, so it
  /// is done once, not on every rebuild.
  MalId? _historyMalId;
  bool _historyStale = true;

  /// Reads the newest history entry for this show into [_history]: this
  /// entry first, else the same MAL id. Titles are not trusted: a remake or
  /// a live-action version shares the name but not the episodes.
  void _loadHistory(MalId? malId) {
    if (!_historyStale && malId == _historyMalId) return;
    _historyStale = false;
    _historyMalId = malId;
    _history = null;
    _historySameEntry = false;
    if (!sl.isRegistered<WatchHistory>()) return;
    final item = widget.item;
    for (final h in sl<WatchHistory>().all()) {
      final sameEntry =
          h.sourceId == item.sourceId &&
          (h.showId == ShowId(item.url) ||
              h.showId == ShowId(item.id) ||
              h.showUrl == ShowUrl(item.url));
      if (sameEntry || (malId != null && h.malId == malId)) {
        _history = h;
        _historySameEntry = sameEntry;
        return;
      }
    }
  }

  /// Index in [eps] of the episode [h] was on: by id on the same source,
  /// else by episode number when it is unique in the list. Matches are by
  /// this entry or by MAL id, which is per season, so the number belongs to
  /// the same season. Null if not found, and null for this entry's own
  /// history when that episode is in the list: its resume marks are the
  /// truth there (unmarking episodes must reset the page).
  int? _historyEpisode(List<Episode> eps, HistoryEntry h) {
    if (h.sourceId == widget.item.sourceId) {
      final i = eps.indexWhere((e) => e.id == EntityId(h.episodeId));
      if (i >= 0) return _historySameEntry ? null : i;
    }
    final n = h.episodeNumber;
    if (n == null) return null;
    final hits = [
      for (var j = 0; j < eps.length; j++)
        if (eps[j].number == n) j,
    ];
    return hits.length == 1 ? hits.first : null;
  }

  /// Where the history says to resume: the episode it was on, or the next
  /// one when that episode was finished. Null with no matching history.
  int? _historyResumeIndex(List<Episode> eps) {
    final h = _history;
    if (h == null) return null;
    final i = _historyEpisode(eps, h);
    if (i == null) return null;
    if (h.finished && i + 1 < eps.length) return i + 1;
    return i;
  }

  // ── Resume index (identical to _DetailViewState._resumeIndex) ─────────────
  int _resumeIndex(List<Episode> eps) {
    final store = sl<ResumeStore>();
    final fromHistory = _historyResumeIndex(eps);
    int? highestMarked;
    for (int j = 0; j < eps.length; j++) {
      final mark = store.get(widget.item.sourceId, ShowId(widget.item.url), EpisodeId(eps[j].id));
      if (mark != null) highestMarked = j;
    }
    if (highestMarked == null) return fromHistory ?? 0;
    final mark = store.get(
      widget.item.sourceId,
      ShowId(widget.item.url),
      EpisodeId(eps[highestMarked].id),
    )!;
    var local = highestMarked;
    if (mark.finished && highestMarked + 1 < eps.length) {
      local = highestMarked + 1;
    }
    // Watched further somewhere else (another source or entry) — go there.
    if (fromHistory != null && fromHistory > local) return fromHistory;
    return local;
  }

  /// Whether this show has anything to resume: a mark on this entry or a
  /// matching watch-history entry.
  bool _hasResumePoint(List<Episode> eps) {
    final store = sl<ResumeStore>();
    return eps.any(
          (e) => store.get(widget.item.sourceId, ShowId(widget.item.url), EpisodeId(e.id)) != null,
        ) ||
        _historyResumeIndex(eps) != null;
  }

  /// Resume target for Play (mirrors _DetailViewState._resumeTarget): local
  /// playback first, else the connected tracker's watched count (single-season).
  ({int index, bool hasResume}) _resumeTarget(List<Episode> eps) {
    if (eps.isEmpty) return (index: 0, hasResume: false);
    if (_hasResumePoint(eps)) {
      return (index: _resumeIndex(eps), hasResume: true);
    }
    final p = _trackerProgress;
    if (p != null && p > 0 && seasonsOf(eps).length <= 1) {
      for (var j = 0; j < eps.length; j++) {
        final n = eps[j].number?.toInt();
        if (n != null && n > p) return (index: j, hasResume: true);
      }
    }
    return (index: 0, hasResume: false);
  }

  bool _stremioSheetOpen = false;

  /// Pick a link, then check that the episode and addon are still valid.
  Future<VideoSource?> _pickStremioSource(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
  ) async {
    if (_stremioSheetOpen ||
        index < 0 ||
        index >= episodes.length ||
        !StremioRef.isRef(episodes[index].url)) {
      return null;
    }
    final ref = StremioRef.parse(episodes[index].url);
    final manager = sl<StremioManager>();
    final revision = manager.byId(EntityId(ref.installationId))?.revision;
    if (!manager.canOpen(ref)) {
      showAppToast(context, 'This addon is no longer installed');
      return null;
    }
    _stremioSheetOpen = true;
    try {
      final title = episodes[index].title.isEmpty
          ? detail.title
          : '${detail.title} · ${episodes[index].title}';
      final picked = await showStremioEpisodeLinksSheet(
        context,
        manager: manager,
        ref: ref,
        title: title,
        bannerUrl: detail.banner ?? detail.cover,
        bannerHeaders: detail.coverHeaders,
      );
      if (!mounted || picked == null) return null;
      if (!manager.canOpen(ref, revision: revision)) {
        showAppToast(context, 'Addon changed — pick the link again');
        return null;
      }
      if (index >= episodes.length ||
          StremioRef.parse(episodes[index].url) != ref) {
        showAppToast(context, 'Episode changed — pick the link again');
        return null;
      }
      return picked;
    } catch (_) {
      if (mounted) showAppToast(context, 'Could not open Stremio links');
      return null;
    } finally {
      _stremioSheetOpen = false;
    }
  }

  void _funnel(
    DetailFunnelAction action,
    DetailFunnelOutcome outcome,
    MediaDetail detail,
    DetailFunnelOrigin origin,
  ) => DetailFunnel.recordDetail(
    action: action,
    outcome: outcome,
    type: detail.type,
    surface: DetailFunnelSurface.tv,
    origin: origin,
  );

  DetailFunnelAttempt _attempt(
    DetailFunnelAction action,
    MediaDetail detail,
    DetailFunnelOrigin origin,
  ) => DetailFunnelAttempt(
    action: action,
    type: detail.type,
    surface: DetailFunnelSurface.tv,
    origin: origin,
  );

  // ── Player launch (mirrors _DetailViewState._openPlayer exactly) ──────────
  Future<void> _openPlayer(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.detail,
  }) async {
    final attempt = _attempt(DetailFunnelAction.play, detail, origin);
    try {
      await _openPlayerInner(episodes, index, detail, category, attempt: attempt);
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
  }

  Future<void> _openPlayerInner(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    required DetailFunnelAttempt attempt,
  }) async {
    // Same as the phone screen: a finished download plays from disk first.
    if (index >= 0 && index < episodes.length) {
      final ep = episodes[index];
      final dl = await sl<DownloadManager>().finishedForEpisode(
        sourceId: widget.item.sourceId,
        showId: ShowId(widget.item.id),
        episodeId: EpisodeId(ep.id),
        episodeUrl: EpisodeUrl(ep.url),
        malId: detail.malId ?? widget.item.malId,
        episodeNumber: ep.number,
      );
      if (dl != null) {
        if (!mounted) {
          attempt.settle(DetailFunnelOutcome.cancelled);
          return;
        }
        final outcome = await launchDownloadedEpisode(
          context,
          dl,
          episodes: episodes,
          startIndex: index,
          fallbackResolveSources: (url) => sl<CatalogueRepository>().sources(
            url,
            sourceId: widget.item.sourceId,
            fast: true,
          ),
          // Success at the handoff itself, not after the session.
          onLaunched: () => attempt.settle(DetailFunnelOutcome.success),
        );
        attempt.settle(switch (outcome) {
          PlaybackLaunchOutcome.launched => DetailFunnelOutcome.success,
          PlaybackLaunchOutcome.cancelled => DetailFunnelOutcome.cancelled,
          PlaybackLaunchOutcome.failed => DetailFunnelOutcome.failure,
        });
        return;
      }
    }
    if (!mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    VideoSource? seed;
    if (usesStremioLinks(widget.item.sourceId)) {
      seed = await _pickStremioSource(episodes, index, detail);
      if (seed == null || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    // Same as the phone screen: name the source that stops short of this
    // episode and let the viewer choose the sweep rather than imposing it
    // (see [Episode.unavailable]). Re-applied on top of the TV rewrite.
    if (index >= 0 && index < episodes.length && !episodes[index].available) {
      final sweep = await showEpisodeUnavailable(context, episodes[index]);
      if (!sweep || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    final available = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final availableCategories = available.isEmpty ? [category] : available;
    final preferred =
        sl<TitlePrefsStore>().category(widget.item.sourceId, ShowUrl(widget.item.url)) ??
        sl<PlaybackPrefs>().defaultCategory;
    final launchCategory =
        !showSubDubFor(detail) && availableCategories.contains(preferred)
        ? preferred
        : category;
    resolveSources(String u) {
      final picked = seed;
      if (picked != null && u == episodes[index].url) {
        seed = null;
        return Future.value([picked]);
      }
      return sl<CatalogueRepository>().sources(
        EpisodeUrl(u),
        sourceId: widget.item.sourceId,
        fast: true,
      );
    }

    final outcome = await launchTvPlayback(
      context: context,
      sourceId: widget.item.sourceId,
      episodes: episodes,
      startIndex: index,
      resume: sl<ResumeStore>(),
      resolveSources: resolveSources,
      pollSources: (url) async =>
          (await sl<CatalogueRepository>().polledSources(
            url,
            sourceId: widget.item.sourceId,
          )).sources,
      showUrl: ShowUrl(widget.item.url),
      showTitle: detail.title,
      cover: detail.cover ?? widget.item.cover,
      coverHeaders: detail.coverHeaders ?? widget.item.coverHeaders,
      loadingArtwork: detail.banner ?? widget.item.banner,
      category: launchCategory,
      availableCategories: availableCategories,
      malId: detail.malId ?? widget.item.malId,
      scrobbleTitle: detail.type == ProviderType.anime ? detail.title : null,
      tmdbId: detail.tmdbId ?? widget.item.tmdbId,
      tmdbIsTv: detail.tmdbIsTv,
      imdbId: detail.imdbId ?? widget.item.imdbId,
      listItem: widget.item,
      synopsis: detail.description,
      year: detail.year,
      cast: detail.cast,
      // The episode the history says the viewer stopped in: start at that
      // spot when this entry has no resume mark of its own for it.
      startPosition: _historyStart(episodes, index),
      startDuration: _history?.duration,
      // Success at the handoff itself, not after the session.
      onLaunched: () => attempt.settle(DetailFunnelOutcome.success),
    );
    // A launch that never started settles its real outcome
    // (started == false/NoSourceMatch/unmounted = failure, the
    // install-sources prompt dismissed = cancelled); a throw
    // settles failure alone in the wrapper.
    attempt.settle(switch (outcome) {
      PlaybackLaunchOutcome.launched => DetailFunnelOutcome.success,
      PlaybackLaunchOutcome.cancelled => DetailFunnelOutcome.cancelled,
      PlaybackLaunchOutcome.failed => DetailFunnelOutcome.failure,
    });
    // The play just written new history: read it again on the next build.
    _historyStale = true;
    if (mounted) setState(() {});
  }

  /// The history position for episode [index], when the newest history entry
  /// for this show stopped part-way through that same episode; else null.
  Duration? _historyStart(List<Episode> episodes, int index) {
    final h = _history;
    if (h == null || h.finished) return null;
    // This entry's own episode counts too: the history may hold a newer spot
    // from another device than this TV's resume mark.
    final own =
        h.sourceId == widget.item.sourceId &&
        index >= 0 &&
        index < episodes.length &&
        episodes[index].id == EntityId(h.episodeId);
    return own || _historyEpisode(episodes, h) == index ? h.position : null;
  }

  Future<void> _openListSheet(MediaDetail detail) async {
    _funnel(
      DetailFunnelAction.favorite,
      DetailFunnelOutcome.started,
      detail,
      DetailFunnelOrigin.hero,
    );
    var changed = false;
    try {
      await showListStatusSheet(
        context,
        item: itemWithDetailYear(widget.item, detail),
        malId: detail.malId ?? widget.item.malId,
        tmdbId: detail.tmdbId ?? widget.item.tmdbId,
        tmdbIsTv: detail.tmdbIsTv,
        imdbId: detail.imdbId ?? widget.item.imdbId,
        onChanged: () {
          changed = true;
          if (!mounted) return;
          setState(() {
            _status = _listStatus.statusOf(widget.item);
            _inMyList = _status != null || _myList.contains(widget.item);
          });
        },
      );
    } catch (_) {
      _funnel(
        DetailFunnelAction.favorite,
        DetailFunnelOutcome.failure,
        detail,
        DetailFunnelOrigin.hero,
      );
      rethrow;
    }
    _funnel(
      DetailFunnelAction.favorite,
      changed ? DetailFunnelOutcome.success : DetailFunnelOutcome.cancelled,
      detail,
      DetailFunnelOrigin.hero,
    );
  }

  // Tracker-driven episode grey-out (mirrors the phone view).
  int? _trackerProgress;
  bool _trackerFetchStarted = false;

  /// Whether any connected tracker has this title on a list — drives the
  /// Tracking action's icon. Mirrors the phone view.
  bool _tracked = false;

  void _maybeFetchTrackerProgress(MediaDetail detail) {
    if (_trackerFetchStarted) return;
    _trackerFetchStarted = true;
    // Detail refresh backfill (mirrors phone): fill-if-unknown only.
    unawaited(() async {
      try {
        await _myList.fillReleaseYearIfUnknown(
          widget.item,
          detailReleaseYearFor(widget.item, detail),
          automatic: true,
        );
      } catch (_) {
        // Best-effort backfill; the page never pays for it.
      }
    }());
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return;
    final isAnime = detail.type == ProviderType.anime;
    final pins = sl<TrackerBindingStore>().get(
      TrackerBindingStore.keyOf(widget.item.sourceId, ShowUrl(widget.item.url)),
    );
    hub
        .fetchEntry(
          malId: detail.malId ?? widget.item.malId,
          title: isAnime ? detail.title : null,
          tmdbId: detail.tmdbId ?? widget.item.tmdbId,
          tmdbIsTv: detail.tmdbIsTv,
          imdbId: detail.imdbId ?? widget.item.imdbId,
          pinnedIds: pins.isEmpty
              ? null
              : pins.map((k, v) => MapEntry(k, EntityId(v))),
        )
        .then((e) {
          if (!mounted) return;
          final p = e?.progress;
          setState(() {
            _tracked = e?.onList ?? false;
            if (p != null && p > 0) _trackerProgress = p;
          });
        });
  }

  /// Whether the Tracking action should show — same rule as the phone view: a
  /// tracker is connected AND it can track this title (anime always; movies/TV
  /// only via Simkl with a tmdb/imdb id).
  bool _trackingAvailable(MediaDetail detail) {
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return false;
    if (detail.type == ProviderType.anime) return true;
    final simklOn = hub.connected.any((t) => t.displayName == 'Simkl');
    final hasId =
        (detail.tmdbId ?? widget.item.tmdbId) != null ||
        ((detail.imdbId ?? widget.item.imdbId)?.isNotEmpty ?? false);
    return simklOn && hasId;
  }

  /// Open the tracker sync sheet (status / score / episode progress) on TV.
  Future<void> _openTrackingSheet(MediaDetail detail) async {
    final applied = await showTrackerSyncSheet(
      context,
      title: detail.title,
      isAnime: detail.type == ProviderType.anime,
      malId: detail.malId ?? widget.item.malId,
      tmdbId: detail.tmdbId ?? widget.item.tmdbId,
      tmdbIsTv: detail.tmdbIsTv,
      imdbId: detail.imdbId ?? widget.item.imdbId,
      bindingKey: TrackerBindingStore.keyOf(
        widget.item.sourceId,
        ShowUrl(widget.item.url),
      ),
    );
    if (applied != null && mounted && applied > (_trackerProgress ?? 0)) {
      setState(() => _trackerProgress = applied);
    }
    // Re-read: the sheet may have added or removed tracking, and a removal
    // applies nothing for [applied] to report.
    if (!mounted) return;
    _trackerFetchStarted = false;
    _maybeFetchTrackerProgress(detail);
  }

  Future<void> _openDownloadSheet({
    required MediaDetail detail,
    required String category,
    required Map<int, List<Episode>> episodesBySeason,
    required int initialSeason,
  }) async {
    final attempt = _attempt(
      DetailFunnelAction.download,
      detail,
      DetailFunnelOrigin.hero,
    );
    final bool sourcesReady;
    try {
      sourcesReady = await ensureTvPlaybackSourcesOrPrompt(
        context,
        showUrl: ShowUrl(widget.item.url),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (!sourcesReady) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    if (!mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    final total = episodesBySeason.values.fold<int>(0, (a, b) => a + b.length);
    if (total == 0) {
      attempt.settle(DetailFunnelOutcome.failure);
      _snack(context.l10n.noEpisodesToDownload);
      return;
    }
    if (total == 1) {
      try {
        await _pickSourceAndDownload(
          episodesBySeason.values.first.first,
          detail,
          category,
          origin: DetailFunnelOrigin.hero,
          funnelAttempt: attempt,
        );
      } catch (_) {
        attempt.settle(DetailFunnelOutcome.failure);
        rethrow;
      }
      return;
    }
    final availableCategories = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final ({String quality, String category, List<Episode> episodes})? res;
    try {
      res = await showModalBottomSheet<
        ({String quality, String category, List<Episode> episodes})
      >(
          context: context,
          backgroundColor: AppColors.surface,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => DownloadSheet(
            title: detail.title,
            episodesBySeason: episodesBySeason,
            initialSeason: initialSeason,
            initialCategory: category,
            availableCategories: availableCategories,
            coverUrl: ImageUrl(detail.cover ?? widget.item.cover ?? ''),
            coverHeaders: detail.coverHeaders ?? widget.item.coverHeaders,
            resolve: (ep) => sl<CatalogueRepository>().sources(
              EpisodeUrl(ep.url),
              sourceId: widget.item.sourceId,
            ),
            resolveEpisodes: _episodesByCategory,
          ),
        );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (res == null || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    _startDownload(
      detail,
      res.category,
      res.quality,
      res.episodes,
      funnelAttempt: attempt,
    );
  }

  Future<Map<int, List<Episode>>> _episodesByCategory(String category) async {
    final d = await sl<CatalogueRepository>().detail(
      widget.item.url,
      category: category,
      sourceId: widget.item.sourceId,
    );
    final byS = <int, List<Episode>>{};
    for (final e in d.episodes) {
      (byS[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
    }
    if (byS.isEmpty) byS[1] = d.episodes;
    return byS;
  }

  Future<void> _pickSourceAndDownload(
    Episode ep,
    MediaDetail detail,
    String category, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.episode,
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt =
        funnelAttempt ?? _attempt(DetailFunnelAction.download, detail, origin);
    final item = widget.item;
    final SingleEpisodeDownloadChoice? res;
    try {
      res = await showModalBottomSheet<SingleEpisodeDownloadChoice>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EpisodeDownloadSourceSheet(
        title: ep.title.trim().isNotEmpty ? ep.title : detail.title,
        category: category,
        episode: ep,
        availableCategories: [
          if ((detail.subCount ?? 0) > 0) 'sub',
          if ((detail.dubCount ?? 0) > 0) 'dub',
        ],
        resolveEpisodes: _episodesByCategory,
        resolve: (episode) => sl<CatalogueRepository>().sources(
          EpisodeUrl(episode.url),
          sourceId: item.sourceId,
        ),
      ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (res == null || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    try {
      attempt.track(
        sl<DownloadManager>().enqueueSource(
        sourceId: item.sourceId,
        showId: ShowId(item.id),
        showTitle: detail.title,
        cover: detail.cover ?? item.cover,
        coverHeaders: detail.coverHeaders ?? item.coverHeaders,
        showUrl: ShowUrl(item.url),
        category: res.category,
        episode: res.episode,
        source: res.chosen,
        qualityLabel: res.chosen.quality ?? 'auto',
        fallbacks: res.all,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        malId: detail.malId ?? item.malId,
        ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    _snack(context.l10n.addedToDownloads);
  }

  void _startDownload(
    MediaDetail detail,
    String category,
    String quality,
    List<Episode> episodes, {
    DetailFunnelAttempt? funnelAttempt,
  }) {
    final attempt =
        funnelAttempt ??
        _attempt(DetailFunnelAction.download, detail, DetailFunnelOrigin.hero);
    final item = widget.item;
    try {
      attempt.track(
        sl<DownloadManager>().enqueueEpisodes(
        sourceId: item.sourceId,
        showId: ShowId(item.id),
        showTitle: detail.title,
        cover: detail.cover ?? item.cover,
        coverHeaders: detail.coverHeaders ?? item.coverHeaders,
        showUrl: ShowUrl(item.url),
        category: category,
        quality: quality,
        episodes: episodes,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        malId: detail.malId ?? item.malId,
        ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    _snack(
      episodes.length == 1
          ? context.l10n.addedToDownloads
          : context.l10n.downloadingNEpisodes(episodes.length),
    );
  }

  /// Opens a related title the same way the phone does: the metadata page
  /// or the source, by what the relation is.
  Future<void> _openRelation(MediaRelation r) {
    // Re-check at open time: a gate that closed after the row was built
    // (but before the rebuild lands) still refuses.
    final detail = context.read<DetailCubit>().state.detail;
    if (!detailSensitiveMediaAllowedNow(
      isAdult: (detail?.isAdult ?? false) || widget.item.isAdult,
    )) {
      return Future.value();
    }
    return openRelatedTitle(
    context,
    title: r.title,
    romaji: r.romaji,
    cover: r.cover,
    isReading: r.isReading,
    malId: r.malId,
    anilistId: r.anilistId,
    tmdbId: r.tmdbId,
    tmdbIsTv: r.tmdbIsTv,
    sourceId: widget.item.sourceId,
    fromReadingPage:
        widget.item.type == ProviderType.manga ||
        widget.item.type == ProviderType.novel,
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: AppText.caption.copyWith(color: Colors.white),
          ),
          backgroundColor: AppColors.surface2,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<DetailCubit, DetailState>(
      // Detail funnel entry stage (TV): see the phone screen.
      listenWhen: (prev, curr) =>
          prev.status == DetailStatus.loading &&
          curr.status != DetailStatus.loading,
      listener: (context, state) {
        DetailFunnel.recordDetail(
          action: DetailFunnelAction.view,
          outcome:
              state.status == DetailStatus.success && state.detail != null
              ? DetailFunnelOutcome.success
              : DetailFunnelOutcome.failure,
          type: state.detail?.type ?? widget.item.type,
          surface: DetailFunnelSurface.tv,
          origin: DetailFunnelOrigin.detail,
        );
      },
      child: BlocBuilder<DetailCubit, DetailState>(
      builder: (context, state) {
        _lastDetailState = state;
        if (state.status == DetailStatus.loading) {
          // The title's art, logo and a small spinner while the page loads,
          // instead of a black screen. The backdrop keeps its key, so it
          // carries straight on into the loaded page without fading again.
          final item = widget.item;
          return Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                _TvDetailBackdrop(
                  key: _backdropKey,
                  item: item,
                  banner: item.banner,
                  cover: ImageUrl(item.cover ?? ''),
                  headers: item.coverHeaders,
                  scroll: _page,
                ),
                Positioned(
                  left: _kTvDetailEdge,
                  bottom: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TvDetailTitle(item: item, title: item.title),
                      const SizedBox(height: 24),
                      // Its own layer, so each turn of the spinner repaints
                      // only the spinner, not the art and title around it.
                      RepaintBoundary(
                        child: SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        if (state.status == DetailStatus.error || state.detail == null) {
          return Scaffold(
            backgroundColor: AppColors.bg,
            body: EmptyState(
              icon: Icons.error_outline,
              message: context.l10n.failedToLoadThisTitle,
            ),
          );
        }
        return _buildStage(context, state, state.detail!);
      },
      ),
    );
  }

  /// The page: the title's art behind everything, its logo, actions and
  /// synopsis filling the first screen, then the episodes, the cast and the
  /// related titles as rows below.
  Widget _buildStage(
    BuildContext context,
    DetailState state,
    MediaDetail detail,
  ) {
    final item = widget.item;
    final category = state.category;
    final eps = detail.episodes;
    // Kick the (cached, once-per-malId) filler lookup for the FILLER badge.
    _ensureFiller(detail.malId ?? item.malId);
    // Once-per-detail tracker-progress lookup for episode grey-out.
    _maybeFetchTrackerProgress(detail);

    _loadHistory(detail.malId ?? item.malId);
    // Resume / play label (mirrors _DetailViewState._buildBody).
    final resume = _resumeTarget(eps);
    final resumeIdx = resume.index;
    if (eps.isNotEmpty &&
        detail.type != ProviderType.manga &&
        detail.type != ProviderType.novel) {
      widget.onPrefetchEpisode?.call(eps[resumeIdx].url);
    }
    final hasAnyMark = _hasResumePoint(eps);
    final episodeNum = eps.isNotEmpty
        ? (eps[resumeIdx].number?.toInt() ?? resumeIdx + 1)
        : 1;
    final buttonLabel = resume.hasResume
        ? context.l10n.continueEpisode(episodeNum)
        : context.l10n.play;

    final coverUrl = detail.cover ?? item.cover ?? '';
    final coverHeaders = detail.coverHeaders ?? item.coverHeaders;

    // Season data (mirrors _DetailViewState._buildBody).
    final seasonSet = seasonsOf(eps);
    final hasMultipleSeasons = seasonSet.length > 1;
    final currentSeason = hasMultipleSeasons
        ? (seasonSet.contains(state.selectedSeason)
              ? state.selectedSeason
              : seasonSet.first)
        : 1;
    final seasonEps = hasMultipleSeasons
        ? episodesInSeason(eps, currentSeason)
        : eps;

    final episodesBySeason = <int, List<Episode>>{};
    if (hasMultipleSeasons) {
      for (final e in eps) {
        (episodesBySeason[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
      }
    } else {
      episodesBySeason[1] = eps;
    }

    final sourceName = detailSourceLabel(item.sourceId);
    final statusStr = statusLabel(detail.status);

    // Genres · year · length, then the score.
    final metaParts = <String>[
      ...detail.genres.take(3),
      if ((detail.year ?? '').isNotEmpty) detail.year!,
      if (hasMultipleSeasons)
        context.l10n.seasonCount(seasonSet.length)
      else if (eps.length > 1)
        context.l10n.episodeCount(eps.length),
    ];
    final score = detail.score;
    final facts = <String>[
      if (statusStr.isNotEmpty) statusStr,
      if (detail.studios.isNotEmpty) detail.studios.first,
      if (sourceName.isNotEmpty) sourceName,
    ];
    final synopsis = gatedDetailSynopsis(item, detail);

    // Same fail-closed adult gate + cleaning as the phone Overview.
    final extrasAllowed = detailSensitiveMediaAllowedNow(
      isAdult: detail.isAdult || widget.item.isAdult,
    );
    final cast = extrasAllowed
        ? detailCastCleaned(
            state.cast.isNotEmpty
                ? state.cast
                : [for (final n in detail.cast) CastMember(name: n)],
          )
        : const <CastMember>[];
    final relations = RelationsTab(
      relations: extrasAllowed
          ? detailRelationsCleaned(state.relations)
          : const [],
      seasons: extrasAllowed ? state.seasons : const [],
      onOpen: _openRelation,
    );
    final related = [
      if (extrasAllowed)
        for (final s in state.seasons) RelationsTab.asRelation(context, s),
      // The TV has no reader, so a show's source manga or light novel is
      // left out; only watchable titles are listed.
      for (final r in relations.restRelations)
        if (!r.isReading) r,
    ];

    void play() {
      if (eps.isEmpty) return;
      _openPlayer(
        eps,
        resumeIdx,
        detail,
        category,
        origin: DetailFunnelOrigin.hero,
      );
    }

    void download() => _openDownloadSheet(
      detail: detail,
      category: category,
      episodesBySeason: episodesBySeason,
      initialSeason: currentSeason,
    );

    final size = MediaQuery.sizeOf(context);
    final heroInputs = <Object?>[
      detail,
      buttonLabel,
      _inMyList,
      _status,
      _tracked,
      _epQuery,
      category,
      resumeIdx,
      size,
      eps.length,
      _trackingAvailable(detail),
      Localizations.localeOf(context),
    ];
    final cached = _heroCache;
    final hero =
        cached != null &&
            _heroInputs != null &&
            listEquals(heroInputs, _heroInputs)
        ? cached
        : _heroCache = SizedBox(
            height: size.height,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                _kTvDetailEdge,
                24,
                size.width * 0.38,
                30,
              ),
              child: FocusScope(
                node: _heroScope,
                onKeyEvent: _onHeroKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TvDetailTitle(item: item, title: detail.title),
                    const SizedBox(height: 20),
                    // The buttons and lines below rise in one after another.
                    _TvRise(
                      delay: Duration.zero,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          _TvDetailAction(
                            focusKey: const ValueKey('tv-detail-play'),
                            icon: Icons.play_arrow_rounded,
                            label: buttonLabel,
                            primary: true,
                            autofocus: true,
                            onTap: play,
                          ),
                          _TvDetailAction(
                            focusKey: const ValueKey('tv-detail-download'),
                            icon: Icons.download_rounded,
                            label: context.l10n.download,
                            onTap: download,
                          ),
                          _TvDetailAction(
                            focusKey: const ValueKey('tv-detail-mylist'),
                            icon: _inMyList
                                ? Icons.check_rounded
                                : Icons.add_rounded,
                            label: _status?.shortLabel ?? context.l10n.myList,
                            active: _inMyList,
                            toggleable: true,
                            onTap: () => _openListSheet(detail),
                          ),
                          if (_trackingAvailable(detail))
                            _TvDetailAction(
                              focusKey: const ValueKey('tv-detail-tracking'),
                              icon: _tracked
                                  ? Icons.published_with_changes_rounded
                                  : Icons.sync_rounded,
                              label: context.l10n.tracking,
                              active: _tracked,
                              toggleable: true,
                              onTap: () => _openTrackingSheet(detail),
                            ),
                          if (eps.length > 1)
                            _TvDetailAction(
                              focusKey: const ValueKey('tv-detail-ep-search'),
                              icon: _epQuery.isEmpty
                                  ? Icons.search_rounded
                                  : Icons.filter_alt_rounded,
                              label: _epQuery.isEmpty
                                  ? context.l10n.searchEpisodes
                                  : context.l10n.searchColon(_epQuery),
                              active: _epQuery.isNotEmpty,
                              toggleable: true,
                              onTap: _openEpisodeSearch,
                            ),
                        ],
                      ),
                    ),
                    // Z Mode: matched source + "Wrong title?", same as the phone.
                    if (ZmodeIds.isZ(item.url)) ...[
                      const SizedBox(height: 12),
                      MatchLine(
                        canonical: ZmodeIds.parseShow(item.url)!,
                        title: detail.title,
                        altTitle: detail.englishTitle,
                        malId: detail.malId,
                        metadataAliases: [
                          if (detail.englishTitle != null) detail.englishTitle!,
                          if (detail.nativeTitle != null) detail.nativeTitle!,
                          ...detail.synonyms,
                        ],
                      ),
                    ],
                    if (synopsis.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      // Three lines here; "Show more" takes you to the Details
                      // section below, which has the whole text.
                      _TvRise(
                        delay: const Duration(milliseconds: 90),
                        child: _TvDetailSynopsis(
                          text: synopsis,
                          onShowMore: _showDetails,
                        ),
                      ),
                    ],
                    if (metaParts.isNotEmpty || score != null) ...[
                      const SizedBox(height: 14),
                      _TvRise(
                        delay: const Duration(milliseconds: 160),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                metaParts.join('  •  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (score != null && score > 0) ...[
                              const SizedBox(width: 12),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5C518),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    (score / 10).toStringAsFixed(1),
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (facts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _TvRise(
                        delay: const Duration(milliseconds: 220),
                        child: Text(
                          facts.join('   ·   '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
    _heroInputs = heroInputs;

    final versions = <Widget>[
      if (showSubDubFor(detail))
        for (final (i, version, label) in [
          (0, 'sub', context.l10n.sub),
          (1, 'dub', context.l10n.dub),
        ])
          _TvDetailPill(
            focusKey: ValueKey('tv-version-$i'),
            label: label,
            selected: category == version,
            onTap: () => changeDetailEpisodeVersion(context, version),
          ),
    ];

    // The sections behind the pills under the first screen. Cast and
    // Relations only appear when the title has them.
    final personalAllowed = detailPersonalAllowedNow(
      isAdult: detail.isAdult || widget.item.isAdult,
    );
    final sections = <(String, Widget Function())>[
      (
        context.l10n.episodes,
        () => _TvEpisodeList(
          key: const ValueKey('tv-detail-episodes'),
          eps: eps,
          seasonEps: seasonEps,
          fillerEps: _fillerEps,
          query: _epQuery,
          hasMultipleSeasons: hasMultipleSeasons,
          seasonSet: seasonSet,
          currentSeason: currentSeason,
          onSelectSeason: context.read<DetailCubit>().selectSeason,
          sourceId: item.sourceId,
          showId: ShowId(item.id),
          showUrl: ShowUrl(item.url),
          coverUrl: ImageUrl(coverUrl),
          coverHeaders: coverHeaders,
          hasAnyMark: hasAnyMark,
          resumeIndex: _resumeIndex,
          trackerProgress: _trackerProgress,
          onOpen: (i) {
            if (i >= 0 && i < eps.length) {
              _publishHandoff(episode: eps[i]);
            }
            _openPlayer(
              eps,
              i,
              detail,
              category,
              origin: DetailFunnelOrigin.episode,
            );
          },
          onDownload: (ep) => _pickSourceAndDownload(ep, detail, category),
          hasScheduledVideos: detail.hasScheduledVideos,
          extraPills: versions,
        ),
      ),
      if (cast.isNotEmpty)
        (
          context.l10n.cast,
          () => _TvDetailCastRow(
            cast: cast,
            // The person page keeps this show's art behind it, so it
            // carries on from the show page instead of a plain screen.
            onOpen: (ref) {
              if (!detailSensitiveMediaAllowedNow(
                isAdult: detail.isAdult || widget.item.isAdult,
              )) {
                return;
              }
              Navigator.of(context).pushPerson<void>(PersonRouteArgs(person: ref, sourceId: item.sourceId, tvBackdrop: _TvDetailBackdrop(
                  item: item,
                  banner: detail.banner ?? item.banner,
                  cover: ImageUrl(coverUrl),
                  headers: coverHeaders,
                  // The person page dims the art evenly over the whole
                  // screen instead.
                  edgeFades: false,
                )));
            },
          ),
        ),
      if (related.isNotEmpty)
        (
          context.l10n.relations,
          () => _TvDetailRelatedRow(related: related, onOpen: _openRelation),
        ),
      // Personal rating/notes/tags. The section gates itself
      // fail-closed; the pill only exists while the gate is open,
      // so a closed gate (Kids/incognito/adult toggle off/profile
      // not loaded) leaves no trace of it on the page. Gate flips
      // rebuild this page via _gateChanges, like cast/relations.
      if (personalAllowed)
        (
          context.l10n.personalNotesTitle,
          () => DetailPersonalSection(
            item: widget.item,
            isAdult: detail.isAdult || widget.item.isAdult,
            episodes: eps,
            isReading:
                detail.type == ProviderType.manga ||
                detail.type == ProviderType.novel ||
                widget.item.type == ProviderType.manga ||
                widget.item.type == ProviderType.novel,
            tv: true,
          ),
        ),
    ];
    final section = _section.clamp(0, sections.length - 1);
    final personalVanishing =
        _personalGateWasOpen &&
        !personalAllowed &&
        _personalSectionWasSelected;
    final focusWasInSection =
        FocusManager.instance.primaryFocus?.ancestors.contains(
          _sectionBody,
        ) ??
        false;
    _personalGateWasOpen = personalAllowed;
    _personalSectionWasSelected =
        personalAllowed && section == sections.length - 1;
    if (personalVanishing) {
      _section = section;
      if (focusWasInSection) {
        // The focused action is about to leave the tree with the
        // personal section; hand D-pad focus to the first live
        // row control instead of stranding it on a dead subtree.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final current = FocusManager.instance.primaryFocus;
          if (current != null &&
              current.context != null &&
              current.canRequestFocus) {
            return;
          }
          _rowsScope.traversalDescendants
              .where((n) => n.canRequestFocus)
              .firstOrNull
              ?.requestFocus();
        });
      }
    }

    return Focus(
      onKeyEvent: _onRootBackKey,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _TvDetailBackdrop(
              key: _backdropKey,
              item: item,
              banner: detail.banner ?? item.banner,
              cover: ImageUrl(coverUrl),
              headers: coverHeaders,
              scroll: _page,
            ),
            SingleChildScrollView(
              controller: _page,
              clipBehavior: Clip.none,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  hero,
                  // Cast and relations came back empty (the lookup services
                  // refuse or time out now and then): ask once more, like the
                  // phone's Overview does.
                  // Keyed on fetched state, not the drawn rows: plain
                  // source cast names fill the row without a fetch and
                  // must not block the retry that loads relations after
                  // the adult gate opens.
                  if (extrasAllowed &&
                      !state.extrasLoading &&
                      !state.episodesLoading &&
                      state.cast.isEmpty &&
                      state.relations.isEmpty &&
                      state.seasons.isEmpty)
                    RetryOnce(
                      onRetry: context.read<DetailCubit>().retryExtras,
                    ),
                  FocusScope(
                    node: _rowsScope,
                    onKeyEvent: _onRowsKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Each part below the first screen is built a moment
                        // after the one before, once the buttons have risen in,
                        // so the page never builds everything in one frame.
                        _TvLater(
                          delay: const Duration(milliseconds: 420),
                          child: _TvDetailSections(
                            labels: [for (final s in sections) s.$1],
                            selected: section,
                            onSelect: (i) {
                              setState(() => _section = i);
                              _publishHandoff();
                            },
                          ),
                        ),
                        // Switching sections cross-fades the rows with a
                        // short rise while the page height eases to fit.
                        _TvLater(
                          delay: const Duration(milliseconds: 520),
                          child: Focus(
                            focusNode: _sectionBody,
                            child: AnimatedSize(
                              duration: personalVanishing
                                  ? Duration.zero
                                  : const Duration(milliseconds: 320),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: AnimatedSwitcher(
                                // Gate-closed personal section: no
                                // fade-out of private notes, swap now.
                                duration: personalVanishing
                                    ? Duration.zero
                                    : const Duration(milliseconds: 300),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.topLeft,
                                  children: [
                                    // The fading-out rows must not take focus.
                                    // Same wrapper and key on both sides, so a
                                    // row is kept, not rebuilt, as it leaves.
                                    for (final p in previous)
                                      ExcludeFocus(
                                        key: ValueKey(p.key),
                                        child: p,
                                      ),
                                    if (current != null)
                                      ExcludeFocus(
                                        key: ValueKey(current.key),
                                        excluding: false,
                                        child: current,
                                      ),
                                  ],
                                ),
                                transitionBuilder: (child, anim) =>
                                    FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, 0.06),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    ),
                                child: KeyedSubtree(
                                  key: ValueKey('tv-detail-body-$section'),
                                  child: sections[section].$2(),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Source transparency sits above Details inside
                        // the rows scope: Details consumes Down to glide
                        // its own scroll, so anything below it would be
                        // unreachable by D-pad.
                        if (detail.type != ProviderType.manga &&
                            detail.type != ProviderType.novel)
                          _TvLater(
                            delay: const Duration(milliseconds: 600),
                            child: DetailSourceTransparency(
                              item: item,
                              detail: detail,
                              episode: eps.isEmpty ? null : eps[resumeIdx],
                              category: category,
                              isTv: true,
                            ),
                          ),
                        // Below the section pills, not one of them: the full
                        // synopsis and every fact about the title.
                        _TvLater(
                          delay: const Duration(milliseconds: 640),
                          child: _TvDetailInfo(
                            focusNode: _detailsFocus,
                            onUpOut: _upFromDetails,
                            scroll: _page,
                            synopsis: synopsis,
                            facts: [
                              if (sourceName.isNotEmpty)
                                (context.l10n.playerInfoSource, sourceName),
                              if (statusStr.isNotEmpty)
                                (context.l10n.status, statusStr),
                              if ((detail.year ?? '').isNotEmpty)
                                (context.l10n.year, detail.year!),
                              if (!detail.isFilm && eps.isNotEmpty)
                                (context.l10n.episodes, '${eps.length}'),
                              if (detail.studios.isNotEmpty)
                                (
                                  context.l10n.studio,
                                  detail.studios.join(', '),
                                ),
                              if (detail.genres.isNotEmpty)
                                (context.l10n.genres, detail.genres.join(', ')),
                              if (score != null && score > 0)
                                ('Score', (score / 10).toStringAsFixed(1)),
                              if ((detail.englishTitle ?? '').isNotEmpty &&
                                  detail.englishTitle != detail.title)
                                ('English', detail.englishTitle!),
                              if ((detail.nativeTitle ?? '').isNotEmpty)
                                ('Native', detail.nativeTitle!),
                              // Metadata provenance/conflicts ride the
                              // same D-pad focusable facts section; no
                              // new focus stop, no layout change.
                              ...detailMetadataFacts(context, item, detail),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: size.height * 0.3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TV episodes — season, range and Sub / Dub chips above a row of 16:9 episode
// cards. OK plays, a long OK shows the full synopsis. Long seasons use the same
// 50-episode ranges as the phone.
// ─────────────────────────────────────────────────────────────────────────────

/// The TV detail page's episode section: chips for seasons, 50-episode
/// ranges and [extraPills], then the visible episodes as a row of cards.
class _TvEpisodeList extends StatefulWidget {
  const _TvEpisodeList({
    super.key,
    required this.eps,
    required this.seasonEps,
    required this.fillerEps,
    required this.hasMultipleSeasons,
    required this.seasonSet,
    required this.currentSeason,
    required this.onSelectSeason,
    required this.sourceId,
    required this.showId,
    required this.showUrl,
    required this.coverUrl,
    required this.coverHeaders,
    required this.hasAnyMark,
    required this.resumeIndex,
    required this.onOpen,
    required this.onDownload,
    this.trackerProgress,
    this.query = '',
    this.hasScheduledVideos = false,
    this.extraPills = const [],
  });

  final List<Episode> eps;
  final List<Episode> seasonEps;
  final Set<int> fillerEps;
  final bool hasMultipleSeasons;
  final Set<int> seasonSet;
  final int currentSeason;
  final ValueChanged<int> onSelectSeason;
  final SourceId sourceId;
  final ShowId showId;
  final ShowUrl showUrl;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final bool hasAnyMark;
  final int Function(List<Episode>) resumeIndex;

  /// Connected tracker's watched-episode count (grey-out); null when none.
  final int? trackerProgress;
  final void Function(int fullIndex) onOpen;
  final void Function(Episode ep) onDownload;

  /// Episode search query (typed in the search dialog). Same matcher as the
  /// phone: title substring or episode number.
  final String query;

  /// Catalogue knows episodes exist but none released yet — show "not yet
  /// aired" instead of "no episodes".
  final bool hasScheduledVideos;

  /// More chips after the season and range chips (Sub / Dub).
  final List<Widget> extraPills;

  @override
  State<_TvEpisodeList> createState() => _TvEpisodeListState();
}

/// Holds the chosen 50-episode range, opening on the one Play continues in.
class _TvEpisodeListState extends State<_TvEpisodeList> {
  int _rangeIndex = 0;

  /// Scroll of the episode cards, made fresh for each season / range /
  /// search so the row opens on the episode Play continues from.
  ScrollController? _cards;

  /// The season / range / search [_cards] was made for.
  String? _cardsFor;

  /// The card row's controller for [id], starting at [offset] when new.
  ScrollController _cardsController(EntityId id, double offset) {
    if (_cardsFor == id && _cards != null) return _cards!;
    final old = _cards;
    // The row it drove is replaced in this same build; free it afterwards.
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _cardsFor = id;
    return _cards = ScrollController(initialScrollOffset: offset);
  }

  @override
  void dispose() {
    _cards?.dispose();
    super.dispose();
  }

  List<Episode> get _filteredEps =>
      filterEpisodes(widget.seasonEps, widget.query);

  /// The range holding the episode Play continues from.
  int _initialRange() {
    if (!widget.hasAnyMark || widget.seasonEps.isEmpty) return 0;
    final resumeEp = widget.eps[widget.resumeIndex(widget.eps)];
    final local = _filteredEps.indexOf(resumeEp);
    return episodeRangeIndex(local);
  }

  @override
  void initState() {
    super.initState();
    _rangeIndex = _initialRange();
  }

  @override
  void didUpdateWidget(covariant _TvEpisodeList old) {
    super.didUpdateWidget(old);
    if (old.currentSeason != widget.currentSeason ||
        old.query != widget.query ||
        old.seasonEps.length != widget.seasonEps.length) {
      _rangeIndex = _initialRange();
    } else {
      final maxRange = episodeRangeCount(_filteredEps.length);
      if (maxRange > 0 && _rangeIndex > maxRange - 1) {
        _rangeIndex = maxRange - 1;
      }
    }
  }

  /// A plain line in place of the cards (no episodes, nothing matched).
  Widget _message(String text) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(_kTvDetailEdge, 8, 0, 8),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.6),
        fontSize: 13,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final eps = widget.eps;
    final filtered = _filteredEps;
    final store = sl<ResumeStore>();
    final total = filtered.length;
    final rangeCount = episodeRangeCount(total);
    final maxRange = rangeCount == 0 ? 0 : rangeCount - 1;
    final rangeIndex = _rangeIndex.clamp(0, maxRange);
    final slice = episodeRangeSlice(rangeIndex, total);
    final visible = total == 0
        ? filtered
        : filtered.sublist(slice.start, slice.end);
    final resumeAt = widget.hasAnyMark ? widget.resumeIndex(eps) : -1;
    final resumeCard = visible.indexWhere((e) => eps.indexOf(e) == resumeAt);
    final cards = _cardsController(
      EntityId('${widget.currentSeason}|$rangeIndex|${widget.query}'),
      resumeCard <= 0 ? 0 : resumeCard * (_kTvEpisodeCardWidth + 14),
    );

    final pills = <Widget>[
      if (widget.hasMultipleSeasons)
        for (final s in widget.seasonSet.toList()..sort())
          _TvDetailPill(
            focusKey: ValueKey('tv-season-$s'),
            label: 'Season $s',
            selected: s == widget.currentSeason,
            onTap: () => widget.onSelectSeason(s),
          ),
      if (rangeCount > 1)
        for (var i = 0; i < rangeCount; i++)
          _TvDetailPill(
            focusKey: ValueKey('tv-range-$i'),
            label: episodeRangeLabel(filtered, i),
            selected: i == rangeIndex,
            onTap: () => setState(() => _rangeIndex = i),
          ),
      ...widget.extraPills,
    ];

    final Widget body;
    if (widget.seasonEps.isEmpty) {
      body = _message(
        widget.hasScheduledVideos
            ? context.l10n.episodesNotYetAired
            : context.l10n.noEpisodesAvailableFromThisSource,
      );
    } else if (filtered.isEmpty) {
      body = _message(context.l10n.noEpisodesMatchYourSearch);
    } else {
      body = SizedBox(
        height: _kTvEpisodeCardWidth * 9 / 16 + 16,
        child: ListView.separated(
          key: ValueKey(_cardsFor),
          controller: cards,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: const EdgeInsetsDirectional.only(
            start: _kTvDetailEdge,
            end: _kTvDetailEdge * 2,
            top: 8,
            bottom: 8,
          ),
          itemCount: visible.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (context, i) {
            final ep = visible[i];
            final fullIndex = eps.indexOf(ep);
            final mark = store.get(widget.sourceId, ShowId(widget.showUrl), EpisodeId(ep.id));
            final inProgress =
                mark != null && !mark.finished && mark.duration > Duration.zero;
            final watched =
                (mark != null && mark.finished) ||
                (widget.trackerProgress != null &&
                    !widget.hasMultipleSeasons &&
                    ep.number != null &&
                    ep.number!.toInt() <= widget.trackerProgress!);
            final resume = fullIndex == resumeAt;
            final fraction = inProgress
                ? (mark.position.inMilliseconds / mark.duration.inMilliseconds)
                      .clamp(0.0, 1.0)
                : 0.0;
            final epNum = ep.number?.toInt() ?? (fullIndex + 1);
            final displayTitle = widget.hasMultipleSeasons
                ? cleanTitle(ep.title)
                : ep.title;
            final titleText =
                episodeDisplayTitle(
                  ep,
                  sourceTitle: displayTitle.trim(),
                  number: epNum,
                ) ??
                '';
            // Announced as before the redesign: "N. source title",
            // plus the status the card only shows (watched check,
            // progress bar, filler tag, dimming) and its rating.
            final heading = [
              displayTitle.isNotEmpty
                  ? '$epNum. $displayTitle'
                  : context.l10n.episodeLabel(epNum),
              detailUnitStatusLabel(
                context.l10n,
                done: watched,
                inProgress: inProgress,
                fraction: fraction,
                resume: resume,
                filler: isFillerEpisode(
                  ep,
                  widget.fillerEps,
                  fallbackNumber: epNum,
                ),
              ),
              if (ep.rating != null)
                context.l10n.detailRating(ep.rating!.toStringAsFixed(1)),
              if (!ep.available &&
                  ep.unavailable != null &&
                  ep.unavailable!.trim().isNotEmpty)
                ep.unavailable!.trim(),
            ].join(', ');
            final thumb = (ep.thumbnail ?? '').isNotEmpty
                ? ep.thumbnail!
                : widget.coverUrl;
            return TvFocusable(
              key: ValueKey('tv-ep-$fullIndex'),
              variant: TvFocusVariant.float,
              scale: 1.04,
              borderRadius: 12,
              focusScrollEdgeMargin: _kTvDetailRowEdge,
              focusScrollAlignment: _kTvDetailRowAlignment,
              focusScrollCurve: Curves.easeOutCubic,
              focusScrollDuration: const Duration(milliseconds: 380),
              onTap: () => widget.onOpen(fullIndex),
              onLongPress: () => showTvEpisodeDescriptionDialog(
                context,
                ep: ep,
                epNum: epNum,
                displayTitle: displayTitle,
              ),
              semanticLabel: heading,
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: _TvDetailEpisodeCard(
                    ep: ep,
                    epNum: epNum,
                    title: titleText.isNotEmpty
                        ? titleText
                        : context.l10n.episodeLabel(epNum),
                    thumbUrl: thumb,
                    headers: widget.coverHeaders,
                    filler: isFillerEpisode(
                      ep,
                      widget.fillerEps,
                      fallbackNumber: epNum,
                    ),
                    watched: watched,
                    inProgress: inProgress,
                    resume: resume,
                    fraction: fraction,
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The section pills above already say "Episodes".
        if (pills.isNotEmpty)
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsetsDirectional.only(
                start: _kTvDetailEdge,
                end: _kTvDetailEdge * 2,
                top: 8,
                bottom: 8,
              ),
              itemCount: pills.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => pills[i],
            ),
          ),
        body,
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TV episode synopsis — long-press an episode row to read the full description.
// The scroll body is focusable and moves with D-pad up/down; arrow-down at the
// end hands focus to Close.
// ─────────────────────────────────────────────────────────────────────────────

Future<void> showTvEpisodeDescriptionDialog(
  BuildContext context, {
  required Episode ep,
  required int epNum,
  String? displayTitle,
}) {
  final l10n = context.l10n;
  final srcTitle = (displayTitle ?? ep.title).trim();
  final titleText =
      episodeDisplayTitle(ep, sourceTitle: srcTitle, number: epNum) ?? '';
  final heading = titleText.isNotEmpty
      ? '$epNum. $titleText'
      : l10n.episodeLabel(epNum);
  final desc = (ep.description != null && ep.description!.trim().isNotEmpty)
      ? ep.description!.trim()
      : l10n.noDescriptionAvailable;

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) =>
        _TvEpisodeDescriptionDialog(title: heading, description: desc),
  );
}

class _TvEpisodeDescriptionDialog extends StatefulWidget {
  const _TvEpisodeDescriptionDialog({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  State<_TvEpisodeDescriptionDialog> createState() =>
      _TvEpisodeDescriptionDialogState();
}

class _TvEpisodeDescriptionDialogState
    extends State<_TvEpisodeDescriptionDialog> {
  final _closeFocus = FocusNode();

  @override
  void dispose() {
    _closeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final height = MediaQuery.sizeOf(context).height * 0.65;

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 96, vertical: 64),
      child: SizedBox(
        width: 720,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 36, 40, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: AppText.largeTitle.copyWith(fontSize: 26),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.synopsis,
                style: AppText.caption.copyWith(
                  color: detailMutedText,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _TvSynopsisScroll(
                  description: widget.description,
                  onReachEnd: () => _closeFocus.requestFocus(),
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TvFocusable(
                  focusNode: _closeFocus,
                  variant: TvFocusVariant.pill,
                  onTap: () => Navigator.pop(context),
                  semanticLabel: l10n.close,
                  builder: (focused) => DecoratedBox(
                    decoration: BoxDecoration(
                      color: focused ? Colors.white : AppColors.accent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 36,
                        vertical: 14,
                      ),
                      child: Text(
                        l10n.close,
                        style: AppText.headline.copyWith(
                          fontSize: 18,
                          color: focused ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TvSynopsisScroll extends StatefulWidget {
  const _TvSynopsisScroll({
    required this.description,
    required this.onReachEnd,
  });

  final String description;
  final VoidCallback onReachEnd;

  @override
  State<_TvSynopsisScroll> createState() => _TvSynopsisScrollState();
}

class _TvSynopsisScrollState extends State<_TvSynopsisScroll> {
  final _scroll = ScrollController();
  final _focus = FocusNode();
  bool _focused = false;

  static const _step = 72.0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focused != _focus.hasFocus) {
      setState(() => _focused = _focus.hasFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _atTop => !_scroll.hasClients || _scroll.offset <= 0;
  bool get _atBottom =>
      !_scroll.hasClients ||
      _scroll.offset >= _scroll.position.maxScrollExtent - 1;

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    _scroll.animateTo(
      (_scroll.offset + delta).clamp(0.0, max),
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!event.isDown) return KeyEventResult.ignored;

    if (event.direction == TraversalDirection.down) {
      if (_atBottom) {
        widget.onReachEnd();
        return KeyEventResult.handled;
      }
      _scrollBy(_step);
      return KeyEventResult.handled;
    }
    if (event.direction == TraversalDirection.up) {
      if (_atTop) return KeyEventResult.ignored;
      _scrollBy(-_step);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.pageDown) {
      if (_atBottom) {
        widget.onReachEnd();
        return KeyEventResult.handled;
      }
      _scrollBy(_step * 3);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.pageUp) {
      if (_atTop) return KeyEventResult.ignored;
      _scrollBy(-_step * 3);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _focused ? Colors.white54 : AppColors.hairline,
            width: _focused ? 2 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Text(
              widget.description,
              style: AppText.body.copyWith(
                fontSize: 18,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
