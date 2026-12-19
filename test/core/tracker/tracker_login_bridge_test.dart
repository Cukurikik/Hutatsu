import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker_login_bridge.dart';

// B19: the tracker login bridge is the external browser handing back
// through a deep link. Any app/page can fire that scheme, so only a
// redirect answering a pending, in-window login with the right target,
// state and an unconsumed code may be exchanged.
void main() {
  final start = DateTime(2026, 12, 19, 15);
  Uri link(String query, {String scheme = 'hutatsu', String host = 'mal-auth'}) =>
      Uri.parse('$scheme://$host?$query');

  TrackerRedirectDecision eval(
    Uri uri, {
    bool pending = true,
    DateTime? since,
    DateTime? now,
    bool requireState = true,
    String? state = 's3cret-state',
    Set<String> consumed = const {},
  }) => evaluateTrackerRedirect(
    uri: uri,
    expectedScheme: 'hutatsu',
    expectedHost: 'mal-auth',
    hasPendingLogin: pending,
    pendingSince: pending ? (since ?? start) : null,
    now: now ?? start.add(const Duration(seconds: 30)),
    requireState: requireState,
    expectedState: state,
    consumedCodes: consumed,
  );

  group('accept path', () {
    test('pending in-window redirect with matching state is accepted', () {
      final d = eval(link('code=abc123&state=s3cret-state'));
      expect(d.verdict, TrackerRedirectVerdict.accept);
      expect(d.code, 'abc123');
      expect(d.failsPendingLogin, isFalse);
    });

    test('no-state provider (Simkl shape) accepts inside the window', () {
      final d = eval(
        link('code=xyz', host: 'mal-auth'),
        requireState: false,
        state: null,
      );
      expect(d.accepted, isTrue);
      expect(d.code, 'xyz');
    });

    test('redirect at the exact window edge is still accepted', () {
      final d = eval(
        link('code=abc&state=s3cret-state'),
        now: start.add(trackerLoginWindow),
      );
      expect(d.accepted, isTrue);
    });
  });

  group('unsolicited / forged links never exchange', () {
    test('no pending login: ignored, even with a code and state', () {
      final d = eval(link('code=abc&state=s3cret-state'), pending: false);
      expect(d.verdict, TrackerRedirectVerdict.ignoredNoPendingLogin);
      expect(d.code, isNull);
      expect(d.failsPendingLogin, isFalse);
    });

    test('wrong host (another tracker) is ignored, pending untouched', () {
      final d = eval(link('code=abc&state=s3cret-state', host: 'simkl-auth'));
      expect(d.verdict, TrackerRedirectVerdict.ignoredWrongTarget);
      expect(d.failsPendingLogin, isFalse);
    });

    test('wrong scheme is ignored', () {
      final d = eval(
        link('code=abc&state=s3cret-state', scheme: 'https'),
      );
      expect(d.verdict, TrackerRedirectVerdict.ignoredWrongTarget);
    });

    test('host suffix spoof does not match', () {
      final d = eval(
        link('code=abc&state=s3cret-state', host: 'mal-auth.evil.example'),
      );
      expect(d.verdict, TrackerRedirectVerdict.ignoredWrongTarget);
    });

    test('state mismatch is ignored WITHOUT killing the real login', () {
      final d = eval(link('code=abc&state=forged-state'));
      expect(d.verdict, TrackerRedirectVerdict.ignoredStateMismatch);
      expect(d.failsPendingLogin, isFalse);
    });

    test('missing state where required is a mismatch, not a failure', () {
      final d = eval(link('code=abc'));
      expect(d.verdict, TrackerRedirectVerdict.ignoredStateMismatch);
      expect(d.failsPendingLogin, isFalse);
    });

    test('forged error with wrong state cannot DoS the pending login', () {
      final d = eval(link('error=access_denied&state=forged-state'));
      expect(d.verdict, TrackerRedirectVerdict.ignoredStateMismatch);
      expect(d.failsPendingLogin, isFalse);
    });

    test('already-consumed code is a duplicate, not a second exchange', () {
      final d = eval(
        link('code=abc&state=s3cret-state'),
        consumed: {'abc'},
      );
      expect(d.verdict, TrackerRedirectVerdict.ignoredDuplicateCode);
      expect(d.failsPendingLogin, isFalse);
    });

    test('oversized code is ignored without killing the login', () {
      final d = eval(
        link('code=${'a' * (trackerMaxCodeLength + 1)}&state=s3cret-state'),
      );
      expect(d.verdict, TrackerRedirectVerdict.ignoredCodeTooLong);
      expect(d.failsPendingLogin, isFalse);
    });
  });

  group('legitimate failures resolve promptly', () {
    test('provider error with matching state fails the pending login', () {
      final d = eval(link('error=access_denied&state=s3cret-state'));
      expect(d.verdict, TrackerRedirectVerdict.rejectedProviderError);
      expect(d.failsPendingLogin, isTrue);
    });

    test('provider error on a no-state provider fails the login', () {
      final d = eval(
        link('error=access_denied'),
        requireState: false,
        state: null,
      );
      expect(d.verdict, TrackerRedirectVerdict.rejectedProviderError);
      expect(d.failsPendingLogin, isTrue);
    });

    test('missing code with matching state fails the pending login', () {
      final d = eval(link('state=s3cret-state'));
      expect(d.verdict, TrackerRedirectVerdict.rejectedMissingCode);
      expect(d.failsPendingLogin, isTrue);
    });

    test('empty code fails the pending login', () {
      final d = eval(link('code=&state=s3cret-state'));
      expect(d.verdict, TrackerRedirectVerdict.rejectedMissingCode);
    });

    test('redirect after the window is expired, not exchanged', () {
      final d = eval(
        link('code=abc&state=s3cret-state'),
        now: start.add(trackerLoginWindow + const Duration(seconds: 1)),
      );
      expect(d.verdict, TrackerRedirectVerdict.rejectedExpired);
      expect(d.failsPendingLogin, isTrue);
      expect(d.code, isNull);
    });
  });

  group('state comparison', () {
    test('exact match only', () {
      expect(trackerStateMatches('abc', 'abc'), isTrue);
      expect(trackerStateMatches('abc', 'abd'), isFalse);
      expect(trackerStateMatches('abc', 'ab'), isFalse);
      expect(trackerStateMatches('abc', 'abcd'), isFalse);
      expect(trackerStateMatches('abc', null), isFalse);
      expect(trackerStateMatches(null, 'abc'), isFalse);
      expect(trackerStateMatches('', ''), isFalse);
    });
  });

  group('authorize URL building', () {
    test('parameters are percent-encoded, never concatenated raw', () {
      final uri = trackerAuthorizeUri('https://example.com/oauth/authorize', {
        'response_type': 'code',
        'client_id': 'id&admin=1',
        'redirect_uri': 'hutatsu://mal-auth',
        'state': 'a b+c/d',
      });
      expect(uri.scheme, 'https');
      expect(uri.host, 'example.com');
      expect(uri.path, '/oauth/authorize');
      // Round-trips as single parameters: no smuggled extra parameter.
      expect(uri.queryParameters['client_id'], 'id&admin=1');
      expect(uri.queryParameters['admin'], isNull);
      expect(uri.queryParameters['redirect_uri'], 'hutatsu://mal-auth');
      expect(uri.queryParameters['state'], 'a b+c/d');
      expect(uri.queryParameters.length, 4);
    });
  });
}
