/// Visual layer for personal statistics (UX17): activity heatmap,
/// weekly duration bars, and genre bars.
///
/// Read-only rendering over the already-aggregated [StatsResult]
/// data. These widgets carry no titles at all — only dates, genre
/// names, and durations — so an adult title recorded before a
/// profile became Kids can never leak through this layer. Recorded
/// and estimated time stay separate, labelled segments everywhere a
/// number is shown; only bar/heatmap intensity uses their sum, and
/// the captions say so.
library;

import 'package:flutter/material.dart';

import '../../core/stats/stats_aggregate.dart';
import '../../core/theme/app_colors.dart';

/// Monday (`yyyy-MM-dd`) of the week containing [date].
String statsWeekStart(String date) {
  final p = date.split('-');
  final dt = DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  return shiftLocalDate(date, -(dt.weekday - 1));
}

/// Heatmap grid: [weeks] week-columns ending with the week that
/// contains [today], each column Monday..Sunday. Days after [today]
/// are null (future, rendered as empty space); days with no ledger
/// row are explicit zero days, never skipped, so columns always
/// align to real calendar weeks.
List<List<StatsDay?>> statsHeatmapWeeks(
  List<StatsDay> daily, {
  required String today,
  int weeks = 26,
  String? windowStart,
}) {
  final byDate = {for (final d in daily) d.localDate: d};
  final firstMonday = shiftLocalDate(statsWeekStart(today), -(weeks - 1) * 7);
  return [
    for (var w = 0; w < weeks; w++)
      [
        for (var dow = 0; dow < 7; dow++)
          () {
            final date = shiftLocalDate(firstMonday, w * 7 + dow);
            if (date.compareTo(today) > 0) return null;
            // Before the selected period: unknown, not zero. The
            // daily series is period-scoped, so painting these as
            // empty days would invent inactivity.
            if (windowStart != null && date.compareTo(windowStart) < 0) {
              return null;
            }
            return byDate[date] ??
                StatsDay(
                  localDate: date,
                  recordedMs: 0,
                  estimatedMs: 0,
                  active: false,
                );
          }(),
      ],
  ];
}

/// 0 (no credited time) .. 4 (busiest) intensity bucket. Thresholds
/// are fractions of the busiest day in the window so a light viewer
/// still sees contrast; an all-zero window is all level 0.
int statsIntensityLevel(int totalMs, int maxMs) {
  if (totalMs <= 0 || maxMs <= 0) return 0;
  final f = totalMs / maxMs;
  if (f <= 0.25) return 1;
  if (f <= 0.5) return 2;
  if (f <= 0.75) return 3;
  return 4;
}

/// One calendar week of credited time, split by bucket.
class StatsWeek {
  const StatsWeek({
    required this.weekStart,
    required this.recordedMs,
    required this.estimatedMs,
  });

  /// Monday of the week, `yyyy-MM-dd`.
  final String weekStart;
  final int recordedMs;
  final int estimatedMs;

  int get totalMs => recordedMs + estimatedMs;
}

/// The last [weeks] calendar weeks ending with [today]'s week,
/// oldest first. Weeks with no activity are explicit zeros.
List<StatsWeek> statsWeeklyTotals(
  List<StatsDay> daily, {
  required String today,
  int weeks = 12,
}) {
  final firstMonday = shiftLocalDate(statsWeekStart(today), -(weeks - 1) * 7);
  final recorded = List<int>.filled(weeks, 0);
  final estimated = List<int>.filled(weeks, 0);
  for (final d in daily) {
    final start = statsWeekStart(d.localDate);
    // Whole weeks between the first Monday and this day's Monday.
    final a = firstMonday.split('-');
    final b = start.split('-');
    final diffDays = DateTime.utc(
      int.parse(b[0]),
      int.parse(b[1]),
      int.parse(b[2]),
    ).difference(
      DateTime.utc(int.parse(a[0]), int.parse(a[1]), int.parse(a[2])),
    ).inDays;
    final idx = diffDays ~/ 7;
    if (idx < 0 || idx >= weeks) continue;
    recorded[idx] += d.recordedMs;
    estimated[idx] += d.estimatedMs;
  }
  return [
    for (var i = 0; i < weeks; i++)
      StatsWeek(
        weekStart: shiftLocalDate(firstMonday, i * 7),
        recordedMs: recorded[i],
        estimatedMs: estimated[i],
      ),
  ];
}

Color _levelColor(int level) => switch (level) {
  0 => AppColors.surface2,
  1 => AppColors.accent.withValues(alpha: 0.30),
  2 => AppColors.accent.withValues(alpha: 0.55),
  3 => AppColors.accent.withValues(alpha: 0.80),
  _ => AppColors.accent,
};

/// GitHub-style activity heatmap over the last 26 weeks. One
/// semantics summary for the whole grid instead of 182 cells read
/// aloud one by one.
class StatsHeatmap extends StatelessWidget {
  const StatsHeatmap({
    super.key,
    required this.daily,
    required this.today,
    required this.formatMs,
    this.weeks = 26,
    this.windowStart,
  });

  final List<StatsDay> daily;
  final String today;
  final String Function(int ms) formatMs;
  final int weeks;

  /// First date of the selected period; earlier cells are masked.
  final String? windowStart;

