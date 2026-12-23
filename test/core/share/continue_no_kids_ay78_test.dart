import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/continue_direct.dart';

/// AY78 slice5: gate umur dihapus total owner, snapshot
/// direct-continue tidak lagi membawa isKids. Identitas
/// belum termuat + incognito tetap fail-closed.
void main() {
  test('snapshot tanpa isKids: bersih main, incognito blokir', () {
    const open = ContinueGateSnapshot(
      identityLoaded: true,
      incognito: false,
      identityKey: 'owner:adult',
      adultAllowed: false,
    );
    expect(open.blocked, isFalse);
    const incognito = ContinueGateSnapshot(
      identityLoaded: true,
      incognito: true,
      identityKey: 'owner:adult',
      adultAllowed: true,
    );
    expect(incognito.blocked, isTrue);
    const unloaded = ContinueGateSnapshot(
      identityLoaded: false,
      incognito: false,
      identityKey: '',
      adultAllowed: true,
    );
    expect(unloaded.blocked, isTrue);
  });

  test('permukaan continue_direct nol isKids AY78', () {
    final text =
        File('lib/core/share/continue_direct.dart').readAsStringSync();
    expect(text.contains('isKids'), isFalse);
  });
}
