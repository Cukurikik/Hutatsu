// P3 flake-suite gate: quarantine is a registry + rerun protocol, never
// a skip/retry/exclude. Masking a flake (skip, retry action,
// continue-on-error, --exclude) weakens the suite and is forbidden;
// a quarantined test stays in the suite and must pass targeted reruns
// repeatedly before anyone calls it deterministic. This gate pins the
// anti-masking CI shape and ratchets the measured nondeterminism
// inventory on this branch: any new/grown/stale entry fails here and
// forces an explicit, reviewed inventory update instead of silent drift.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _self = 'test/core/quality/flake_determinism_gate_test.dart';

Map<String, String> _testSources() {
  final out = <String, String>{};
  for (final e in Directory('test').listSync(recursive: true)) {
    if (e is File && e.path.endsWith('.dart')) {
      final path = e.path.replaceAll('\\', '/');
      if (path != _self) out[path] = e.readAsStringSync();
    }
  }
  return out;
}

Map<String, int> _inventory(Map<String, String> sources, RegExp pattern) {
  final out = <String, int>{};
  for (final entry in sources.entries) {
    final n = pattern.allMatches(entry.value).length;
    if (n > 0) out[entry.key] = n;
  }
  return out;
}

void main() {
  final sources = _testSources();

  test('CI runs the full suite with no flake masking', () {
    final lines = File('.github/workflows/ci.yml')
        .readAsLinesSync()
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    expect(
      lines.where((l) => l == 'run: flutter test --concurrency=2'),
      hasLength(1),
      reason: 'CI test step must stay the exact full-suite command',
    );
    final joined = lines.join('\n');
    for (final banned in [
      '--exclude',
      'continue-on-error',
      'retry',
      '--test-randomize-ordering-seed',
      '--update-goldens',
    ]) {
      expect(joined, isNot(contains(banned)),
          reason: 'flake masking in CI: $banned');
    }
    // The JS runtime bridge is provisioned, not excluded: box-local
    // failures without it are environmental, never a reason to drop
    // the provider tests from CI.
    expect(joined, contains('LIBQUICKJSC_TEST_PATH'));
  });

  test('no unseeded Random or sleep anywhere in tests', () {
    expect(_inventory(sources, RegExp(r'\bRandom\(\)')), isEmpty);
    expect(_inventory(sources, RegExp(r'\bsleep\(')), isEmpty);
  });

  test('Random.secure in tests is exactly the ephemeral TLS fixture', () {
    // Certificate generation for a local TLS fixture; the randomness
    // never reaches an assertion. Any other use must be reviewed here.
    expect(
      _inventory(sources, RegExp(r'Random\.secure')),
      {'test/support/ephemeral_tls_certificates.dart': 1},
    );
  });

  test('zero skip markers in the whole test tree', () {
    for (final marker in ['@Skip', 'skip: true', 'markTestSkipped']) {
      expect(_inventory(sources, RegExp(RegExp.escape(marker))), isEmpty,
          reason: 'skipping is weakening, not quarantine: $marker');
    }
  });

  test('quarantine registry: proven flakes stay present and unskipped', () {
    // path -> marker that must remain, with the evidence for listing.
    const registry = <String, String>{
      // Flaked once under full-suite concurrency (P2 plantain run:
      // suite -85 vs baseline -84), green on targeted rerun. Stays in
      // the suite; rerun targeted 3x before calling it deterministic.
      'test/features/detail/wrong_title_sheet_test.dart':
          'wrong_title_sheet.dart',
      // Only golden test; CI header records font-rendering flake risk
      // and orders fixing the golden, never excluding it.
      'test/companion_settings_test.dart': 'matchesGoldenFile',
    };
    for (final entry in registry.entries) {
      final src = sources[entry.key];
      expect(src, isNotNull, reason: 'quarantined file vanished: ${entry.key}');
      expect(src, contains(entry.value),
          reason: 'quarantine marker gone: ${entry.key}');
      expect(src, isNot(contains('skip: true')));
      expect(src, isNot(contains('@Skip')));
    }
  });

  test('ratchet: DateTime.now() inventory per test file is exact', () {
    expect(_inventory(sources, RegExp(r'DateTime\.now\(\)')), {
      'test/aniyomi/nsfw_aniyomi_filter_test.dart': 1,
      'test/aniyomi/source_switcher_aniyomi_test.dart': 1,
      'test/core/backup/backup_cloud_supabase_test.dart': 1,
      'test/core/dexgate/dex_gate_r52fix_test.dart': 1,
      'test/core/dexgate/dex_gate_test.dart': 2,
      'test/core/discord/discord_browsing_adversarial_test.dart': 1,
      'test/core/echo/echo_test.dart': 2,
      'test/core/playback/library_quarantine_recovery_test.dart': 1,
      'test/core/playback/source_playback_health_test.dart': 2,
      'test/core/playback/watch_history_supabase_test.dart': 4,
      'test/core/profiles/profile_sources_adversarial_test.dart': 1,
      'test/core/profiles/profile_sources_test.dart': 1,
      'test/core/profiles/synced_profile_lock_store_test.dart': 1,
      'test/core/provider/ensure_runtime_loaded_test.dart': 1,
      'test/core/provider/js_call_scheduler_test.dart': 2,
      'test/core/provider/provider_logo_test.dart': 3,
      'test/core/provider/registry_revision_test.dart': 1,
      'test/core/reading/read_history_test.dart': 1,
      'test/core/stremio/stremio_subtitles_test.dart': 2,
      'test/core/time/clock_test.dart': 7,
      'test/core/ui/source_picker_icons_test.dart': 1,
      'test/core/ui/source_picker_test.dart': 2,
      'test/core/ui/source_switcher_lnreader_test.dart': 1,
      'test/core/ui/source_switcher_mihon_test.dart': 1,
      'test/core/ui/source_switcher_perf_test.dart': 2,
      'test/core/zmode/anilist_catalogue_test.dart': 1,
      'test/core/zmode/mal_airing_next_episode_test.dart': 1,
      'test/core/zmode/mal_season_rows_test.dart': 2,
      'test/features/detail/detail_offline_cache_test.dart': 1,
      'test/features/detail/reading_detail_routing_test.dart': 1,
      'test/features/home/home_loaded_empty_test.dart': 2,
      'test/features/home/tv_search_style_test.dart': 1,
      'test/features/schedule/schedule_screen_test.dart': 1,
      'test/features/schedule/schedule_screen_tv_test.dart': 1,
      'test/features/search/browse_sources_screen_test.dart': 1,
      'test/features/settings/plugin_settings_screen_test.dart': 2,
      'test/features/sources/hutatsu_add_repo_recommended_test.dart': 1,
      'test/features/sources/hutatsu_sources_screen_test.dart': 1,
      'test/features/sources/mode_filtered_sources_test.dart': 1,
      'test/features/sources/reading_source_buckets_test.dart': 2,
      'test/features/sources/sources_screen_redesign_test.dart': 1,
      'test/provider/provider_registry_test.dart': 1,
      'test/support/picker_deps.dart': 1,
    });
  });

  test('ratchet: Stopwatch inventory per test file is exact', () {
    expect(_inventory(sources, RegExp(r'Stopwatch\(')), {
      'test/core/boot/app_sync_controller_test.dart': 3,
      'test/core/nuvio/nuvio_test.dart': 2,
      'test/core/profiles/profile_sources_adversarial_test.dart': 1,
      'test/core/profiles/synced_profile_lock_store_test.dart': 2,
      'test/core/profiles/viewer_profile_store_test.dart': 1,
      'test/core/seanime/seanime_test.dart': 2,
      'test/core/zmode/chosen_source_budget_test.dart': 1,
      'test/core/zmode/progressive_resolve_test.dart': 3,
      'test/core/zmode/sweep_waves_test.dart': 1,
      'test/download/chapter_downloader_failure_test.dart': 1,
      'test/download/chapter_store_cache_test.dart': 4,
      'test/features/detail/detail_offline_cache_test.dart': 1,
      'test/features/home/home_screen_tv_test.dart': 1,
      'test/features/search/browse_source_link_test.dart': 1,
      'test/features/sources/stremio_directory_test.dart': 2,
    });
  });

  test('ratchet: real Future.delayed >= 1s inventory is exact', () {
    expect(
      _inventory(
          sources, RegExp(r'Future\.delayed\(const Duration\((seconds|minutes):')),
      {'test/features/player/player_watch_page_test.dart': 1},
    );
  });
}
