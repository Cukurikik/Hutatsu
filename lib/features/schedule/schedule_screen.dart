import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/lifecycle/disposable_scope.dart';
import '../../core/playback/my_list.dart';
import '../../core/schedule/ics_export.dart';
import '../../core/schedule/airing_service.dart';
import '../../core/schedule/calendar_day.dart';
import '../../core/schedule/coming_soon_service.dart';
import '../../core/schedule/schedule_models.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'schedule_calendar.dart';
import 'schedule_calendar_gate_live.dart';
import 'schedule_calendar_view.dart';
import 'schedule_cubit.dart';
import 'schedule_ics_export.dart';
import 'schedule_screen_tv.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The Schedule tab: a monthly/weekly anime airing calendar + upcoming
/// movies/TV. Self-contained (creates its own ScheduleCubit) so it can sit
/// directly in the shell page list.
class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ScheduleCubit(
        sl<AiringService>(),
        sl<ComingSoonService>(),
        sl<MyListStore>(),
        trackerHub: sl.isRegistered<TrackerHub>() ? sl<TrackerHub>() : null,
      )..load(),
      child: sl<AppMode>().isTv
          ? const ScheduleScreenTv()
          : const ScheduleBody(),
    );
  }
}

/// Search the user's sources for [title]. The fallback for a row we can't
/// identify — see [openCanonical], which is the normal path now.
void openTitle(BuildContext context, String title) {
  Navigator.of(context).pushSearch<void>(SearchRouteArgs(initialQuery: title));
}

/// Open a schedule row's Detail directly.
///
/// Every row used to bounce through Search, because the schedule was metadata
/// with no url of its own. It isn't any more: the calendar carries TMDB ids
/// and AniList carries MAL ids, which is exactly what a `zm://` url is made
/// of — so the row can go straight to the title. [CatalogueRouter] picks the
/// metadata repository off the url itself, so this works whether or not Z
/// Mode is on.
///
/// Falls back to [openTitle] when there is no id, which is the case for a
/// minority of AniList airings.
void openCanonical(
  BuildContext context, {
  required ZKind kind,
  required EntityId? id,
  required String title,
  ImageUrl? coverUrl,
}) {
  if (id == null || id.isEmpty) {
    openTitle(context, title);
    return;
  }
  final c = ZCanonical(kind, id);
  Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: MediaItem(
        id: c.id,
        title: title,
        url: WebUrl(ZmodeIds.showUrl(c)),
        // Matches what TmdbCatalogue/AniListCatalogue stamp on their own
        // items, so a row opened from here is the same shape as one opened
        // from Home rather than a lookalike.
        type: switch (kind) {
          ZKind.manga => ProviderType.manga,
          ZKind.novel => ProviderType.novel,
          ZKind.movie || ZKind.tv => ProviderType.movie,
          ZKind.anime => ProviderType.anime,
        },
        sourceId: ZmodeIds.sourceId,
        cover: coverUrl,
      )));
}

// ── formatting helpers ───────────────────────────────────────────────────────

/// Live-green accent for "airing now" — not part of the app palette (which is
/// coral-only), scoped to the Schedule screen.
const Color _live = AppColors.success;

DateTime _dayOf(DateTime d) => localDay(d);

/// First column of the phone week strip. The loaded schedule covers
/// exactly today..today+6, so the strip must start on today's weekday:
/// with table_calendar's Sunday default, the tail of that range falls
/// on the next calendar page (on a Saturday even tomorrow does), where
/// its count marker is not rendered and the day cannot be tapped.
/// [DateTime.weekday] is Monday=1..Sunday=7 and [StartingDayOfWeek]
/// is declared in that same order.
@visibleForTesting
StartingDayOfWeek scheduleWeekStart(DateTime today) =>
    StartingDayOfWeek.values[today.weekday - 1];

/// Last day of the loaded schedule: local midnight of the sixth
/// calendar day after [today] (the strip covers today..today+6).
/// Calendar arithmetic, not `today.add(Duration(days: 6))`: across a
/// fall-back DST transition that 144-hour span lands at 23:00 on
/// day +5, so day +6 fell outside the TableCalendar range/clamp and
/// vanished from the strip; across spring-forward it lands at 01:00
/// on day +6, off the midnight key the grouped counts use.
@visibleForTesting
DateTime scheduleLastDay(DateTime today) => addCalendarDays(today, 6);

