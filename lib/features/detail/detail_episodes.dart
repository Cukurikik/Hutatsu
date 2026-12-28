// Episodes tab: list and grid rows, season sheet, range chips, jump dialog.
part of 'detail_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Episodes tab — season selector (multi-season) + rich episode rows. PRESERVES
// season filtering and _openPlayer.
// ─────────────────────────────────────────────────────────────────────────────

class _EpisodesTab extends StatefulWidget {
  const _EpisodesTab({
    required this.loading,
    this.versionPicker,
    required this.eps,
    required this.seasonEps,
    required this.fillerEps,
    required this.hasMultipleSeasons,
    required this.seasonSet,
    required this.currentSeason,
    required this.onSelectSeason,
    required this.coverUrl,
    required this.coverHeaders,
    required this.sourceId,
    required this.downloadSourceId,
    required this.showId,
    required this.showUrl,
    required this.resumeIndex,
    required this.hasAnyMark,
    this.resumeAt,
    this.trackerProgress,
    this.nextAiringEpisode,
    this.nextAiringAt,
    required this.onOpen,
    this.onEpisodeMenu,
    this.onRefresh,
    required this.onDownload,
    this.onDownloadMany,
    this.onBulkMarked,
    this.resumeChapter,
    this.onSwitchSource,
    this.isReading = false,
    this.canBookmarkChapters = false,
    this.filmMeta,
    this.filmTitle,
    this.hasScheduledVideos = false,
    this.initialHighlightEpisodeId,
    this.initialHighlightEpisodeNumber,
    this.initialHighlightSeason,
    this.subtitleKnownTracks = const {},
    this.episodeKnownSources = const {},
    this.subtitleGateInputs,
    this.subtitleCategory = 'sub',
    this.isAdultTitle = false,
  });

  /// Episode/chapter selected on the viewer's other device
  /// (cross-device handoff): outlined on open, exactly like a
  /// jump target, without auto-opening it.
  final String? initialHighlightEpisodeId;

  /// Exact-episode deep link fallback: highlight the episode
  /// with this number in the current season when the id is
  /// absent or belongs to another source's id space.
  final double? initialHighlightEpisodeNumber;

  /// Season the link/handoff pinned. A number-only match is
  /// only trusted inside that season (multi-season titles):
  /// episode 7 of the wrong season is the wrong episode.
  final int? initialHighlightSeason;

  /// Subtitle tracks already known per episode URL (prefetch captures
  /// from the parent screen). Presence of a key means checked.
  final Map<String, List<DetailSubtitleTrackRef>> subtitleKnownTracks;

  /// Resolved stream sources already known per episode URL (prefetch
  /// captures from the parent screen), for the episode x source
  /// availability matrix. Presence of a key means checked.
  final Map<String, List<DetailEpisodeSourceRef>> episodeKnownSources;

  /// Gate facts for the subtitle matrix; null hides it (fail-closed).
  final DetailSubtitleGateInputs? subtitleGateInputs;

  /// Sub/dub cut the known tracks and download sidecars belong to.
  final String subtitleCategory;

  final bool isAdultTitle;

  /// The catalogue knows episodes exist but none are released yet — the empty
  /// state says "not yet aired" instead of "no episodes". Defaults off so
  /// every existing caller is unchanged.
  final bool hasScheduledVideos;

  /// Opens the source picker for this title. Set only for catalogue titles,
  /// which are the ones that HAVE another source to try: when the one they
  /// are on returns nothing, the empty state below is otherwise a dead end
  /// and the way out (tapping the source name) is not obvious.
  final VoidCallback? onSwitchSource;

  /// The matched source's list is still being fetched — show the skeleton
  /// rather than the "no episodes" empty state (see
  /// [DetailState.episodesLoading]).
  final bool loading;
  final Widget? versionPicker;

  final List<Episode> eps;
  final List<Episode> seasonEps;
  final Set<int> fillerEps; // episode numbers that are filler
  final bool hasMultipleSeasons;
  final Set<int> seasonSet;
  final int currentSeason;
  final ValueChanged<int> onSelectSeason;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final SourceId sourceId;

  /// The source that owns the chapter FILES, which for a metadata title is
  /// the matched extension rather than the `zm` pseudo-source in [sourceId].
  ///
  /// Kept apart on purpose: reading progress is keyed to the canonical id and
  /// must stay there, while downloads have to name the source that can
  /// actually fetch the pages.
  final SourceId downloadSourceId;
  final ShowId showId;
  final ShowUrl showUrl;
  final int Function(List<Episode>) resumeIndex;
  final bool hasAnyMark;

  /// Resume row index in [eps], computed once by the parent from the same
  /// single store scan that produced [hasAnyMark] (non-null exactly when
  /// a local mark exists on the video path). Rows compare against this
  /// instead of each re-running the O(n) [resumeIndex] store scan —
  /// measured 1.0-1.2 ms and 1,101 store gets per row at n=1100, so a
  /// 50-row chunk cost ~55k gets / ~55-64 ms per build. Null keeps the
  /// old behaviour for the reading path's initial range only.
  final int? resumeAt;

  /// The connected tracker's watched-episode count, or null. Episodes at or
  /// below it render as watched (grey-out), merged with local playback marks.
  final int? trackerProgress;

  /// Next episode to air and when. Both null unless the title matched a
  /// tracker and is still airing, which is what keeps the row off finished
  /// shows and movies instead of showing an empty countdown.
  final int? nextAiringEpisode;
  final DateTime? nextAiringAt;
  final void Function(int fullIndex) onOpen;

  /// Long-press an episode → pick which player opens it, this once. Null on
  /// the reading path: a chapter opens the reader, so there's nothing to pick.
  final void Function(int fullIndex)? onEpisodeMenu;

  /// Force-refresh the list past the 10-min source cache. Null hides the menu item.
  final Future<void> Function()? onRefresh;

