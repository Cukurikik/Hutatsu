import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker_login_bridge.dart';

void main() {
  late DateTime now;
  late TrackerLoginBridge bridge;

  setUp(() {
    now = DateTime.utc(2026, 12, 19, 6);
    bridge = TrackerLoginBridge(clock: () => now);
  });

  TrackerLoginDecision eval(
    String uri, {
    bool requireState = false,
    String path = '',
  }) => bridge.evaluate(
    Uri.parse(uri),
    scheme: 'hutatsu',
    host: 'mal-auth',
    path: path,
    requireState: requireState,
  );

  group('pending attempt gating', () {
    test('unsolicited redirect without a started login is ignored', () {
      final d = eval('hutatsu://mal-auth?code=abc');
      expect(d.accepted, isFalse);
      expect(d.reject, TrackerLoginReject.noPendingAttempt);
      expect(d.endsAttempt, isFalse);
    });

    test('valid redirect inside the window is accepted once', () {
      expect(bridge.begin(), isTrue);
      final d = eval('hutatsu://mal-auth?code=abc123');
      expect(d.accepted, isTrue);
      expect(d.code, 'abc123');
      expect(bridge.hasPendingAttempt, isFalse);
    });

    test('duplicate delivery of the same redirect is ignored, not failed', () {
      bridge.begin();
      expect(eval('hutatsu://mal-auth?code=abc').accepted, isTrue);
      final dup = eval('hutatsu://mal-auth?code=abc');
      expect(dup.reject, TrackerLoginReject.noPendingAttempt);
      expect(dup.endsAttempt, isFalse);
    });

    test('redirect after the window expires is rejected and consumed', () {
      bridge.begin();
      now = now.add(const Duration(minutes: 11));
      final d = eval('hutatsu://mal-auth?code=abc');
      expect(d.reject, TrackerLoginReject.expiredAttempt);
      expect(d.endsAttempt, isTrue);
      expect(bridge.hasPendingAttempt, isFalse);
    });

    test('second begin while pending is refused; expired can restart', () {
      expect(bridge.begin(state: 'first'), isTrue);
      expect(bridge.begin(state: 'second'), isFalse);
      now = now.add(const Duration(minutes: 11));
      expect(bridge.begin(state: 'second'), isTrue);
    });

    test('cancel makes a later redirect unsolicited', () {
      bridge.begin();
      bridge.cancel();
      expect(
        eval('hutatsu://mal-auth?code=abc').reject,
        TrackerLoginReject.noPendingAttempt,
      );
    });
  });

  group('cold-start restore', () {
    test('marker inside the window restores and completes once', () {
      final started = now;
      now = now.add(const Duration(minutes: 4));
      expect(bridge.restore(startedAt: started, state: 's1'), isTrue);
      final d = eval('hutatsu://mal-auth?code=abc&state=s1',
          requireState: true);
      expect(d.accepted, isTrue);
    });

    test('stale marker is refused', () {
      final started = now.subtract(const Duration(minutes: 11));
      expect(bridge.restore(startedAt: started), isFalse);
      expect(bridge.hasPendingAttempt, isFalse);
    });

    test('marker implausibly in the future is refused', () {
      final started = now.add(const Duration(minutes: 5));
      expect(bridge.restore(startedAt: started), isFalse);
    });

    test('restore never replaces a live attempt', () {
      bridge.begin(state: 'live');
      expect(bridge.restore(startedAt: now, state: 'other'), isFalse);
    });
  });

  group('target validation', () {
    test('wrong scheme/host/path does not consume the attempt', () {
      bridge.begin();
      for (final uri in [
        'https://mal-auth?code=abc',
        'hutatsu://other-auth?code=abc',
        'hutatsu://mal-auth/extra?code=abc',
        'hutatsu://mal-auth.evil.example?code=abc',
      ]) {
        final d = eval(uri);
        expect(d.reject, TrackerLoginReject.wrongTarget, reason: uri);
        expect(d.endsAttempt, isFalse, reason: uri);
      }
      expect(bridge.hasPendingAttempt, isTrue);
      expect(eval('hutatsu://mal-auth?code=abc').accepted, isTrue);
    });

    test('host-style redirect tolerates a trailing slash only', () {
      bridge.begin();
      expect(eval('hutatsu://mal-auth/?code=abc').accepted, isTrue);
    });

    test('path-style redirect must match exactly', () {
      bridge.begin();
      final ok = bridge.evaluate(
        Uri.parse('hutatsu://auth/simkl?code=abc'),
        scheme: 'hutatsu',
        host: 'auth',
        path: '/simkl',
      );
      expect(ok.accepted, isTrue);
      bridge.begin();
      final slash = bridge.evaluate(
        Uri.parse('hutatsu://auth/simkl/?code=abc'),
        scheme: 'hutatsu',
        host: 'auth',
        path: '/simkl',
      );
      expect(slash.reject, TrackerLoginReject.wrongTarget);
      expect(bridge.hasPendingAttempt, isTrue);
    });
  });

  group('state validation', () {
    test('matching state is accepted', () {
      bridge.begin(state: 'state-123');
      expect(
        eval('hutatsu://mal-auth?code=abc&state=state-123',
                requireState: true)
            .accepted,
        isTrue,
      );
    });

    test('mismatched or missing state consumes the attempt', () {
      bridge.begin(state: 'state-123');
      final d = eval('hutatsu://mal-auth?code=abc&state=wrong',
          requireState: true);
      expect(d.reject, TrackerLoginReject.stateMismatch);
      expect(d.endsAttempt, isTrue);
      expect(bridge.hasPendingAttempt, isFalse);

      bridge.begin(state: 'state-123');
      expect(
        eval('hutatsu://mal-auth?code=abc', requireState: true).reject,
        TrackerLoginReject.stateMismatch,
      );
    });

    test('duplicated state parameter is a mismatch', () {
      bridge.begin(state: 's');
      expect(
        eval('hutatsu://mal-auth?code=abc&state=s&state=s',
                requireState: true)
            .reject,
        TrackerLoginReject.stateMismatch,
      );
    });
  });

  group('code and error handling', () {
    test('provider error ends the attempt without surfacing the value', () {
      bridge.begin();
      final d = eval('hutatsu://mal-auth?error=access_denied');
      expect(d.reject, TrackerLoginReject.providerError);
      expect(d.endsAttempt, isTrue);
      expect(d.toString(), isNot(contains('access_denied')));
      expect(bridge.hasPendingAttempt, isFalse);
    });

    test('missing or empty code ends the attempt', () {
      bridge.begin();
      expect(eval('hutatsu://mal-auth').reject,
          TrackerLoginReject.missingCode);
      bridge.begin();
      expect(eval('hutatsu://mal-auth?code=').reject,
          TrackerLoginReject.malformedCode);
    });

    test('duplicated, oversized, or whitespace code is malformed', () {
      bridge.begin();
      expect(eval('hutatsu://mal-auth?code=a&code=b').reject,
          TrackerLoginReject.malformedCode);
      bridge.begin();
      final big = 'x' * (TrackerLoginBridge.maxCodeLength + 1);
      expect(eval('hutatsu://mal-auth?code=$big').reject,
          TrackerLoginReject.malformedCode);
      bridge.begin();
      expect(eval('hutatsu://mal-auth?code=a%20b').reject,
          TrackerLoginReject.malformedCode);
    });

    test('code smuggled via fragment or user-info is malformed', () {
      bridge.begin();
      expect(eval('hutatsu://mal-auth#code=abc').reject,
          TrackerLoginReject.malformedCode);
      bridge.begin();
      expect(eval('hutatsu://user@mal-auth?code=abc').reject,
          TrackerLoginReject.malformedCode);
    });

    test('decision toString never contains the code', () {
      bridge.begin();
      final d = eval('hutatsu://mal-auth?code=secret-code-value');
      expect(d.toString(), isNot(contains('secret-code-value')));
    });
  });
}