/// "6:30" + separate "PM" — split so the rail can stack them.
({String hm, String ap}) _timeParts(DateTime d, String locale) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  final ap = DateFormat('a', locale).format(d);
  return (hm: '$h:$m', ap: ap);
}

String _monthDay(DateTime d, String locale) =>
    DateFormat.yMMMd(locale).format(d);

String _selectedHeader(
  AppLocalizations l10n,
  String locale,
  DateTime day,
  DateTime today,
) {
  if (day == today) return l10n.relativeToday;
  if (day == addCalendarDays(today, 1)) return l10n.relativeTomorrow;
  return DateFormat('EEE, MMM d', locale).format(day);
}

/// Time-of-day slot label for grouping the timeline.
String _slotLabel(AppLocalizations l10n, int hour) {
  if (hour < 5 || hour >= 21) return l10n.scheduleSlotLateNight;
  if (hour < 12) return l10n.scheduleSlotMorning;
  if (hour < 17) return l10n.scheduleSlotAfternoon;
  return l10n.scheduleSlotEvening;
}

/// Countdown/live status for an episode. `live` = aired within the last 30 min.
({String text, bool live}) _airStatus(
  AppLocalizations l10n,
  DateTime airs,
  DateTime now,
) {
  final diff = airs.difference(now);
  if (diff.isNegative) {
    if (now.difference(airs) < const Duration(minutes: 30)) {
      return (text: l10n.scheduleLive, live: true);
    }
    return (text: l10n.scheduleAired, live: false);
  }
  if (diff.inMinutes < 60) return (text: '${diff.inMinutes}m', live: false);
  if (diff.inHours < 24) {
    return (text: '${diff.inHours}h ${diff.inMinutes % 60}m', live: false);
  }
  return (text: '${diff.inDays}d ${diff.inHours % 24}h', live: false);
}

// ── screen body ──────────────────────────────────────────────────────────────

class ScheduleBody extends StatefulWidget {
  const ScheduleBody({
    super.key,
    this.onExportIcs,
    this.icsGate,
    this.identityLoadedOverride,
    this.isKidsOverride,
    this.incognitoOverride,
    this.allowAdultOverride,
    this.calendarGateOverride,
  });

  /// Test seam: receives the built calendar instead of the share sheet.
  final void Function(String ics)? onExportIcs;

  /// Test seam: gate inputs; production reads the live profile/incognito.
  final IcsGateInputs Function()? icsGate;
  final bool? identityLoadedOverride;
  final bool? isKidsOverride;
  final bool? incognitoOverride;
  final bool? allowAdultOverride;
  final ScheduleCalendarGate? calendarGateOverride;
  @override
  State<ScheduleBody> createState() => _ScheduleBodyState();
}

