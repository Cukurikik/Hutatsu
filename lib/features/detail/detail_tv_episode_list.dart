// Episode section of the TV detail page.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/ui/detail_prefs.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/app_toast.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/models/episode_filter.dart';
import 'detail_bulk_mark.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_a11y.dart';
import 'detail_episode_source_matrix.dart';
import 'detail_episode_source_section.dart';
import 'detail_subtitle_matrix.dart';
import 'detail_subtitle_section.dart';
import 'detail_tv_episode_dialog.dart';
import 'detail_tv_backdrop.dart';
import 'detail_tv_hero_widgets.dart';
import 'detail_tv_episode_card.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TV episodes — season, range and Sub / Dub chips above a row of 16:9 episode
// cards. OK plays, a long OK shows the full synopsis. Long seasons use the same
// 50-episode ranges as the phone.
// ─────────────────────────────────────────────────────────────────────────────

/// The TV detail page's episode section: chips for seasons, 50-episode
/// ranges and [extraPills], then the visible episodes as a row of cards.
class TvEpisodeList extends StatefulWidget {
  const TvEpisodeList({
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
    this.onBulkMarked,
    this.trackerProgress,
    this.query = '',
    this.hasScheduledVideos = false,
    this.extraPills = const [],
    this.subtitleKnownTracks = const {},
    this.episodeKnownSources = const {},
    this.subtitleGateInputs,
    this.subtitleCategory = 'sub',
  });

  /// Subtitle tracks already known per episode URL (parent prefetch
  /// captures). Presence of a key means checked.
  final Map<String, List<DetailSubtitleTrackRef>> subtitleKnownTracks;

  /// Resolved stream sources already known per episode URL (parent
  /// prefetch captures), for the episode x source availability matrix.
  final Map<String, List<DetailEpisodeSourceRef>> episodeKnownSources;

  /// Gate facts for the subtitle matrix; null hides it (fail-closed).
  final DetailSubtitleGateInputs? subtitleGateInputs;

  /// Sub/dub cut the known tracks and download sidecars belong to.
  final String subtitleCategory;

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

  /// Highest bulk-marked episode, for the one tracker scrobble.
  final ValueChanged<Episode>? onBulkMarked;

  /// Episode search query (typed in the search dialog). Same matcher as the
  /// phone: title substring or episode number.
  final String query;

  /// Catalogue knows episodes exist but none released yet — show "not yet
  /// aired" instead of "no episodes".
  final bool hasScheduledVideos;

  /// More chips after the season and range chips (Sub / Dub).
  final List<Widget> extraPills;

  @override
  State<TvEpisodeList> createState() => TvEpisodeListState();
}

/// Holds the chosen 50-episode range, opening on the one Play continues in.
class TvEpisodeListState extends State<TvEpisodeList> {
  int _rangeIndex = 0;

  /// Hide finished episodes (partly-watched stay), and the sort order —
  /// starting from the same Behaviour default as the phone list.
  bool _unwatchedOnly = false;
  bool _reverseList = DetailPrefs.reverseEpisodesDefault;

  /// Last bulk mark from this section, undoable from its pill.
  BulkMarkSession? _bulkSession;

  /// Subtitle matrix favourite/filter for this visit, and the matrix
  /// as last built (the filter getter runs outside build).
  final DetailSubtitleVisit _subtitleVisit = DetailSubtitleVisit();
  DetailSubtitleMatrix? _subtitleMatrix;

  void _onSubtitleGateFlip() {
    if (mounted) setState(() {});
  }

  EpisodeSortDirection get _sortDirection => _reverseList
      ? EpisodeSortDirection.descending
      : EpisodeSortDirection.ascending;

  bool _isWatched(Episode ep) {
    final mark = sl<ResumeStore>().get(
      widget.sourceId,
      ShowId(widget.showUrl),
      EpisodeId(ep.id),
    );
    return (mark != null && mark.finished) ||
        (widget.trackerProgress != null &&
            !widget.hasMultipleSeasons &&
            ep.number != null &&
            ep.number!.toInt() <= widget.trackerProgress!);
  }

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