  /// Per-row download icon → the download sheet for an episode, or a straight
  /// enqueue for a chapter.
  final void Function(Episode ep) onDownload;

  /// Queue a run of chapters in one go. Null for video, where downloading is
  /// per-episode through the source picker.
  final Future<void> Function(List<Episode> eps)? onDownloadMany;

  /// After a bulk mark, the highest changed episode/chapter, so the parent
  /// can send the one tracker scrobble (progress is a high-water mark).
  /// Undo never calls this: trackers have no unwatch to send.
  final ValueChanged<Episode>? onBulkMarked;

  /// Reading resume target from ReadStore / ReadHistory. Batch download starts
  /// here instead of at chapter one; an unfinished chapter is included.
  final Episode? resumeChapter;

  /// True for reading types — the section header reads "Chapters" instead
  /// of "Episodes" (single-season case only; multi-season keeps the season
  /// pill either way).
  final bool isReading;
  final bool canBookmarkChapters;

  /// Non-null when this title is a film: the episodes tab becomes a single
  /// "Movie · 1h 52m" line. Null keeps the normal episode/chapter list.
  final String? filmMeta;
  final String? filmTitle;

  @override
  State<_EpisodesTab> createState() => _EpisodesTabState();
}

class _EpisodesTabState extends State<_EpisodesTab> {
  bool _grid = false;

  /// AY30: per-title persisted preference wins; the Behaviour
  /// setting is only the starting point for a title with no
  /// stored choice. Loaded in initState, saved on every change.
  bool _reverseList = DetailPrefs.reverseEpisodesDefault;

  ChapterListPrefsStore get _chapterPrefs => ChapterListPrefsStore(
    currentProfileId: () => sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().activeId
        : null,
  );

  void _loadChapterPrefs() {
    final prefs = _chapterPrefs.load(widget.sourceId, widget.showId);
    if (prefs == null) return;
    _reverseList = prefs.reverse ?? _reverseList;
    _bookmarkedOnly = prefs.bookmarkedOnly && widget.canBookmarkChapters;
    _unwatchedOnly = prefs.unfinishedOnly;
    _scanlator = prefs.scanlator;
  }

  void _saveChapterPrefs() {
    _chapterPrefs.save(
      widget.sourceId,
      widget.showId,
      ChapterListPrefs(
        reverse: _reverseList,
        bookmarkedOnly: _bookmarkedOnly,
        unfinishedOnly: _unwatchedOnly,
        scanlator: _scanlator,
      ),
    );
  }

  /// Selected scanlation group, or null for "All". Several groups release the
  /// same chapter number, so an unfiltered list legitimately reads 1, 1, 2, 2
  /// — picking a group is what makes it a single readable run.
  String? _scanlator;
  bool _bookmarkedOnly = false;

  /// Hide finished episodes/chapters; partly-watched ones stay.
  bool _unwatchedOnly = false;

  /// The last bulk mark applied from this tab, undoable from the header
  /// menu until another bulk mark replaces it or the title changes.
  BulkMarkSession? _bulkSession;
  int _rangeIndex = 0;
  EpisodeId? _highlightEpId; // outlines a grid tile right after a jump

  /// Subtitle matrix favourite/filter for this visit, and the matrix
  /// as last built (the filter getter runs outside build).
  final DetailSubtitleVisit _subtitleVisit = DetailSubtitleVisit();
  DetailSubtitleMatrix? _subtitleMatrix;