  @override
  Widget build(BuildContext context) {
    final weeks = statsHeatmapWeeks(
      daily,
      today: today,
      weeks: this.weeks,
      windowStart: windowStart,
    );
    var maxMs = 0;
    var activeDays = 0;
    StatsDay? busiest;
    for (final week in weeks) {
      for (final day in week) {
        if (day == null) continue;
        if (day.active) activeDays++;
        if (day.totalMs > maxMs) {
          maxMs = day.totalMs;
          busiest = day;
        }
      }
    }
    final summary = busiest == null || busiest.totalMs == 0
        ? 'Activity heatmap, last ${this.weeks} weeks: no credited time.'
        : 'Activity heatmap, last ${this.weeks} weeks: '
              '$activeDays active days. '
              'Busiest day ${busiest.localDate}: '
              '${formatMs(busiest.recordedMs)} recorded, '
              '${formatMs(busiest.estimatedMs)} estimated.';
    return Semantics(
      label: summary,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 3.0;
                final cell =
                    (constraints.maxWidth - gap * (weeks.length - 1)) /
                    weeks.length;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var w = 0; w < weeks.length; w++) ...[
                      if (w > 0) const SizedBox(width: gap),
                      Column(
                        children: [
                          for (var dow = 0; dow < 7; dow++) ...[
                            if (dow > 0) const SizedBox(height: gap),
                            Container(
                              width: cell,
                              height: cell,
                              decoration: BoxDecoration(
                                color: weeks[w][dow] == null
                                    ? Colors.transparent
                                    : _levelColor(
                                        statsIntensityLevel(
                                          weeks[w][dow]!.totalMs,
                                          maxMs,
                                        ),
                                      ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Less',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(width: 6),
                for (var level = 0; level <= 4; level++) ...[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _levelColor(level),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 3),
                ],
                const SizedBox(width: 3),
                Text(
                  'More credited time (recorded + estimated)',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Stacked recorded/estimated bar shared by weekly and genre rows:
/// solid accent is recorded, faded accent is estimated, the track
/// behind shows the scale maximum.
class _StackedBar extends StatelessWidget {
  const _StackedBar({
    required this.recordedMs,
    required this.estimatedMs,
    required this.maxMs,
    this.height = 8,
  });

  final int recordedMs;
  final int estimatedMs;
  final int maxMs;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = recordedMs + estimatedMs;
    final fraction = maxMs <= 0 ? 0.0 : (total / maxMs).clamp(0.0, 1.0);
    final recordedShare = total <= 0 ? 0.0 : recordedMs / total;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth * fraction;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(height / 2),
              child: SizedBox(
                width: width,
                height: height,
                child: Row(
                  children: [
                    Container(
                      width: width * recordedShare,
                      color: AppColors.accent,
                    ),
                    Expanded(
                      child: Container(
                        color: AppColors.accent.withValues(alpha: 0.40),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Duration trend: one stacked bar per week for the last 12 weeks,
/// oldest at the top. Numbers stay split recorded/estimated.
class StatsWeeklyBars extends StatelessWidget {
  const StatsWeeklyBars({
    super.key,
    required this.daily,
    required this.today,
    required this.formatMs,
    required this.recordedLabel,
    required this.estimatedLabel,
    this.weeks = 12,
    this.windowStart,
  });

  final List<StatsDay> daily;
  final String today;
  final String Function(int ms) formatMs;
  final String recordedLabel;
  final String estimatedLabel;
  final int weeks;

  /// First date of the selected period; weeks ending before it are
  /// dropped instead of shown as false zero weeks.
  final String? windowStart;

  @override
  Widget build(BuildContext context) {
    final allWeeks = statsWeeklyTotals(daily, today: today, weeks: this.weeks);
    final start = windowStart;
    final weeks = start == null
        ? allWeeks
        : [
            for (final w in allWeeks)
              if (shiftLocalDate(w.weekStart, 6).compareTo(start) >= 0) w,
          ];
    var maxMs = 0;
    StatsWeek? busiest;
    for (final w in weeks) {
      if (w.totalMs > maxMs) {
        maxMs = w.totalMs;
        busiest = w;
      }
    }
    final summary = busiest == null || busiest.totalMs == 0
        ? 'Weekly duration, last ${weeks.length} weeks: no credited time.'
        : 'Weekly duration, last ${weeks.length} weeks. '
              'Busiest week starting '
              '${busiest.weekStart}: ${formatMs(busiest.recordedMs)} '
              'recorded, ${formatMs(busiest.estimatedMs)} estimated.';
    return Semantics(
      label: summary,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final w in weeks) ...[
              Row(
                children: [
                  SizedBox(
                    width: 76,
                    child: Text(
                      w.weekStart.substring(5),
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _StackedBar(
                      recordedMs: w.recordedMs,
                      estimatedMs: w.estimatedMs,
                      maxMs: maxMs,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 118,
                    child: Text(
                      '${formatMs(w.recordedMs)} + '
                      '${formatMs(w.estimatedMs)}',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Text(
              '$recordedLabel (solid) + $estimatedLabel (faded)',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top genres as proportional stacked bars. The label always spells
/// the recorded/estimated split; the bar length alone never becomes
/// an unlabelled summed number.
class StatsGenreBars extends StatelessWidget {
  const StatsGenreBars({
    super.key,
    required this.genres,
    required this.formatMs,
    this.limit = 5,
  });

  final List<RankedStat> genres;
  final String Function(int ms) formatMs;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final shown = genres.take(limit).toList();
    var maxMs = 0;
    for (final g in shown) {
      final total = g.recordedMs + g.estimatedMs;
      if (total > maxMs) maxMs = total;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final g in shown) ...[
          Semantics(
            label:
                '${g.name}: ${formatMs(g.recordedMs)} recorded, '
                '${formatMs(g.estimatedMs)} estimated.',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${g.name} · ${formatMs(g.recordedMs)} recorded + '
                    '${formatMs(g.estimatedMs)} estimated',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _StackedBar(
                    recordedMs: g.recordedMs,
                    estimatedMs: g.estimatedMs,
                    maxMs: maxMs,
                    height: 10,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
