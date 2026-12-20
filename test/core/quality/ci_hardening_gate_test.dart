import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang CI hardening (20 Des 2026): pin SHA tetap, tidak ada action
/// v4/Node 20 yang deprecated, setiap workflow punya timeout, dan
/// temuan info analyzer dijaga ratchet — bukan bebas lewat
/// --no-fatal-infos.
void main() {
  final workflowDir = Directory('.github/workflows');
  final files = workflowDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.yml'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('ada workflow untuk diperiksa', () {
    expect(files, isNotEmpty);
  });

  test('semua uses dipin SHA penuh 40 hex + komentar versi', () {
    final uses = RegExp(r'uses:\s*(\S+)');
    final pinned = RegExp(r'^[\w.-]+/[\w.-]+@[0-9a-f]{40}$');
    for (final f in files) {
      for (final line in f.readAsLinesSync()) {
        final m = uses.firstMatch(line);
        if (m == null) continue;
        expect(pinned.hasMatch(m.group(1)!), isTrue,
            reason: '${f.path}: uses tidak dipin SHA: ${line.trim()}');
        expect(line, contains(RegExp(r'# v\d+\.\d+\.\d+')),
            reason: '${f.path}: pin tanpa komentar versi: ${line.trim()}');
      }
    }
  });

  test('tidak ada action deprecated Node 20 (v4 line)', () {
    // checkout/setup-java/setup-node: v5 = Node 24 pertama.
    // upload-artifact: v5 masih Node 20, v6 = Node 24 pertama.
    // softprops/action-gh-release: v2 Node 20, v3 Node 24.
    final minMajor = <String, int>{
      'actions/checkout': 5,
      'actions/setup-java': 5,
      'actions/setup-node': 5,
      'actions/upload-artifact': 6,
      'softprops/action-gh-release': 3,
    };
    final uses = RegExp(r'uses:\s*([\w.-]+/[\w.-]+)@[0-9a-f]{40} # v(\d+)\.');
    for (final f in files) {
      for (final m in uses.allMatches(f.readAsStringSync())) {
        final min = minMajor[m.group(1)];
        if (min == null) continue;
        expect(int.parse(m.group(2)!), greaterThanOrEqualTo(min),
            reason: '${f.path}: ${m.group(1)} v${m.group(2)} di bawah '
                'minimum Node 24 v$min');
      }
    }
  });

  test('setiap workflow punya timeout-minutes job', () {
    for (final f in files) {
      final text = f.readAsStringSync();
      // Job-level timeout = indentasi 4 spasi di bawah runs-on.
      expect(text, contains(RegExp(r'\n    timeout-minutes: \d+')),
          reason: '${f.path}: job tanpa timeout-minutes');
    }
  });

  test('ci.yml: ratchet info + timeout suite >13k', () {
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('INFO_RATCHET_BASELINE: "0"'));
    expect(ci, contains('flutter analyze --no-fatal-infos'));
    expect(ci, contains(r'if [ "$infos" -gt "$INFO_RATCHET_BASELINE" ]'));
    expect(ci, contains('timeout-minutes: 90')); // job
    expect(ci, contains('timeout-minutes: 40')); // test + build step
    expect(ci, isNot(contains('timeout-minutes: 25')));
  });

  test('semua flutter pub get workflow enforce-lockfile', () {
    var seen = 0;
    for (final f in files) {
      for (final line in f.readAsLinesSync()) {
        if (!line.contains('run: flutter pub get')) continue;
        seen++;
        expect(line, contains('--enforce-lockfile'),
            reason: '${f.path}: pub get tanpa --enforce-lockfile');
      }
    }
    expect(seen, greaterThanOrEqualTo(9),
        reason: 'workflow pub get menyusut tanpa alasan');
  });

  test('cancel-in-progress hanya pull_request di workflow push', () {
    // Workflow jadwal (nightly/patrol) boleh membatalkan run lama:
    // tidak ada verdict head di sana. Workflow yang terpicu push
    // tidak boleh: push berikutnya akan membatalkan verdict head
    // sebelumnya sebelum selesai.
    for (final f in files) {
      final text = f.readAsStringSync();
      if (!text.contains(RegExp(r'\n  push:'))) continue;
      expect(text, isNot(contains('cancel-in-progress: true')),
          reason: '${f.path}: push bisa membatalkan verdict head');
      final cancel = text
          .split('\n')
          .firstWhere((l) => l.trim().startsWith('cancel-in-progress:'),
              orElse: () => '');
      expect(cancel, contains('pull_request'),
          reason: '${f.path}: cancel harus khusus pull_request');
    }
  });

  test('artefak debug CI/nightly diverifikasi ABI-nya', () {
    for (final path in [
      '.github/workflows/ci.yml',
      '.github/workflows/nightly.yml',
    ]) {
      final text = File(path).readAsStringSync();
      expect(text, contains('Verify debug APK ABI'), reason: path);
      expect(text, contains(r'lib/$abi/libflutter.so'), reason: path);
      expect(text, contains('for abi in armeabi-v7a arm64-v8a x86_64'),
          reason: path);
      expect(text, contains('lib/x86/'), reason: path);
      // Urutan: build -> verifikasi -> upload.
      expect(text.indexOf('Build debug APK'),
          lessThan(text.indexOf('Verify debug APK ABI')),
          reason: path);
      expect(text.indexOf('Verify debug APK ABI'),
          lessThan(text.indexOf('Upload APK')),
          reason: path);
    }
  });

  test('fallback QuickJS dipin sha256, bukan hanya ukuran', () {
    const sha =
        '38e8e9fd71bb040ef3bfb26b32b8866687be20492c1f03ed0c31578abeecf9da';
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('echo "$sha  \$SO" | sha256sum -c -'));
    expect(ci, isNot(contains('stat -c%s')));
    // Mirror lokal ci-server.sh memakai pin yang sama.
    final server = File('scripts/ci-server.sh').readAsStringSync();
    expect(server, contains('echo "$sha  \$SO" | sha256sum -c -'));
    expect(server, isNot(contains('stat -c%s')));
  });

  test('abiFilters hanya satu blok di build.gradle.kts', () {
    final gradle =
        File('android/app/build.gradle.kts').readAsStringSync();
    expect(RegExp(r"^\s+abiFilters", multiLine: true).allMatches(gradle).length, 1,
        reason: 'blok abiFilters ganda kembali');
    expect(
      gradle,
      contains(
          'abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a", "x86_64"))'),
    );
  });
}
