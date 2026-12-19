/// Personal statistics + local Hutatsu Wrapped (ronde 67, pilihan 6).
///
/// Read-only screen over [ActivityLedger]: one aggregation object feeds
/// both the screen and the shared Wrapped text, so the two can never
/// disagree. Opening or computing statistics makes no network call; the
/// share sheet opens only on an explicit tap and the payload carries no
/// profile name by default.
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/injector.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/watch_history.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import '../../core/stats/activity_ledger.dart';
import '../../core/stats/stats_aggregate.dart';
import '../../core/stats/wrapped_share_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/clock.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

String statsDurationLabel(AppLocalizations l10n, int ms) {
  final seconds = (ms / 1000).round();
  if (seconds < 60) return l10n.statsDurationSeconds(seconds);
  final minutes = seconds ~/ 60;
  if (minutes < 60) return l10n.statsDurationMinutes(minutes);
  return l10n.statsDurationHoursMinutes(minutes ~/ 60, minutes % 60);
}

String _formatLabel(AppLocalizations l10n, String format) =>
    switch (format) {
      'anime' => l10n.anime,
      'movie' => l10n.movie,
      'manga' => l10n.historyKindManga,
      'novel' => l10n.historyKindNovel,
      _ => format,
    };

/// The exact text a Wrapped share sends, from the privacy-safe card:
/// aggregates only — no profile name, account, or title of any kind,
/// ever. Deterministic for a given card and locale.
String buildWrappedShareText(AppLocalizations l10n, WrappedShareCard card) {
  final lines = <String>[
    l10n.statsWrappedTitle,
    // The period the numbers cover, named explicitly: a month Wrapped
    // must never read as all-time (streaks below are all-time and are
    // labelled as such).
    switch (card.period) {
      StatsPeriod.month => l10n.statsSharePeriodMonth,
      StatsPeriod.year => l10n.statsSharePeriodYear,
      StatsPeriod.all => l10n.statsSharePeriodAll,
    },
    if (card.since != null)
      l10n.statsSinceRecording(
        DateFormat.yMMMd(l10n.localeName).format(card.since!),
      ),
    '${l10n.statsRecordedTime}: '
        '${statsDurationLabel(l10n, card.recordedMs)}',
    if (card.estimatedMs > 0)
      '${l10n.statsEstimatedTime}: '
          '${statsDurationLabel(l10n, card.estimatedMs)}',
    l10n.statsEpisodesFinished(card.episodesFinished),
    l10n.statsChaptersFinished(card.chaptersFinished),
    if (card.pagesRead > 0) l10n.statsPagesRead(card.pagesRead),
    l10n.statsActiveDays(card.activeDays),
    l10n.statsCurrentStreakAllTime(card.currentStreak),
    l10n.statsLongestStreakAllTime(card.longestStreak),
    if (card.topFormat != null)
      '${l10n.statsTopFormat}: ${_formatLabel(l10n, card.topFormat!)}',
    if (card.topGenreName != null) ...[
      '${l10n.statsTopGenre}: ${card.topGenreName}',
      l10n.statsGenreCoverage(card.genreCoveragePercent),
    ],
  ];
  return lines.join('\n');
}

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    this.ledger,
    this.profileId,
    this.legacy,
    this.clock = const SystemClock(),
    this.onShare,
    this.identityLoadedOverride,
    this.isKidsOverride,
    this.incognitoOverride,
  });

  final ActivityLedger? ledger;
  final ProfileId? profileId;
  final LegacySummary? legacy;
  final Clock clock;

  /// Test seam: replaces the OS share sheet.
  final void Function(String text)? onShare;

  /// Test seams for the fail-closed share gate; null resolves live
  /// from the profile store / incognito switch.
  final bool? identityLoadedOverride;
  final bool? isKidsOverride;
  final bool? incognitoOverride;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.all;
  late StatsResult _result;
  List<LedgerEntry> _entries = const [];
  int _invalidEntries = 0;
  DateTime? _since;
  LegacySummary _legacy = const LegacySummary();

  ActivityLedger get _ledger => widget.ledger ?? sl<ActivityLedger>();

  ProfileId get _profileId =>
      widget.profileId ??
      (sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().dataProfileId
          : kDefaultProfileId);

  void _onGateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    // The share gate is live: toggling incognito or switching to a
    // Kids profile while this screen is open closes sharing at once.
    IncognitoMode.notifier.addListener(_onGateChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().active.addListener(_onGateChanged);
      sl<ViewerProfileStore>().identityRevision.addListener(_onGateChanged);
    }
    _compute();
    // Flush pending credit in the background; the numbers above already
    // include it, so the screen never waits on Hive IO. The recording
    // start date is persisted by the injector at startup and by the
    // first credited activity, not by opening this screen.
    if (_ledger.hasPending) _ledger.flush();
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onGateChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().active.removeListener(_onGateChanged);
      sl<ViewerProfileStore>().identityRevision.removeListener(_onGateChanged);
    }
    if (_ledger.hasPending) _ledger.flush();
    super.dispose();
  }

  void _compute() {
    final profileId = _profileId;
    final data = _ledger.entriesFor(profileId);
    _entries = data.entries;
    _invalidEntries = data.invalidEntries;
    _since = _ledger.recordingStartedAt(profileId);
    _legacy = widget.legacy ?? _legacyFromHistory();
    _result = aggregateStats(
      data.entries,
      profileId: profileId,
      period: _period,
      nowLocal: widget.clock.now(),
      invalidEntries: data.invalidEntries,
    );
  }

  LegacySummary _legacyFromHistory() {
    var watch = 0;
    var manga = 0;
    var novel = 0;
    if (sl.isRegistered<WatchHistory>()) {
      watch = sl<WatchHistory>().all().length;
    }
    if (sl.isRegistered<ReadHistory>()) {
      for (final e in sl<ReadHistory>().all()) {
        if (e.type == ProviderType.manga) {
          manga++;
        } else {
          novel++;
        }
      }
    }
    return LegacySummary(
      watchTitles: watch,
      mangaTitles: manga,
      novelTitles: novel,
    );
  }

  void _setPeriod(StatsPeriod period) {
    if (period == _period) return;
    setState(() {
      _period = period;
      _compute();
    });
  }

  /// Fail-closed share gate, resolved live at build and again at tap
  /// time. An explicit [StatisticsScreen.profileId] is the caller
  /// asserting whose data this is (test seam); in production the
  /// profile must be loaded for the current user, and a missing store
  /// blocks sharing instead of guessing.
  WrappedShareOutcome _shareOutcome() {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return buildWrappedShareCard(
      entries: _entries,
      profileId: _profileId,
      period: _period,
      nowLocal: widget.clock.now(),
      identityLoaded:
          widget.identityLoadedOverride ??
          (widget.profileId != null ||
              (store?.isLoadedForCurrentUser ?? false)),
      isKids:
          widget.isKidsOverride ?? (store?.activeProfile.isKids ?? false),
      incognito: widget.incognitoOverride ?? IncognitoMode.on,
      since: _since,
      invalidEntries: _invalidEntries,
    );
  }

  Future<void> _share() async {
    // Re-resolve at tap time: a gate that closed after build (Kids
    // switch, incognito on, identity reload) must not share. A
    // blocked attempt persists nothing.
    final card = _shareOutcome().card;
    if (card == null) return;
    final text = buildWrappedShareText(context.l10n, card);
    final onShare = widget.onShare;
    if (onShare != null) {
      onShare(text);
      return;
    }
    await SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        title: Text(l10n.statistics),
      ),
      body: ListView(
              // Keep the Share button built below the fold so TV D-pad
              // traversal can reach it; this list is short.
              scrollCacheExtent: const ScrollCacheExtent.pixels(800),
              padding: const EdgeInsets.all(16),
              children: [
                if (_since != null)
                  Text(
                    l10n.statsSinceRecording(
                      DateFormat.yMMMd(l10n.localeName).format(_since!),
                    ),
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                const SizedBox(height: 4),
                Text(
                  l10n.statsLocalOnly,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.statsRecordedCaveat,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                Semantics(
                  label: l10n.statistics,
                  child: SegmentedButton<StatsPeriod>(
                    segments: [
                      ButtonSegment(
                        value: StatsPeriod.month,
                        label: Text(l10n.statsPeriodMonth),
                      ),
                      ButtonSegment(
                        value: StatsPeriod.year,
                        label: Text(l10n.statsPeriodYear),
                      ),
                      ButtonSegment(
                        value: StatsPeriod.all,
                        label: Text(l10n.statsPeriodAll),
                      ),
                    ],
                    selected: {_period},
                    onSelectionChanged: (s) => _setPeriod(s.first),
                  ),
                ),
                const SizedBox(height: 16),
                if (result.isEmpty)
                  _card(
                    Semantics(
                      label: _period == StatsPeriod.all
                          ? l10n.statsEmpty
                          : l10n.statsEmptyPeriod,
                      child: Text(
                        _period == StatsPeriod.all
                            ? l10n.statsEmpty
                            : l10n.statsEmptyPeriod,
                        style: TextStyle(color: AppColors.textPrimary),
                      ),
                    ),
                  )
                else ...[
                  _statCard(
                    l10n.statsRecordedTime,
                    statsDurationLabel(l10n, result.recordedMs),
                  ),
                  if (result.estimatedMs > 0)
                    _statCard(
                      l10n.statsEstimatedTime,
                      statsDurationLabel(l10n, result.estimatedMs),
                    ),
                  if (result.unknownUnits > 0)
                    _statCard(
                      l10n.statsUnknownDuration,
                      '${result.unknownUnits}',
                    ),
                  _statCard(
                    l10n.statsEpisodesFinished(result.episodesFinished),
                    '${result.episodesFinished}',
                  ),
                  _statCard(
                    l10n.statsChaptersFinished(result.chaptersFinished),
                    '${result.chaptersFinished}',
                  ),
                  if (result.pagesRead > 0)
                    _statCard(
                      l10n.statsPagesRead(result.pagesRead),
                      '${result.pagesRead}',
                    ),
                  _statCard(
                    l10n.statsCurrentStreakAllTime(result.currentStreak),
                    '${result.currentStreak}',
                  ),
                  _statCard(
                    l10n.statsLongestStreakAllTime(result.longestStreak),
                    '${result.longestStreak}',
                  ),
                  if (result.topGenres.isNotEmpty)
                    _statCard(
                      l10n.statsTopGenre,
                      result.topGenres.first.name,
                      detail: l10n.statsGenreCoverage(
                        (result.genreCoverage * 100).round(),
                      ),
                    )
                  else
                    _statCard(l10n.statsTopGenre, l10n.statsNoGenreData),
                  if (result.topGenres.isNotEmpty)
                    _genreChartCard(context, result),
                  if (result.topFormats.isNotEmpty)
                    _statCard(
                      l10n.statsTopFormat,
                      _formatLabel(l10n, result.topFormats.first.name),
                    ),
                  if (result.topTitles.isNotEmpty)
                    _statCard(
                      l10n.statsTopTitle,
                      result.topTitles.first.name,
                    ),
                ],
                if (!_legacy.isEmpty) ...[
                  const SizedBox(height: 8),
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.statsLegacyTitle,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.statsLegacyBody(
                            _legacy.watchTitles,
                            _legacy.readTitles,
                          ),
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  l10n.statsDownloadsDeferred,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                if (result.invalidEntries > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.statsInvalidEntries(result.invalidEntries),
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final outcome = _shareOutcome();
                    final privacyBlocked =
                        outcome.block != null &&
                        outcome.block != WrappedShareBlock.empty;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (privacyBlocked) ...[
                          Semantics(
                            label: l10n.statsShareBlocked,
                            child: Text(
                              l10n.statsShareBlocked,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        FilledButton.icon(
                          onPressed: outcome.canShare ? _share : null,
                          icon: const Icon(Icons.share_rounded),
                          label: Text(l10n.statsShareWrapped),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
    );
  }

  /// Genre time as grouped bars. Recorded and estimated stay separate
  /// rods (never summed into one bar); unknown-duration units are not
  /// plotted at all and keep their own honest card above.
  Widget _genreChartCard(BuildContext context, StatsResult result) {
    final l10n = context.l10n;
    final genres = result.topGenres.take(5).toList();
    double minutes(int ms) => ms / 60000;
    final maxMinutes = genres.fold<double>(
      0,
      (m, g) => [
        m,
        minutes(g.recordedMs),
        minutes(g.estimatedMs),
      ].reduce((a, b) => a > b ? a : b),
    );
    final summary = [
      l10n.statsTopGenre,
      for (final g in genres)
        '${g.name}: ${l10n.statsRecordedTime} '
            '${statsDurationLabel(l10n, g.recordedMs)}, '
            '${l10n.statsEstimatedTime} '
            '${statsDurationLabel(l10n, g.estimatedMs)}',
    ].join('. ');
    return _card(
      // Focusable so TV D-pad traversal can land on the chart summary
      // and continue down to Share instead of the button staying
      // unbuilt below the fold.
      Focus(
        child: Semantics(
        label: summary,
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.statsTopGenre,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 16,
                children: [
                  _legendDot(AppColors.accent, l10n.statsRecordedTime),
                  _legendDot(
                    AppColors.textTertiary,
                    l10n.statsEstimatedTime,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 120,
                child: BarChart(
                  BarChartData(
                    maxY: maxMinutes <= 0 ? 1 : maxMinutes * 1.15,
                    alignment: BarChartAlignment.spaceAround,
                    barTouchData: BarTouchData(enabled: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: AppColors.hairline,
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 36,
                          getTitlesWidget: (value, meta) => Text(
                            '${value.round()}m',
                            style: TextStyle(
                              color: AppColors.textTertiary,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final i = value.toInt();
                            if (i < 0 || i >= genres.length) {
                              return const SizedBox.shrink();
                            }
                            return SideTitleWidget(
                              meta: meta,
                              child: SizedBox(
                                width: 56,
                                child: Text(
                                  genres[i].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < genres.length; i++)
                        BarChartGroupData(
                          x: i,
                          barsSpace: 3,
                          barRods: [
                            BarChartRodData(
                              toY: minutes(genres[i].recordedMs),
                              color: AppColors.accent,
                              width: 12,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            BarChartRodData(
                              toY: minutes(genres[i].estimatedMs),
                              color: AppColors.textTertiary,
                              width: 12,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ],
                        ),
                    ],
                  ),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
    ],
  );

  Widget _card(Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  Widget _statCard(String label, String value, {String? detail}) => _card(
    Semantics(
      // Count labels already carry the value ("Episodes finished: 3");
      // repeating it would read "Episodes finished: 3: 3" aloud.
      label: () {
        final base = label.endsWith(': $value') ? label : '$label: $value';
        return detail == null ? base : '$base. $detail';
      }(),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
