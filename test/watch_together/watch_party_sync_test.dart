import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/watch_party_sync.dart';

WatchSyncEvent _ev({
  int seq = 1,
  String host = 'host-1',
  WatchSyncKind kind = WatchSyncKind.heartbeat,
  int pos = 10000,
  double rate = 1.0,
  bool playing = true,
  int at = 100000,
}) => WatchSyncEvent(
  seq: seq,
  hostId: host,
  kind: kind,
  positionMs: pos,
  rate: rate,
  playing: playing,
  sentAtMs: at,
);

void main() {
  group('WatchSyncEvent payload', () {
    test('round-trips through the wire payload', () {
      final e = _ev(seq: 7, kind: WatchSyncKind.seek, pos: 42000, rate: 1.5);
      final back = WatchSyncEvent.fromPayload(e.toPayload());
      expect(back, isNotNull);
      expect(back!.seq, 7);
      expect(back.kind, WatchSyncKind.seek);
      expect(back.positionMs, 42000);
      expect(back.rate, 1.5);
      expect(back.hostId, 'host-1');
    });

    test('legacy unauthenticated v1 payload is dropped', () {
      expect(
        WatchSyncEvent.fromPayload({
          'pos': 1000,
          'rate': 1.0,
          'playing': true,
          'at': 5,
        }),
        isNull,
      );
    });

    test('malformed and out-of-range payloads are dropped', () {
      final base = _ev().toPayload();
      for (final bad in [
        {...base, 'seq': 0},
        {...base, 'seq': '3'},
        {...base, 'host': ''},
        {...base, 'kind': 'explode'},
        {...base, 'pos': -1},
        {...base, 'pos': WatchSyncEvent.maxPositionMs + 1},
        {...base, 'rate': 0},
        {...base, 'rate': 99},
        {...base, 'rate': double.nan},
        {...base, 'playing': 'yes'},
        {...base, 'at': 0},
      ]) {
        expect(WatchSyncEvent.fromPayload(bad), isNull, reason: '$bad');
      }
    });

    test('kind/state incoherence is dropped', () {
      expect(
        WatchSyncEvent.fromPayload(
          _ev(kind: WatchSyncKind.pause, playing: true).toPayload(),
        ),
        isNull,
      );
      expect(
        WatchSyncEvent.fromPayload(
          _ev(kind: WatchSyncKind.play, playing: false).toPayload(),
        ),
        isNull,
      );
    });
  });

  group('expectedPositionMs (receipt-anchored)', () {
    test('advances at host rate from receipt, ignoring host clock', () {
      final e = _ev(pos: 10000, rate: 2.0, at: 999999999);
      expect(
        e.expectedPositionMs(receivedAtMs: 5000, localNowMs: 8000),
        16000,
      );
    });

    test('paused and not-yet-elapsed stay at the anchor', () {
      expect(
        _ev(playing: false)
            .expectedPositionMs(receivedAtMs: 5000, localNowMs: 99000),
        10000,
      );
      expect(
        _ev().expectedPositionMs(receivedAtMs: 5000, localNowMs: 4000),
        10000,
      );
    });
  });

  group('WatchSyncReceiver', () {
    test('accepts only current host, strictly newer seq', () {
      final r = WatchSyncReceiver();
      expect(r.accept(_ev(seq: 1), currentHostId: 'host-1'), isTrue);
      expect(r.accept(_ev(seq: 1), currentHostId: 'host-1'), isFalse);
      expect(r.accept(_ev(seq: 3), currentHostId: 'host-1'), isTrue);
      expect(r.accept(_ev(seq: 2), currentHostId: 'host-1'), isFalse);
      // Spoofed host_state from a non-host member.
      expect(
        r.accept(_ev(seq: 99, host: 'mallory'), currentHostId: 'host-1'),
        isFalse,
      );
      expect(r.lastSeq, 3);
    });

    test('host change resets the sequence window', () {
      final r = WatchSyncReceiver();
      expect(r.accept(_ev(seq: 50), currentHostId: 'host-1'), isTrue);
      expect(
        r.accept(_ev(seq: 1, host: 'host-2'), currentHostId: 'host-2'),
        isTrue,
      );
      expect(
        r.accept(_ev(seq: 1, host: 'host-2'), currentHostId: 'host-2'),
        isFalse,
      );
    });

    test('empty current host accepts nothing', () {
      final r = WatchSyncReceiver();
      expect(r.accept(_ev(), currentHostId: ''), isFalse);
    });
  });

  group('decideWatchDrift', () {
    test('explicit transport events always apply', () {
      for (final kind in [
        WatchSyncKind.play,
        WatchSyncKind.pause,
        WatchSyncKind.seek,
        WatchSyncKind.rate,
      ]) {
        final d = decideWatchDrift(kind: kind, localMs: 10000, expectedMs: 10050);
        expect(d.action, WatchDriftAction.applyEvent);
        expect(d.rateFactor, 1.0);
      }
    });

    test('heartbeat jitter is ignored', () {
      final d = decideWatchDrift(
        kind: WatchSyncKind.heartbeat,
        localMs: 10000,
        expectedMs: 10350,
      );
      expect(d.action, WatchDriftAction.none);
    });

    test('moderate drift rate-nudges in the right direction, bounded', () {
      final behind = decideWatchDrift(
        kind: WatchSyncKind.heartbeat,
        localMs: 10000,
        expectedMs: 12000,
      );
      expect(behind.action, WatchDriftAction.softRate);
      expect(behind.rateFactor, greaterThan(1.0));
      expect(behind.rateFactor, lessThanOrEqualTo(1.1));

      final ahead = decideWatchDrift(
        kind: WatchSyncKind.heartbeat,
        localMs: 12000,
        expectedMs: 10000,
      );
      expect(ahead.action, WatchDriftAction.softRate);
      expect(ahead.rateFactor, lessThan(1.0));
      expect(ahead.rateFactor, greaterThanOrEqualTo(0.9));
    });

    test('large drift hard-seeks', () {
      final d = decideWatchDrift(
        kind: WatchSyncKind.heartbeat,
        localMs: 10000,
        expectedMs: 20000,
      );
      expect(d.action, WatchDriftAction.hardSeek);
    });
  });
}
