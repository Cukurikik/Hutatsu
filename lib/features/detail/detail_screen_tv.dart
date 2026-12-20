// TV detail page (see banner below). Split from detail_screen.dart's
// library in the TV-detail god-file round; behaviour unchanged.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/analytics/detail_funnel.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/watch_status.dart';
import '../../core/playback/list_status_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/watch_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/tv/tv_keys.dart';
import '../../core/tv/tv_smooth_scroll.dart';
import '../../core/ui/states.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_handoff_wiring.dart';
import 'detail_hero_meta.dart';
import 'detail_media_gallery.dart';
import 'detail_prefetch.dart';
import 'detail_episode_source_matrix.dart';
import 'detail_subtitle_matrix.dart';

import 'detail_tv_stage.dart';
import 'detail_tv_backdrop.dart';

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
    this.onDetailPrefetch,
    this.onPrefetchCancel,
    this.initialTab = 0,
    this.initialSeason = 1,
    this.initialCategory,
    this.initialEpisodeId,
    this.initialEpisodeNumber,
    this.subtitleKnownTracks = const {},
    this.episodeKnownSources = const {},
  });
  final MediaItem item;

  /// Subtitle tracks the parent screen's prefetch already resolved,
  /// per episode URL, for the subtitle-language matrix.
  final Map<String, List<DetailSubtitleTrackRef>> subtitleKnownTracks;

  /// Resolved stream sources the parent screen's prefetch already
  /// resolved, per episode URL, for the episode x source matrix.
  final Map<String, List<DetailEpisodeSourceRef>> episodeKnownSources;

  /// Predictive-prefetch request sink owned by the parent screen, which
  /// holds the gate and cancel token for the whole Detail visit.
  final ValueChanged<DetailPrefetchRequest>? onDetailPrefetch;

  /// Cancels the parent's prefetch plan (cache included) when this
  /// page turns Kids-blocked on detail/badge evidence the parent
  /// could not see from the item alone.
  final VoidCallback? onPrefetchCancel;

  /// Cross-device handoff restore position. Phone tab 1
  /// (Episodes/Chapters) maps to the TV episodes section;
  /// season/category/episode ride the cubit seed and the
  /// publish below.
  final int initialTab;
  final int initialSeason;
  final String? initialCategory;
  final String? initialEpisodeId;

  /// Exact-episode deep link number (see DetailRouteArgs).
  /// TV opens on the link's season; per-episode focus
  /// restore on TV is the handoff round's seam, not this one.
  final double? initialEpisodeNumber;

  @override
  State<DetailScreenTv> createState() => DetailScreenTvState();
}

class DetailScreenTvState extends State<DetailScreenTv> {
  /// Forwarded so the extension libraries (stage / playback / actions) can
  /// call it; identical to [State.setState].
  @override
  void setState(VoidCallback fn) => super.setState(fn);

  // Episode search. The query is typed in a DIALOG (opened from the left-pane
  // button) rather than an inline TextField: a focused TextField eats the
  // D-pad arrows for cursor movement, so an inline field TRAPS focus — the
  // tester literally needed a mouse to escape it. A dialog auto-opens the
  // leanback keyboard, applies on Done/submit, and hands focus back cleanly.
  String epQuery = '';

  DetailState? lastDetailState;
  Episode? handoffEpisode;

  /// Publishes this Detail position for the viewer's other
  /// device over C5 sync (fail-closed in the service). TV
  /// section 0 is Episodes, spelled as phone tab 1.
  void publishHandoff({Episode? episode}) {
    if (episode != null) handoffEpisode = episode;
    final state = lastDetailState;
    publishDetailHandoff(
      item: widget.item,
      detailIsAdult: state?.detail?.isAdult ?? false,
      tab: sectionIndex == 0 ? 1 : 0,
      season: state?.selectedSeason ?? widget.initialSeason,
      category: state?.category ?? widget.initialCategory ?? 'sub',
      scrollFraction: 0,
      episode: handoffEpisode,
    );
  }

