import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/schedule/schedule_models.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'schedule_calendar.dart';
import 'schedule_cubit.dart';

/// Daftar/Kalender segmented toggle for the Schedule tab. Plain
/// focusable chips so D-pad traversal reaches them in reading order.
class ScheduleViewToggle extends StatelessWidget {
  const ScheduleViewToggle({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ScheduleViewMode mode;
  final ValueChanged<ScheduleViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _chip(
            context,
            key: const ValueKey('schedule-view-list'),
            icon: Icons.view_list_rounded,
            label: l10n.scheduleViewList,
            selected: mode == ScheduleViewMode.list,
            onTap: () => onChanged(ScheduleViewMode.list),
          ),
          _chip(
            context,
            key: const ValueKey('schedule-view-calendar'),
            icon: Icons.calendar_month_rounded,
            label: l10n.scheduleViewCalendar,
            selected: mode == ScheduleViewMode.calendar,
            onTap: () => onChanged(ScheduleViewMode.calendar),
          ),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(17),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppText.caption.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? AppColors.accent
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// UX12 weekly calendar: followed episodes for one Monday–Sunday week,
/// with previous/next/current week navigation. When [gate] is closed
/// (Kids, incognito, or identity not loaded yet) no followed title,
/// cover, or count is rendered at all.
class ScheduleCalendarView extends StatelessWidget {
  const ScheduleCalendarView({
    super.key,
    required this.state,
    required this.gate,
    required this.onShiftWeek,
    required this.onCurrentWeek,
    required this.onEntryTap,
    required this.onRetry,
    this.todayOverride,
  });

  final ScheduleState state;
  final ScheduleCalendarGate gate;
  final ValueChanged<int> onShiftWeek;
  final VoidCallback onCurrentWeek;
  final ValueChanged<AiringEntry> onEntryTap;

  /// Refetch the displayed week (never the day list).
  final VoidCallback onRetry;

  /// Test seam for "today" (week bounds, today highlight).
  final DateTime? todayOverride;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final today = scheduleDayOf(todayOverride ?? DateTime.now());
    final weekStart = state.calendarWeekStart ?? scheduleWeekStart(today);
    final days = scheduleWeekDays(weekStart);
    final range =
        '${DateFormat.MMMd(locale).format(days.first)} – '
        '${DateFormat.MMMd(locale).format(days.last)}';
    final canPrev = scheduleCanShiftWeek(weekStart, -1, today);
    final canNext = scheduleCanShiftWeek(weekStart, 1, today);
    final isCurrentWeek = weekStart == scheduleWeekStart(today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('schedule-calendar-prev-week'),
                tooltip: l10n.scheduleWeekPrevious,
                onPressed: canPrev ? () => onShiftWeek(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
                color: AppColors.textPrimary,
              ),
              Expanded(
                child: Text(
                  range,
                  key: const ValueKey('schedule-calendar-range'),
                  textAlign: TextAlign.center,
                  style: AppText.headline.copyWith(fontSize: 14),
                ),
              ),
              if (!isCurrentWeek)
                TextButton(
                  key: const ValueKey('schedule-calendar-current-week'),
                  onPressed: onCurrentWeek,
                  child: Text(l10n.scheduleWeekCurrent),
                ),
              IconButton(
                key: const ValueKey('schedule-calendar-next-week'),
                tooltip: l10n.scheduleWeekNext,
                onPressed: canNext ? () => onShiftWeek(1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
                color: AppColors.textPrimary,
              ),
            ],
          ),
        ),
        Expanded(child: _body(context, weekStart, today, locale)),
      ],
    );
  }

  Widget _body(
    BuildContext context,
    DateTime weekStart,
    DateTime today,
    String locale,
  ) {
    final l10n = context.l10n;
    if (!gate.mayShowTitles) {
      return _message(
        context,
        key: const ValueKey('schedule-calendar-hidden'),
        icon: Icons.lock_rounded,
        text: l10n.scheduleCalendarHidden,
      );
    }
    if (state.calendarLoading &&
        !state.calendarByWeek.containsKey(weekStart)) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }
    final entries = state.calendarByWeek[weekStart];
    if (entries == null) {
      // This week never loaded (fetch failed / offline / first
      // frame): say so honestly with a Retry that refetches this
      // week. Claiming "no followed episodes this week" here was
      // a false empty state (TV fixed in isi ulang 10, phone now).
      return _message(
        context,
        key: const ValueKey('schedule-calendar-unloaded'),
        icon: Icons.cloud_off_rounded,
        text: state.offline
            ? '${l10n.offlineTitle}\n${l10n.offlineBody}'
            : l10n.failedToLoad,
        onRetry: onRetry,
      );
    }
    final followed = state.activeFollowed ?? state.followed;
    final week = buildScheduleCalendarWeek(
      weekStart: weekStart,
      entries: entries,
      followed: followed,
    );
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView.builder(
      key: const ValueKey('schedule-calendar-days'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: bottom + 12),
      itemCount: week.length,
      itemBuilder: (context, i) =>
          _daySection(context, week[i], today, locale),
    );
  }

  Widget _message(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String text,
    VoidCallback? onRetry,
  }) {
    return Center(
      key: key,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: AppColors.textTertiary),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('schedule-calendar-retry'),
                onPressed: onRetry,
                child: Text(context.l10n.retry),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _daySection(
    BuildContext context,
    ScheduleCalendarDay day,
    DateTime today,
    String locale,
  ) {
    final l10n = context.l10n;
    final isToday = day.day == today;
    final title = isToday
        ? '${l10n.relativeToday} · ${DateFormat.EEEE(locale).format(day.day)}'
        : DateFormat.EEEE(locale).format(day.day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: AppText.headline.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isToday
                      ? AppColors.accent
                      : AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                DateFormat.MMMd(locale).format(day.day),
                style: AppText.caption.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
              if (day.entries.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  '(${day.entries.length})',
                  style: AppText.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          if (day.entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                l10n.scheduleCalendarEmptyDay,
                style: AppText.caption.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            )
          else
            for (final entry in day.entries) _entryRow(context, entry, locale),
        ],
      ),
    );
  }

  Widget _entryRow(
    BuildContext context,
    AiringEntry entry,
    String locale,
  ) {
    final l10n = context.l10n;
    return InkWell(
      key: ValueKey(
        'schedule-calendar-entry-${entry.malId}-${entry.episode}-'
        '${entry.airsAtLocal.millisecondsSinceEpoch}',
      ),
      borderRadius: BorderRadius.circular(12),
      onTap: () => onEntryTap(entry),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                DateFormat.jm(locale).format(entry.airsAtLocal),
                style: AppText.caption.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.episodeLabel(entry.episode),
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}
