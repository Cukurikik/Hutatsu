// Gerbang determinisme suite / anti-flake (P3, audit 20 Des 2026).
//
// Audit basis vc23804: CI menjalankan `flutter test --concurrency=2`
// tanpa retry, tanpa --exclude, tanpa continue-on-error — flake
// TIDAK ditutupi, dan gerbang ini menjaga keadaan itu tetap begitu:
// karantina dengan skip/retry/exclude adalah pelemahan test dan
// dilarang. Flake yang terbukti dicatat di registry bawah dan tetap
// JALAN; perbaikannya adalah akar determinisme (seed, jam palsu,
// best-of, jendela longgar), bukan menyembunyikan kegagalan.
//
// Sumber nondeterminisme terukur di test/ (berkas *_test.dart):
// - DateTime.now(): 152 kemunculan di 85 berkas (inventaris per berkas;
//   diukur ulang rotasi RB1 vc23907: berkas jarum stack siklus248).
// - Stopwatch(: 28 kemunculan di 17 berkas (anggaran wall-clock).
// - Random() tanpa seed / Random.secure(): 0 — semua Random ber-seed.
// - Future.delayed nyata >= 1 detik: 1 baris terinventaris.
// - sleep(: 0.
// Inventaris bersifat ratchet PERSIS per berkas: berkas baru, jumlah
// naik, dan entri basi (sudah dibersihkan tapi masih tercatat)
// semuanya gagal. Menambah entri butuh keputusan eksplisit mengubah
// file ini dalam commit yang sama; menyusutkan inventaris wajib
// memperbarui daftarnya di commit yang sama juga.
//
// Bukti deterministik berulang (Helium 3 vCPU, ronde P3): 2 test
// stopForExtension (echo_library) dijalankan 3x terpisah, lulus
// 2/2 setiap kali. Suite penuh +
// Emuly tetap gerbang merge >= 8 GiB.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _selfPath = 'test/core/quality/flake_determinism_gate_test.dart';

/// Flake terbukti dari laporan ronde sebelumnya. Berkasnya wajib ada,
/// penanda testnya wajib masih ada, dan berkasnya tidak boleh
/// mengandung skip — flake tetap jalan sampai akarnya diperbaiki.
const List<(String, String, String)> _knownFlakes = <(String, String, String)>[
  (
    'test/core/echo/echo_library_test.dart',
    'stopForExtension',
    'flake lintas gelombang; akar async stop, rerun terisolasi lulus',
  ),
  (
    'test/companion_settings_test.dart',
    'golden',
    'golden remote sensitif rendering font CI; perbaiki golden, '
        'jangan exclude (komentar ci.yml)',
  ),
  (
    'test/core/quality/frame_budget_gate_test.dart',
    'frame budget',
    'rasio wall-clock runtuh di bawah beban paralel; best-of-15 '
        'dengan repeats, nilai tidak berubah',
  ),
  (
    'test/features/sources/suggested_repos_test.dart',
    'suggested',
    'jendela test di bawah beban suite penuh; anggaran dilonggarkan '
        'tanpa mengubah perilaku yang diuji',
  ),
];

Map<String, int> _countPerFile(RegExp pattern) {
  final counts = <String, int>{};
  for (final entity in Directory('test').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('_test.dart')) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (path == _selfPath) continue;
    final n = pattern.allMatches(entity.readAsStringSync()).length;
    if (n > 0) counts[path] = n;
  }
  return counts;
}

List<String> _linesMatching(RegExp pattern) {
  final hits = <String>[];
  for (final entity in Directory('test').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('_test.dart')) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (path == _selfPath) continue;
    for (final line in entity.readAsLinesSync()) {
      if (pattern.hasMatch(line)) hits.add('$path :: ${line.trim()}');
    }
  }
  hits.sort();
  return hits;
}

