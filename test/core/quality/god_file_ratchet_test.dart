// Ratchet god file gelombang baru (P10, audit 20 Des 2026).
//
// Tujuan: file tulisan tangan yang sudah besar tidak boleh tumbuh
// diam-diam, dan file besar baru tidak boleh lahir tanpa keputusan
// eksplisit. Ambang 1.500 baris adalah konvensi ronde ini (skill
// arsitektur tidak menetapkan angka baris file); yang dijaga adalah
// arahnya: baseline hanya boleh menyusut. Menaikkan angka baseline
// atau menambah entri butuh alasan eksplisit dalam commit yang sama;
// menurunkan wajib begitu file menyusut sampai ambang atau di
// bawahnya (entri basi gagal agar daftar tidak menggelembung).
// Penyusutan yang masih
// di atas ambang sebaiknya diikuti penurunan baseline pada commit
// yang sama agar ruang tumbuh tidak kembali.
//
// Cakupan: lib/**/*.dart tulisan tangan. Dikecualikan: lib/l10n/
// (hasil gen-l10n dari ARB), *.g.dart dan *.freezed.dart (hasil
// generate). Pemecahan file yang sudah antre (echo_player,
// injector, detail_subtitle_matrix, hutatsu_ext_b_html,
// transfer_payload) tidak disentuh ronde ini; gate ini menjaga
// sisanya agar gelombang berikutnya tidak bertambah.
//
// Basis terukur ulang saat merge gelombang 12 Luna (vc23812): 38 file di atas
// ambang, total 89884 baris. Saat merge, baseline wajib
// diukur ulang pada head merge karena branch lain mengubah file
// yang sama; angka di sini adalah potret branch ini, bukan klaim
// tentang main.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const int _threshold = 1500;

