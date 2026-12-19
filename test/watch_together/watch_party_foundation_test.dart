import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/watch_party_foundation.dart';

WatchPartyIdentity _id({
  bool loaded = true,
  bool kids = false,
  bool incognito = false,
  String account = 'acc1',
  String profile = 'prof1',
  String user = 'guest1',
}) =>
    WatchPartyIdentity(
      identityLoaded: loaded,
      isKids: kids,
      incognito: incognito,
      accountId: account,
      profileId: profile,
      userId: user,
    );

WatchPartySessionGuard _guard({
  WatchPartyIdentity? identity,
  bool sync = true,
  bool presence = true,
  bool title = false,
  bool position = false,
}) {
  final g = WatchPartySessionGuard(sessionId: 'sess1');
  final block = g.grant(
    identity: identity ?? _id(),
    grantedAtMs: 1000,
    sync: sync,
    sharePresence: presence,
    shareTitle: title,
    sharePosition: position,
  );
  expect(block, isNull);
  return g;
}

WatchPartySyncEvent _event({
  WatchPartySyncKind kind = WatchPartySyncKind.play,
  String actor = 'host1',
  String host = 'host1',
  int seq = 1,
  int positionMs = 10000,
  bool playing = true,
  double rate = 1.0,
  int issuedAtMs = 100000,
  String sessionId = 'sess1',
}) =>
    WatchPartySyncEvent(
      kind: kind,
      roomCode: 'ABC123',
      sessionId: sessionId,
      actorId: actor,
      hostId: host,
      seq: seq,
      positionMs: positionMs,
      playing: playing,
      rate: rate,
      issuedAtMs: issuedAtMs,
    );

