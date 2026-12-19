import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/watch_presence_gate.dart';

WatchPartyGateState _gate({
  String? userId = 'u1',
  bool hasAccessToken = true,
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool isGuest = false,
  bool presenceOptIn = false,
}) => WatchPartyGateState(
  userId: userId,
  hasAccessToken: hasAccessToken,
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  isGuest: isGuest,
  presenceOptIn: presenceOptIn,
);

void main() {
  group('WatchPartyGateState', () {
    test('closed default blocks party and presence', () {
      expect(WatchPartyGateState.closed.canParty, isFalse);
      expect(WatchPartyGateState.closed.canPresence, isFalse);
    });

    test('presence defaults OFF even for a fully eligible user', () {
      final g = _gate();
      expect(g.canParty, isTrue);
      expect(g.canPresence, isFalse);
      expect(g.presenceBlock, WatchPartyBlock.presenceOptedOut);
    });

    test('explicit opt-in opens presence for eligible user', () {
      expect(_gate(presenceOptIn: true).canPresence, isTrue);
    });

    test('Kids/incognito/guest/unloaded/signed-out fail closed', () {
      for (final g in [
        _gate(isKids: true, presenceOptIn: true),
        _gate(incognito: true, presenceOptIn: true),
        _gate(isGuest: true, presenceOptIn: true),
        _gate(identityLoaded: false, presenceOptIn: true),
        _gate(userId: null, presenceOptIn: true),
        _gate(userId: '', presenceOptIn: true),
        _gate(hasAccessToken: false, presenceOptIn: true),
      ]) {
        expect(g.canParty, isFalse);
        expect(g.canPresence, isFalse);
      }
    });

    test('block reasons name the root cause first', () {
      expect(_gate(userId: null).partyBlock, WatchPartyBlock.signedOut);
      expect(
        _gate(identityLoaded: false).partyBlock,
        WatchPartyBlock.identityNotLoaded,
      );
      expect(_gate(isKids: true).partyBlock, WatchPartyBlock.kidsProfile);
      expect(_gate(incognito: true).partyBlock, WatchPartyBlock.incognito);
    });
  });

  group('watchPresencePayload', () {
    test('carries identity + generic state only, never title/position', () {
      final p = watchPresencePayload(
        userId: 'u1',
        name: 'Andi',
        avatar: '',
        watching: true,
        joinedAtMs: 123,
        wantsControl: false,
      );
      expect(p['state'], 'watching');
      expect(watchPresencePayloadIsClean(p), isTrue);
      for (final k in kWatchPresenceForbiddenKeys) {
        expect(p.containsKey(k), isFalse, reason: k);
      }
    });

    test('guard rejects payloads smuggling title or position', () {
      expect(
        watchPresencePayloadIsClean({'userId': 'u', 'showTitle': 'X'}),
        isFalse,
      );
      expect(
        watchPresencePayloadIsClean({'userId': 'u', 'positionMs': 42}),
        isFalse,
      );
      expect(watchPresencePayloadIsClean({'userId': 'u', 'code': 'ABC234'}), isFalse);
    });
  });
}