void main() {
  group('P3 flake determinism gate', () {
    test('CI test step cannot mask flakes (no retry/exclude/continue)', () {
      final ci = File('.github/workflows/ci.yml')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(ci, contains('run: flutter test --concurrency=2'));
      for (final banned in <String>[
        '--exclude',
        'continue-on-error: true',
        'nick-fields/retry',
        'retry-action',
        '--test-randomize-ordering-seed=random',
      ]) {
        expect(
          ci,
          isNot(contains(banned)),
          reason: 'CI must not mask flakes via $banned',
        );
      }
    });

    test('no unseeded Random or secure Random in tests', () {
      expect(_linesMatching(RegExp(r'Random\(\s*\)')), isEmpty);
      expect(_linesMatching(RegExp(r'Random\.secure\(')), isEmpty);
      expect(_linesMatching(RegExp(r'^\s*sleep\(')), isEmpty);
    });

    test('known flakes stay running: file, marker present, no skip', () {
      for (final (path, marker, _) in _knownFlakes) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: '$path must exist');
        final text = file.readAsStringSync();
        expect(
          text,
          contains(marker),
          reason: '$path must still contain $marker',
        );
        expect(
          RegExp(r'^\s*skip\s*:', multiLine: true).hasMatch(text),
          isFalse,
          reason: '$path must not quarantine flakes with skip',
        );
      }
    });

    test('real Future.delayed >= 1s inventory is exact', () {
      expect(
        _linesMatching(
          RegExp(
            r'Future\.delayed\(const Duration\((seconds|minutes):\s*[1-9]',
          ),
        ),
        _expectedRealDelays,
      );
    });

    test('DateTime.now per-file inventory is exact ratchet', () {
      expect(_countPerFile(RegExp(r'DateTime\.now\(')), _expectedDateTimeNow);
    });

    test('Stopwatch per-file inventory is exact ratchet', () {
      expect(_countPerFile(RegExp(r'Stopwatch\(')), _expectedStopwatch);
    });
  });
}

const List<String> _expectedRealDelays = <String>[
  'test/features/player/player_watch_page_test.dart :: await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));',
];

const Map<String, int> _expectedDateTimeNow = <String, int>{
  // Rotasi RB5 vc23915: pin box siklus132/133/137/157/211 memakai
  // DateTime.now sebagai stamp junk/sah; inventaris diukur ulang persis.
  'test/core/playback/category_sync_meta_box_siklus211_test.dart': 1,
  'test/core/state/session_snapshot_box_siklus157_test.dart': 1,
  'test/core/zmode/genre_catalog_box_siklus133_test.dart': 1,
  'test/core/zmode/genre_catalog_box_siklus137_test.dart': 1,
  'test/features/detail/detail_restoration_box_siklus132_test.dart': 1,
  // Rotasi RB2 vc23911: pin siklus79/80/82/107 memakai DateTime.now
  // sebagai stamp junk/sah; inventaris diukur ulang persis.
  'test/core/playback/siklus107_rb2_series_sync_meta_box_test.dart': 1,
  'test/core/playback/siklus79_rb2_playback_junk_test.dart': 1,
  'test/core/playback/siklus80_rb2_health_huge_stamp_test.dart': 1,
  'test/core/playback/siklus82_rb2_playback_blank_key_test.dart': 1,
  'test/siklus81_rb3/schedule_partial_banner_test.dart': 1,
  'test/aniyomi/nsfw_aniyomi_filter_test.dart': 1,
  'test/aniyomi/source_switcher_aniyomi_test.dart': 1,
  'test/core/background/ios_background_tasks_test.dart': 7,
  'test/core/backup/backup_cloud_supabase_test.dart': 1,
  'test/core/dexgate/dex_gate_r52fix_test.dart': 1,
  'test/core/dexgate/dex_gate_test.dart': 2,
  'test/core/discord/discord_browsing_adversarial_test.dart': 1,
  'test/core/echo/echo_catalog_test.dart': 1,
  'test/core/echo/echo_test.dart': 2,
  'test/core/hutatsu_plugin/hutatsu_plugin_install_manager_test.dart': 1,
  'test/core/hutatsu_plugin_extension/dex_loader_test.dart': 1,
  'test/core/network/public_http_cache_test.dart': 1,
  'test/core/notify/push_background_inbox_test.dart': 1,
  'test/core/notify/siklus140_rb4_durian_test.dart': 2,
  'test/core/notify/siklus147_rb4_durian_test.dart': 2,
  'test/core/notify/siklus156_rb4_durian_test.dart': 1,
  'test/core/notify/siklus168_rb4_durian_test.dart': 1,
  'test/core/notify/push_service_test.dart': 6,
  'test/core/playback/hls_inspector_heal_a3_test.dart': 3,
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
  'test/core/sync/personal_annotation_sync_test.dart': 3,
  'test/core/time/clock_test.dart': 7,
  'test/core/tracker/betaseries_service_test.dart': 8,
  'test/core/tracker/fetch_entry_stale_s62_test.dart': 3,
  'test/core/tracker/fetch_list_write_s63_test.dart': 2,
  'test/core/tracker/jarum64_s64_test.dart': 4,
  'test/core/tracker/jarum65_s65_test.dart': 2,
  'test/core/tracker/oauth_callback_ay11_test.dart': 8,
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
  'test/features/home/cubit/because_you_inputs_test.dart': 1,
  'test/features/home/detail_handoff_banner_test.dart': 1,
  'test/features/home/home_loaded_empty_test.dart': 2,
  'test/features/home/tv_search_style_test.dart': 1,
  'test/features/schedule/schedule_calendar_cubit_test.dart': 2,
  'test/features/schedule/schedule_calendar_view_test.dart': 2,
  'test/features/schedule/schedule_export_ics_test.dart': 1,
  'test/features/schedule/schedule_export_ics_tv_test.dart': 1,
  'test/features/schedule/schedule_screen_test.dart': 2,
  'test/features/schedule/schedule_screen_tv_test.dart': 1,
  'test/features/search/browse_sources_screen_test.dart': 1,
  // Rotasi RB4 vc23896: snapshot sesi memakai cap waktu kini agar
  // tawaran restore tidak basi; diinventaris persis.
  'test/features/shell/session_restore_prompt_test.dart': 1,
  'test/features/settings/plugin_settings_screen_test.dart': 2,
  'test/features/settings/support_screen_test.dart': 1,
  'test/features/sources/hutatsu_add_repo_recommended_test.dart': 1,
  'test/features/sources/hutatsu_sources_screen_test.dart': 1,
  'test/features/sources/mode_filtered_sources_test.dart': 1,
  'test/features/sources/reading_source_buckets_test.dart': 2,
  'test/features/sources/sources_bloc_human_error_test.dart': 1,
  'test/features/sources/sources_screen_redesign_test.dart': 1,
  'test/features/transfer/transfer_review_fix_test.dart': 1,
  'test/provider/provider_registry_test.dart': 1,
  // Rotasi RB6 vc23901: berkas test baru dari stack gabungan.
  'test/core/provider/default_repo_seed_test.dart': 1,
  'test/features/downloads/p0_library_download_flow_test.dart': 2,
  'test/features/history/history_screen_test.dart': 1,
  // Rotasi RB1 vc23907: berkas test baru stack siklus248.
  'test/core/network/jarum162_s162_test.dart': 4,
  'test/core/tracker/jarum67_s67_test.dart': 1,
  'test/core/tracker/jarum91_s91_test.dart': 1,
  'test/core/tracker/jarum92_s92_test.dart': 1,
  'test/core/tracker/jarum93_s93_test.dart': 1,
  'test/core/tracker/jarum94_s94_test.dart': 1,
  'test/core/tracker/jarum95_s95_test.dart': 1,
  'test/core/tracker/jarum96_s96_test.dart': 1,
  'test/core/tracker/jarum97_s97_test.dart': 1,
  'test/core/tracker/jarum101_s101_test.dart': 1,
  'test/core/tracker/jarum102_s102_test.dart': 1,
  'test/core/tracker/jarum121_s121_test.dart': 1,
  'test/core/tracker/jarum143_s143_test.dart': 2,
  'test/features/auth/jarum152_s152_test.dart': 2,
};

