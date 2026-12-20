import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/security/turnstile_policy.dart';

const _siteKey = '0x4AAAAAAABBBBBBBBBBBBBBBBBB';
const _nonce = 'session-nonce-0123456789';
const _token = 'tok_0123456789abcdefghijklmnopqrstuv';
final _now = DateTime.utc(2026, 12, 20, 5);

TurnstileConfig config({
  String siteKey = _siteKey,
  Set<String> hostnames = const {'auth.hutatsu.example'},
  String secretName = 'TURNSTILE_SECRET_KEY',
  bool devMode = false,
}) => TurnstileConfig(
  siteKey: siteKey,
  hostnames: hostnames,
  secretName: secretName,
  devMode: devMode,
);

TurnstilePolicy openPolicy([TurnstileConfig? cfg]) => TurnstilePolicy(
  gate: const TurnstileGate(open: true),
  config: cfg ?? config(),
);

TurnstileSiteverify goodAnswer({
  String hostname = 'auth.hutatsu.example',
  String action = 'sign-in',
  DateTime? challengeTs,
}) => TurnstileSiteverify(
  success: true,
  hostname: hostname,
  action: action,
  challengeTs: challengeTs ?? _now.subtract(const Duration(seconds: 30)),
);

TurnstileDecision verify(
  TurnstilePolicy policy, {
  String token = _token,
  TurnstileSiteverify? answer,
  Set<String> seen = const {},
}) => policy.verify(
  token: token,
  expectedAction: TurnstileAction.signIn,
  answer: answer ?? goodAnswer(),
  now: _now,
  seenTokenHashes: seen,
);