// Rotasi RB4 vc23896: stack gabungan durian+yuzu siklus68-102 mendarat; baseline diukur ulang persis di head rotasi, ratchet tetap hanya turun sesudah ini.
// Rotasi RB2 vc23891: stack gabungan RB2 (Helium reader komik, union detail film/novel/native, AY8-AY31) mendarat di atas main; baseline diukur ulang persis di head rotasi, ratchet tetap hanya turun sesudah ini, pemecahan/refactor tetap antrean terpisah.
// Rotasi RB1 vc23888: stack RB1 (tracker generation guards,
// translation settings, novel reader, l10n) mendarat di atas main;
// 4 file tracker/shosetsu melewati ambang karena fitur RB1 dan 4
// file tumbuh karena wiring RB1. Baseline diukur ulang persis di
// head rotasi; pemecahan file tetap antrean arsitektur terpisah.
// Rotasi RB5 vc23900: portable_export/sources_backup/echo_lrclib
// melewati ambang karena stack backup/Echo s.d. siklus118 dan
// echo_sources_screen tumbuh 1781->1820; baseline diukur ulang
// persis di head rotasi, pemecahan tetap antrean terpisah.
// Rotasi RB1 vc23907: stack siklus248+OneSignal+index Cloudflare+pin
// Ed25519 mendarat di atas main RB6; anilist/simkl melewati ambang dan
// 5 file tumbuh karena lineage RB1. Baseline diukur ulang persis di
// head rotasi; pemecahan file tetap antrean arsitektur terpisah.
const Map<String, int> _baseline = <String, int>{
  // Rotasi RB2 vc23911: _PrefsBox fail-closed siklus105 menumbuhkan
  // playback_prefs melewati ambang; baseline diukur ulang persis,
  // pemecahan tetap antrean terpisah.
  'lib/core/playback/audio_track_kind.dart': 4952,
  'lib/core/playback/playback_prefs.dart': 1547,
  // Rotasi RB3 vc23912: airing_service tumbuh 584->9600 karena
  // stack luna siklus96-294 partial fail-closed; baseline
  // diukur ulang persis, pemecahan tetap antrean terpisah.
  'lib/core/schedule/airing_service.dart': 9600,
  'lib/core/anilist/anilist_service.dart': 1630,
  'lib/core/tracker/simkl_service.dart': 1512,
  'lib/core/backup/portable_export.dart': 2346,
  'lib/core/backup/sources_backup.dart': 1634,
  'lib/core/echo/echo_lrclib.dart': 2575,
  'lib/core/shosetsu/shosetsu_manager.dart': 1569,
  'lib/core/tracker/betaseries_service.dart': 1732,
  'lib/core/tracker/mal_service.dart': 1684,
  'lib/core/tracker/mangabaka_service.dart': 1644,
  // Rotasi RB3 vc23895: wiring sync live-engine stack plantain
  // menumbuhkan injector 4131 -> 4188; baseline diukur ulang persis.
  'lib/core/di/injector.dart': 4188,
  'lib/core/download/download_manager.dart': 3034,
  'lib/core/download/smart_download_service.dart': 1641,
  'lib/core/echo/echo_library.dart': 3094,
  'lib/core/echo/echo_manager.dart': 2250,
  'lib/core/echo/echo_player.dart': 5088,
  'lib/core/hutatsu_ext_b/hutatsu_ext_b_html.dart': 3330,
  'lib/core/hutatsu_plugin/hutatsu_plugin_reader.dart': 2007,
  'lib/core/hutatsu_plugin/hutatsu_plugin_sync.dart': 2280,
  'lib/core/hutatsu_plugin/install/hutatsu_plugin_install.dart': 1891,
  'lib/core/hutatsu_plugin/install/hutatsu_plugin_install_manager.dart': 1923,
  'lib/core/notify/push_service.dart': 1611,
  'lib/core/playback/my_list.dart': 2183,
  'lib/core/provider/cloudstream_manager.dart': 1506,
  'lib/core/provider/provider_manager.dart': 2052,
  'lib/core/repository/source_repository.dart': 2055,
  'lib/core/seanime/seanime_manager.dart': 2148,
  'lib/core/shosetsu/shosetsu_runtime.dart': 2760,
  'lib/core/ui/source_switcher.dart': 1817,
  'lib/core/zmode/playback_resolver.dart': 2769,
  'lib/features/auth/auth_cubit.dart': 1762,
  'lib/features/companion/remote_panel.dart': 1645,
  // Rotasi RB4 vc23896: layar companion stack gabungan lahir di
  // atas ambang; baseline diukur ulang persis, pemecahan antrean terpisah.
  'lib/features/companion/companion_settings_screen.dart': 1628,
  'lib/features/detail/cubit/detail_cubit.dart': 1833,
  'lib/features/detail/detail_offline_cache.dart': 3776, // rotasi RB6 vc23916
  'lib/features/detail/detail_screen.dart': 2593,
  'lib/features/detail/detail_subtitle_matrix.dart': 3599,
  'lib/features/downloads/downloads_screen.dart': 1921,
  'lib/features/home/home_screen.dart': 1604,
  'lib/features/home/home_screen_tv.dart': 1581,
  'lib/features/home/my_list_screen.dart': 1923,
  'lib/features/home/search_screen.dart': 2489,
  'lib/features/home/search_screen_tv.dart': 2071,
  'lib/features/home/tv_search_input_screen.dart': 1587,
  'lib/features/profiles/viewer_profiles_screen.dart': 1536,
  'lib/features/settings/settings_playback.dart': 1948,
  'lib/features/settings/settings_screen.dart': 1622,
  'lib/features/shell/root_shell.dart': 1917,
  'lib/features/sources/cloudstream_sources_screen_tv.dart': 1605,
  'lib/features/sources/echo_player_screen.dart': 1557,
  'lib/features/sources/echo_sources_screen.dart': 1820,
  // Rotasi RB5 vc23915: stack plum+box1 siklus119-336 mendarat;
  // share-target policy + transfer store lahir di atas ambang,
  // baseline diukur ulang persis, ratchet hanya turun sesudah ini.
  'lib/core/share_target/android_share_target_policy.dart': 2115,
  'lib/core/share_target/ios_share_target_policy.dart': 2127,
  'lib/features/transfer/transfer_store.dart': 2683,
};

