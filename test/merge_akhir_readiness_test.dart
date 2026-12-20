import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kesiapan merge akhir 8.2: rencana persiapan harus menyebut semua
/// stack PASS belum merge beserta syarat merge-nya, dan version code
/// branch ini tidak boleh mundur dari head 7.2 (vc23740).
void main() {
  test('rencana merge akhir menyebut stack dan syarat merge', () {
    final plan = File('docs/MERGE-AKHIR-8-2-PLAN.md').readAsStringSync();
    for (final anchor in <String>[
      '8e02e13f', // box7 7.2
      '3b6b910e', // box6 kuota 3.3
      'e245cf5c', // daytona2 uninstall 2.3
      '7eaaedfb', // box1 index 1.1
      'f6b892d0', // plum adapter CloudStream 5.2
      '5bfd5e06', // box3 R2.4
      'a4da7900', // yuzu Sync
      '1acbd3956', // basis merge gelombang 2 box4
      '≥8 GiB',
      'entrySha256',
      '2027-01-17',
      'Compile Android',
    ]) {
      expect(plan, contains(anchor), reason: 'rencana kehilangan: $anchor');
    }
  });

  test('version code tidak mundur dari vc23740', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*\d+\.\d+\.\d+\+(\d+)', multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull);
    expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(23741));
  });
}
