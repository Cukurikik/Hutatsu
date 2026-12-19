import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/auth_guard.dart';

void main() {
  group('TurnstileConfig', () {
    test('empty defines are unconfigured, auth unchanged', () {
      const config = TurnstileConfig(siteKey: '', hostname: '');
      expect(config.isUnconfigured, isTrue);
      expect(config.isConfigured, isFalse);
      expect(config.isMisconfigured, isFalse);
    });

    test('well-formed pair is configured', () {
      const config = TurnstileConfig(
        siteKey: '0x4AAAAAAAExampleSiteKey',
        hostname: 'hutatsu.example.com',
      );
      expect(config.isConfigured, isTrue);
    });

    test('partial or malformed config is misconfigured', () {
      for (final config in const [
        TurnstileConfig(siteKey: '0x4AAAAAAAExampleSiteKey', hostname: ''),
        TurnstileConfig(siteKey: '', hostname: 'hutatsu.example.com'),
        TurnstileConfig(siteKey: 'bad key!', hostname: 'hutatsu.example.com'),
        TurnstileConfig(
          siteKey: '0x4AAAAAAAExampleSiteKey',
          hostname: 'https://hutatsu.example.com/path',
        ),
        TurnstileConfig(
          siteKey: '0x4AAAAAAAExampleSiteKey',
          hostname: 'localhost',
        ),
      ]) {
        expect(config.isMisconfigured, isTrue, reason: config.hostname);
        expect(config.isConfigured, isFalse);
      }
    });
  });

  group('evaluateCaptchaGate', () {
    const configured = TurnstileConfig(
      siteKey: '0x4AAAAAAAExampleSiteKey',
      hostname: 'hutatsu.example.com',
    );

    test('unconfigured proceeds without a token and drops any token', () {
      const config = TurnstileConfig(siteKey: '', hostname: '');
      expect(evaluateCaptchaGate(config, null), isA<CaptchaNotRequired>());
      expect(
        evaluateCaptchaGate(config, 'a-fresh-token-value'),
        isA<CaptchaNotRequired>(),
      );
    });

    test('configured requires a fresh well-formed token', () {
      final ready = evaluateCaptchaGate(configured, 'a-fresh-token-value');
      expect(ready, isA<CaptchaTokenReady>());
      expect((ready as CaptchaTokenReady).token, 'a-fresh-token-value');
    });

    test('configured without a token refuses before the network', () {
      for (final token in [null, '']) {
        final result = evaluateCaptchaGate(configured, token);
        expect(result, isA<CaptchaRefused>());
        expect(
          (result as CaptchaRefused).reason,
          CaptchaRefusal.tokenMissing,
        );
      }
    });

    test('malformed tokens refuse', () {
      for (final token in ['short', 'has whitespace in it', 'x' * 5000]) {
        final result = evaluateCaptchaGate(configured, token);
        expect(result, isA<CaptchaRefused>());
        expect(
          (result as CaptchaRefused).reason,
          CaptchaRefusal.tokenMalformed,
        );
      }
    });

    test('misconfiguration refuses even with a token', () {
      const config = TurnstileConfig(siteKey: '0x4AAAAAAAExample', hostname: '');
      final result = evaluateCaptchaGate(config, 'a-fresh-token-value');
      expect(result, isA<CaptchaRefused>());
      expect((result as CaptchaRefused).reason, CaptchaRefusal.misconfigured);
    });
  });

  group('AuthAttemptLimiter', () {
    test('cools down only after the failure threshold, then doubles', () {
      var now = DateTime(2026, 12, 19, 12);
      final limiter = AuthAttemptLimiter(clock: () => now);
      for (var i = 0; i < 4; i++) {
        limiter.recordFailure();
        expect(limiter.isCoolingDown, isFalse);
      }
      limiter.recordFailure();
      expect(limiter.cooldownRemaining, const Duration(seconds: 30));
      now = now.add(const Duration(seconds: 31));
      expect(limiter.isCoolingDown, isFalse);
      limiter.recordFailure();
      expect(limiter.cooldownRemaining, const Duration(seconds: 60));
    });

    test('cooldown is capped and success resets everything', () {
      final now = DateTime(2026, 12, 19, 12);
      final limiter = AuthAttemptLimiter(clock: () => now);
      for (var i = 0; i < 40; i++) {
        limiter.recordFailure();
      }
      expect(limiter.cooldownRemaining, const Duration(minutes: 5));
      limiter.recordSuccess();
      expect(limiter.isCoolingDown, isFalse);
      limiter.recordFailure();
      expect(limiter.isCoolingDown, isFalse);
    });
  });

  group('classifyAuthGuardError', () {
    test('captcha failures classify by code and message', () {
      expect(
        classifyAuthGuardError(code: 'captcha_failed'),
        AuthGuardError.captchaFailed,
      );
      expect(
        classifyAuthGuardError(
          message: 'captcha protection: request disallowed',
        ),
        AuthGuardError.captchaFailed,
      );
    });

    test('rate limits classify by status, code, and message', () {
      expect(
        classifyAuthGuardError(statusCode: '429'),
        AuthGuardError.rateLimited,
      );
      expect(
        classifyAuthGuardError(code: 'over_request_rate_limit'),
        AuthGuardError.rateLimited,
      );
      expect(
        classifyAuthGuardError(code: 'over_email_send_rate_limit'),
        AuthGuardError.rateLimited,
      );
      expect(
        classifyAuthGuardError(message: 'Email rate limit exceeded'),
        AuthGuardError.rateLimited,
      );
    });

    test('ordinary failures stay other', () {
      expect(
        classifyAuthGuardError(code: 'invalid_credentials'),
        AuthGuardError.other,
      );
      expect(classifyAuthGuardError(), AuthGuardError.other);
    });
  });
}
