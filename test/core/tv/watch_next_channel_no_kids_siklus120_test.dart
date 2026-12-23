import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/watch_next_channel.dart';

void main() {
  test('siklus120 seam watch next channel tanpa gate Kids', () {
    // Konteks terbuka tidak purge tanpa field Kids.
    const open = WatchNextGate(identityLoaded: true, incognito: false);
    expect(open.mustPurge, isFalse);
    // Identity/incognito fail-closed utuh, default tertutup.
    expect(
      const WatchNextGate(identityLoaded: false, incognito: false).mustPurge,
      isTrue,
    );
    expect(
      const WatchNextGate(identityLoaded: true, incognito: true).mustPurge,
      isTrue,
    );
    expect(const WatchNextGate().mustPurge, isTrue);
    final source = File(
      'lib/core/tv/watch_next_channel.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