class _ScheduleBodyState extends State<ScheduleBody>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// Tab controller and countdown timer, released in the exact
  /// sequence the hand-written dispose used (FIFO).
  final _scope = DisposableScope(order: DisposableOrder.fifo);

  /// Calendar export, shared with the TV Schedule screen so the
  /// fail-closed gate is the same code on both.
  /// A fresh value each read: the action is stateless, and the test
  /// seams must follow the widget if it is rebuilt with new overrides.
  ScheduleIcsExport get _icsExport => ScheduleIcsExport(
        onExportIcs: widget.onExportIcs,
        identityLoadedOverride:
            widget.identityLoadedOverride ?? widget.icsGate?.call().identityLoaded,
        isKidsOverride: widget.isKidsOverride ?? widget.icsGate?.call().isKids,
        incognitoOverride:
            widget.incognitoOverride ?? widget.icsGate?.call().incognito,
        allowAdultOverride: widget.allowAdultOverride,
      );

  int get _tab => _tabs.index;

  @override
  void initState() {
    super.initState();
    // Open on the tab for the kind you were browsing: Schedule is reached from
    // the Home card now, and arriving on Anime after tapping it from a
    // Movies/TV Home meant a tab switch every single time.
    _tabs =
        TabController(
          length: 2,
          vsync: this,
          initialIndex: ZModePrefs.streamKind == StreamKind.movie ? 1 : 0,
        )..addListener(() {
          if (mounted) {
            setState(() {}); // header (filter / busy state) follows the tab
          }
        });
    _scope.addDisposable(() => _tabs.dispose());
    // Re-render every 30s so countdowns/“LIVE” stay current. Cancelled in
    // dispose, so no timer leaks in tests.
    // Owned by the scope from here; no field needs to hold it.
    _scope.addTimer(
      Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      }),
    );
    // The export gate is live: toggling incognito or switching to a
    // Kids profile while this screen is open closes exporting at once.
    _icsExport.addGateListener(_onGateChanged);
  }

  void _onGateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _icsExport.removeGateListener(_onGateChanged);
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = _dayOf(DateTime.now());
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: BlocBuilder<ScheduleCubit, ScheduleState>(
          builder: (context, state) {
            final cubit = context.read<ScheduleCubit>();
            final selected = state.selectedDay ?? today;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(context, state, cubit),
                _tabRow(context, state, cubit),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: ScheduleViewToggle(
                    mode: state.viewMode,
                    onChanged: cubit.setViewMode,
                  ),
                ),
                // Siklus81: partial airing (a rest page failed
                // and was dropped) must not look like a
                // complete week — banner above both views.
                if (state.partialAiring)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Container(
                        key: const ValueKey('schedule-partial-airing'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              size: 18,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.l10n.schedulePartialAiring,
                                style: AppText.caption.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (state.viewMode == ScheduleViewMode.calendar)
                  Expanded(
                    child: ScheduleCalendarGateBuilder(
                      gateOverride: widget.calendarGateOverride,
                      builder: (context, gate) => ScheduleCalendarView(
                        state: state,
                        gate: gate,
                        onShiftWeek: cubit.shiftCalendarWeek,
                        onCurrentWeek: cubit.goToCurrentCalendarWeek,
                        onRetry: cubit.retryCalendarWeek,
                        onEntryTap: (e) => openCanonical(
                          context,
                          kind: ZKind.anime,
                          id: EntityId.fromNullable(
                            e.malId == null ? null : 'mal:${e.malId}',
                          ),
                          title: e.title,
                          coverUrl: e.coverUrl,
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: TabBarView(
                    controller: _tabs,
                    children: [
                      _page(
                        context,
                        state,
                        cubit,
                        today,
                        selected,
                        forMovies: false,
                      ),
                      _page(
                        context,
                        state,
                        cubit,
                        today,
                        selected,
                        forMovies: true,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // Pushed from the lists hub and from Search on phone (no back affordance
  // before — the header was title-only); a no-op arrow on the TV rail tab
  // would be dead, so it only shows when there is something to pop.
  Widget _header(
    BuildContext context,
    ScheduleState state,
    ScheduleCubit cubit,
  ) {
    final canPop = Navigator.of(context).canPop();
    return Padding(
      padding: EdgeInsets.fromLTRB(canPop ? 4 : 16, 10, 12, 6),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded),
              color: AppColors.textPrimary,
            ),
          Expanded(
            child: Text(context.l10n.schedule, style: AppText.largeTitle),
          ),
          if (_tab == 0)
            IconButton(
              key: const ValueKey('schedule-export-ics'),
              tooltip: context.l10n.scheduleExportIcs,
              onPressed: () => _icsExport.run(context, state),
              icon: const Icon(Icons.calendar_month_rounded),
              color: _icsExport.gateClosed(state)
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
            ),
          // Anime-list filter only applies to the anime tab; slide it in/out.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => SizeTransition(
              axis: Axis.horizontal,
              sizeFactor: a,
              child: FadeTransition(opacity: a, child: c),
            ),
            child: _tab == 0
                ? _scheduleFilterMenu(context, state, cubit)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _scheduleFilterMenu(
    BuildContext context,
    ScheduleState state,
    ScheduleCubit cubit,
  ) {
    final selectedName = state.myListOnly
        ? context.l10n.myList
        : state.trackerFilterName == null
        ? context.l10n.all
        : _trackerLabel(state.trackerFilterName!);
    final selected = state.activeFollowed != null;
    final loading =
        state.trackerFilterName != null &&
        state.loadingTrackerName == state.trackerFilterName;

    return MenuAnchor(
      key: const ValueKey('schedule-filter-source'),
      animated: true,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomEnd,
        backgroundColor: WidgetStatePropertyAll(AppColors.surface2),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(
          Colors.black.withValues(alpha: 0.4),
        ),
        elevation: const WidgetStatePropertyAll(4),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 8),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(180, 0)),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AppColors.hairline),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      menuChildren: [
        _scheduleFilterItem(
          key: 'all',
          label: context.l10n.all,
          isSelected: state.activeFollowed == null,
          onPressed: cubit.selectAllAirings,
        ),
        _scheduleFilterItem(
          key: 'my-list',
          label: context.l10n.myList,
          isSelected: state.myListOnly,
          onPressed: cubit.selectMyListFilter,
        ),
        if (state.connectedTrackerNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Divider(color: AppColors.hairline, height: 9),
          ),
        for (final trackerName in state.connectedTrackerNames)
          _scheduleFilterItem(
            key: trackerName,
            label: _trackerLabel(trackerName),
            isSelected: state.trackerFilterName == trackerName,
            onPressed: () {
              cubit.selectTrackerFilter(trackerName);
            },
          ),
      ],
      builder: (context, controller, _) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.14)
                : AppColors.surface2,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? AppColors.accent.withValues(alpha: 0.4)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                state.myListOnly
                    ? Icons.bookmark_rounded
                    : Icons.filter_list_rounded,
                size: 16,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                selectedName,
                style: AppText.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.accent : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              if (loading)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: AppColors.accent,
                  ),
                )
              else
                Icon(
                  controller.isOpen
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 17,
                  color: selected ? AppColors.accent : AppColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  MenuItemButton _scheduleFilterItem({
    required String key,
    required String label,
    required bool isSelected,
    required VoidCallback onPressed,
  }) => MenuItemButton(
    key: ValueKey('schedule-filter-option-$key'),
    onPressed: onPressed,
    style: ButtonStyle(
      foregroundColor: WidgetStatePropertyAll(
        isSelected ? AppColors.accent : AppColors.textPrimary,
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
    ),
    leadingIcon: SizedBox(
      key: ValueKey('schedule-filter-leading-$key'),
      width: 24,
      height: 24,
      child: isSelected
          ? Icon(Icons.check_rounded, color: AppColors.accent, size: 18)
          : null,
    ),
    child: Text(label),
  );

  String _trackerLabel(String name) => switch (name) {
    'MyAnimeList' => 'MAL',
    _ => name,
  };

  // ── Anime/Movies TabBar (animated sliding underline) ──
  Widget _tabRow(
    BuildContext context,
    ScheduleState state,
    ScheduleCubit cubit,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: EdgeInsets.zero,
              labelPadding: const EdgeInsetsDirectional.only(end: 24),
              // .label → the bar matches the word width exactly (no padding
              // gap). Thin height.
              indicatorSize: TabBarIndicatorSize.label,
              indicator: UnderlineTabIndicator(
                borderSide: BorderSide(width: 3, color: AppColors.accent),
                borderRadius: BorderRadius.all(Radius.circular(3)),
                insets: EdgeInsets.only(bottom: 2),
              ),
              dividerColor: Colors.transparent,
              labelColor: AppColors.textPrimary,
              unselectedLabelColor: AppColors.textTertiary,
              labelStyle: AppText.headline.copyWith(fontSize: 14),
              unselectedLabelStyle: AppText.headline.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                Tab(text: context.l10n.anime),
                Tab(text: context.l10n.moviesTV),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── one tab page: day selector + day content ──
  Widget _page(
    BuildContext context,
    ScheduleState state,
    ScheduleCubit cubit,
    DateTime today,
    DateTime selected, {
    required bool forMovies,
  }) {
    final counts = forMovies ? _soonDayCounts(state) : _animeByDay(state);
    // The day strip is pinned and only the CONTENT scrolls. It used to be the
    // first child of one big ListView whose second child was a Column holding
    // every row for the day — and a Movies day is ~330 rows (see
    // groupSoonByLocalDay), so all 330 cards and their images were built,
    // laid out and measured by AnimatedSize before a single frame, then again
    // on every 30s countdown tick. Pinning the strip lets the rows live in a
    // lazy builder, and keeps the day picker on screen through a long day.
    return Column(
      children: [
        _weekTabs(context, cubit, today, selected, counts),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surface,
            onRefresh: cubit.refresh,
            // Day content: fade + vertical slide on day / filter change.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.06),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(
                key: ValueKey(
                  'day-$forMovies-'
                  '${selected.millisecondsSinceEpoch}-${state.myListOnly}-'
                  '${state.trackerFilterName}-'
                  '${_loadingFor(state, forMovies)}',
                ),
                child: _dayContent(context, state, today, selected, forMovies),
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool _loadingFor(ScheduleState state, bool forMovies) => forMovies
      ? state.loadingSoon
      : state.loadingAiring ||
            (state.trackerFilterName != null &&
                state.loadingTrackerName == state.trackerFilterName);

  /// The scrollable half of a tab. Returns a scroll view rather than a Column
  /// so RefreshIndicator still has something to pull, and — for Movies —
  /// so the day's rows are built as they are reached instead of all at once.
  Widget _dayContent(
    BuildContext context,
    ScheduleState state,
    DateTime today,
    DateTime selected,
    bool forMovies,
  ) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (_loadingFor(state, forMovies)) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: bottom),
        children: const [_SkeletonTimeline()],
      );
    }

    if (!forMovies) {
      var list = state.airingByDay[selected] ?? const <AiringEntry>[];
      final followedFilter = state.activeFollowed;
      if (followedFilter != null) {
        list = list.where(followedFilter.matches).toList();
      }
      // Anime is a handful of rows a day and the timeline draws its own
      // time-bucket headers across the whole list, so it stays one piece.
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: bottom),
        children: [
          _dayHead(
            context,
            _selectedHeader(l10n, locale, selected, today),
            list.length,
            l10n.scheduleNounAiring,
          ),
          if (list.isEmpty)
            // "Nothing airing today" is a claim about the schedule. Don't make
            // it when the schedule never loaded.
            _empty(
              state.offline
                  ? '${l10n.offlineTitle}\n${l10n.offlineBody}'
                  : state.errorAiring && followedFilter == null
                  ? l10n.failedToLoad
                  : followedFilter != null
                  ? l10n.noneOfFollowedAirOnThisDay
                  : l10n.nothingAiringOnThisDay,
              onRetry: state.errorAiring && followedFilter == null
                  ? () => context.read<ScheduleCubit>().refresh()
                  : null,
            )
          else
            _timeline(context, list),
        ],
      );
    }

    final list = state.soonByDay[selected] ?? const <ComingSoonEntry>[];
    if (list.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: bottom),
        children: [
          _dayHead(
            context,
            _selectedHeader(l10n, locale, selected, today),
            0,
            l10n.scheduleNounReleasing,
          ),
          _empty(
            state.offline
                ? '${l10n.offlineTitle}\n${l10n.offlineBody}'
                : state.errorSoon
                ? l10n.failedToLoad
                : l10n.nothingReleasingOnThisDay,
            onRetry: state.errorSoon
                ? () => context.read<ScheduleCubit>().refresh()
                : null,
          ),
        ],
      );
    }
    // Index 0 is the day header, so the whole tab is ONE lazy list — a
    // separate header above it would need its own non-scrolling slot and
    // put the count out of sync with what is actually being scrolled.
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: bottom),
      itemCount: list.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return _dayHead(
            context,
            _selectedHeader(l10n, locale, selected, today),
            list.length,
            l10n.scheduleNounReleasing,
          );
        }
        final e = list[i - 1];
        return _ReleaseCard(
          title: e.title,
          imageUrl: e.posterUrl,
          // The TV calendar is per-episode, so one series appears on many
          // days — without its S/E the rows read as the same title over
          // and over. Prefixed onto the existing line rather than adding
          // a third, which would make every movie row taller for nothing.
          subtitle: [
            if (e.episodeLabel != null) e.episodeLabel!,
            e.isTv
                ? l10n.seriesWithDate(
                    _monthDay(e.releaseDate ?? selected, locale),
                  )
                : l10n.movieWithDate(
                    _monthDay(e.releaseDate ?? selected, locale),
                  ),
          ].join('  ·  '),
          onTap: () => openCanonical(
            context,
            kind: e.isTv ? ZKind.tv : ZKind.movie,
            id: EntityId('tmdb:${e.tmdbId}'),
            title: e.title,
            coverUrl: e.posterUrl,
          ),
        );
      },
    );
  }

  // ── week calendar (table_calendar, pub.dev ronde 3) ────────────────
  // Phone only: TV keeps its own D-pad screen (schedule_screen_tv.dart).
  // The loaded data covers today..today+6, so the calendar range is
  // exactly that — days outside it are disabled, never shown as empty
  // schedule we do not actually know.
  Widget _weekTabs(
    BuildContext context,
    ScheduleCubit cubit,
    DateTime today,
    DateTime selected,
    Map<DateTime, ({int count, bool followed})> counts,
  ) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    // A selection left over from before midnight can sit outside the
    // loaded week; clamp the calendar's focus/selection into range.
    final lastDay = scheduleLastDay(today);
    final effectiveSelected = selected.isBefore(today)
        ? today
        : selected.isAfter(lastDay)
        ? lastDay
        : selected;
    final selectedCount = counts[effectiveSelected]?.count ?? 0;
    return Semantics(
      label:
          '${l10n.schedule}: '
          '${_selectedHeader(l10n, locale, effectiveSelected, today)}, '
          '$selectedCount',
      child: TableCalendar<int>(
        key: const ValueKey('schedule-week-calendar'),
        locale: locale,
        firstDay: today,
        lastDay: lastDay,
        focusedDay: effectiveSelected,
        currentDay: today,
        calendarFormat: CalendarFormat.week,
        availableCalendarFormats: const {CalendarFormat.week: ''},
        // Strip page is exactly the loaded today..today+6 range (see
        // scheduleWeekStart); swiping would only reach weeks that are
        // entirely outside that range and disabled.
        startingDayOfWeek: scheduleWeekStart(today),
        availableGestures: AvailableGestures.none,
        headerVisible: false,
        daysOfWeekHeight: 18,
        rowHeight: 44,
        selectedDayPredicate: (day) => isSameDay(day, effectiveSelected),
        onDaySelected: (day, _) => cubit.selectDay(day),
        eventLoader: (day) =>
            List<int>.filled(counts[_dayOf(day)]?.count ?? 0, 1),
        calendarBuilders: CalendarBuilders<int>(
          markerBuilder: (context, day, events) {
            if (events.isEmpty) return null;
            final followed = counts[_dayOf(day)]?.followed ?? false;
            return Align(
              alignment: Alignment.bottomCenter,
              child: Text(
                '(${events.length})',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: followed ? _live : AppColors.accent,
                ),
              ),
            );
          },
        ),
        calendarStyle: CalendarStyle(
          outsideDaysVisible: false,
          defaultTextStyle: TextStyle(color: AppColors.textPrimary),
          weekendTextStyle: TextStyle(color: AppColors.textPrimary),
          disabledTextStyle: TextStyle(color: AppColors.textTertiary),
          todayTextStyle: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
          todayDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.accent, width: 2),
          ),
          selectedTextStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
          selectedDecoration: BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
          ),
        ),
        daysOfWeekStyle: DaysOfWeekStyle(
          weekdayStyle: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
          weekendStyle: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _dayHead(BuildContext context, String label, int count, String noun) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              label,
              style: AppText.headline.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 8),
            if (count > 0)
              Text(
                context.l10n.scheduleCountDot(count, noun),
                style: AppText.caption.copyWith(color: AppColors.textSecondary),
              ),
          ],
        ),
      );

  // Timeline: episodes sorted by time, grouped by slot header, time on the rail.
  Widget _timeline(BuildContext context, List<AiringEntry> list) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final rows = <Widget>[];
    String? lastSlot;
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      final slot = _slotLabel(l10n, e.airsAtLocal.hour);
      if (slot != lastSlot) {
        rows.add(
          Padding(
            padding: EdgeInsets.fromLTRB(18, i == 0 ? 8 : 14, 18, 6),
            child: Text(
              slot,
              style: AppText.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: AppColors.textTertiary,
              ),
            ),
          ),
        );
        lastSlot = slot;
      }
      rows.add(
        _TimelineRow(
          entry: e,
          status: _airStatus(l10n, e.airsAtLocal, now),
          timeParts: _timeParts(e.airsAtLocal, locale),
          episodeLabel: l10n.episodeLabel(e.episode),
          last:
              i == list.length - 1 ||
              _slotLabel(l10n, list[i + 1].airsAtLocal.hour) != slot,
          onTap: () => openCanonical(
            context,
            kind: ZKind.anime,
            id: EntityId.fromNullable(e.malId == null ? null : 'mal:${e.malId}'),
            title: e.title,
            coverUrl: e.coverUrl,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  Widget _empty(String message, {VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 36),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center, style: AppText.caption),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(
              key: const ValueKey('schedule-retry'),
              onPressed: onRetry,
              child: Text(context.l10n.retry),
            ),
          ],
        ],
      ),
    ),
  );

  // ── per-day count/followed for the week strip ──
  Map<DateTime, ({int count, bool followed})> _animeByDay(ScheduleState state) {
    final src = state.airingByDay;
    final out = <DateTime, ({int count, bool followed})>{};
    src.forEach((day, entries) {
      final activeFilter = state.activeFollowed;
      final filtered = activeFilter == null
          ? entries
          : entries.where(activeFilter.matches).toList();
      if (filtered.isEmpty) return;
      final followed = activeFilter == null
          ? filtered.any(state.followed.matches)
          : true;
      out[day] = (count: filtered.length, followed: followed);
    });
    return out;
  }

  Map<DateTime, ({int count, bool followed})> _soonDayCounts(
    ScheduleState state,
  ) {
    final out = <DateTime, ({int count, bool followed})>{};
    state.soonByDay.forEach((day, entries) {
      out[day] = (count: entries.length, followed: false);
    });
    return out;
  }
}

