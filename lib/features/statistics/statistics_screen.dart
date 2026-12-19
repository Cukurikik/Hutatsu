/// Personal statistics + local Hutatsu Wrapped (ronde 67, pilihan 6).
///
/// Read-only screen over [ActivityLedger]: one aggregation object feeds
/// both the screen and the shared Wrapped text, so the two can never
/// disagree. Opening or computing statistics makes no network call; the
/// share sheet opens only on an explicit tap and the payload carries no
/// profile name by default.
library;

import 'package:flutter/material.dart';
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
import '../../core/stats/streak_prefs.dart';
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

/// The exact text a Wrapped share sends. No profile name, ever, by default.
String buildWrappedShareText(
  AppLocalizations l10n,
  StatsResult result,
  DateTime? since, {
  bool showStreak = true,
}) {
  final lines = <String>[
    l10n.statsWrappedTitle,
    // The period the numbers cover, named explicitly: a month Wrapped
    // must never read as all-time (streaks below are all-time and are
    // labelled as such).
    switch (result.period) {
      StatsPeriod.month => l10n.statsSharePeriodMonth,
      StatsPeriod.year => l10n.statsSharePeriodYear,
      StatsPeriod.all => l10n.statsSharePeriodAll,
    },
    if (since != null)
      l10n.statsSinceRecording(
        DateFormat.yMMMd(l10n.localeName).format(since),
      ),
    '${l10n.statsRecordedTime}: '
        '${statsDurationLabel(l10n, result.recordedMs)}',
    if (result.estimatedMs > 0)
      '${l10n.statsEstimatedTime}: '
          '${statsDurationLabel(l10n, result.estimatedMs)}',
    l10n.statsEpisodesFinished(result.episodesFinished),
    l10n.statsChaptersFinished(result.chaptersFinished),
    if (showStreak) l10n.statsCurrentStreakAllTime(result.currentStreak),
    if (result.topGenres.isNotEmpty) ...[
      '${l10n.statsTopGenre}: ${result.topGenres.first.name}',
      l10n.statsGenreCoverage((result.genreCoverage * 100).round()),
    ],
    if (result.topTitles.isNotEmpty)
      '${l10n.statsTopTitle}: ${result.topTitles.first.name}',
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
  });

  final ActivityLedger? ledger;
  final ProfileId? profileId;
  final LegacySummary? legacy;
  final Clock clock;

  /// Test seam: replaces the OS share sheet.
  final void Function(String text)? onShare;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.all;
  late StatsResult _result;
  DateTime? _since;
  LegacySummary _legacy = const LegacySummary();

  /// Identity the current [_result] was computed for. The streak
  /// gate compares it against the live identity on every build,
  /// so a profile/account switch under an open screen hides the
  /// previous identity's streak until the recompute lands.
  String _computedOwner = 'local';
  ProfileId _computedProfileId = kDefaultProfileId;
  bool _computedIdentityLoaded = false;

  /// Captured once in [initState] so [dispose] removes listeners
  /// from the same instance even if registration changed since.
  ViewerProfileStore? _store;

  /// Live identity: owner, data profile, and whether the profile
  /// identity has loaded for the current account. With no store
  /// registered the caller-asserted [StatisticsScreen.profileId]
  /// is the identity (test seam); with a store, an unloaded or
  /// mismatched identity fails the streak gate closed.
  ({String owner, ProfileId profileId, bool loaded, bool matches})
  get _identity {
    final store = _store;
    if (store == null) {
      return (
        owner: 'local',
        profileId: widget.profileId ?? kDefaultProfileId,
        loaded: true,
        matches: true,
      );
    }
    final loaded = store.isLoadedForCurrentUser;
    final profileId = store.dataProfileId;
    return (
      owner: store.ownerKey,
      profileId: profileId,
      loaded: loaded,
      matches:
          loaded &&
          (widget.profileId == null || widget.profileId == profileId),
    );
  }

  bool get _streakVisible {
    final identity = _identity;
    return StreakPrefs.visible(
      enabled: StreakPrefs.enabledFor(identity.owner, identity.profileId),
      incognito: IncognitoMode.on,
      identityLoaded: identity.loaded && _computedIdentityLoaded,
      identityMatches:
          identity.matches &&
          identity.owner == _computedOwner &&
          identity.profileId == _computedProfileId,
    );
  }

  /// The toggle itself is only offered when changing it is safe:
  /// identity loaded and matching, and not incognito (a persisted
  /// preference write is still a write incognito should not make).
  bool get _streakToggleOffered {
    final identity = _identity;
    return identity.loaded &&
        identity.matches &&
        identity.owner == _computedOwner &&
        identity.profileId == _computedProfileId &&
        !IncognitoMode.on;
  }

  void _onGateSignal() {
    if (!mounted) return;
    final identity = _identity;
    setState(() {
      // Identity moved: recompute for the new identity instead of
      // showing the previous one's numbers under it.
      if (identity.owner != _computedOwner ||
          identity.profileId != _computedProfileId ||
          identity.loaded != _computedIdentityLoaded) {
        _compute();
      }
    });
  }

  ActivityLedger get _ledger => widget.ledger ?? sl<ActivityLedger>();

  ProfileId get _profileId =>
      widget.profileId ??
      (sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().dataProfileId
          : kDefaultProfileId);

  @override
  void initState() {
    super.initState();
    _store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    _compute();
    IncognitoMode.notifier.addListener(_onGateSignal);
    StreakPrefs.revision.addListener(_onGateSignal);
    _store?.contextRevision.addListener(_onGateSignal);
    _store?.identityRevision.addListener(_onGateSignal);
    // Flush pending credit in the background; the numbers above already
    // include it, so the screen never waits on Hive IO. The recording
    // start date is persisted by the injector at startup and by the
    // first credited activity, not by opening this screen.
    if (_ledger.hasPending) _ledger.flush();
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onGateSignal);
    StreakPrefs.revision.removeListener(_onGateSignal);
    _store?.contextRevision.removeListener(_onGateSignal);
    _store?.identityRevision.removeListener(_onGateSignal);
    if (_ledger.hasPending) _ledger.flush();
    super.dispose();
  }

  void _compute() {
    final identity = _identity;
    _computedOwner = identity.owner;
    _computedProfileId = identity.profileId;
    _computedIdentityLoaded = identity.loaded;
    final profileId = _profileId;
    final data = _ledger.entriesFor(profileId);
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

  Future<void> _share() async {
    final result = _result;
    if (result.isEmpty) return;
    final text = buildWrappedShareText(
      context.l10n,
      result,
      _since,
      showStreak: _streakVisible,
    );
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
                  if (_streakToggleOffered)
                    _card(
                      Material(
                        color: Colors.transparent,
                        child: SwitchListTile(
                          key: const ValueKey('streak-toggle'),
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(
                            Icons.local_fire_department_outlined,
                            color: AppColors.textSecondary,
                          ),
                          title: Text(
                            l10n.showLabel,
                            style: TextStyle(color: AppColors.textPrimary),
                          ),
                          subtitle: Text(
                            l10n.statsLocalOnly,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          value: StreakPrefs.enabledFor(
                            _computedOwner,
                            _computedProfileId,
                          ),
                          onChanged: (value) => StreakPrefs.setEnabledFor(
                            _computedOwner,
                            _computedProfileId,
                            value,
                          ),
                        ),
                      ),
                    ),
                  if (_streakVisible) ...[
                    _statCard(
                      l10n.statsCurrentStreakAllTime(result.currentStreak),
                      '${result.currentStreak}',
                    ),
                    _statCard(
                      l10n.statsLongestStreakAllTime(result.longestStreak),
                      '${result.longestStreak}',
                    ),
                  ],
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
                FilledButton.icon(
                  onPressed: result.isEmpty ? null : _share,
                  icon: const Icon(Icons.share_rounded),
                  label: Text(l10n.statsShareWrapped),
                ),
              ],
            ),
    );
  }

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
