import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/watch_party_foundation.dart';

WatchPartyIdentity _id({
  bool loaded = true,
  bool incognito = false,
  String account = 'acc1',
  String profile = 'prof1',
  String user = 'guest1',
}) =>
    WatchPartyIdentity(
      identityLoaded: loaded,
      incognito: incognito,
      accountId: account,
      profileId: profile,
      userId: user,
    );

void main() {
  test('siklus123 seam watch party foundation tanpa gate Kids', () {
    final guard = WatchPartySessionGuard(sessionId: 'sess1');
    // Konteks terbuka + opt-in eksplisit diizinkan tanpa field Kids.
    expect(
      guard.grant(
        identity: _id(),
        grantedAtMs: 1000,
        sync: true,
        sharePresence: true,
        shareTitle: true,
        sharePosition: true,
      ),
      isNull,
    );
    expect(guard.canEnterRoom(_id()), isTrue);
    expect(guard.blockFor(_id()), isNull);
    // Identity/ids/incognito fail-closed utuh.
    expect(guard.blockFor(_id(loaded: false)),
        WatchPartyBlock.identityNotLoaded);
    expect(
        guard.blockFor(_id(profile: '')), WatchPartyBlock.identityNotLoaded);
    expect(guard.blockFor(_id(incognito: true)), WatchPartyBlock.incognito);
    // Tanpa opt-in / mismatch fail-closed utuh.
    final bare = WatchPartySessionGuard(sessionId: 'sess1');
    expect(bare.blockFor(_id()), WatchPartyBlock.noExplicitOptIn);
    expect(bare.canEnterRoom(_id()), isFalse);
    expect(guard.blockFor(_id(profile: 'prof2')),
        WatchPartyBlock.consentContextMismatch);
    final source = File(
      'lib/features/watch_together/watch_party_foundation.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
    expect(source.contains('WatchPartyBlock.kids'), isFalse);
  });
}
