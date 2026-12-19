import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    hide AuthState, AuthUser;

import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/auth_guard.dart';
import 'package:hutatsu/features/auth/mfa_screen.dart';
import 'package:hutatsu/features/auth/mfa_totp.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

Map<String, dynamic> _factor({
  String id = 'factor-1',
  String type = 'totp',
  String status = 'verified',
}) => {
  'id': id,
  'friendly_name': 'Hutatsu',
  'factor_type': type,
  'status': status,
  'created_at': '2026-12-19T00:00:00Z',
  'updated_at': '2026-12-19T00:00:00Z',
};

/// Recording mock Supabase Auth backend with MFA endpoints.
/// The accepted TOTP code is 123456 and the accepted password
/// is 'correct-password'; everything else is refused the way
/// GoTrue refuses it.
class _Harness {
  _Harness({
    List<Map<String, dynamic>> factors = const [],
    this.enrollEnabled = true,
    MfaGateContext? gate = const MfaGateContext(
      identityLoaded: true,
      isKids: false,
      incognito: false,
    ),
    AuthAttemptLimiter? mfaLimiter,
    TurnstileConfig turnstileConfig = const TurnstileConfig(
      siteKey: '',
      hostname: '',
    ),
  }) : factors = List.of(factors) {
    final client = SupabaseClient(
      'https://auth.test',
      'test-only-key',
      httpClient: MockClient(_handle),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    cubit = AuthCubit(
      _Service(client),
      turnstileConfig: turnstileConfig,
      mfaGateContext: gate == null ? null : () => gate,
      mfaAttemptLimiter: mfaLimiter,
    );
  }

  final bool enrollEnabled;
  final List<http.Request> requests = [];
  List<Map<String, dynamic>> factors;
  String aal = 'aal1';
  late final AuthCubit cubit;

  String _jwt() {
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    return '${part({'alg': 'none', 'typ': 'JWT'})}.'
        '${part({
          'sub': 'user-1',
          'role': 'authenticated',
          'exp': 9999999999,
          'aal': aal,
          'amr': [
            {'method': 'password', 'timestamp': 1766000000},
          ],
        })}.'
        'signature';
  }

  Map<String, dynamic> _user() => {
    'id': 'user-1',
    'aud': 'authenticated',
    'email': 'user@example.com',
    'app_metadata': <String, dynamic>{},
    'user_metadata': {'name': 'User'},
    'created_at': '2026-12-19T00:00:00Z',
    'factors': factors,
  };

  Map<String, dynamic> _session() => {
    'access_token': _jwt(),
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'refresh-token',
    'user': _user(),
  };

  http.Response _error(int status, String code, String message) =>
      http.Response(
        jsonEncode({'code': code, 'error_code': code, 'message': message}),
        status,
        headers: {'content-type': 'application/json'},
      );

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (path.endsWith('/auth/v1/token')) {
      if (request.url.queryParameters['grant_type'] == 'password' &&
          body['password'] != 'correct-password') {
        return _error(400, 'invalid_credentials', 'Invalid login credentials');
      }
      if (request.url.queryParameters['grant_type'] == 'password') {
        aal = 'aal1';
      }
      return http.Response(jsonEncode(_session()), 200);
    }
    if (path.endsWith('/auth/v1/logout')) {
      return http.Response('', 204);
    }
    if (path.endsWith('/auth/v1/factors') && request.method == 'POST') {
      if (!enrollEnabled) {
        return _error(
          422,
          'mfa_totp_enroll_not_enabled',
          'TOTP enroll is not enabled',
        );
      }
      factors.add(_factor(id: 'factor-2', status: 'unverified'));
      return http.Response(
        jsonEncode({
          'id': 'factor-2',
          'type': 'totp',
          'totp': {
            'qr_code': '<svg></svg>',
            'secret': 'JBSWY3DPEHPK3PXP',
            'uri':
                'otpauth://totp/Hutatsu:user@example.com'
                '?secret=JBSWY3DPEHPK3PXP&issuer=Hutatsu',
          },
        }),
        200,
      );
    }
    if (path.contains('/auth/v1/factors/') && path.endsWith('/challenge')) {
      return http.Response(
        jsonEncode({'id': 'challenge-1', 'expires_at': 9999999999}),
        200,
      );
    }
    if (path.contains('/auth/v1/factors/') && path.endsWith('/verify')) {
      if (body['code'] != '123456') {
        return _error(
          422,
          'mfa_verification_failed',
          'Invalid code provided',
        );
      }
      aal = 'aal2';
      for (final factor in factors) {
        factor['status'] = 'verified';
      }
      return http.Response(jsonEncode(_session()), 200);
    }
    if (path.contains('/auth/v1/factors/') && request.method == 'DELETE') {
      final id = path.split('/').last;
      factors.removeWhere((f) => f['id'] == id);
      return http.Response(jsonEncode({'id': id}), 200);
    }
    if (path.contains('/rest/v1/profiles')) {
      return http.Response(
        jsonEncode([
          {'display_name': 'User'},
        ]),
        200,
      );
    }
    return http.Response('{}', 200);
  }

  int countRequests(String fragment) =>
      requests.where((r) => r.url.path.contains(fragment)).length;

  Future<void> loginWithMfa() async {
    expect(
      await cubit.login('user@example.com', 'correct-password'),
      isFalse,
    );
    expect(cubit.state.mfaChallengeRequired, isTrue);
    final result = await cubit.verifyMfaChallenge('123456');
    expect(result.ok, isTrue);
    expect(cubit.state.isLoggedIn, isTrue);
  }
}

