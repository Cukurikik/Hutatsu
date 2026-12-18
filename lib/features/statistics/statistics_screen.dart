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
import '../../core/personal/personal_title_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import 'package:hive/hive.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import '../../core/stats/activity_ledger.dart';
import '../../core/stats/stats_aggregate.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/clock.dart';
import '../../l10n/l10n.dart';
import '../detail/detail_media_gallery.dart';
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
  DateTime? since,
) {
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
    l10n.statsCurrentStreakAllTime(result.currentStreak),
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

  /// Live privacy/profile inputs (same gate listenable Detail
  /// uses, plus the personal store's revision): flipping to
  /// Kids/incognito, switching profile/account, or saving a note
  /// must update or hide the personal card at once, not at the
  /// next unrelated rebuild.
  Listenable? _liveChanges;
  ProfileId? _computedProfileId;

  ActivityLedger get _ledger => widget.ledger ?? sl<ActivityLedger>();

  ProfileId get _profileId =>
      widget.profileId ??
      (sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().dataProfileId
          : kDefaultProfileId);

  @override
  void initState() {
    super.initState();
    _liveChanges = Listenable.merge([
      detailSensitiveMediaGateChanges(),
      if (sl.isRegistered<ViewerProfileStore>())
        sl<ViewerProfileStore>().revision,
      if (sl.isRegistered<PersonalTitleStore>())
        sl<PersonalTitleStore>().revision,
    ]);
    _liveChanges!.addListener(_onLiveChange);
    _compute();
    // Flush pending credit in the background; the numbers above already
    // include it, so the screen never waits on Hive IO. The recording
    // start date is persisted by the injector at startup and by the
    // first credited activity, not by opening this screen.
    if (_ledger.hasPending) _ledger.flush();
  }

  void _onLiveChange() {
    if (!mounted) return;
    setState(() {
      // A profile switch also re-bases the ledger numbers; a mere
      // gate flip only re-reads the personal summary in build.
      if (_profileId != _computedProfileId) _compute();
    });
  }

  @override
  void dispose() {
    _liveChanges?.removeListener(_onLiveChange);
    if (_ledger.hasPending) _ledger.flush();
    super.dispose();
  }

  void _compute() {
    final profileId = _profileId;
    _computedProfileId = profileId;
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
    final text = buildWrappedShareText(context.l10n, result, _since);
    final onShare = widget.onShare;
    if (onShare != null) {
      onShare(text);
      return;
    }
    await SharePlus.instance.share(ShareParams(text: text));
  }

  /// Personal ratings/notes aggregate for the active profile,
  /// read live from the local store. Adult entries count only
  /// while the same fail-closed gate Detail uses is open
  /// (adultMetadata && loaded non-Kids profile && !incognito);
  /// a profile that has not loaded yet counts nothing at all,
  /// so another profile's bucket is never quoted. Never part of
  /// the Wrapped share text.
  PersonalTitleSummary get _personalSummary {
    if (!sl.isRegistered<PersonalTitleStore>()) {
      return const PersonalTitleSummary();
    }
    final profileLoaded =
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser;
    if (!profileLoaded || IncognitoMode.on) {
      return const PersonalTitleSummary();
    }
    // A caller naming another profile gets nothing: the store
    // only ever reads the active profile's bucket.
    final named = widget.profileId;
    if (named != null &&
        named != sl<ViewerProfileStore>().dataProfileId) {
      return const PersonalTitleSummary();
    }
    final includeAdult = personalTitleAllowed(
      isAdult: true,
      adultMetadata:
          sl.isRegistered<PlaybackPrefs>() &&
              Hive.isBoxOpen(PlaybackPrefs.boxName)
          ? sl<PlaybackPrefs>().adultMetadata
          : false,
      profileLoaded: profileLoaded,
      isKids: sl<ViewerProfileStore>().activeProfile.isKids,
      incognito: IncognitoMode.on,
    );
    // Re-check adult classification against My List's current
    // flag when the title is saved there: the entry's save-time
    // snapshot may predate the title being marked adult, and the
    // stale snapshot must not let it count under a closed gate.
    final adultNow = <String>{
      if (sl.isRegistered<MyListStore>())
        for (final item in sl<MyListStore>().all())
          if (item.isAdult) '${item.sourceId}::${item.id}',
    };
    return summarizePersonalTitles(
      sl<PersonalTitleStore>().all(),
      includeAdult: includeAdult,
      isAdultNow: (entry) =>
          entry.sourceId != null &&
          entry.titleId != null &&
          adultNow.contains('${entry.sourceId}::${entry.titleId}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    final personal = _personalSummary;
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
                if (!personal.isEmpty)
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.statsPersonalTitle,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.statsPersonalRated(personal.ratedCount),
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        if (personal.averageRating != null)
                          Text(
                            l10n.statsPersonalAverage(
                              personal.averageRating!.toStringAsFixed(1),
                            ),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        Text(
                          l10n.statsPersonalNotes(
                            personal.noteCount + personal.episodeNoteCount,
                          ),
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        if (personal.topTags.isNotEmpty)
                          Text(
                            personal.topTags
                                .map((t) => '#${t.tag} (${t.count})')
                                .join('  '),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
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