  List<Episode> get _filteredEps {
    var episodes = filterEpisodes(widget.seasonEps, widget.query);
    if (_unwatchedOnly) {
      episodes = filterUnfinished(episodes, _isWatched);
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
    return sortEpisodesSmart(episodes, _sortDirection);
  }

  /// Gate + matrix for this build; mirrors the phone tab.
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

  /// The range holding the episode Play continues from.
  int _initialRange() {
    if (!widget.hasAnyMark || widget.seasonEps.isEmpty) return 0;
    final resumeEp = widget.eps[widget.resumeIndex(widget.eps)];
    final local = _filteredEps.indexOf(resumeEp);
    return episodeRangeIndex(
      local,
      total: _filteredEps.length,
      reversed: _reverseList,
    );
  }

  @override
  void initState() {
    super.initState();
    _rangeIndex = _initialRange();
    // Live incognito/NSFW flips pull the matrix and its filter in
    // the same frame; profile flips rebuild through the parent.
    IncognitoMode.notifier.addListener(_onSubtitleGateFlip);
    PlaybackPrefs.nsfwSwitchChanges.addListener(_onSubtitleGateFlip);
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onSubtitleGateFlip);
    PlaybackPrefs.nsfwSwitchChanges.removeListener(_onSubtitleGateFlip);
    _cards?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TvEpisodeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final titleOrSourceChanged =
        oldWidget.showId != widget.showId ||
        oldWidget.sourceId != widget.sourceId;
    final categoryChanged =
        oldWidget.subtitleCategory != widget.subtitleCategory;
    // Effective (matched) source changed in-page while
    // [widget.sourceId] stayed put: the known tracks belong to a
    // different source now, so the favourite filter resets.
    final effectiveSourceChanged =
        oldWidget.subtitleGateInputs?.effectiveSourceId !=
        widget.subtitleGateInputs?.effectiveSourceId;
    final seasonChanged = oldWidget.currentSeason != widget.currentSeason;
    // One shared reset decision with the phone tab.
    _subtitleVisit.resetFilterForContextChange(
      titleOrSourceChanged: titleOrSourceChanged,
      categoryChanged: categoryChanged,
      effectiveSourceChanged: effectiveSourceChanged,
      seasonChanged: seasonChanged,
    );
    if (titleOrSourceChanged) {
      _bulkSession = null;
      _unwatchedOnly = false;
      _subtitleMatrix = null;
    }
    if (categoryChanged) {
      _rangeIndex = 0;
    }
    if (effectiveSourceChanged) {
      _subtitleMatrix = null;
    }
    if (seasonChanged ||
        oldWidget.query != widget.query ||
        oldWidget.seasonEps.length != widget.seasonEps.length) {
      // A season change also drops the favourite filter: it was
      // chosen against the old season's known rows (handled above;
      // a query/count change alone does not drop it).
      _subtitleMatrix = null;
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
    padding: const EdgeInsetsDirectional.fromSTEB(kTvDetailEdge, 8, 0, 8),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.6),
        fontSize: 13,
      ),
    ),
  );

  /// Mark the whole current season watched. Same guard as the phone:
  /// exact count, scope named, Cancel focused first (AppDialog
  /// destructive), undo pill afterwards. Search/filter state never
  /// widens or narrows the scope silently — it is the season.
  Future<void> _bulkMark() async {
    final targets = bulkMarkTargets(
      widget.seasonEps,
      isReading: false,
      sourceId: widget.sourceId,
      showId: ShowId(widget.showUrl),
    );
    if (targets.isEmpty) {
      showAppToast(context, context.l10n.allEpisodesWatched);
      return;
    }
    final ok = await AppDialog.confirm(
      context,
      title: context.l10n.markAllWatchedQuestion(targets.length),
      message: widget.hasMultipleSeasons
          ? context.l10n.bulkMarkSeasonWarning(widget.currentSeason)
          : context.l10n.bulkMarkListWarning,
      confirmLabel: context.l10n.markAllWatched,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    final session = await applyBulkMark(
      targets,
      isReading: false,
      sourceId: widget.sourceId,
      showId: ShowId(widget.showUrl),
      scope: widget.seasonEps,
    );
    if (!mounted) return;
    setState(() => _bulkSession = session.count == 0 ? null : session);
    // One scrobble, for the highest finished row of the whole season --
    // and none at all when a profile switch aborted the apply.
    final scrobble = session.scrobbleTarget;
    if (scrobble != null) widget.onBulkMarked?.call(scrobble);
    showAppToast(
      context,
      session.aborted
          ? context.l10n.bulkMarkAborted(session.count)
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

  @override
  Widget build(BuildContext context) {
    final eps = widget.eps;
    final subtitleData = _subtitleData();
    final subtitleMatrix = subtitleData?.matrix;
    final filtered = _filteredEps;
    final store = sl<ResumeStore>();
    final total = filtered.length;
    final rangeCount = episodeRangeCount(total);
    final maxRange = rangeCount == 0 ? 0 : rangeCount - 1;
    final rangeIndex = _rangeIndex.clamp(0, maxRange);
    final slice = episodeRangeSlice(rangeIndex, total, reversed: _reverseList);
    final visible = total == 0
        ? filtered
        : filtered.sublist(slice.start, slice.end);
    final resumeAt = widget.hasAnyMark ? widget.resumeIndex(eps) : -1;
    final resumeCard = visible.indexWhere((e) => eps.indexOf(e) == resumeAt);
    final cards = _cardsController(
      EntityId(
        '${widget.currentSeason}|$rangeIndex|${widget.query}'
        '|$_unwatchedOnly|$_reverseList'
        '|${_subtitleVisit.onlyFavourite}:${_subtitleVisit.favouriteCode}',
      ),
      resumeCard <= 0 ? 0 : resumeCard * (kTvEpisodeCardWidth + 14),
    );

    final pills = <Widget>[
      if (widget.hasMultipleSeasons)
        for (final s in widget.seasonSet.toList()..sort())
          TvDetailPill(
            focusKey: ValueKey('tv-season-$s'),
            label: 'Season $s',
            selected: s == widget.currentSeason,
            onTap: () => widget.onSelectSeason(s),
          ),
      if (rangeCount > 1)
        for (var i = 0; i < rangeCount; i++)
          TvDetailPill(
            focusKey: ValueKey('tv-range-$i'),
            label: episodeRangeLabel(
              filtered,
              i,
              reversed: _reverseList,
              fallbackNumber: (e) => widget.seasonEps.indexOf(e) + 1,
            ),
            selected: i == rangeIndex,
            onTap: () => setState(() => _rangeIndex = i),
          ),
      // Sub/Dub stay ahead of the smart pills: they are the primary
      // switch, and the horizontal pill row builds lazily — pushing them
      // past the viewport would unbuild them.
      ...widget.extraPills,
      TvDetailPill(
        focusKey: const ValueKey('tv-unwatched-only'),
        label: context.l10n.unwatchedOnly,
        selected: _unwatchedOnly,
        onTap: () => setState(() {
          _unwatchedOnly = !_unwatchedOnly;
          _rangeIndex = 0;
        }),
      ),
      TvDetailPill(
        focusKey: const ValueKey('tv-sort-direction'),
        label: _reverseList
            ? context.l10n.sortDescending
            : context.l10n.sortAscending,
        selected: _reverseList,
        onTap: () => setState(() {
          _reverseList = !_reverseList;
          if (rangeCount > 0) {
            _rangeIndex = rangeCount - 1 - rangeIndex;
          }
        }),
      ),
      TvDetailPill(
        focusKey: const ValueKey('tv-bulk-mark'),
        label: context.l10n.markAllWatched,
        selected: false,
        onTap: _bulkMark,
      ),
      if (_bulkSession != null)
        TvDetailPill(
          focusKey: const ValueKey('tv-undo-bulk-mark'),
          label: context.l10n.undoBulkMark,
          selected: false,
          onTap: _undoBulkMark,
        ),
    ];

    final Widget body;
    if (widget.seasonEps.isEmpty) {
      body = _message(
        widget.hasScheduledVideos
            ? context.l10n.episodesNotYetAired
            : context.l10n.noEpisodesAvailableFromThisSource,
      );
    } else if (filtered.isEmpty) {
      body = _message(
        _subtitleVisit.onlyFavourite && subtitleMatrix != null
            ? context.l10n.detailSubtitleNoFavouriteEpisodes(
                detailSubtitleLanguageLabel(
                  context,
                  detailSubtitleLanguageForCode(
                        _subtitleVisit.favouriteCode,
                      ) ??
                      const DetailSubtitleLanguage(code: 'unknown'),
                ),
              )
            : _unwatchedOnly
            ? context.l10n.allEpisodesWatched
            : context.l10n.noEpisodesMatchYourSearch,
      );
    } else {
      body = SizedBox(
        height: kTvEpisodeCardWidth * 9 / 16 + 16,
        child: ListView.separated(
          key: ValueKey(_cardsFor),
          controller: cards,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: const EdgeInsetsDirectional.only(
            start: kTvDetailEdge,
            end: kTvDetailEdge * 2,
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
            // plus known subtitle languages when the matrix has them.
            final subtitleRow = subtitleMatrix?.rowFor(ep.url);
            final subtitleLabel = subtitleRow == null || !subtitleRow.known
                ? null
                : subtitleRow.knownNone
                ? context.l10n.detailSubtitleNoneKnown
                : subtitleRow.languages
                      .map((l) => detailSubtitleLanguageLabel(context, l))
                      .join(', ');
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
              focusScrollEdgeMargin: kTvDetailRowEdge,
              focusScrollAlignment: kTvDetailRowAlignment,
              focusScrollCurve: Curves.easeOutCubic,
              focusScrollDuration: const Duration(milliseconds: 380),
              onTap: () => widget.onOpen(fullIndex),
              onLongPress: () => showTvEpisodeDescriptionDialog(
                context,
                ep: ep,
                epNum: epNum,
                displayTitle: displayTitle,
              ),
              semanticLabel: subtitleLabel == null
                  ? heading
                  : '$heading, $subtitleLabel',
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: TvDetailEpisodeCard(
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
                    subtitleLabel: subtitleLabel,
                    hasFavouriteSubtitle:
                        subtitleRow?.hasLanguage(
                          _subtitleVisit.favouriteCode,
                        ) ??
                        false,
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
        if (subtitleMatrix != null)
          DetailSubtitleSection(
            matrix: subtitleMatrix,
            onlyFavourite: _subtitleVisit.onlyFavourite,
            isTv: true,
            onSelectFavourite: (code) => _subtitleVisit
                .setFavourite(
                  code,
                  stillActive: () => mounted,
                  gateStillOpen: () =>
                      detailSubtitleGateStillOpen(widget.subtitleGateInputs),
                  onChanged: () {
                    if (!mounted) return;
                    setState(() => _rangeIndex = 0);
                  },
                )
                .ignore(),
            onToggleOnlyFavourite: () => setState(() {
              _subtitleVisit.onlyFavourite = !_subtitleVisit.onlyFavourite;
              _rangeIndex = 0;
            }),
          ),
        if (subtitleData?.sourceMatrix != null)
          DetailEpisodeSourceSection(
            matrix: subtitleData!.sourceMatrix!,
            episodes: widget.seasonEps,
            isTv: true,
          ),
        // The section pills above already say "Episodes".
        if (pills.isNotEmpty)
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsetsDirectional.only(
                start: kTvDetailEdge,
                end: kTvDetailEdge * 2,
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