  void funnel(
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

  DetailFunnelAttempt funnelAttempt(
    DetailFunnelAction action,
    MediaDetail detail,
    DetailFunnelOrigin origin,
  ) => DetailFunnelAttempt(
    action: action,
    type: detail.type,
    surface: DetailFunnelSurface.tv,
    origin: origin,
  );

  // Filler episode numbers (from Tenrai by MAL id), for the "FILLER" badge —
  // mirrors phone [_DetailViewState._fillerEps].
  Set<int> fillerEps = const {};
  int? fillerForMal;

  // ── My List / status ──────────────────────────────────────────────────────
  final MyListStore myList = sl<MyListStore>();
  final ListStatusStore listStatus = sl<ListStatusStore>();
  late WatchStatus? status;
  late bool inMyList;

  /// Which section the pills below the first screen show (0 = episodes,
  /// then cast and relations when the title has them).
  int sectionIndex = 0;

  /// Whether the personal section was open/selected at the last
  /// build. When its gate closes while it is selected, the section
  /// list shrinks and the AnimatedSwitcher would otherwise fade
  /// the private notes out over 300 ms; that switch is cut to an
  /// instant swap instead.
  bool personalGateWasOpen = false;
  bool personalSectionWasSelected = false;

  /// The first screen as last built, and what it was built from. When cast
  /// or relations arrive the page rebuilds; if nothing the first screen
  /// shows has changed, this same widget is reused and its part of the
  /// tree is skipped instead of being built again.
  Widget? heroCache;
  List<Object?>? heroCacheInputs;

  /// Keeps the backdrop the same widget from the loading screen into the
  /// loaded page, so its art doesn't load or fade in twice.
  final GlobalKey backdropKey = GlobalKey(debugLabel: 'tv-detail-backdrop');

  /// Scrolls the whole page; the backdrop darkens as it moves down. Moves
  /// keep their speed when a new press arrives, so fast Up / Down glides.
  final ScrollController page = TvSmoothScrollController();

  /// Focus area of the first screen (actions, source match line).
  final FocusScopeNode heroScope = FocusScopeNode(
    debugLabel: 'tv-detail-hero',
  );

  /// Focus area of the rows below (episodes, cast, related).
  final FocusScopeNode rowsScope = FocusScopeNode(
    debugLabel: 'tv-detail-rows',
  );

  /// Focus of the Details section at the bottom of the page.
  final FocusNode detailsFocus = FocusNode(debugLabel: 'tv-detail-details');

  /// "Show more" under the synopsis: moves focus to the Details section,
  /// which scrolls the page down to the full text.
  void showDetails() => detailsFocus.requestFocus();

  /// The card in the open section (episodes, cast, relations) that last had
  /// focus, so Up from Details goes back to it.
  FocusNode? lastSectionFocus;

  /// Wraps the open section's cards, to tell when focus is among them.
  final FocusNode sectionBody = FocusNode(
    debugLabel: 'tv-detail-section-body',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Remembers each card focused inside the open section.
  void trackSectionFocus() {
    final pf = FocusManager.instance.primaryFocus;
    if (pf != null && pf.ancestors.contains(sectionBody)) {
      lastSectionFocus = pf;
    }
  }

  /// Up from the top of Details: back to the card focus came from.
  bool upFromDetails() {
    final node = lastSectionFocus;
    if (node == null || node.context == null || !node.canRequestFocus) {
      return false;
    }
    node.requestFocus();
    return true;
  }

  /// In the first screen: Left / Right stay among its buttons (they used to
  /// jump to a row below when nothing was beside them) and Down past the
  /// last button enters the rows where focus last was.
  KeyEventResult onHeroKey(FocusNode _, KeyEvent event) {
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
        (rowsScope.focusedChild ??
                rowsScope.traversalDescendants
                    .where((n) => n.canRequestFocus)
                    .firstOrNull)
            ?.requestFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// In the rows: Left / Right stay within their row (they used to jump
  /// diagonally past the cards below, e.g. Right from the last section
  /// pill landed on Details), Down goes to the nearest row below, Up
  /// into the pill row returns to the selected section's pill, and Up
  /// from the top row goes back to the button in the first screen that
  /// had focus (Play when the page opened).
  KeyEventResult onRowsKey(FocusNode _, KeyEvent event) {
    if (!event.isDownOrRepeat) {
      return KeyEventResult.ignored;
    }
    final from = FocusManager.instance.primaryFocus;
    final direction = event.direction;
    if (direction == TraversalDirection.left ||
        direction == TraversalDirection.right) {
      // Directional traversal is scope-wide, so it can still pick a
      // target in another row (the wide Details section below). Pick
      // the nearest focusable in the same row ourselves instead; at
      // the row's end focus stays put.
      if (from != null) {
        final right = direction == TraversalDirection.right;
        final row = rowsScope.traversalDescendants.where(
          (n) =>
              n.canRequestFocus &&
              n != from &&
              n.rect.top < from.rect.bottom &&
              n.rect.bottom > from.rect.top &&
              (right
                  ? n.rect.center.dx > from.rect.center.dx
                  : n.rect.center.dx < from.rect.center.dx),
        );
        FocusNode? best;
        for (final n in row) {
          if (best == null ||
              (n.rect.center.dx - from.rect.center.dx).abs() <
                  (best.rect.center.dx - from.rect.center.dx).abs()) {
            best = n;
          }
        }
        best?.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (direction == TraversalDirection.down) {
      // Directional traversal prefers candidates overlapping this
      // node's x-range, so Down from the Relations pill (which no
      // related card sits under) skipped the cards and landed on the
      // wide Details section. Go to the nearest row below instead,
      // nearest card in that row.
      if (from != null) {
        final below = rowsScope.traversalDescendants.where(
          (n) => n.canRequestFocus && n != from && n.rect.top >= from.rect.bottom - 1,
        );
        FocusNode? best;
        for (final n in below) {
          if (best == null ||
              n.rect.top < best.rect.top - 8 ||
              (n.rect.top <= best.rect.top + 8 &&
                  (n.rect.center.dx - from.rect.center.dx).abs() <
                      (best.rect.center.dx - from.rect.center.dx).abs())) {
            best = n;
          }
        }
        best?.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (direction != TraversalDirection.up) {
      return KeyEventResult.ignored;
    }
    // Up into the section-pill row returns to the selected section's
    // pill: directional traversal would land on whichever pill
    // overlaps the card's x-range and switch the section away.
    if (from != null) {
      final above = rowsScope.traversalDescendants.where(
        (n) => n.canRequestFocus && n != from && n.rect.bottom <= from.rect.top + 1,
      );
      FocusNode? nearest;
      for (final n in above) {
        if (nearest == null || n.rect.bottom > nearest.rect.bottom) {
          nearest = n;
        }
      }
      if (nearest != null) {
        final row = above.where(
          (n) => n.rect.bottom >= nearest!.rect.bottom - 8,
        );
        String? keyOf(FocusNode n) {
          // The pill's key sits on its TvFocusable, an ancestor of the
          // focus node's own element.
          String? found;
          n.context?.visitAncestorElements((e) {
            final key = e.widget.key;
            if (key is ValueKey<String>) {
              found = key.value;
              return false;
            }
            return true;
          });
          return found;
        }

        if (row.any(
          (n) => (keyOf(n) ?? '').startsWith('tv-detail-section-'),
        )) {
          for (final n in row) {
            if (keyOf(n) == 'tv-detail-section-$sectionIndex') {
              n.requestFocus();
              return KeyEventResult.handled;
            }
          }
        }
      }
    }
    if (from != null && !from.focusInDirection(TraversalDirection.up)) {
      (heroScope.focusedChild ??
              heroScope.traversalDescendants
                  .where((n) => n.canRequestFocus)
                  .firstOrNull)
          ?.requestFocus();
    }
    return KeyEventResult.handled;
  }

  /// Swallows remote Back KeyUp so it cannot land on Home and re-open this
  /// title (same leak class as [TvExoPlayerScreen]'s deferred back handling).
  bool backKeyConsumed = false;

  KeyEventResult onRootBackKey(FocusNode _, KeyEvent event) {
    if (!event.isBack) {
      return KeyEventResult.ignored;
    }
    if (event.isDown) {
      backKeyConsumed = false;
      return KeyEventResult.handled;
    }
    if (event.isUp) {
      if (!backKeyConsumed) {
        backKeyConsumed = true;
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  /// Cast/relations gate flips (incognito, adult-metadata toggle, profile
  /// switch) rebuild the page so adult rows hide/show live, like phone.
  late final Listenable gateChanges = detailSensitiveMediaGateChanges();

  void onGateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    gateChanges.addListener(onGateChanged);
    FocusManager.instance.addListener(trackSectionFocus);
    status = listStatus.statusOf(widget.item);
    inMyList = status != null || myList.contains(widget.item);
    if (sl.isRegistered<DiscordRpc>()) {
      sl<DiscordRpc>().setBrowsing(
        title: widget.item.title,
        posterUrl: widget.item.cover,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) publishHandoff();
    });
  }

  @override
  void dispose() {
    publishHandoff();
    gateChanges.removeListener(onGateChanged);
    if (sl.isRegistered<DiscordRpc>()) sl<DiscordRpc>().setBrowsing();
    page.dispose();
    heroScope.dispose();
    rowsScope.dispose();
    detailsFocus.dispose();
    FocusManager.instance.removeListener(trackSectionFocus);
    sectionBody.dispose();
    super.dispose();
  }

  /// The newest watch-history entry for this show. Resume marks are keyed by
  /// this exact entry and episode id, so a show watched from another My List
  /// entry, another source or the other audio version has none here; the
  /// history still knows where the viewer stopped.
  HistoryEntry? history;

  /// Whether [history] was saved by this very entry (same source + show).
  bool historySameEntry = false;

  /// The MAL id [history] was looked up for, and whether it must be read
  /// again (a play just ended). Reading the history walks every row, so it
  /// is done once, not on every rebuild.
  MalId? historyMalId;
  bool historyStale = true;

  bool stremioSheetOpen = false;

  // Tracker-driven episode grey-out (mirrors the phone view).
  int? trackerProgress;
  bool trackerFetchStarted = false;

  /// Whether any connected tracker has this title on a list — drives the
  /// Tracking action's icon. Mirrors the phone view.
  bool tracked = false;

  @override
  Widget build(BuildContext context) => detailProfileAware(buildTv);

  Widget buildTv(BuildContext context) {
    return BlocListener<DetailCubit, DetailState>(
      // Detail funnel entry stage (TV): see the phone screen.
      listenWhen: (prev, curr) =>
          prev is DetailLoadingState && curr is! DetailLoadingState,
      listener: (context, state) {
        DetailFunnel.recordDetail(
          action: DetailFunnelAction.view,
          outcome: state is DetailContentState
              ? DetailFunnelOutcome.success
              : DetailFunnelOutcome.failure,
          type: state.detail?.type ?? widget.item.type,
          surface: DetailFunnelSurface.tv,
          origin: DetailFunnelOrigin.detail,
        );
      },
      child: BlocBuilder<DetailCubit, DetailState>(
      builder: (context, state) {
        lastDetailState = state;
        final kidsClass = detailKidsClassification(
          isKids: detailIsKidsProfile(),
          itemIsAdult: widget.item.isAdult,
          detailIsAdult: state.detail?.isAdult ?? false,
          genres: [
            ...widget.item.genres,
            ...?state.detail?.genres,
          ],
          ageRating: state.badges?.ageRating,
        );
        if (kidsClass == DetailKidsClassification.blocked ||
            (kidsClass == DetailKidsClassification.unknown &&
                state is DetailFailureState)) {
          widget.onPrefetchCancel?.call();
          return const DetailKidsBlocked();
        }
        if (kidsClass == DetailKidsClassification.unknown &&
            state is DetailLoadingState) {
          // No art, no title until the detail proves the title safe.
          return Scaffold(
            backgroundColor: AppColors.bg,
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (state is DetailLoadingState) {
          // The title's art, logo and a small spinner while the page loads,
          // instead of a black screen. The backdrop keeps its key, so it
          // carries straight on into the loaded page without fading again.
          final item = widget.item;
          return Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                TvDetailBackdrop(
                  key: backdropKey,
                  item: item,
                  banner: item.banner,
                  cover: ImageUrl(item.cover ?? ''),
                  headers: item.coverHeaders,
                  scroll: page,
                ),
                Positioned(
                  left: kTvDetailEdge,
                  bottom: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TvDetailTitle(item: item, title: item.title),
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
        if (state is DetailFailureState) {
          return Scaffold(
            backgroundColor: AppColors.bg,
            body: EmptyState(
              icon: Icons.error_outline,
              message: context.l10n.failedToLoadThisTitle,
            ),
          );
        }
        return buildStage(
          context,
          state,
          (state as DetailContentState).detail,
        );
      },
      ),
    );
  }

}