// ── calendar grid ─────────────────────────────────────────────────────────────

// ── timeline row (anime) ──────────────────────────────────────────────────────

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.entry,
    required this.status,
    required this.timeParts,
    required this.episodeLabel,
    required this.last,
    required this.onTap,
  });
  final AiringEntry entry;
  final ({String text, bool live}) status;
  final ({String hm, String ap}) timeParts;
  final String episodeLabel;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = timeParts;
    final live = status.live;
    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Time rail.
            SizedBox(
              width: 42,
              child: Column(
                children: [
                  Text(
                    t.hm,
                    style: AppText.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    t.ap,
                    style: AppText.caption.copyWith(
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 1.5,
                        margin: const EdgeInsets.only(top: 4),
                        color: AppColors.hairline,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 11),
            // Chip.
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: live
                        ? _live.withValues(alpha: 0.08)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: live
                        ? Border.all(color: _live.withValues(alpha: 0.3))
                        : null,
                  ),
                  child: Row(
                    children: [
                      _thumb(WebUrl.fromNullable(entry.coverUrl), 36, 50),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              entry.title,
                              style: AppText.headline.copyWith(fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              episodeLabel,
                              style: AppText.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        status.text,
                        style: AppText.caption.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: live ? _live : AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── release card (movies) ─────────────────────────────────────────────────────

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({
    required this.title,
    required this.imageUrl,
    required this.subtitle,
    required this.onTap,
  });
  final String title;
  final ImageUrl? imageUrl;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          children: [
            _thumb(WebUrl.fromNullable(imageUrl), 44, 62),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.headline.copyWith(fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Shared poster thumbnail (dark placeholder, silent on error).
Widget _thumb(WebUrl? url, double w, double h) => ClipRRect(
  borderRadius: BorderRadius.circular(7),
  child: SizedBox(
    width: w,
    height: h,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColors.surface2),
        if (url != null)
          Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
      ],
    ),
  ),
);

// ── skeleton loader ───────────────────────────────────────────────────────────

/// Pulsing grey placeholder rows shown while a day's list loads — replaces the
/// bare spinner so the screen feels responsive (especially the slower month
/// fetch). Self-contained ticker so it doesn't touch the body's controllers.
class _SkeletonTimeline extends StatefulWidget {
  const _SkeletonTimeline();
  @override
  State<_SkeletonTimeline> createState() => _SkeletonTimelineState();
}

class _SkeletonTimelineState extends State<_SkeletonTimeline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 0.9).animate(_c),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          children: [
            _bar(
              width: 120,
              height: 12,
              align: AlignmentDirectional.centerStart,
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < 5; i++) ...[
              Row(
                children: [
                  _bar(width: 34, height: 12),
                  const SizedBox(width: 11),
                  Expanded(child: _box(height: 66)),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }

  Widget _box({required double height}) => Container(
    height: height,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
    ),
  );

  Widget _bar({
    required double width,
    required double height,
    AlignmentGeometry? align,
  }) {
    final b = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return align == null ? b : Align(alignment: align, child: b);
  }
}
