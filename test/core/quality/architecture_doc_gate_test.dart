// AY75: dokumen arsitektur satu halaman wajib ada dan angkanya
// selaras baseline gate arsitektur. Dokumen basi lebih buruk
// daripada tidak ada: pembaca percaya angka lama.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ARCHITECTURE.md ada, satu halaman, angka selaras gate', () {
    final doc = File('docs/ARCHITECTURE.md');
    expect(doc.existsSync(), isTrue, reason: 'dokumen arsitektur hilang');
    final text = doc.readAsStringSync();
    expect(text.split('\n').length, lessThanOrEqualTo(60));
    final arch = File(
      'test/core/quality/architecture_gate_test.dart',
    ).readAsStringSync();
    final core = RegExp(
      r'_coreToFeaturesBaseline = (\d+)',
    ).firstMatch(arch)!.group(1);
    final bidir = RegExp(
      r'_bidirectionalBaseline = (\d+)',
    ).firstMatch(arch)!.group(1);
    expect(text, contains('core->features: **$core**'));
    expect(text, contains('bidirectional: **$bidir**'));
    expect(text, contains('103988'));
    expect(text, contains('Signing Android masih debug'));
    expect(text, contains('torii'));
  });
}