void main() {
  group('gate fail-closed', () {
    test('no opt-in at all blocks room entry, presence and sync', () {
      final g = WatchPartySessionGuard(sessionId: 'sess1');
      expect(g.blockFor(_id()), WatchPartyBlock.noExplicitOptIn);
      expect(g.canEnterRoom(_id()), isFalse);
      expect(
        g.presencePayload(
          identity: _id(),
          roomCode: 'ABC123',
          displayName: 'Guest',
          joinedAtMs: 1,
          title: 'Secret Title',
          positionMs: 42000,
          playing: true,
        ),
        isNull,
      );
      expect(
        g.outboundEvent(
          identity: _id(user: 'host1'),
          kind: WatchPartySyncKind.play,
          roomCode: 'ABC123',
          hostId: 'host1',
          positionMs: 42000,
          playing: true,
          rate: 1.0,
          issuedAtMs: 100000,
        ),
        isNull,
      );
    });

    test('Kids, incognito and unloaded identity cannot even grant', () {
      for (final identity in [
        _id(kids: true),
        _id(incognito: true),
        _id(loaded: false),
        _id(profile: ''),
      ]) {
        final g = WatchPartySessionGuard(sessionId: 'sess1');
        expect(
          g.grant(
            identity: identity,
            grantedAtMs: 1,
            sync: true,
            sharePresence: true,
            shareTitle: true,
            sharePosition: true,
          ),
          isNotNull,
        );
        expect(g.consent, isNull);
        expect(g.canEnterRoom(identity), isFalse);
      }
    });

    test('identity turning Kids/incognito after grant closes the gate', () {
      final g = _guard();
      expect(g.canEnterRoom(_id()), isTrue);
      expect(g.blockFor(_id(kids: true)), WatchPartyBlock.kids);
      expect(g.blockFor(_id(incognito: true)), WatchPartyBlock.incognito);
      expect(
          g.blockFor(_id(loaded: false)), WatchPartyBlock.identityNotLoaded);
    });

    test('consent is bound to session, account, profile and user', () {
      final g = _guard();
      expect(g.blockFor(_id(profile: 'prof2')),
          WatchPartyBlock.consentContextMismatch);
      expect(g.blockFor(_id(account: 'acc2')),
          WatchPartyBlock.consentContextMismatch);
      expect(g.blockFor(_id(user: 'other')),
          WatchPartyBlock.consentContextMismatch);
      final other = WatchPartySessionGuard(sessionId: 'sess2');
      expect(
        watchPartyBlock(
          identity: _id(),
          consent: g.consent,
          sessionId: other.sessionId,
        ),
        WatchPartyBlock.consentSessionMismatch,
      );
    });

    test('revoke and endSession destroy consent; re-entry needs new opt-in',
        () {
      final g = _guard();
      g.revoke();
      expect(g.blockFor(_id()), WatchPartyBlock.consentRevoked);
      expect(g.canEnterRoom(_id()), isFalse);
      g.endSession();
      expect(g.blockFor(_id()), WatchPartyBlock.noExplicitOptIn);
      expect(g.consent, isNull);
    });

    test('room entry requires both sync and presence scopes', () {
      expect(_guard(sync: false).canEnterRoom(_id()), isFalse);
      expect(_guard(presence: false).canEnterRoom(_id()), isFalse);
      expect(_guard().canEnterRoom(_id()), isTrue);
    });
  });

  group('presence payload redaction', () {
    test('title and position keys absent without their scopes', () {
      final p = _guard().presencePayload(
        identity: _id(),
        roomCode: 'ABC123',
        displayName: 'Guest',
        joinedAtMs: 5,
        title: 'Secret Title',
        positionMs: 42000,
        playing: true,
      )!;
      expect(p['state'], 'watching');
      expect(p.containsKey('title'), isFalse);
      expect(p.containsKey('positionMs'), isFalse);
      expect(p.containsKey('playing'), isFalse);
      expect(p.toString(), isNot(contains('Secret Title')));
      expect(p.toString(), isNot(contains('42000')));
    });

    test('title/position present only with explicit scopes', () {
      final p = _guard(title: true, position: true).presencePayload(
        identity: _id(),
        roomCode: 'ABC123',
        displayName: 'Guest',
        joinedAtMs: 5,
        title: 'Shared Title',
        positionMs: 42000,
        playing: true,
      )!;
      expect(p['title'], 'Shared Title');
      expect(p['positionMs'], 42000);
      expect(p['playing'], isTrue);
      // URLs/covers are never presence fields.
      expect(p.containsKey('episodeUrl'), isFalse);
      expect(p.containsKey('showUrl'), isFalse);
      expect(p.containsKey('cover'), isFalse);
    });

    test('presence scope off means no payload even with title scope on', () {
      final p = _guard(presence: false, title: true, position: true)
          .presencePayload(
        identity: _id(),
        roomCode: 'ABC123',
        displayName: 'Guest',
        joinedAtMs: 5,
        title: 'Shared Title',
        positionMs: 1,
        playing: true,
      );
      expect(p, isNull);
    });

    test('name/title sanitised and capped', () {
      final p = _guard(title: true).presencePayload(
        identity: _id(),
        roomCode: 'ABC123',
        displayName: 'A\nB${'x' * 200}',
        joinedAtMs: 5,
        title: 'T${'y' * 500}',
      )!;
      expect((p['name'] as String).length,
          lessThanOrEqualTo(kWatchPartyMaxNameLength));
      expect(p['name'], isNot(contains('\n')));
      expect((p['title'] as String).length,
          lessThanOrEqualTo(kWatchPartyMaxTitleLength));
    });
  });

  group('outbound sync host-only', () {
    test('host with sync opt-in emits sequenced events', () {
      final g = _guard(identity: _id(user: 'host1'));
      final e1 = g.outboundEvent(
        identity: _id(user: 'host1'),
        kind: WatchPartySyncKind.play,
        roomCode: 'ABC123',
        hostId: 'host1',
        positionMs: 10000,
        playing: true,
        rate: 1.0,
        issuedAtMs: 100000,
      )!;
      final e2 = g.outboundEvent(
        identity: _id(user: 'host1'),
        kind: WatchPartySyncKind.pause,
        roomCode: 'ABC123',
        hostId: 'host1',
        positionMs: 12000,
        playing: false,
        rate: 1.0,
        issuedAtMs: 102000,
      )!;
      expect(e1.seq, 1);
      expect(e2.seq, 2);
      expect(e1.actorId, 'host1');
    });

    test('guest can never build an outbound control event', () {
      final g = _guard();
      expect(
        g.outboundEvent(
          identity: _id(),
          kind: WatchPartySyncKind.seek,
          roomCode: 'ABC123',
          hostId: 'host1',
          positionMs: 0,
          playing: false,
          rate: 1.0,
          issuedAtMs: 100000,
        ),
        isNull,
      );
    });

    test('sync scope off or revoked emits nothing and burns no sequence', () {
      final off = _guard(identity: _id(user: 'host1'), sync: false);
      expect(
        off.outboundEvent(
          identity: _id(user: 'host1'),
          kind: WatchPartySyncKind.play,
          roomCode: 'ABC123',
          hostId: 'host1',
          positionMs: 0,
          playing: true,
          rate: 1.0,
          issuedAtMs: 100000,
        ),
        isNull,
      );
      final g = _guard(identity: _id(user: 'host1'));
      g.revoke();
      expect(
        g.outboundEvent(
          identity: _id(user: 'host1'),
          kind: WatchPartySyncKind.play,
          roomCode: 'ABC123',
          hostId: 'host1',
          positionMs: 0,
          playing: true,
          rate: 1.0,
          issuedAtMs: 100000,
        ),
        isNull,
      );
    });
  });

  group('inbound sync decision', () {
    test('play within drift resumes without seek; drifted play seeks', () {
      final g = _guard();
      final near = g.decideInbound(
        identity: _id(),
        expectedHostId: 'host1',
              event: _event(seq: 1, positionMs: 10000, issuedAtMs: 100000),
        localPositionMs: 10500,
        nowMs: 100500,
      );
      expect(near.accepted, isTrue);
      expect(near.applyPlaying, isTrue);
      expect(near.seekToMs, isNull);

      final far = g.decideInbound(
        identity: _id(),
        expectedHostId: 'host1',
              event: _event(seq: 2, positionMs: 60000, issuedAtMs: 101000),
        localPositionMs: 11000,
        nowMs: 101000,
      );
      expect(far.accepted, isTrue);
      expect(far.seekToMs, 60000);
    });

    test('pause freezes exactly; seek always lands; rate advances target',
        () {
      final g = _guard();
      final pause = g.decideInbound(
        identity: _id(),
        expectedHostId: 'host1',
              event: _event(
          kind: WatchPartySyncKind.pause,
          seq: 1,
          positionMs: 30000,
          playing: false,
          issuedAtMs: 100000,
        ),
        localPositionMs: 30100,
        nowMs: 100900,
      );
      expect(pause.applyPlaying, isFalse);
      expect(pause.seekToMs, 30000);

      final seek = g.decideInbound(
        identity: _id(),
        expectedHostId: 'host1',
              event: _event(
          kind: WatchPartySyncKind.seek,
          seq: 2,
          positionMs: 45000,
          playing: true,
          rate: 2.0,
          issuedAtMs: 101000,
        ),
        localPositionMs: 44900,
        nowMs: 102000,
      );
      // 45000 + 1000ms elapsed * 2.0 rate.
      expect(seek.seekToMs, 47000);
      expect(seek.rate, 2.0);
    });

    test('non-host actor, host self-echo and wrong session rejected', () {
      final g = _guard();
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(actor: 'guest2', seq: 1),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.notHost,
      );
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(sessionId: 'sessX', seq: 2),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.invalidEvent,
      );
      final hostGuard = _guard(identity: _id(user: 'host1'));
      expect(
        hostGuard
            .decideInbound(
              identity: _id(user: 'host1'),
              expectedHostId: 'host1',
              event: _event(seq: 1),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.notHost,
      );
    });

    test('replayed/stale sequence rejected; rejection does not wedge', () {
      final g = _guard();
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 5),
              localPositionMs: 10000,
              nowMs: 100000,
            )
            .accepted,
        isTrue,
      );
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 5, positionMs: 0),
              localPositionMs: 10000,
              nowMs: 100100,
            )
            .block,
        WatchPartyBlock.staleSequence,
      );
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 6, positionMs: 11000, issuedAtMs: 101000),
              localPositionMs: 10500,
              nowMs: 101000,
            )
            .accepted,
        isTrue,
      );
    });

    test('future-skewed and ancient events rejected as clock skew', () {
      final g = _guard();
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 1, issuedAtMs: 200000),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.clockSkew,
      );
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 2, issuedAtMs: 1000),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.clockSkew,
      );
    });

    test('Kids/incognito/no-consent guest never evaluates peer commands', () {
      final g = _guard();
      for (final identity in [_id(kids: true), _id(incognito: true)]) {
        final d = g.decideInbound(
          identity: identity,
          expectedHostId: 'host1',
              event: _event(seq: 1),
          localPositionMs: 0,
          nowMs: 100000,
        );
        expect(d.accepted, isFalse);
        expect(d.seekToMs, isNull);
      }
      final bare = WatchPartySessionGuard(sessionId: 'sess1');
      expect(
        bare
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 1),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.noExplicitOptIn,
      );
    });

    test('target clamped to duration', () {
      final g = _guard();
      final d = g.decideInbound(
        identity: _id(),
        expectedHostId: 'host1',
              event: _event(
          kind: WatchPartySyncKind.seek,
          seq: 1,
          positionMs: 999999,
          playing: false,
        ),
        localPositionMs: 0,
        nowMs: 100000,
        durationMs: 60000,
      );
      expect(d.seekToMs, 60000);
    });

    test('forged host claim rejected; legit host transfer resets seq', () {
      final g = _guard();
      // Guest2 asserts actorId == hostId == guest2; anchor says host1.
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(actor: 'guest2', host: 'guest2', seq: 99),
              localPositionMs: 0,
              nowMs: 100000,
            )
            .block,
        WatchPartyBlock.notHost,
      );
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host1',
              event: _event(seq: 50),
              localPositionMs: 10000,
              nowMs: 100000,
            )
            .accepted,
        isTrue,
      );
      // Anchor host_key moves to host2: its seq=1 is a fresh epoch.
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host2',
              event: _event(actor: 'host2', host: 'host2', seq: 1,
                  positionMs: 11000, issuedAtMs: 101000),
              localPositionMs: 10500,
              nowMs: 101000,
            )
            .accepted,
        isTrue,
      );
      // Old host no longer matches the anchor.
      expect(
        g
            .decideInbound(
              identity: _id(),
              expectedHostId: 'host2',
              event: _event(seq: 51, issuedAtMs: 102000),
              localPositionMs: 11000,
              nowMs: 102000,
            )
            .block,
        WatchPartyBlock.notHost,
      );
    });
  });

  group('event wire contract', () {
    test('round-trip preserves fields', () {
      final e = _event(kind: WatchPartySyncKind.seek, seq: 7, rate: 1.5);
      final back = WatchPartySyncEvent.fromMap(e.toMap())!;
      expect(back.kind, WatchPartySyncKind.seek);
      expect(back.seq, 7);
      expect(back.rate, 1.5);
      expect(back.actorId, 'host1');
    });

    test('strict parse rejects smuggled/invalid payloads', () {
      final good = _event().toMap();
      for (final bad in [
        {...good, 'kind': 'explode'},
        {...good, 'positionMs': -1},
        {...good, 'rate': 99.0},
        {...good, 'seq': 0},
        {...good, 'playing': 'yes'},
        {...good, 'kind': 'pause'}, // pause but playing=true
        {...good}..remove('hostId'),
        {...good, 'seq': '3'},
      ]) {
        expect(WatchPartySyncEvent.fromMap(bad), isNull, reason: '$bad');
      }
    });
  });
}
