import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/watch_presence_gate.dart';

void main() {
  test('siklus119 seam watch presence tanpa gate Kids', () {
    // Konteks terbuka lolos party+presence tanpa field Kids.
    const open = WatchPartyGateState(
      userId: 'u1',
      hasAccessToken: true,
      identityLoaded: true,
      incognito: false,
      isGuest: false,
      presenceOptIn: true,
    );
    expect(open.partyBlock, isNull);
    expect(open.canParty, isTrue);
    expect(open.canPresence, isTrue);
    // Signed-out/identity/guest/incognito/opt-in fail-closed utuh.
    WatchPartyGateState gate({
      String? userId = 'u1',
      bool hasAccessToken = true,
      bool identityLoaded = true,
      bool incognito = false,
      bool isGuest = false,
      bool presenceOptIn = true,
    }) => WatchPartyGateState(
      userId: userId,
      hasAccessToken: hasAccessToken,
      identityLoaded: identityLoaded,
      incognito: incognito,
      isGuest: isGuest,
      presenceOptIn: presenceOptIn,
    );
    expect(gate(userId: null).partyBlock, WatchPartyBlock.signedOut);
    expect(gate(hasAccessToken: false).partyBlock, WatchPartyBlock.signedOut);
    expect(
      gate(identityLoaded: false).partyBlock,
      WatchPartyBlock.identityNotLoaded,
    );
    expect(gate(isGuest: true).partyBlock, WatchPartyBlock.guest);
    expect(gate(incognito: true).partyBlock, WatchPartyBlock.incognito);
    expect(gate(incognito: true).canPresence, isFalse);
    expect(
      gate(presenceOptIn: false).presenceBlock,
      WatchPartyBlock.presenceOptedOut,
    );
    expect(WatchPartyGateState.closed.canParty, isFalse);
    final source = File(
      'lib/features/watch_together/watch_presence_gate.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