void main() {
  group('pure MFA rules', () {
    test('gate: kids, then incognito, then unloaded identity', () {
      expect(
        evaluateMfaGate(
          const MfaGateContext(
            identityLoaded: false,
            isKids: true,
            incognito: true,
          ),
        ),
        MfaGateBlock.kidsProfile,
      );
      expect(
        evaluateMfaGate(
          const MfaGateContext(
            identityLoaded: false,
            isKids: false,
            incognito: true,
          ),
        ),
        MfaGateBlock.incognito,
      );
      expect(
        evaluateMfaGate(
          const MfaGateContext(
            identityLoaded: false,
            isKids: false,
            incognito: false,
          ),
        ),
        MfaGateBlock.identityNotLoaded,
      );
      expect(
        evaluateMfaGate(
          const MfaGateContext(
            identityLoaded: true,
            isKids: false,
            incognito: false,
          ),
        ),
        isNull,
      );
      expect(evaluateMfaGate(MfaGateContext.blocked), isNotNull);
    });

    test('code shape: exactly six digits, spaces grouped', () {
      expect(isWellFormedTotpCode('123456'), isTrue);
      expect(isWellFormedTotpCode('123 456'), isTrue);
      expect(normalizeTotpCode('123 456'), '123456');
      expect(isWellFormedTotpCode('12345'), isFalse);
      expect(isWellFormedTotpCode('1234567'), isFalse);
      expect(isWellFormedTotpCode('12a456'), isFalse);
      expect(isWellFormedTotpCode(''), isFalse);
    });

    test('challenge required only below aal2 with a verified factor', () {
      expect(
        mfaChallengeRequired(
          currentLevel: AuthenticatorAssuranceLevels.aal1,
          nextLevel: AuthenticatorAssuranceLevels.aal2,
        ),
        isTrue,
      );
      expect(
        mfaChallengeRequired(
          currentLevel: null,
          nextLevel: AuthenticatorAssuranceLevels.aal2,
        ),
        isTrue,
      );
      expect(
        mfaChallengeRequired(
          currentLevel: AuthenticatorAssuranceLevels.aal2,
          nextLevel: AuthenticatorAssuranceLevels.aal2,
        ),
        isFalse,
      );
      expect(
        mfaChallengeRequired(
          currentLevel: AuthenticatorAssuranceLevels.aal1,
          nextLevel: AuthenticatorAssuranceLevels.aal1,
        ),
        isFalse,
      );
      expect(
        mfaChallengeRequired(currentLevel: null, nextLevel: null),
        isFalse,
      );
    });

    test('server error classification incl. dashboard-off', () {
      expect(
        classifyMfaServerError(code: 'mfa_totp_enroll_not_enabled'),
        MfaServerError.notEnabled,
      );
      expect(
        classifyMfaServerError(code: 'mfa_verification_failed'),
        MfaServerError.invalidCode,
      );
      expect(
        classifyMfaServerError(code: 'insufficient_aal'),
        MfaServerError.aal2Required,
      );
      expect(
        classifyMfaServerError(statusCode: '429'),
        MfaServerError.rateLimited,
      );
    });

    test('enrollment toString never leaks secret or uri', () {
      const info = TotpEnrollmentInfo(
        factorId: 'factor-2',
        secret: 'JBSWY3DPEHPK3PXP',
        uri: 'otpauth://totp/x?secret=JBSWY3DPEHPK3PXP',
      );
      expect(info.toString(), isNot(contains('JBSWY3DPEHPK3PXP')));
      expect(info.toString(), isNot(contains('otpauth')));
    });
  });

  group('login challenge', () {
    test('password login stops at pending until code verifies', () async {
      final h = _Harness(factors: [_factor()]);
      expect(
        await h.cubit.login('user@example.com', 'correct-password'),
        isFalse,
      );
      expect(h.cubit.state.isLoggedIn, isFalse);
      expect(h.cubit.state.status, AuthStatus.unknown);
      expect(h.cubit.state.mfaPendingFactorId, 'factor-1');

      final wrong = await h.cubit.verifyMfaChallenge('000000');
      expect(wrong.failure, MfaFailure.invalidCode);
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      expect(h.cubit.state.isLoggedIn, isFalse);

      final ok = await h.cubit.verifyMfaChallenge('123 456');
      expect(ok.ok, isTrue);
      expect(h.cubit.state.isLoggedIn, isTrue);
      expect(h.cubit.state.mfaChallengeRequired, isFalse);
      await h.cubit.close();
    });

    test('cancelling the challenge signs out fail-closed', () async {
      final h = _Harness(factors: [_factor()]);
      await h.cubit.login('user@example.com', 'correct-password');
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      await h.cubit.cancelMfaChallenge();
      expect(h.cubit.state.status, AuthStatus.unauthenticated);
      expect(h.cubit.state.isLoggedIn, isFalse);
      final logout = h.requests.lastWhere(
        (r) => r.url.path.endsWith('/auth/v1/logout'),
      );
      expect(logout.url.queryParameters['scope'], 'local');
      await h.cubit.close();
    });

    test('login without a factor is unchanged', () async {
      final h = _Harness();
      expect(
        await h.cubit.login('user@example.com', 'correct-password'),
        isTrue,
      );
      expect(h.cubit.state.isLoggedIn, isTrue);
      expect(h.cubit.state.mfaChallengeRequired, isFalse);
      await h.cubit.close();
    });

    test('non-TOTP verified factor fails closed, never waved through',
        () async {
      final h = _Harness(factors: [_factor(type: 'phone')]);
      expect(
        await h.cubit.login('user@example.com', 'correct-password'),
        isFalse,
      );
      expect(h.cubit.state.isLoggedIn, isFalse);
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      final result = await h.cubit.verifyMfaChallenge('123456');
      expect(result.failure, MfaFailure.unavailable);
      await h.cubit.cancelMfaChallenge();
      expect(h.cubit.state.status, AuthStatus.unauthenticated);
      await h.cubit.close();
    });

    test('malformed code sends nothing; cooldown stops attempts', () async {
      var now = DateTime(2026, 12, 19);
      final h = _Harness(
        factors: [_factor()],
        mfaLimiter: AuthAttemptLimiter(
          failureThreshold: 2,
          baseCooldown: const Duration(seconds: 30),
          clock: () => now,
        ),
      );
      await h.cubit.login('user@example.com', 'correct-password');
      final before = h.requests.length;
      final malformed = await h.cubit.verifyMfaChallenge('12a456');
      expect(malformed.failure, MfaFailure.malformedCode);
      expect(h.requests.length, before);

      await h.cubit.verifyMfaChallenge('000000');
      await h.cubit.verifyMfaChallenge('000000');
      final cooled = h.requests.length;
      final refused = await h.cubit.verifyMfaChallenge('123456');
      expect(refused.failure, MfaFailure.cooldown);
      expect(h.requests.length, cooled);

      now = now.add(const Duration(seconds: 31));
      final ok = await h.cubit.verifyMfaChallenge('123456');
      expect(ok.ok, isTrue);
      await h.cubit.close();
    });
  });

  group('enroll / disable', () {
    test('enroll shows secret once, cancel unenrolls unverified', () async {
      final h = _Harness();
      await h.cubit.login('user@example.com', 'correct-password');
      final started = await h.cubit.startTotpEnroll();
      expect(started.ok, isTrue);
      expect(started.enrollment!.uri, startsWith('otpauth://'));
      expect(started.enrollment!.secret, isNotEmpty);
      final cancelled = await h.cubit.cancelTotpEnroll(
        started.enrollment!.factorId,
      );
      expect(cancelled.ok, isTrue);
      expect(h.factors, isEmpty);
      final status = await h.cubit.mfaStatus();
      expect(status.status!.enabled, isFalse);
      await h.cubit.close();
    });

    test('enroll verifies first code before factor is active', () async {
      final h = _Harness();
      await h.cubit.login('user@example.com', 'correct-password');
      final started = await h.cubit.startTotpEnroll();
      final wrong = await h.cubit.verifyTotpEnroll(
        started.enrollment!.factorId,
        '000000',
      );
      expect(wrong.failure, MfaFailure.invalidCode);
      expect((await h.cubit.mfaStatus()).status!.enabled, isFalse);
      final ok = await h.cubit.verifyTotpEnroll(
        started.enrollment!.factorId,
        '123456',
      );
      expect(ok.ok, isTrue);
      expect((await h.cubit.mfaStatus()).status!.enabled, isTrue);
      // Second enrollment refused while one is verified.
      final again = await h.cubit.startTotpEnroll();
      expect(again.failure, MfaFailure.alreadyEnabled);
      // Cancel path must never remove the verified factor.
      final cancel = await h.cubit.cancelTotpEnroll(
        started.enrollment!.factorId,
      );
      expect(cancel.failure, MfaFailure.alreadyEnabled);
      expect(h.factors, isNotEmpty);
      await h.cubit.close();
    });

    test('gate blocks enroll before network: kids/incognito/unloaded/none',
        () async {
      for (final gate in <MfaGateContext?>[
        const MfaGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
        ),
        const MfaGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ),
        const MfaGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
        ),
        null,
      ]) {
        final h = _Harness(gate: gate);
        await h.cubit.login('user@example.com', 'correct-password');
        final before = h.countRequests('/factors');
        final result = await h.cubit.startTotpEnroll();
        expect(result.failure, MfaFailure.gateBlocked);
        expect(h.countRequests('/factors'), before);
        final disable = await h.cubit.disableTotp(
          password: 'correct-password',
          code: '123456',
        );
        expect(disable.failure, MfaFailure.gateBlocked);
        await h.cubit.close();
      }
    });

    test('server TOTP off is reported honestly, not a crash', () async {
      final h = _Harness(enrollEnabled: false);
      await h.cubit.login('user@example.com', 'correct-password');
      final result = await h.cubit.startTotpEnroll();
      expect(result.failure, MfaFailure.notEnabledOnServer);
      await h.cubit.close();
    });

    test('disable needs password and code; wrong code leaves challenge',
        () async {
      final h = _Harness(factors: [_factor()]);
      await h.loginWithMfa();

      final wrongPassword = await h.cubit.disableTotp(
        password: 'wrong-password',
        code: '123456',
      );
      expect(wrongPassword.failure, MfaFailure.wrongPassword);
      expect(h.factors, isNotEmpty);
      expect(h.cubit.state.mfaChallengeRequired, isFalse);

      final wrongCode = await h.cubit.disableTotp(
        password: 'correct-password',
        code: '000000',
      );
      expect(wrongCode.failure, MfaFailure.invalidCode);
      // Re-auth dropped the session to aal1: it now owes the
      // challenge instead of sitting silently signed in.
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      expect(h.factors, isNotEmpty);
      final recovered = await h.cubit.verifyMfaChallenge('123456');
      expect(recovered.ok, isTrue);
      expect(h.cubit.state.isLoggedIn, isTrue);

      final ok = await h.cubit.disableTotp(
        password: 'correct-password',
        code: '123456',
      );
      expect(ok.ok, isTrue);
      expect(h.factors, isEmpty);
      expect(h.cubit.state.isLoggedIn, isTrue);
      expect((await h.cubit.mfaStatus()).status!.enabled, isFalse);
      await h.cubit.close();
    });

    test('disable with captcha configured and no token refuses honestly',
        () async {
      final h = _Harness(
        factors: [_factor()],
        turnstileConfig: const TurnstileConfig(
          siteKey: '0x4AAAAAAAExampleSiteKey',
          hostname: 'hutatsu.example.com',
        ),
      );
      // Sign in with a captcha token, complete MFA, then the
      // disable re-auth without a fresh token must refuse
      // before any password request is sent.
      final login = await h.cubit.login(
        'user@example.com',
        'correct-password',
        captchaToken: 'a-fresh-token-value',
      );
      expect(login, isFalse);
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      expect((await h.cubit.verifyMfaChallenge('123456')).ok, isTrue);
      int passwordRequests() => h.requests
          .where(
            (r) =>
                r.url.path.endsWith('/auth/v1/token') &&
                r.url.queryParameters['grant_type'] == 'password',
          )
          .length;
      final before = passwordRequests();
      final result = await h.cubit.disableTotp(
        password: 'correct-password',
        code: '123456',
      );
      expect(result.failure, MfaFailure.captchaRequired);
      expect(passwordRequests(), before);
      expect(h.factors, isNotEmpty);
      await h.cubit.close();
    });
  });

  group('uninitialized supabase', () {
    test('mfaStatus fails closed instead of throwing', () async {
      // Default SupabaseService reads Supabase.instance, which
      // throws when boot init failed; the account tile calls
      // mfaStatus on build and must not crash the screen.
      final cubit = AuthCubit(SupabaseService());
      cubit.emit(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUser(
            id: EntityId('user-1'),
            name: 'User',
            email: 'user@example.com',
          ),
        ),
      );
      final result = await cubit.mfaStatus();
      expect(result.failure, MfaFailure.notSignedIn);
      final enroll = await cubit.startTotpEnroll();
      expect(enroll.failure, isNotNull);
      await cubit.close();
    });
  });

  group('widgets', () {
    tearDown(() async {
      await GetIt.instance.reset();
    });

    Future<void> pumpApp(WidgetTester tester, _Harness h, Widget home) async {
      await GetIt.instance.reset();
      GetIt.instance
        ..registerSingleton<AppMode>(const AppMode(isTv: false))
        ..registerSingleton<AuthCubit>(h.cubit);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('settings screen enrolls with QR, secret and code',
        (tester) async {
      final h = _Harness();
      await h.cubit.login('user@example.com', 'correct-password');
      await pumpApp(tester, h, const MfaSettingsScreen());
      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(find.textContaining('JBSWY3DPEHPK3PXP'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(MfaCodeField),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(MfaCodeField),
          matching: find.byType(TextField),
        ),
        '123456',
      );
      await tester.scrollUntilVisible(
        find.text('Verify'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Two-factor authentication is on'),
        findsOneWidget,
      );
      expect(find.textContaining('JBSWY3DPEHPK3PXP'), findsNothing);
    });

    testWidgets('settings screen offers pending challenge completion',
        (tester) async {
      final h = _Harness(factors: [_factor()]);
      await h.cubit.login('user@example.com', 'correct-password');
      expect(h.cubit.state.mfaChallengeRequired, isTrue);
      await pumpApp(tester, h, const MfaSettingsScreen());
      expect(find.text('Enter your code'), findsOneWidget);
    });

    testWidgets('challenge dialog verifies and pops true', (tester) async {
      final h = _Harness(factors: [_factor()]);
      await h.cubit.login('user@example.com', 'correct-password');
      bool? result;
      await pumpApp(
        tester,
        h,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showMfaChallengeDialog(context);
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      // The autofocused code field blinks its cursor forever,
      // so pumpAndSettle would never settle; pump fixed frames.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Enter your code'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '000000');
      await tester.tap(find.text('Verify'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('not accepted'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text('Verify'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(result, isTrue);
      expect(h.cubit.state.isLoggedIn, isTrue);
    });
  });
}