void main() {
  group('inactive means unchanged behaviour', () {
    test('closed gate with a config is not required', () {
      final policy = TurnstilePolicy(config: config());
      final plan = policy.plan(
        action: TurnstileAction.signIn,
        sessionNonce: _nonce,
      );
      expect(plan.required, isFalse);
      expect(plan.refused, isFalse);
    });

    test('open gate without a config is not required', () {
      const policy = TurnstilePolicy(gate: TurnstileGate(open: true));
      final plan = policy.plan(
        action: TurnstileAction.signUp,
        sessionNonce: _nonce,
      );
      expect(plan.required, isFalse);
      expect(plan.refused, isFalse);
    });

    test('default policy verifies nothing', () {
      const policy = TurnstilePolicy();
      expect(verify(policy).refusal, TurnstileRefusal.gateClosed);
    });
  });

  group('activation must be complete or refused', () {
    test('open gate with an invalid site key refuses, never bypasses', () {
      final policy = openPolicy(config(siteKey: 'not-a-key'));
      final plan = policy.plan(
        action: TurnstileAction.signIn,
        sessionNonce: _nonce,
      );
      expect(plan.refused, isTrue);
      expect(plan.refusal, TurnstileRefusal.invalidSiteKey);
    });

    test('always-pass test key is refused in production', () {
      final policy = openPolicy(
        config(siteKey: '1x00000000000000000000AA'),
      );
      expect(policy.configRefusal(), TurnstileRefusal.testKeyInProduction);
    });

    test('test key and localhost are admissible only in dev mode', () {
      final policy = openPolicy(
        config(
          siteKey: '1x00000000000000000000AA',
          hostnames: const {'localhost'},
          devMode: true,
        ),
      );
      expect(policy.configRefusal(), isNull);
    });

    test('wildcard, IP, uppercase and empty hostnames are refused', () {
      for (final hosts in [
        {'*.hutatsu.example'},
        {'203.0.113.7'},
        {'Auth.Hutatsu.Example'},
        {'auth.hutatsu.example.'},
        <String>{},
      ]) {
        final policy = openPolicy(config(hostnames: hosts));
        expect(
          policy.configRefusal(),
          TurnstileRefusal.invalidHostname,
          reason: '$hosts',
        );
      }
    });

    test('secret must be a name, never a value', () {
      for (final name in ['turnstile-secret', 'has space', '0x4AAAA']) {
        final policy = openPolicy(config(secretName: name));
        expect(
          policy.configRefusal(),
          TurnstileRefusal.invalidSecretName,
          reason: name,
        );
      }
    });
  });

  group('challenge plan', () {
    test('active plan carries site key, action and hashed cData', () {
      final plan = openPolicy().plan(
        action: TurnstileAction.passwordReset,
        sessionNonce: _nonce,
      );
      expect(plan.required, isTrue);
      expect(plan.siteKey, _siteKey);
      expect(plan.action, TurnstileAction.passwordReset);
      expect(plan.cData, hasLength(32));
      expect(plan.cData, isNot(contains(_nonce)));
    });

    test('cData binds the action: same nonce, different action differs', () {
      final policy = openPolicy();
      final a = policy.plan(
        action: TurnstileAction.signIn,
        sessionNonce: _nonce,
      );
      final b = policy.plan(
        action: TurnstileAction.signUp,
        sessionNonce: _nonce,
      );
      expect(a.cData, isNot(b.cData));
    });

    test('identity-shaped or short nonces are refused', () {
      final policy = openPolicy();
      for (final nonce in ['user@example.com-0123456789', 'short']) {
        final plan = policy.plan(
          action: TurnstileAction.signIn,
          sessionNonce: nonce,
        );
        expect(plan.refusal, TurnstileRefusal.invalidNonce, reason: nonce);
      }
    });

    test('only UUID idempotency keys are admissible', () {
      final policy = openPolicy();
      expect(
        policy.idempotencyKeyAdmissible(
          '123e4567-e89b-42d3-a456-426614174000',
        ),
        isTrue,
      );
      expect(policy.idempotencyKeyAdmissible(_token), isFalse);
    });
  });

  group('verification fails closed', () {
    test('a good answer is accepted and returns only the token hash', () {
      final decision = verify(openPolicy());
      expect(decision.accepted, isTrue);
      expect(decision.tokenHash, hasLength(64));
      expect(decision.tokenHash, isNot(_token));
    });

    test('replayed token hash is refused before anything else', () {
      final policy = openPolicy();
      final seen = {policy.tokenHash(_token)};
      expect(verify(policy, seen: seen).refusal,
          TurnstileRefusal.tokenReplayed);
    });

    test('malformed tokens are refused', () {
      for (final token in ['short', 'has space in the token value!!']) {
        expect(
          verify(openPolicy(), token: token).refusal,
          TurnstileRefusal.tokenMalformed,
          reason: token,
        );
      }
    });

    test('success for another hostname or action is refused', () {
      final policy = openPolicy();
      expect(
        verify(policy, answer: goodAnswer(hostname: 'evil.example'))
            .refusal,
        TurnstileRefusal.hostnameMismatch,
      );
      expect(
        verify(policy, answer: goodAnswer(action: 'sign-up')).refusal,
        TurnstileRefusal.actionMismatch,
      );
    });

    test('stale and future challenge timestamps are refused', () {
      final policy = openPolicy();
      expect(
        verify(
          policy,
          answer: goodAnswer(
            challengeTs: _now.subtract(const Duration(minutes: 6)),
          ),
        ).refusal,
        TurnstileRefusal.tokenExpired,
      );
      expect(
        verify(
          policy,
          answer: goodAnswer(
            challengeTs: _now.add(const Duration(minutes: 5)),
          ),
        ).refusal,
        TurnstileRefusal.verificationFailed,
      );
    });

    test('error codes map to distinct refusals', () {
      final policy = openPolicy();
      TurnstileSiteverify failed(String code) =>
          TurnstileSiteverify(success: false, errorCodes: [code]);
      expect(
        verify(policy, answer: failed('timeout-or-duplicate')).refusal,
        TurnstileRefusal.tokenReplayed,
      );
      expect(
        verify(policy, answer: failed('invalid-input-secret')).refusal,
        TurnstileRefusal.serverMisconfigured,
      );
      expect(
        verify(policy, answer: failed('invalid-input-response')).refusal,
        TurnstileRefusal.tokenMalformed,
      );
      expect(
        verify(policy, answer: failed('internal-error')).refusal,
        TurnstileRefusal.verificationFailed,
      );
    });
  });

  group('attempt limiter', () {
    test('budget exhausts into cooldown, success resets', () {
      final limiter = TurnstileAttemptLimiter();
      expect(limiter.canAttempt(_now), isTrue);
      expect(limiter.recordFailure(_now), isNull);
      expect(limiter.recordFailure(_now), isNull);
      expect(
        limiter.recordFailure(_now),
        TurnstileRefusal.attemptsExhausted,
      );
      expect(limiter.canAttempt(_now), isFalse);
      expect(
        limiter.canAttempt(_now.add(const Duration(minutes: 6))),
        isTrue,
        reason: 'serving the cooldown restores the budget',
      );
      limiter.recordSuccess();
      expect(limiter.canAttempt(_now), isTrue);
    });
  });
}
