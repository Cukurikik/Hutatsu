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
}