  void _onSubtitleGateFlip() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _loadChapterPrefs();
    _highlightEpId = _resolveHighlight();
    _rangeIndex = _initialRange();
    // A live incognito/NSFW flip must pull the matrix and its filter
    // in the same frame, not at the next unrelated rebuild. Profile
    // flips already rebuild through detailProfileAware in the parent.
    IncognitoMode.notifier.addListener(_onSubtitleGateFlip);
    PlaybackPrefs.nsfwSwitchChanges.addListener(_onSubtitleGateFlip);
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onSubtitleGateFlip);
    PlaybackPrefs.nsfwSwitchChanges.removeListener(_onSubtitleGateFlip);
    super.dispose();
  }

  /// The episode a handoff/deep link asked to land on: exact
  /// id first, then exact number inside the current season
  /// (a recipient resolving through another source has
  /// different ids for the same episode). Null when the list
  /// has not landed yet or carries neither — the number/id
  /// stay on the widget, so [didUpdateWidget] re-resolves
  /// when the episodes arrive.
  EpisodeId? _resolveHighlight() {
    final numberTrusted =
        !widget.hasMultipleSeasons ||
        widget.initialHighlightSeason == null ||
        widget.initialHighlightSeason == widget.currentSeason;
    final resolved = resolveLinkedEpisode(
      widget.seasonEps,
      episodeId: widget.initialHighlightEpisodeId,
      episodeNumber:
          numberTrusted ? widget.initialHighlightEpisodeNumber : null,
    );
    if (resolved != null) return EpisodeId(resolved.id);
    // Id named but not in this season's list yet (still
    // loading, or another season): keep it outlined for when
    // it lands, exactly as the handoff path always did.
    final id = widget.initialHighlightEpisodeId;
    return id == null ? null : EpisodeId(id);
  }

  @override
  void didUpdateWidget(covariant _EpisodesTab old) {
    super.didUpdateWidget(old);
    if (!widget.canBookmarkChapters) _bookmarkedOnly = false;
    final titleOrSourceChanged =
        old.showId != widget.showId || old.sourceId != widget.sourceId;
    final categoryChanged = old.subtitleCategory != widget.subtitleCategory;
    // The effective (matched) source changed in-page while
    // [widget.sourceId] stayed put — a metadata title re-matched to
    // another extension. The known tracks now belong to a different
    // source, so the favourite filter must not carry over.
    final effectiveSourceChanged =
        old.subtitleGateInputs?.effectiveSourceId !=
            widget.subtitleGateInputs?.effectiveSourceId ||
        old.downloadSourceId != widget.downloadSourceId;
    final seasonChanged = old.currentSeason != widget.currentSeason;
    // One shared reset decision with the TV list (unit-tested there
    // and here by construction): any of these contexts changing
    // drops the only-favourite filter.
    _subtitleVisit.resetFilterForContextChange(
      titleOrSourceChanged: titleOrSourceChanged,
      categoryChanged: categoryChanged,
      effectiveSourceChanged: effectiveSourceChanged,
      seasonChanged: seasonChanged,
    );
    // A different title/source: the old bulk snapshots belong to it, and
    // undoing them from here would write into the wrong show.
    if (titleOrSourceChanged) {
      _bulkSession = null;
      _subtitleMatrix = null;
      // AY30: the new title brings its own stored list prefs;
      // reset to defaults first so nothing leaks across titles.
      _reverseList = DetailPrefs.reverseEpisodesDefault;
      _bookmarkedOnly = false;
      _unwatchedOnly = false;
      _scanlator = null;
      _loadChapterPrefs();
    }
    if (categoryChanged) {
      _rangeIndex = 0;
    }
    if (effectiveSourceChanged) {
      _subtitleMatrix = null;
    }
    // Season switched (or the episode set changed) → reset to the resume chunk.
    if (seasonChanged || old.seasonEps.length != widget.seasonEps.length) {
      // A handoff/deep-link episode stays outlined across the
      // episode list landing (re-resolved by id, then number);
      // ordinary jump highlights clear.
      final resolved = _resolveHighlight();
      final keepHighlight =
          widget.initialHighlightEpisodeId != null ||
          widget.initialHighlightEpisodeNumber != null;
      _highlightEpId = keepHighlight ? resolved : null;
      // The matrix is per-season; a stale one would filter the new
      // season by the old season's rows in _initialRange. The filter
      // itself resets on a season change too — it was chosen against
      // the old season's known rows (handled above; an episode-count
      // change alone does not drop it).
      _subtitleMatrix = null;
      _rangeIndex = _initialRange();
    }
  }

  /// The chunk holding the episode the tab should open on:
  /// a handoff/deep-link target first (it must be VISIBLE,
  /// not just outlined in a chunk nobody opened), then the
  /// resume episode, so the tab opens where the user left
  /// off instead of always at episode 1.
  int _initialRange() {
    final highlight = _highlightEpId;
    if (highlight != null && widget.seasonEps.isNotEmpty) {
      final local = _displayEps.indexWhere((e) => e.id == highlight.value);
      if (local >= 0) {
        return episodeRangeIndex(
          local,
          total: _displayEps.length,
          reversed: _reverseList,
        );
      }
    }
    if (!widget.hasAnyMark || widget.seasonEps.isEmpty) return 0;
    final at = widget.resumeAt ?? widget.resumeIndex(widget.eps);
    if (at < 0 || at >= widget.eps.length) return 0;
    final resumeEp = widget.eps[at];
    // Against the filtered display order so reversed lists open at the range
    // containing the saved resume episode. One display list, not three
    // reversed copies from repeated getter calls.
    final display = _displayEps;
    final local = display.indexOf(resumeEp);
    return episodeRangeIndex(
      local,
      total: display.length,
      reversed: _reverseList,
    );
  }

  /// Scanlation groups on offer, first-seen order (which is the source's own
  /// ordering, so the group a reader is following tends to come first).
  List<String> get _scanlators => dedupeBy(
    [
      for (final e in widget.seasonEps)
        if ((e.scanlator?.trim() ?? '').isNotEmpty) e.scanlator!.trim(),
    ],
    (s) => s,
  );

  List<Episode> get _groupEps {
    final want = _scanlator;
    if (want == null) return widget.seasonEps;
    return [
      for (final e in widget.seasonEps)
        if (e.scanlator?.trim() == want) e,
    ];
  }

  List<Episode> get _filteredEps {
    var episodes = _applyBookmarkFilter(_groupEps);
    if (_unwatchedOnly) {
      episodes = filterUnfinished(episodes, _isFinished);
    }
    final matrix = _subtitleMatrix;
    if (_subtitleVisit.onlyFavourite && matrix != null) {
      episodes = [
        for (final ep in episodes)
          if (detailSubtitleRowKeeps(
            matrix.rowFor(ep.url),
            favouriteCode: _subtitleVisit.favouriteCode,
            onlyFavourite: true,
          ))
            ep,
      ];
    }
    return episodes;
  }

  /// Gate + matrix for this build. Syncs the visit state (identity
  /// change re-reads the favourite, a blocked gate drops the filter)
  /// and recomputes once when the favourite it just read changes the
  /// matrix ordering.
  DetailSubtitleVisitData? _subtitleData() {
    final inputs = widget.subtitleGateInputs;
    if (inputs == null) {
      _subtitleVisit.sync(identity: null, gateOpen: false);
      _subtitleMatrix = null;
      return null;
    }
    DetailSubtitleVisitData compute() => detailSubtitleVisitData(
      inputs: inputs,
      episodes: widget.seasonEps,
      knownTracksByKey: widget.subtitleKnownTracks,
      knownSourcesByKey: widget.episodeKnownSources,
      category: widget.subtitleCategory,
      sourceId: widget.sourceId,
      showId: widget.showId,
      favouriteCode: _subtitleVisit.favouriteCode,
    );
    var data = compute();
    final before = _subtitleVisit.favouriteCode;
    _subtitleVisit.sync(identity: data.identity, gateOpen: data.gateOpen);
    if (data.gateOpen && _subtitleVisit.favouriteCode != before) {
      data = compute();
    }
    _subtitleMatrix = data.matrix;
    return data;
  }

  List<Episode> _applyBookmarkFilter(List<Episode> chapters) =>
      _bookmarkedOnly ? chapters.where(_isBookmarked).toList() : chapters;

  /// Finished for filter purposes: local mark OR tracker progress, the
  /// same merge the rows dim by. (fullIndex -1: resume is not "finished".)
  bool _isFinished(Episode ep) =>
      _stateFor(sl<ResumeStore>(), ep, -1, null).watched;

  /// A row's own position in the season/run — the honest fallback number
  /// for a numberless episode, stable under filtering and sorting (the
  /// filtered position would renumber chapters as filters change).
  int _seasonPosition(Episode ep) => widget.seasonEps.indexOf(ep) + 1;

  EpisodeSortDirection get _sortDirection => _reverseList
      ? EpisodeSortDirection.descending
      : EpisodeSortDirection.ascending;

  List<Episode> get _displayEps =>
      sortEpisodesSmart(_filteredEps, _sortDirection);

  String get _readingSource => widget.downloadSourceId.isNotEmpty
      ? widget.downloadSourceId
      : widget.sourceId;

  bool _isBookmarked(Episode chapter) =>
      sl<ReadStore>().isBookmarked(SourceId(_readingSource), widget.showId, ChapterId(chapter.id));

  Future<void> _toggleBookmark(Episode chapter) async {
    await sl<ReadStore>().setBookmarked(
      SourceId(_readingSource),
      widget.showId,
      ChapterId(chapter.id),
      bookmarked: !_isBookmarked(chapter),
    );
    if (mounted) setState(() {});
  }

  /// Reading progress lives in [ReadStore] (page index / scroll permille),
  /// keyed by showId — the video [ResumeStore] never holds a mark for a
  /// chapter, so without this a read chapter could never dim. Also OR's in
  /// the connected tracker's chapter progress ([_EpisodesTab.trackerProgress]),
  /// same idea as [_stateFor]'s watched calc for video — a chapter you've
  /// only read on AniList/MAL should dim too. No seasons in reading, so no
  /// hasMultipleSeasons guard is needed here.
  ({bool watched, bool inProgress, bool resume, double fraction}) _readStateFor(
    Episode ep,
  ) {
    final store = sl<ReadStore>();
    // Read marks are keyed by the SOURCE that owns the chapters, which is
    // [downloadSourceId] (`detail.sourceId`) — not [sourceId], which for a
    // metadata title is the `zm` pseudo-source. The reader writes under the
    // real source for the same reason it fetches pages with it, so looking
    // them up under `zm` found nothing and a finished chapter never dimmed.
    final mark = store.get(SourceId(_readingSource), widget.showId, ChapterId(ep.id));
    final done = store.finished(SourceId(_readingSource), widget.showId, ChapterId(ep.id));
    final inProgress = mark != null && !done && mark.total > 0;
    final watched =
        done ||
        (widget.trackerProgress != null &&
            ep.number != null &&
            ep.number! <= widget.trackerProgress!);
    return (
      watched: watched,
      inProgress: inProgress,
      // No CONTINUE badge in the reading row, and the resume index we're
      // handed is the video one — so never claim a resume here.
      resume: false,
      fraction: inProgress ? (mark.pos / mark.total).clamp(0.0, 1.0) : 0.0,
    );
  }

  ({bool watched, bool inProgress, bool resume, double fraction}) _stateFor(
    ResumeStore store,
    Episode ep,
    int fullIndex,
    int? resumeAt,
  ) {
    if (widget.isReading) return _readStateFor(ep);
    final mark = store.get(widget.sourceId, ShowId(widget.showUrl), EpisodeId(ep.id));
    final inProgress =
        mark != null && !mark.finished && mark.duration > Duration.zero;
    // Watched = finished locally, OR at/below the tracker's watched count.
    // Only applied to single-season shows, where episode numbers map cleanly
    // to the tracker's per-entry progress (avoids mis-greying across seasons).
    final epNum = ep.number?.toInt();
    final watched =
        (mark != null && mark.finished) ||
        (widget.trackerProgress != null &&
            !widget.hasMultipleSeasons &&
            epNum != null &&
            epNum <= widget.trackerProgress!);
    // Once-per-build resume index from the parent; never rescan the
    // store per row (see [resumeAt]).
    final resume = resumeAt != null && fullIndex == resumeAt;
    final fraction = inProgress
        ? (mark.position.inMilliseconds / mark.duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    return (
      watched: watched,
      inProgress: inProgress,
      resume: resume,
      fraction: fraction,
    );
  }

  Future<void> _jump() async {
    final n = await showDialog<int>(
      context: context,
      builder: (_) => const JumpDialog(),
    );
    if (n == null || !mounted) return;
    // Match by episode number; fall back to a 1-based position. Searched in
    // the FILTERED list, so jumping while a scanlator is picked lands on that
    // group's chapter rather than a position in the unfiltered run.
    final eps = _displayEps;
    var local = eps.indexWhere((e) => e.number?.toInt() == n);
    if (local < 0 && n >= 1 && n <= widget.seasonEps.length) {
      // Numberless rows are labelled by season position, so jump by that
      // identity — under a filter/sort the display position is not the
      // number the user typed. Filtered out means nowhere to land.
      final target = widget.seasonEps[n - 1];
      if (target.number == null) local = eps.indexOf(target);
    }
    if (local < 0) return;
    setState(() {
      _rangeIndex = episodeRangeIndex(
        local,
        total: eps.length,
        reversed: _reverseList,
      );
      _grid = true; // the grid makes the jumped-to episode easy to spot
      _highlightEpId = EpisodeId(eps[local].id);
    });
  }

  /// Back to the top of THIS tab's list after a navigation change
  /// (season, range, group, order, filter). The pinned bar makes those
  /// controls reachable deep in a long list; staying deep in the new
  /// season/range would land mid-list with no context. Resolved from
  /// the bar's own context so only this tab's scrollable moves — the
  /// shared NestedScrollView controller would move every tab.
  void _scrollNavToTop(BuildContext navContext) {
    final position = Scrollable.maybeOf(navContext)?.position;
    if (position == null || !position.hasPixels || position.pixels <= 0) {
      return;
    }
    position.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.seasonEps.isEmpty) {
      if (widget.loading) return const _EpisodeListSkeleton();
      return EmptyState(
        icon: Icons.video_library_outlined,
        message: widget.hasScheduledVideos
            ? context.l10n.episodesNotYetAired
            : context.l10n.noEpisodesAvailableFromThisSource,
        actionLabel: widget.onSwitchSource == null
            ? null
            : context.l10n.switchSource,
        onAction: widget.onSwitchSource,
      );
    }
    final store = sl<ResumeStore>();
    final groupEps = _groupEps;
    final subtitleData = _subtitleData();
    final subtitleMatrix = subtitleData?.matrix;
    final eps = _filteredEps;
    final displayEps = sortEpisodesSmart(eps, _sortDirection);
    final total = eps.length;
    // A group with fewer chapters than the one before it can leave the range
    // index past the end, so clamp before slicing.
    final rangeCount = episodeRangeCount(total);
    final maxRange = rangeCount == 0 ? 0 : rangeCount - 1;
    final rangeIndex = _rangeIndex.clamp(0, maxRange);
    final slice = episodeRangeSlice(rangeIndex, total, reversed: _reverseList);
    final visible = displayEps.sublist(slice.start, slice.end);
    final showRanges = rangeCount > 1;
    final groups = _scanlators;
    // O(1) full-index lookup per row/card/chip instead of an O(n)
    // indexOf scan each (see episodeIdentityIndexes).
    final fullIndexes = episodeIdentityIndexes(widget.eps);

    // Season + group/range navigation as one bar. On a long list in a
    // tall viewport it pins under the tab bar, so switching season or
    // range never means scrolling back to the top first; on a short
    // list or short viewport it scrolls away with the content and the
    // episodes keep the whole height. Either way it is the same bar —
    // one season control, never a pinned duplicate. Group/range chips
    // sit with the season they navigate; notices (next airing,
    // subtitle availability) follow below the bar.
    final chipRows = (groups.length > 1 ? 1 : 0) + (showRanges ? 1 : 0);
    final navPinned = detailEpisodeNavPinned(
      total: total,
      viewportHeight: MediaQuery.sizeOf(context).height,
    );
    final navBar = Builder(
      builder: (navContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EpisodesHeader(
            movieLabel: widget.filmMeta,
            versionPicker: widget.versionPicker,
            hasMultipleSeasons:
                widget.hasMultipleSeasons && widget.filmMeta == null,
            seasons: widget.seasonSet.toList()..sort(),
            currentSeason: widget.currentSeason,
            onSelectSeason: (season) {
              _scrollNavToTop(navContext);
              widget.onSelectSeason(season);
            },
            onRefresh: widget.onRefresh,
            sortDirection: _sortDirection,
            onSelectSortDirection: (direction) {
              final reversed = direction == EpisodeSortDirection.descending;
              if (reversed == _reverseList) return;
              _scrollNavToTop(navContext);
              setState(() {
                _reverseList = reversed;
              // Keep the same range SET selected across the flip (the
              // reversed chunking mirrors the ascending one).
              if (rangeCount > 0) {
                _rangeIndex = rangeCount - 1 - rangeIndex;
              }
                _highlightEpId = null;
              });
              _saveChapterPrefs();
            },
            unwatchedOnly: _unwatchedOnly,
            onToggleUnwatchedOnly: () {
              _scrollNavToTop(navContext);
              setState(() {
                _unwatchedOnly = !_unwatchedOnly;
                _rangeIndex = 0;
                _highlightEpId = null;
              });
              _saveChapterPrefs();
            },
            bookmarkedOnly: _bookmarkedOnly,
            onToggleBookmarkFilter: widget.canBookmarkChapters
                ? () {
                    _scrollNavToTop(navContext);
                    setState(() {
                      _bookmarkedOnly = !_bookmarkedOnly;
                      _rangeIndex = 0;
                      _highlightEpId = null;
                    });
                    _saveChapterPrefs();
                  }
                : null,
            grid: _grid,
            onToggleView: () => setState(() => _grid = !_grid),
            onJump: showRanges ? _jump : null,
            isReading: widget.isReading,
            onBulkDownload: widget.onDownloadMany != null && !sl<AppMode>().isTv
                ? () => _openBulkDownload(groupEps)
                : null,
            // A film's single row has nothing bulk about it.
            onBulkMark: widget.filmMeta == null
                ? () => _bulkMark(groupEps)
                : null,
            onUndoBulkMark: _bulkSession == null ? null : _undoBulkMark,
          ),
          if (groups.length > 1) RangeChips(
              count: groups.length + 1,
              selected: _scanlator == null
                  ? 0
                  : groups.indexOf(_scanlator!) + 1,
              labelFor: (i) => i == 0 ? context.l10n.all : groups[i - 1],
              onSelect: (i) {
                _scrollNavToTop(navContext);
                setState(() {
                  _scanlator = i == 0 ? null : groups[i - 1];
                  _rangeIndex = 0;
                  _highlightEpId = null;
                });
                _saveChapterPrefs();
              },
            ),
          if (showRanges) RangeChips(
              count: rangeCount,
              episodeRanges: true,
              selected: rangeIndex,
              labelFor: (i) => episodeRangeLabel(
                displayEps,
                i,
                reversed: _reverseList,
                fallbackNumber: _bookmarkedOnly
                    ? (chapter) =>
                          episodeIndexOf(fullIndexes, widget.eps, chapter) + 1
                    : _seasonPosition,
              ),
              onSelect: (i) {
                _scrollNavToTop(navContext);
                setState(() {
                  _rangeIndex = i;
                  _highlightEpId = null;
                });
              },
            ),
        ],
      ),
    );

    // One scrollable (slivers) so the tab can never overflow when the
    // NestedScrollView hands it a tiny height during a layout pass
    // (the Column+Expanded version did).
    return CustomScrollView(
      // Always scrollable, like detailEmptyTab: a short episode list
      // must still let a body drag collapse the header.
      physics: const AlwaysScrollableScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(
        DetailScrollRhythm.episodeCacheExtent,
      ),
      slivers: [
        if (navPinned)
          SliverPersistentHeader(
            pinned: true,
            delegate: DetailPinnedNavDelegate(
              extent: detailEpisodeNavExtent(
                textScaler: MediaQuery.textScalerOf(context),
                chipRows: chipRows,
                hasSeasonPill:
                    widget.hasMultipleSeasons && widget.filmMeta == null,
              ),
              child: navBar,
            ),
          )
        else
          SliverToBoxAdapter(child: navBar),
        if (subtitleMatrix != null)
          SliverToBoxAdapter(
            child: DetailSubtitleSection(
              matrix: subtitleMatrix,
              onlyFavourite: _subtitleVisit.onlyFavourite,
              onSelectFavourite: (code) => unawaited(
                _subtitleVisit.setFavourite(
                  code,
                  stillActive: () => mounted,
                  gateStillOpen: () =>
                      detailSubtitleGateStillOpen(widget.subtitleGateInputs),
                  onChanged: () {
                    if (!mounted) return;
                    setState(() {
                      _rangeIndex = 0;
                      _highlightEpId = null;
                    });
                  },
                ),
              ),
              onToggleOnlyFavourite: () => setState(() {
                _subtitleVisit.onlyFavourite =
                    !_subtitleVisit.onlyFavourite;
                _rangeIndex = 0;
                _highlightEpId = null;
              }),
            ),
          ),
        if (subtitleData?.sourceMatrix != null)
          SliverToBoxAdapter(
            child: DetailEpisodeSourceSection(
              matrix: subtitleData!.sourceMatrix!,
              episodes: widget.seasonEps,
              onEpisodeTap: (seasonIndex) {
                if (seasonIndex < 0 ||
                    seasonIndex >= widget.seasonEps.length) {
                  return;
                }
                widget.onOpen(
                  episodeIndexOf(
                    fullIndexes,
                    widget.eps,
                    widget.seasonEps[seasonIndex],
                  ),
                );
              },
            ),
          ),
        // Only when the tracker says the show is still airing. Sits under the
        // header so it reads as part of the episode list rather than another
        // thing competing with the hero.
        if (widget.nextAiringEpisode != null && widget.nextAiringAt != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: RichText(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                  children: [
                    TextSpan(
                      text: context.l10n.episodeLabel(
                        widget.nextAiringEpisode!,
                      ),
                    ),
                    TextSpan(text: context.l10n.airsIn),
                    // The countdown carries the weight — it's the part worth
                    // glancing at; the rest is scaffolding around it.
                    TextSpan(
                      text: airsIn(widget.nextAiringAt!, long: true),
                      style: AppText.body.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_subtitleVisit.onlyFavourite &&
            subtitleMatrix != null &&
            eps.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.subtitles_outlined,
              message: context.l10n.detailSubtitleNoFavouriteEpisodes(
                detailSubtitleLanguageLabel(
                  context,
                  detailSubtitleLanguageForCode(
                        _subtitleVisit.favouriteCode,
                      ) ??
                      const DetailSubtitleLanguage(code: 'unknown'),
                ),
              ),
            ),
          )
        else if (_unwatchedOnly && eps.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.done_all_rounded,
              message: widget.isReading
                  ? context.l10n.allChaptersRead
                  : context.l10n.allEpisodesWatched,
            ),
          )
        else if (_bookmarkedOnly && eps.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.bookmark_border_rounded,
              message: context.l10n.noBookmarkedChapters,
            ),
          )
        else if (_grid && widget.filmMeta == null)
          _buildGrid(store, visible, slice.start, total, fullIndexes)
        else
          _buildList(store, visible, slice.start, total, fullIndexes),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48 + MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }

  /// Opens the chapter batch sheet. "Next N" follows the reader's saved
  /// resume target, while "All" retains its original whole-list behavior.
  void _openBulkDownload(List<Episode> eps) {
    // Label lookups below resolve chapter positions through this map
    // instead of repeated O(n) indexOf scans over a long chapter list.
    final chapterIndexes = episodeIdentityIndexes(eps);
    final store = sl<ChapterDownloadStore>();
    final downloader = sl<ChapterDownloader>();
    final unavailableUrls = <String>{};
    for (final chapter in eps) {
      final id = ChapterDownload.idFor(widget.downloadSourceId, ChapterUrl(chapter.url));
      if (store.isDownloaded(widget.downloadSourceId, ChapterUrl(chapter.url)) ||
          downloader.isBusy(EntityId(id))) {
        unavailableUrls.add(chapter.url);
      }
    }
    final pending = selectChapterDownloadRange(
      chapters: eps,
      fromIndex: 0,
      toIndex: eps.length - 1,
      unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
    );

    if (pending.isEmpty) {
      showAppToast(context, context.l10n.everyChapterIsAlreadyDownloaded);
      return;
    }

    final resume = widget.resumeChapter;
    final startIndex = resolveChapterDownloadStartIndex(
      chapters: eps,
      resumeChapterId: ChapterId.fromNullable(resume?.id),
      resumeChapterUrl: ChapterUrl.fromNullable(resume?.url),
      resumeChapterNumber: resume?.number,
    );
    // We only need to know whether each offered preset can be filled. Capping
    // this probe at the largest preset avoids allocating the entire tail of a
    // very long chapter list merely to build the sheet.
    final fromResume = selectNextChapterDownloads(
      chapters: eps,
      startIndex: startIndex,
      count: 50,
      unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
    );
    // One-volume preset when the resume chapter states a volume;
    // hidden otherwise rather than inventing a grouping.
    final nextVolume = selectNextVolumeChapters(
      chapters: eps,
      startIndex: startIndex,
      unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
    );
    final counts = [
      for (final n in [10, 25, 50])
        if (fromResume.length >= n && !(startIndex == 0 && pending.length == n))
          n,
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textTertiary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.downloadChapters,
                      style: AppText.headline,
                    ),
                  ),
                  Text(
                    context.l10n.notSavedCount(pending.length),
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            if (nextVolume != null)
              ListTile(
                leading: Icon(
                  Icons.menu_book_outlined,
                  color: AppColors.accent,
                ),
                title: Text(
                  context.l10n.downloadNextVolume(
                    nextVolume.volume,
                    nextVolume.chapters.length,
                  ),
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  '${chapterNumberLabel(eps, episodeIndexOf(chapterIndexes, eps, nextVolume.chapters.first))} – '
                  '${chapterNumberLabel(eps, episodeIndexOf(chapterIndexes, eps, nextVolume.chapters.last))}',
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _enqueueAll(nextVolume.chapters);
                },
              ),
            for (final n in counts)
              Builder(
                builder: (context) {
                  final chapters = selectNextChapterDownloads(
                    chapters: eps,
                    startIndex: startIndex,
                    count: n,
                    unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
                  );
                  final first =
                      episodeIndexOf(chapterIndexes, eps, chapters.first);
                  final last =
                      episodeIndexOf(chapterIndexes, eps, chapters.last);
                  return ListTile(
                    leading: Icon(
                      Icons.file_download_outlined,
                      color: AppColors.accent,
                    ),
                    title: Text(
                      context.l10n.nextCount(n),
                      style: AppText.body.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      '${chapterNumberLabel(eps, first)} – '
                      '${chapterNumberLabel(eps, last)}',
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _enqueueAll(chapters);
                    },
                  );
                },
              ),
            ListTile(
              leading: Icon(Icons.tune_rounded, color: AppColors.accent),
              title: Text(
                context.l10n.custom,
                style: AppText.body.copyWith(color: AppColors.textPrimary),
              ),
              onTap: () async {
                Navigator.pop(sheetContext);
                final range = await showModalBottomSheet<({int from, int to})>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: AppColors.surface,
                  barrierColor: Colors.black54,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  builder: (_) => ChapterDownloadRangeSheet(
                    chapters: eps,
                    initialFromIndex: startIndex,
                    initialToIndex: (startIndex + 9).clamp(0, eps.length - 1),
                    unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
                  ),
                );
                if (range == null || !mounted) return;
                final chapters = selectChapterDownloadRange(
                  chapters: eps,
                  fromIndex: range.from,
                  toIndex: range.to,
                  unavailableUrls: (unavailableUrls).map(WebUrl.new).toSet(),
                );
                if (chapters.isNotEmpty) _enqueueAll(chapters);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.download_for_offline_outlined,
                color: AppColors.accent,
              ),
              title: Text(
                context.l10n.allCount(pending.length),
                style: AppText.body.copyWith(color: AppColors.textPrimary),
              ),
              subtitle: pending.length > 50
                  ? Text(
                      context.l10n.thisWillTakeAWhileAndUseALotOfStorage,
                      style: AppText.caption,
                    )
                  : null,
              onTap: () {
                Navigator.pop(sheetContext);
                _enqueueAll(pending);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _enqueueAll(List<Episode> chapters) async {
    // A long series can be thousands of chapters, and one tap shouldn't commit
    // to that much storage and traffic without saying so out loud.
    if (chapters.length > 50) {
      final ok = await AppDialog.confirm(
        context,
        title: context.l10n.downloadChaptersQuestion(chapters.length),
        message: context.l10n.chapterOneAtATimeWarning,
        confirmLabel: context.l10n.download,
      );
      if (ok != true) return;
      if (!mounted) return;
    }
    await widget.onDownloadMany!(chapters);
    if (!mounted) return;
    showAppToast(context, context.l10n.queuedChapters(chapters.length));
  }

  /// Mark the whole current season / chapter run watched/read.
  ///
  /// Scope is [groupEps] — the season on screen (or the chosen scanlation
  /// group's run) — never other seasons, and never rows a filter happens
  /// to hide. Confirmation names the exact count that will change and
  /// lands focus on Cancel; the applied mark stays undoable from the
  /// header menu. Already-finished and unavailable rows are not targets.
  Future<void> _bulkMark(List<Episode> groupEps) async {
    final isReading = widget.isReading;
    final sourceId = isReading ? SourceId(_readingSource) : widget.sourceId;
    final showId = isReading ? widget.showId : ShowId(widget.showUrl);
    final targets = bulkMarkTargets(
      groupEps,
      isReading: isReading,
      sourceId: sourceId,
      showId: showId,
    );
    if (targets.isEmpty) {
      showAppToast(
        context,
        isReading
            ? context.l10n.allChaptersRead
            : context.l10n.allEpisodesWatched,
      );
      return;
    }
    final ok = await AppDialog.confirm(
      context,
      title: isReading
          ? context.l10n.markAllReadQuestion(targets.length)
          : context.l10n.markAllWatchedQuestion(targets.length),
      message: widget.hasMultipleSeasons
          ? context.l10n.bulkMarkSeasonWarning(widget.currentSeason)
          : context.l10n.bulkMarkListWarning,
      confirmLabel: isReading
          ? context.l10n.markAllRead
          : context.l10n.markAllWatched,
      // Cancel takes the initial focus: a stray OK/Enter must not mark a
      // season watched.
      destructive: true,
    );
    if (ok != true || !mounted) return;
    final session = await applyBulkMark(
      targets,
      isReading: isReading,
      sourceId: sourceId,
      showId: showId,
      scope: groupEps,
    );
    if (!mounted) return;
    setState(() => _bulkSession = session.count == 0 ? null : session);
    // One scrobble, for the highest finished row of the whole scope --
    // and none at all when a profile switch aborted the apply.
    final scrobble = session.scrobbleTarget;
    if (scrobble != null) widget.onBulkMarked?.call(scrobble);
    // AY30: an aborted apply (profile switched mid-write) must
    // not read as a clean success.
    showAppToast(
      context,
      session.aborted
          ? context.l10n.bulkMarkAborted(session.count)
          : isReading
          ? context.l10n.markedChaptersAsRead(session.count)
          : context.l10n.markedEpisodesAsWatched(session.count),
    );
  }

  Future<void> _undoBulkMark() async {
    final session = _bulkSession;
    if (session == null) return;
    final undone = await session.undo();
    if (!mounted) return;
    // Keep the session when undo aborted on a profile switch: switching
    // back makes the same snapshots restorable again.
    if (undone) setState(() => _bulkSession = null);
    showAppToast(
      context,
      undone
          ? context.l10n.bulkMarkUndone
          : context.l10n.undoBulkMarkUnavailable,
    );
  }

  Widget _buildList(
    ResumeStore store,
    List<Episode> visible,
    int offset,
    int total,
    Map<Episode, int> fullIndexes,
  ) {
    // Season identity map, built lazily once per build (first row whose
    // episode has no number) instead of once per visible row: rebuilding
    // it inside itemBuilder cost a measured 3.216 ms for a 50-row chunk
    // of an 1100-episode season on Helium (19% of a 16.7 ms frame),
    // vs 0.065 ms hoisted. See frame_budget_gate_test.dart.
    Map<Episode, int>? seasonIndexes;
    return SliverList.builder(
      itemCount: visible.length,
      itemBuilder: (context, i) {
        final ep = visible[i];
        final fullIndex = episodeIndexOf(fullIndexes, widget.eps, ep);
        final st = _stateFor(store, ep, fullIndex, widget.resumeAt);
        final epNum =
            ep.number?.toInt() ??
            (_bookmarkedOnly
                ? fullIndex + 1
                : episodeIndexOf(
                        seasonIndexes ??=
                            episodeIdentityIndexes(widget.seasonEps),
                        widget.seasonEps,
                        ep,
                      ) +
                      1);
        final singleMovie = widget.filmMeta != null && widget.eps.length == 1;
        final displayTitle =
            singleMovie && (widget.filmTitle?.isNotEmpty ?? false)
            ? widget.filmTitle!
            : widget.hasMultipleSeasons
            ? cleanTitle(ep.title)
            : ep.title;
        if (widget.isReading) {
          return RepaintBoundary(
            child: ChapterRow(
              ep: ep,
              number: epNum,
              displayTitle: displayTitle,
              coverUrl: widget.coverUrl,
              coverHeaders: widget.coverHeaders,
              isRead: st.watched,
              isInProgress: st.inProgress,
              fraction: st.fraction,
              onTap: () => widget.onOpen(fullIndex),
              onLongPress: widget.onEpisodeMenu == null
                  ? null
                  : () => widget.onEpisodeMenu!(fullIndex),
              onDownload: () => widget.onDownload(ep),
              bookmarked: widget.canBookmarkChapters && _isBookmarked(ep),
              onToggleBookmark: widget.canBookmarkChapters
                  ? () => _toggleBookmark(ep)
                  : null,
              sourceId: widget.sourceId,
              downloadSourceId: widget.downloadSourceId,
            ),
          );
        }
        return RepaintBoundary(
          child: EpisodeRow(
            ep: ep,
            epNum: epNum,
            isMovie: singleMovie,
            displayTitle: displayTitle,
            filler: isFillerEpisode(
              ep,
              widget.fillerEps,
              fallbackNumber: epNum,
            ),
            coverUrl: widget.coverUrl,
            coverHeaders: widget.coverHeaders,
            isWatched: st.watched,
            isInProgress: st.inProgress,
            isResume: st.resume,
            fraction: st.fraction,
            onTap: () => widget.onOpen(fullIndex),
            onLongPress: widget.onEpisodeMenu == null
                ? null
                : () => widget.onEpisodeMenu!(fullIndex),
            onDownload: () => widget.onDownload(ep),
            sourceId: widget.sourceId,
            showId: widget.showId,
            subtitleRow: _subtitleMatrix?.rowFor(ep.url),
            subtitleFavouriteCode: _subtitleVisit.favouriteCode,
          ),
        );
      },
    );
  }

  Widget _buildGrid(
    ResumeStore store,
    List<Episode> visible,
    int offset,
    int total,
    Map<Episode, int> fullIndexes,
  ) {
    // Same lazy hoist as _buildList: one season identity map per build,
    // not one per visible tile.
    Map<Episode, int>? seasonIndexes;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.15,
        ),
        itemCount: visible.length,
        itemBuilder: (context, i) {
          final ep = visible[i];
          final fullIndex = episodeIndexOf(fullIndexes, widget.eps, ep);
          final st = _stateFor(store, ep, fullIndex, widget.resumeAt);
          final epNum =
              ep.number?.toInt() ??
              (_bookmarkedOnly
                  ? fullIndex + 1
                  : episodeIndexOf(
                          seasonIndexes ??=
                              episodeIdentityIndexes(widget.seasonEps),
                          widget.seasonEps,
                          ep,
                        ) +
                        1);
          return EpisodeGridTile(
            number: epNum,
            isWatched: st.watched,
            isInProgress: st.inProgress,
            isResume: st.resume,
            isFiller: ep.filler,
            bookmarked: widget.canBookmarkChapters && _isBookmarked(ep),
            hasFavouriteSubtitle:
                _subtitleMatrix?.rowFor(ep.url)?.hasLanguage(
                  _subtitleVisit.favouriteCode,
                ) ??
                false,
            favouriteSubtitleLabel: detailSubtitleLanguageForCode(
              _subtitleVisit.favouriteCode,
            )?.displayLabel,
            highlight: _highlightEpId == EpisodeId(ep.id),
            fraction: st.fraction,
            available: ep.available,
            onTap: () => widget.onOpen(fullIndex),
            onLongPress: widget.onEpisodeMenu == null
                ? null
                : () => widget.onEpisodeMenu!(fullIndex),
          );
        },
      ),
    );
  }
}