/// Pelanggaran ratchet untuk [counts] terhadap [baseline], terurut.
/// Fungsi murni agar aturan bisa diuji sintetis tanpa menyentuh disk.
List<String> _violations(Map<String, int> counts, Map<String, int> baseline) {
  final problems = <String>[];
  counts.forEach((path, lines) {
    if (lines <= _threshold) return;
    final allowed = baseline[path];
    if (allowed == null) {
      problems.add('god file baru di atas ambang: $path ($lines baris)');
    } else if (lines > allowed) {
      problems.add('god file tumbuh: $path $allowed -> $lines baris');
    }
  });
  baseline.forEach((path, allowed) {
    if (allowed <= _threshold) {
      problems.add('baseline tidak valid (<= ambang): $path ($allowed)');
      return;
    }
    final lines = counts[path];
    if (lines == null) {
      problems.add('baseline basi, file hilang: $path');
    } else if (lines <= _threshold) {
      problems.add(
        'baseline basi, sudah <= ambang, hapus entri: $path ($lines)',
      );
    }
  });
  problems.sort();
  return problems;
}

Map<String, int> _scanLib() {
  final counts = <String, int>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll('\\\\', '/');
    if (path.startsWith('lib/l10n/')) continue;
    if (path.endsWith('.g.dart') || path.endsWith('.freezed.dart')) {
      continue;
    }
    counts[path] = entity.readAsLinesSync().length;
  }
  return counts;
}

void main() {
  test('ratchet god file: tidak ada yang tumbuh atau lahir baru', () {
    final problems = _violations(_scanLib(), _baseline);
    expect(problems, isEmpty, reason: problems.join('\\n'));
  });

  test('baseline sehat: 56 entri, semua di atas ambang', () {
    expect(_baseline.length, 56);
    expect(_baseline.values.every((lines) => lines > _threshold), isTrue);
    expect(_baseline.values.fold<int>(0, (sum, lines) => sum + lines), 130994);
  });

  group('aturan ratchet (sintetis)', () {
    test('file tepat di ambang bukan god file', () {
      expect(
        _violations(<String, int>{
          'lib/a.dart': _threshold,
        }, const <String, int>{}),
        isEmpty,
      );
    });

    test('file baru satu baris di atas ambang gagal', () {
      final problems = _violations(<String, int>{
        'lib/a.dart': _threshold + 1,
      }, const <String, int>{});
      expect(problems, hasLength(1));
      expect(problems.single, contains('god file baru'));
    });

    test('file baseline yang tumbuh gagal, menyusut lulus', () {
      const baseline = <String, int>{'lib/a.dart': 2000};
      expect(
        _violations(<String, int>{'lib/a.dart': 2001}, baseline),
        hasLength(1),
      );
      expect(_violations(<String, int>{'lib/a.dart': 2000}, baseline), isEmpty);
      expect(_violations(<String, int>{'lib/a.dart': 1600}, baseline), isEmpty);
    });

    test('baseline basi gagal: hilang atau sudah di bawah ambang', () {
      const baseline = <String, int>{'lib/a.dart': 2000};
      expect(_violations(const <String, int>{}, baseline), hasLength(1));
      expect(
        _violations(<String, int>{'lib/a.dart': _threshold}, baseline),
        hasLength(1),
      );
    });

    test('baseline di bawah ambang tidak valid', () {
      final problems = _violations(
        <String, int>{'lib/a.dart': _threshold},
        <String, int>{'lib/a.dart': _threshold},
      );
      expect(problems, hasLength(1));
      expect(problems.single, contains('tidak valid'));
    });
  });
}
