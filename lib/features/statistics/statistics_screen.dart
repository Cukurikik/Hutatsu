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
import '../../core/personal/personal_title_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import '../../core/stats/activity_ledger.dart';
import '../../core/stats/stats_aggregate.dart';
import '../../core/stats/streak_prefs.dart';
import '../../core/stats/wrapped_share_card.dart';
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

/// Signed percent label for the previous-period delta, locale
/// decimal separator included. A tiny non-zero delta never rounds
/// to a signless "0.0": below 0.05 it keeps two decimals, and below
/// 0.005 it reads as a signed bound ("<+0.01" / "<-0.01").
String statsDeltaPercentLabel(String localeName, double deltaPercent) {
  final abs = deltaPercent.abs();
  final digits = abs != 0 && abs < 0.05 ? 2 : 1;
  final format = NumberFormat.decimalPattern(localeName)
    ..minimumFractionDigits = digits
    ..maximumFractionDigits = digits;
  if (abs != 0 && abs < 0.005) {
    return '<${deltaPercent > 0 ? '+' : '-'}${format.format(0.01)}';
  }
  final body = format.format(deltaPercent);
  return deltaPercent > 0 ? '+$body' : body;
}

/// Recorded/estimated split as one labelled string: the two buckets
/// are never summed into an unlabelled total anywhere on this screen
/// or in the share text.
String _splitDurationLabel(
  AppLocalizations l10n,
  int recordedMs,
  int estimatedMs,
) {
  final recorded =
      '${l10n.statsRecordedTime}: ${statsDurationLabel(l10n, recordedMs)}';
  if (estimatedMs <= 0) return recorded;
  return '$recorded · ${l10n.statsEstimatedTime}: '
      '${statsDurationLabel(l10n, estimatedMs)}';
}

DateTime _parseLocalDate(String date) => DateTime(
  int.parse(date.substring(0, 4)),
  int.parse(date.substring(5, 7)),
  int.parse(date.substring(8, 10)),
);