const Map<String, int> _expectedStopwatch = <String, int>{
  'test/core/background/ios_background_tasks_test.dart': 1,
  'test/core/boot/app_sync_controller_test.dart': 3,
  'test/core/echo/echo_library_test.dart': 1,
  'test/core/nuvio/nuvio_test.dart': 2,
  'test/core/profiles/profile_sources_adversarial_test.dart': 1,
  'test/core/profiles/synced_profile_lock_store_test.dart': 2,
  'test/core/profiles/viewer_profile_store_test.dart': 1,
  'test/core/quality/frame_budget_gate_test.dart': 1,
  'test/core/seanime/seanime_test.dart': 2,
  'test/core/zmode/chosen_source_budget_test.dart': 1,
  'test/core/zmode/progressive_resolve_test.dart': 3,
  'test/core/zmode/sweep_waves_test.dart': 1,
  'test/download/chapter_downloader_failure_test.dart': 1,
  'test/download/chapter_store_cache_test.dart': 4,
  'test/features/home/home_screen_tv_test.dart': 1,
  'test/features/search/browse_source_link_test.dart': 1,
  'test/features/detail/detail_offline_cache_test.dart': 1,
  'test/features/sources/stremio_directory_test.dart': 2,
  // Rotasi RB4 vc23896: deadline unduh font dibuktikan dengan
  // elapsed nyata <5 dtk; diinventaris persis.
  'test/features/player/subtitle_font_service_test.dart': 1,
};
