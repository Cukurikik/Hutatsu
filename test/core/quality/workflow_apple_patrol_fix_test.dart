import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// WORKFLOW-APPLE-PATROL fix 25 Des 2026 (main vc23915 01a1418a).
//
// Bukti failure:
// - Apple run 51624672476: job iOS cancelled sesudah ~15 menit dengan
//   nol step dan nol runner; annotation GitHub "The job was not
//   acquired by Runner of type hosted even after multiple attempts" +
//   "Due to capacity constraints, jobs targeting macOS arm64 runners
//   may experience longer queue times". Itu BUKAN timeout-minutes
//   (job 60 menit, hitungan timeout mulai sesudah runner didapat),
//   jadi menaikkan timeout tidak memperbaiki apa pun. Mitigasi di
//   file: pool Intel terpisah (macos-15-intel, label resmi GitHub
//   sampai Agu 2027, 4 CPU/14 GB) + jadwal digeser ke menit/jam
//   sepi. tvOS skipped pada schedule adalah by-design (manual only).
// - Run Apple 21-22 Des yang dapat runner gagal di pod install:
//   Podfile mendeklarasikan target RunnerUITests tanpa syarat,
//   padahal target Xcode itu belum dibuat di project.pbxproj
//   (patrol_test/README: langkah manual Xcode). Podfile kini hanya
//   mendeklarasikannya bila targetnya benar-benar ada, jadi build
//   iOS tidak lagi merah dan Patrol iOS tetap jalan begitu target
//   dibuat owner di Xcode.
// - Patrol run 51675194899: Set up Java gagal karena distribusi
//   temurin bergantung API Adoptium yang offline (balasan HTML).
//   ci.yml + native-tests.yml sudah memakai zulu 17.0.13 dan hijau;
//   patrol-nightly diselaraskan ke distribusi yang sama.
void main() {
  final apple = File('.github/workflows/apple-build.yml').readAsStringSync();
  final patrol =
      File('.github/workflows/patrol-nightly.yml').readAsStringSync();
  final podfile = File('ios/Podfile').readAsStringSync();
  final pbxproj =
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

  group('apple-build.yml kapasitas runner macOS', () {
    test('kedua job memakai pool Intel, bukan arm64 yang kehabisan', () {
      // macos-26-intel sejak run 52957964361 (31 Des 2026): image
      // macos-15 (Xcode default 16.x, SDK iOS 18) tidak punya
      // NWPath.isUltraConstrained (API iOS 26) yang dipakai
      // connectivity_plus 7.3.1, Swift gagal compile. Image
      // macos-26 membawa Xcode 26 + SDK iOS 26. Pool Intel dan
      // jumlah job tidak berubah; pin lama macos-15-intel basi.
      expect('runs-on: macos-26-intel'.allMatches(apple).length, 2);
      expect(apple, isNot(contains('runs-on: macos-15')));
      expect(apple, isNot(contains('runs-on: macos-latest')));
    });

    test('jadwal digeser ke jam sepi, timeout tidak dinaikkan sia-sia', () {
      expect(apple, contains('- cron: "47 3 */6 * *"'));
      expect(apple, isNot(contains('- cron: "15 9 * * *"')));
      expect(apple, contains('timeout-minutes: 60'));
    });

    test('plist Firebase absen dicabut referensinya, bukan dipalsukan', () {
      // Run 52982815868 (31 Des 2026, macos-26-intel): sesudah
      // simbol iOS 26 lolos, Xcode 26 gagal di "Build input file
      // cannot be found: GoogleService-Info.plist" karena plist
      // itu gitignored dan tidak ada di CI. Step CI mencabut
      // referensinya dari salinan runner; membuat plist palsu
      // dilarang supaya bundle tidak membawa konfigurasi karangan.
      expect(apple, contains('Skip Firebase plist reference when absent'));
      expect(apple, contains('ios/Runner/GoogleService-Info.plist'));
    });

    test('tvOS tetap probe manual saja (skipped di schedule by-design)', () {
      expect(
        apple,
        contains(
          'if: github.event_name == \'workflow_dispatch\' && inputs.build_tvos',
        ),
      );
    });
  });

  group('patrol-nightly.yml Java tanpa Adoptium', () {
    test('distribusi zulu selaras ci.yml, temurin hilang', () {
      expect(patrol, contains('distribution: zulu'));
      expect(patrol, isNot(contains('distribution: temurin')));
      expect(patrol, contains('java-version: "17.0.13"'));
    });
  });

  group('ios/Podfile RunnerUITests bersyarat', () {
    test('target hanya dideklarasikan bila ada di pbxproj', () {
      final guard = podfile.indexOf("include?('RunnerUITests')");
      final target = podfile.indexOf("target 'RunnerUITests' do");
      expect(guard, greaterThanOrEqualTo(0),
          reason: 'guard pbxproj RunnerUITests wajib ada');
      expect(target, greaterThan(guard),
          reason: 'deklarasi target wajib di dalam guard');
      // Keadaan hari ini: target Xcode belum dibuat, jadi guard
      // harus mengevaluasi false dan pod install tidak merah.
      // Begitu owner membuat targetnya, guard true otomatis.
      if (!pbxproj.contains('RunnerUITests')) {
        expect(podfile, contains('project.pbxproj'));
      }
    });
  });
}