/// The exact text a Wrapped share sends, from the privacy-safe card:
/// aggregates only — no profile name, account, or title of any kind,
/// ever. Deterministic for a given card and locale.
String buildWrappedShareText(
  AppLocalizations l10n,
  WrappedShareCard card, {
  bool showStreak = true,
}) {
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
    if (showStreak) l10n.statsCurrentStreakAllTime(card.currentStreak),
    if (showStreak) l10n.statsLongestStreakAllTime(card.longestStreak),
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
    this.shareOverride,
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

  /// Test seam: replaces the async share-sheet call so hang/throw
  /// paths are provable. Null runs the real share. No deadline is
  /// applied to sharing: the sheet legitimately waits on the user,
  /// so busy + honest error is the guard (P0 RB4 isi ulang 26).
  final Future<void> Function(String text)? shareOverride;

  /// Test seams for the fail-closed share gate; null resolves live
  /// from the profile store / incognito switch.
  final bool? identityLoadedOverride;
  /// Test seams: force the Kids gate / incognito state instead of
  /// reading the active profile and [IncognitoMode].
  final bool? isKidsOverride;
  final bool? incognitoOverride;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.all;

  /// True while a share is in flight: the button disables so a
  /// second tap cannot stack another sheet (isi ulang 26).
  bool _sharing = false;
  late StatsResult _result;
  List<LedgerEntry> _entries = const [];
  int _invalidEntries = 0;
  DateTime? _since;
  LegacySummary _legacy = const LegacySummary();

  /// Live privacy/profile inputs (same gate listenable Detail
  /// uses, plus the personal store's revision): flipping to
  /// Kids/incognito, switching profile/account, or saving a note
  /// must update or hide the personal card at once, not at the
  /// next unrelated rebuild.
  Listenable? _liveChanges;
  ProfileId? _computedProfileId;
  String _computedOwner = 'local';
  bool _computedIdentityLoaded = false;

  ({String owner, ProfileId profileId, bool loaded, bool matches})
  get _identity {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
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
          loaded && (widget.profileId == null || widget.profileId == profileId),
    );
  }

  bool get _streakVisible {
    final identity = _identity;
    return StreakPrefs.visible(
      enabled: StreakPrefs.enabledFor(identity.owner, identity.profileId),
      incognito: _incognito,
      identityLoaded: identity.loaded && _computedIdentityLoaded,
      identityMatches:
          identity.matches &&
          identity.owner == _computedOwner &&
          identity.profileId == _computedProfileId,
    );
  }

  bool get _streakToggleOffered {
    final identity = _identity;
    return identity.loaded &&
        identity.matches &&
        identity.owner == _computedOwner &&
        identity.profileId == _computedProfileId &&
        !_incognito;
  }

  ActivityLedger get _ledger => widget.ledger ?? sl<ActivityLedger>();

  /// Kids gate, fail-closed: the active profile decides unless a test
  /// override is set. No registered store means the profile is
  /// unknown, so the gate applies — never fail open into ungated
  /// adult/unknown titles.
  bool get _isKids =>
      widget.isKidsOverride ??
      (!sl.isRegistered<ViewerProfileStore>() ||
          sl<ViewerProfileStore>().activeProfile.isKids);

  bool get _incognito => widget.incognitoOverride ?? IncognitoMode.on;

  void _onIncognitoChanged() {
    if (mounted) setState(() {});
  }

  ViewerProfileStore? _profileStore;

  /// A profile switch (or a Kids toggle on the active profile) while
  /// this screen is open must re-gate the numbers at once: showing
  /// the previous profile's ungated totals under a Kids banner would
  /// leak exactly what the gate exists to hide.
  void _onProfileChanged() {
    if (mounted) setState(_compute);
  }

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
    _liveChanges = Listenable.merge([
      detailSensitiveMediaGateChanges(),
      if (sl.isRegistered<ViewerProfileStore>())
        sl<ViewerProfileStore>().revision,
      if (sl.isRegistered<PersonalTitleStore>())
        sl<PersonalTitleStore>().revision,
    ]);
    _liveChanges!.addListener(_onLiveChange);
    // Toggling incognito while this screen is open must take effect
    // at once (banner + share off), not on the next visit.
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
    StreakPrefs.revision.addListener(_onIncognitoChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      _profileStore = sl<ViewerProfileStore>();
      _profileStore!.active.addListener(_onProfileChanged);
      _profileStore!.revision.addListener(_onProfileChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().identityRevision
          .addListener(_onGateChanged);
    }
    IncognitoMode.notifier.addListener(_onGateChanged);
    }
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
  void didUpdateWidget(StatisticsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isKidsOverride != widget.isKidsOverride) _compute();
  }

  @override
  void dispose() {
    _liveChanges?.removeListener(_onLiveChange);
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    StreakPrefs.revision.removeListener(_onIncognitoChanged);
    _profileStore?.active.removeListener(_onProfileChanged);
    _profileStore?.revision.removeListener(_onProfileChanged);
    IncognitoMode.notifier.removeListener(_onGateChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().identityRevision
          .removeListener(_onGateChanged);
    }
    if (_ledger.hasPending) _ledger.flush();
    super.dispose();
  }

  void _compute() {
    final profileId = _profileId;
    _computedProfileId = profileId;
    final identity = _identity;
    _computedOwner = identity.owner;
    _computedIdentityLoaded = identity.loaded;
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
      kidsSafeOnly: _isKids,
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
      // No store and no override: fail closed like the screen gate,
      // never guess an adult profile.
      isKids:
          widget.isKidsOverride ?? (store?.activeProfile.isKids ?? true),
      incognito: widget.incognitoOverride ?? IncognitoMode.on,
      since: _since,
      invalidEntries: _invalidEntries,
    );
  }

  Future<void> _share() async {
    if (_sharing) return;
    // Re-resolve at tap time: a gate that closed after build (Kids
    // switch, incognito on, identity reload) must not share. A
    // blocked attempt persists nothing.
    final card = _shareOutcome().card;
    if (card == null) return;
    final text = buildWrappedShareText(
      context.l10n,
      card,
      showStreak: _streakVisible,
    );
    final onShare = widget.onShare;
    if (onShare != null) {
      onShare(text);
      return;
    }
    // Busy + honest error: a throwing share sheet must not be an
    // unhandled error or a silent dead tap (isi ulang 26).
    setState(() => _sharing = true);
    try {
      final shareOverride = widget.shareOverride;
      if (shareOverride != null) {
        await shareOverride(text);
      } else {
        await SharePlus.instance.share(ShareParams(text: text));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// Personal ratings/notes aggregate for the active profile,
  /// read live from the local store. Entries count only while
  /// the same fail-closed identity/incognito gate Detail uses
  /// is open; a profile that has not loaded yet counts nothing,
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
    // The guard above already returned empty for an unloaded profile
    // or incognito; past it every entry counts, adult or not.
    return summarizePersonalTitles(sl<PersonalTitleStore>().all());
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
              // Build the whole (short) card list so semantics for
              // every card exist without scrolling first.
              scrollCacheExtent: const ScrollCacheExtent.pixels(4000),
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
                if (_isKids) ...[
                  const SizedBox(height: 8),
                  _noteCard(l10n.statsKidsGateNote),
                  if (result.excludedKidsEntries > 0)
                    Text(
                      l10n.statsKidsExcluded(result.excludedKidsEntries),
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                ],
                if (_incognito) ...[
                  const SizedBox(height: 8),
                  _noteCard(l10n.statsIncognitoNote),
                ],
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
                    SwitchListTile(
                      key: const ValueKey('streak-toggle'),
                      title: Text(l10n.statsStreakToggle),
                      value: StreakPrefs.enabledFor(
                        _identity.owner,
                        _identity.profileId,
                      ),
                      onChanged: (value) => StreakPrefs.setEnabledFor(
                        _identity.owner,
                        _identity.profileId,
                        value,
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
                  if (result.busiestDay != null)
                    _statCard(
                      l10n.statsBusiestDay,
                      DateFormat.yMMMd(
                        l10n.localeName,
                      ).format(_parseLocalDate(result.busiestDay!)),
                      detail: _splitDurationLabel(
                        l10n,
                        result.busiestDayRecordedMs,
                        result.busiestDayEstimatedMs,
                      ),
                    ),
                  if (result.favoriteWeekday != null)
                    _statCard(
                      l10n.statsFavoriteWeekday,
                      // 2024-01-01 was a Monday: weekday 1-7 maps
                      // onto that week for a localized weekday name.
                      DateFormat.EEEE(l10n.localeName).format(
                        DateTime(2024, 1, result.favoriteWeekday!),
                      ),
                      detail: _splitDurationLabel(
                        l10n,
                        result.favoriteWeekdayRecordedMs,
                        result.favoriteWeekdayEstimatedMs,
                      ),
                    ),
                  _statCard(
                    l10n.statsAveragePerActiveDay,
                    _splitDurationLabel(
                      l10n,
                      result.averageRecordedMsPerActiveDay.round(),
                      result.averageEstimatedMsPerActiveDay.round(),
                    ),
                    detail: l10n.statsActiveDays(result.activeDays),
                  ),
                  if (result.topGenres.isNotEmpty)
                    _rankedCard(
                      l10n.statsTopGenres,
                      result.topGenres,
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
                    _rankedCard(l10n.statsTopTitles, result.topTitles),
                ],
                if (_period != StatsPeriod.all) _prevCard(l10n, result),
                // An all-zero trend adds nothing over the honest
                // empty state; show it once any month has time.
                if (result.monthlyTrend.any((t) => t.totalMs > 0))
                  _trendCard(l10n, result),
                // Legacy titles carry no adult proof, so the legacy
                // summary is hidden on a Kids profile (see gate note).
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
                if (!_isKids && !_legacy.isEmpty) ...[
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
              ],
            ),
      // Sticky share button: always visible and one D-pad step from
      // the period selector on TV, however long the card list grows.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Builder(
            builder: (context) {
              final outcome = _shareOutcome();
              final privacyBlocked =
                  outcome.block != null &&
                  outcome.block != WrappedShareBlock.empty;
              return Column(
                mainAxisSize: MainAxisSize.min,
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
                    onPressed: outcome.canShare && !_sharing ? _share : null,
                    icon: const Icon(Icons.share_rounded),
                    label: Text(l10n.statsShareWrapped),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _noteCard(String text) => _card(
    Semantics(
      label: text,
      child: ExcludeSemantics(
        child: Text(
          text,
          style: TextStyle(color: AppColors.textPrimary),
        ),
      ),
    ),
  );

  /// Top-5 ranked list (genres/titles): rank, name, and the labelled
  /// recorded/estimated split. Text-only rows, so D-pad focus walks
  /// straight past them to the share button.
  Widget _rankedCard(
    String title,
    List<RankedStat> ranked, {
    String? detail,
  }) {
    final l10n = context.l10n;
    final top = ranked.take(5).toList();
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(
              detail,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
          for (var i = 0; i < top.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                label:
                    '${i + 1}. ${top[i].name}: '
                    '${_splitDurationLabel(l10n, top[i].recordedMs, top[i].estimatedMs)}',
                child: ExcludeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${i + 1}',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          top[i].name,
                          style: TextStyle(color: AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _splitDurationLabel(
                            l10n,
                            top[i].recordedMs,
                            top[i].estimatedMs,
                          ),
                          textAlign: TextAlign.end,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _prevCard(AppLocalizations l10n, StatsResult result) {
    final delta = result.prevDeltaPercent;
    final signed = delta == null
        ? null
        : statsDeltaPercentLabel(l10n.localeName, delta);
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.statsPrevPeriodTitle,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            signed == null
                ? l10n.statsPrevNoComparison
                : l10n.statsPrevDeltaPercent(signed),
            style: TextStyle(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.statsPrevRecorded(
              statsDurationLabel(l10n, result.prevRecordedMs),
            ),
            style: TextStyle(color: AppColors.textSecondary),
          ),
          if (result.prevEstimatedMs > 0)
            Text(
              l10n.statsPrevEstimated(
                statsDurationLabel(l10n, result.prevEstimatedMs),
              ),
              style: TextStyle(color: AppColors.textSecondary),
            ),
          Text(
            l10n.statsPrevEpisodes(result.prevEpisodes),
            style: TextStyle(color: AppColors.textSecondary),
          ),
          Text(
            l10n.statsPrevChapters(result.prevChapters),
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 6-month trend as plain bars: no package, no focus stops, and a
  /// semantics label per month carrying the recorded/estimated split.
  Widget _trendCard(AppLocalizations l10n, StatsResult result) {
    var maxMs = 0;
    for (final point in result.monthlyTrend) {
      if (point.totalMs > maxMs) maxMs = point.totalMs;
    }
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.statsMonthlyTrend,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < result.monthlyTrend.length; i++)
                Expanded(
                  child: Semantics(
                    // The last bar is the current, unfinished month:
                    // marked in semantics, outline, and label weight
                    // so it never reads as a full month.
                    label:
                        l10n.statsTrendMonthLabel(
                          DateFormat.yMMM(l10n.localeName).format(
                            DateTime(
                              result.monthlyTrend[i].year,
                              result.monthlyTrend[i].month,
                            ),
                          ),
                          statsDurationLabel(
                            l10n,
                            result.monthlyTrend[i].recordedMs,
                          ),
                          statsDurationLabel(
                            l10n,
                            result.monthlyTrend[i].estimatedMs,
                          ),
                        ) +
                        (i == result.monthlyTrend.length - 1
                            ? ' (${l10n.statsMonthlyTrend})'
                            : ''),
                    child: ExcludeSemantics(
                      child: Column(
                        children: [
                          SizedBox(
                            height: 72,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: 18,
                                height: maxMs == 0
                                    ? 2
                                    : (result.monthlyTrend[i].totalMs /
                                              maxMs *
                                              64)
                                          .clamp(2, 64),
                                decoration: BoxDecoration(
                                  color: result.monthlyTrend[i].totalMs > 0
                                      ? AppColors.accent
                                      : AppColors.surface2,
                                  borderRadius: BorderRadius.circular(4),
                                  border:
                                      i == result.monthlyTrend.length - 1
                                      ? Border.all(
                                          color: AppColors.textPrimary,
                                          width: 1.5,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat.MMM(l10n.localeName).format(
                              DateTime(
                                result.monthlyTrend[i].year,
                                result.monthlyTrend[i].month,
                              ),
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: i == result.monthlyTrend.length - 1
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              fontWeight:
                                  i == result.monthlyTrend.length - 1
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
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
