import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang CI Apple + native-test + golden (audit ronde 17,
/// 20 Des 2026).
///
/// Tiga lubang yang ditutup ronde ini tidak boleh terbuka lagi
/// diam-diam:
/// 1. Nol CI Apple — apple-build.yml wajib ada: job macos build iOS
///    no-codesign, nightly + manual (bukan push; runner macos mahal,
///    verdict per push tetap ci.yml ubuntu).
/// 2. Test native/JS/server tidak pernah jalan di CI —
///    native-tests.yml wajib menjalankan testDebugUnitTest,
///    js_harness, dan server/sync Python di push main + PR.
/// 3. regenerate-goldens hanya mencakup 1 dari 4 file
///    matchesGoldenFile (+1 Alchemist) — workflow regen wajib
///    menyebut SETIAP file pemilik golden yang ditemukan pindaian
///    test/, jadi file golden baru tanpa jalur regen membuat suite
///    merah di sini, bukan flake misterius di CI.
///
/// Komentar basi ci.yml ("The only golden test is
/// test/companion_settings_test.dart") adalah wilayah pemilik
/// ci.yml (ronde 15); gerbang ini sengaja TIDAK memeriksa ci.yml
/// supaya tidak mengunci branch ronde lain. Patch persisnya dicatat
/// di laporan ronde 17 sebagai dependensi ronde 15.
const String _selfPath =
    'test/core/quality/ci_apple_native_gate_test.dart';

String _read(String path) {
  final file = File(path);
  // Dipanggil saat deklarasi group (di luar test), jadi throw,
  // bukan expect — expect di luar test melempar OutsideTestException.
  if (!file.existsSync()) {
    throw StateError('$path tidak ada');
  }
  return file.readAsStringSync();
}

/// Semua file test pemilik golden: memuat panggilan golden
/// framework (matchesGoldenFile) atau Alchemist (goldenTest).
/// File ini dikecualikan — ia menyebut kedua pola sebagai string.
List<String> _goldenOwners() {
  final owners = <String>[];
  for (final entity in Directory('test').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('_test.dart')) {
      continue;
    }
    final path = entity.path.replaceAll(r'\', '/');
    if (path == _selfPath) continue;
    final text = entity.readAsStringSync();
    if (text.contains('matchesGoldenFile(') ||
        text.contains('goldenTest(')) {
      owners.add(path);
    }
  }
  owners.sort();
  return owners;
}

void main() {
  group('apple-build.yml', () {
    final apple = _read('.github/workflows/apple-build.yml');

    test('job macos build iOS no-codesign', () {
      expect(apple, contains('runs-on: macos-'));
      expect(apple, contains('flutter build ios --release --no-codesign'));
      expect(apple, contains('flutter pub get --enforce-lockfile'));
    });

    test('nightly + manual, bukan push', () {
      expect(apple, contains('schedule:'));
      expect(apple, contains('workflow_dispatch:'));
      // Trigger push akan membuat runner macos jalan per head;
      // menaikkannya butuh keputusan eksplisit, bukan suntingan
      // diam-diam. Baris "push:" di awal baris = trigger.
      expect(
        RegExp(r'^  push:', multiLine: true).hasMatch(apple),
        isFalse,
        reason: 'apple-build.yml tidak boleh trigger push',
      );
    });

    test('upload IPA unsigned jujur: artefak ada, klaim install tidak', () {
      // PL1: artefak IPA unsigned di-upload sebagai bukti build,
      // dengan label jujur di nama artefak + README di dalamnya.
      expect(apple, contains('hutatsu-ios-unsigned.ipa'));
      expect(apple, contains('UNSIGNED-README.txt'));
      expect(apple, contains('TIDAK BISA DIINSTALL'));
      expect(apple, contains('actions/upload-artifact@'));
      expect(apple, contains('if-no-files-found: error'));
      // Tidak ada jalur signing diam-diam: build ipa (export
      // bertanda tangan) dan secret Apple tidak boleh muncul
      // sebelum gerbang Apple team owner dibuka.
      expect(apple, isNot(contains('flutter build ipa')));
      expect(apple, isNot(contains('secrets.')));
      expect(apple, contains('permissions:\n  contents: read'));
    });

    test('probe tvOS manual saja, tidak mengklaim gerbang', () {
      expect(apple, contains('build_tvos'));
      expect(apple, contains('tvos/Runner.xcworkspace'));
    });
  });

  group('native-tests.yml', () {
    final native = _read('.github/workflows/native-tests.yml');

    test('trigger push main + pull_request', () {
      expect(native, contains('push:'));
      expect(native, contains('pull_request:'));
    });

    test('tiga wilayah test native/JS/server jalan', () {
      expect(native, contains(':app:testDebugUnitTest'));
      expect(native, contains('node --test js_harness/*.test.mjs'));
      expect(native, contains('-m unittest discover'));
      expect(native, contains("-s server/sync -p 'test_*.py'"));
      // jwt+cryptography bukan stdlib: requirements terpin wajib
      // dipasang, kalau tidak job merah di import.
      expect(native, contains('server/sync/requirements-klipy.txt'));
    });

    test('cancel hanya PR, verdict push main tidak dibatalkan', () {
      expect(
        native,
        contains(
          "cancel-in-progress: \${{ github.event_name == 'pull_request' }}",
        ),
      );
    });
  });

  group('regenerate-goldens.yml', () {
    final regen = _read('.github/workflows/regenerate-goldens.yml');

    test('mencakup setiap file pemilik golden dari pindaian test/', () {
      final owners = _goldenOwners();
      // Basis ronde 17: 4 matchesGoldenFile + 1 Alchemist.
      expect(owners.length, greaterThanOrEqualTo(5),
          reason: 'pindaian golden menemukan $owners');
      for (final owner in owners) {
        expect(
          regen,
          contains(owner),
          reason: '$owner pemilik golden tapi tidak diregen '
              'regenerate-goldens.yml',
        );
      }
    });

    test('regen lalu verifikasi tanpa --update-goldens', () {
      expect(regen, contains('flutter test --update-goldens'));
      // Langkah verifikasi adalah kemunculan kedua daftar file;
      // cukup buktikan ada run flutter test polos sesudahnya.
      final updateAt = regen.indexOf('--update-goldens');
      final verifyAt = regen.indexOf('flutter test\n', updateAt);
      expect(verifyAt, greaterThan(updateAt),
          reason: 'tidak ada langkah verifikasi flutter test polos');
    });
  });
}
