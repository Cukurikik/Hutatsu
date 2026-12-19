import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _statsKeys = [
  'statistics',
  'statisticsSubtitle',
  'statsSinceRecording',
  'statsLocalOnly',
  'statsPeriodMonth',
  'statsPeriodYear',
  'statsPeriodAll',
  'statsRecordedTime',
  'statsEstimatedTime',
  'statsUnknownDuration',
  'statsEpisodesFinished',
  'statsChaptersFinished',
  'statsPagesRead',
  'statsCurrentStreak',
  'statsLongestStreak',
  'statsTopGenre',
  'statsGenreCoverage',
  'statsTopFormat',
  'statsTopTitle',
  'statsNoGenreData',
  'statsEmpty',
  'statsEmptyPeriod',
  'statsLegacyTitle',
  'statsLegacyBody',
  'statsDownloadsDeferred',
  'statsShareWrapped',
  'statsWrappedTitle',
  'statsInvalidEntries',
  'statsDurationSeconds',
  'statsDurationMinutes',
  'statsDurationHoursMinutes',
  'statsRecordedCaveat',
  'statsSharePeriodMonth',
  'statsSharePeriodYear',
  'statsSharePeriodAll',
  'statsCurrentStreakAllTime',
  'statsLongestStreakAllTime',
  'statsBusiestDay',
  'statsFavoriteWeekday',
  'statsAveragePerActiveDay',
  'statsActiveDays',
  'statsPrevPeriodTitle',
  'statsPrevDeltaPercent',
  'statsPrevNoComparison',
  'statsPrevRecorded',
  'statsPrevEstimated',
  'statsPrevEpisodes',
  'statsPrevChapters',
  'statsMonthlyTrend',
  'statsTrendMonthLabel',
  'statsTopGenres',
  'statsTopTitles',
  'statsKidsGateNote',
  'statsKidsExcluded',
  'statsIncognitoNote',
  'statsShareBlocked',
];

Set<String> _placeholders(String value) =>
    RegExp(r'\{(\w+)\}').allMatches(value).map((m) => m.group(1)!).toSet();

void main() {
  test('statistics strings exist in exactly 12 ARB files with parity', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    Map<String, dynamic> read(File f) =>
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final en = read(File('lib/l10n/app_en.arb'));
    for (final file in files) {
      final arb = read(file);
      for (final key in _statsKeys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '${file.path} missing $key');
        expect((value as String).isNotEmpty, isTrue, reason: key);
        expect(
          _placeholders(value),
          _placeholders(en[key] as String),
          reason: '${file.path} $key placeholders',
        );
      }
    }
  });

  test('aggregation and ledger import no network or analytics', () {
    for (final path in [
      'lib/core/stats/stats_aggregate.dart',
      'lib/core/stats/wrapped_share_card.dart',
      'lib/core/stats/activity_ledger.dart',
      'lib/features/statistics/statistics_screen.dart',
    ]) {
      final source = File(path)
          .readAsLinesSync()
          .where((l) => l.startsWith('import'))
          .join('\n');
      for (final banned in [
        'package:dio',
        'package:http',
        'supabase',
        'firebase',
        'analytics',
      ]) {
        expect(
          source.toLowerCase().contains(banned),
          isFalse,
          reason: '$path must not reference $banned',
        );
      }
    }
  });

  test('ledger box is in the profile-delete purge list', () {
    final source = File(
      'lib/core/profiles/viewer_profile.dart',
    ).readAsStringSync();
    expect(source.contains("'activity_ledger'"), isTrue);
  });
}
