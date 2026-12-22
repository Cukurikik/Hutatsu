import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';

/// AY16 RB2: gate smart list identity+incognito saja; gate
/// umur (isKids) dihapus owner total, jangan kembali.
void main() {
  test('gate smart list tanpa isKids (gate umur tidak kembali)', () {
    final source =
        File('lib/features/home/library_bulk_smart.dart').readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(
      libraryBulkGateOpen(identityLoaded: true, incognito: false),
      isTrue,
    );
    expect(
      libraryBulkGateOpen(identityLoaded: false, incognito: false),
      isFalse,
    );
    expect(
      libraryBulkGateOpen(identityLoaded: true, incognito: true),
      isFalse,
    );
  });

}
