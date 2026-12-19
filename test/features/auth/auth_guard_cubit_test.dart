import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/auth_guard.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

String _jwt() {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none', 'typ': 'JWT'})}.'
      '${part({'sub': 'user-1', 'role': 'authenticated', 'exp': 9999999999})}.'
      'signature';
}

Map<String, dynamic> _sessionJson() => {
  'access_token': _jwt(),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-token',
  'user': {
    'id': 'user-1',
    'aud': 'authenticated',
    'email': 'user@example.com',
    'app_metadata': <String, dynamic>{},
    'user_metadata': {'name': 'User'},
    'created_at': '2026-12-19T00:00:00Z',
  },
};

/// Builds a cubit over a recording mock backend. [failLogout]
/// makes the revoke endpoint answer 500.
({AuthCubit cubit, List<http.Request> requests}) _harness({
  TurnstileConfig config = const TurnstileConfig(siteKey: '', hostname: ''),
  AuthAttemptLimiter? limiter,
  bool failLogout = false,
}) {
  final requests = <http.Request>[];
  final client = SupabaseClient(
    'https://auth.test',
    'test-only-key',
    httpClient: MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (path.endsWith('/auth/v1/token')) {
        return http.Response(jsonEncode(_sessionJson()), 200);
      }
      if (path.endsWith('/auth/v1/logout')) {
        return http.Response('', failLogout ? 500 : 204);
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
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (
    cubit: AuthCubit(
      _Service(client),
      turnstileConfig: config,
      attemptLimiter: limiter,
    ),
    requests: requests,
  );
}

const _configured = TurnstileConfig(
  siteKey: '0x4AAAAAAAExampleSiteKey',
  hostname: 'hutatsu.example.com',
);

void main() {
  test('configured captcha without a token refuses before network', () async {
    final h = _harness(config: _configured);
    expect(await h.cubit.login('user@example.com', 'password'), isFalse);
    expect(h.cubit.state.error, 'Please complete the verification below');
    expect(h.requests, isEmpty);
    expect(
      await h.cubit.sendRecovery('user@example.com'),
      'Please complete the verification below',
    );
    expect(h.requests, isEmpty);
    await h.cubit.close();
  });

  test('misconfigured captcha refuses instead of bypassing', () async {
    final h = _harness(
      config: const TurnstileConfig(siteKey: '0x4AAAAAAAExample', hostname: ''),
    );
    expect(
      await h.cubit.login(
        'user@example.com',
        'password',
        captchaToken: 'a-fresh-token-value',
      ),
      isFalse,
    );
    expect(
      h.cubit.state.error,
      'Sign-in verification is not configured correctly',
    );
    expect(h.requests, isEmpty);
    await h.cubit.close();
  });

  test('fresh token is sent with the password sign-in', () async {
    final h = _harness(config: _configured);
    expect(
      await h.cubit.login(
        'user@example.com',
        'password',
        captchaToken: 'a-fresh-token-value',
      ),
      isTrue,
    );
    final tokenRequest = h.requests.firstWhere(
      (r) => r.url.path.endsWith('/auth/v1/token'),
    );
    final body = jsonDecode(tokenRequest.body) as Map<String, dynamic>;
    expect(body['gotrue_meta_security'], {
      'captcha_token': 'a-fresh-token-value',
    });
    await h.cubit.close();
  });

  test('unconfigured login sends no captcha token, as before', () async {
    final h = _harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    final tokenRequest = h.requests.firstWhere(
      (r) => r.url.path.endsWith('/auth/v1/token'),
    );
    final body = jsonDecode(tokenRequest.body) as Map<String, dynamic>;
    // The SDK always sends the field; unconfigured means a null
    // token, exactly what it sent before S2.
    expect(body['gotrue_meta_security'], {'captcha_token': null});
    await h.cubit.close();
  });

  test('client cooldown refuses before network', () async {
    final limiter = AuthAttemptLimiter();
    for (var i = 0; i < 5; i++) {
      limiter.recordFailure();
    }
    final h = _harness(limiter: limiter);
    expect(await h.cubit.login('user@example.com', 'password'), isFalse);
    expect(h.cubit.state.error, 'Too many attempts. Please try again later.');
    expect(h.requests, isEmpty);
    await h.cubit.close();
  });

  test('revoke refuses while signed out, sends nothing', () async {
    final h = _harness();
    expect(await h.cubit.revokeOtherSessions(), isFalse);
    expect(await h.cubit.revokeAllSessions(), isFalse);
    expect(h.requests, isEmpty);
    await h.cubit.close();
  });

  test('revoke others keeps this device signed in', () async {
    final h = _harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    h.requests.clear();
    expect(await h.cubit.revokeOtherSessions(), isTrue);
    final logout = h.requests.singleWhere(
      (r) => r.url.path.endsWith('/auth/v1/logout'),
    );
    expect(logout.url.queryParameters['scope'], 'others');
    expect(h.cubit.state.isLoggedIn, isTrue);
    await h.cubit.close();
  });

  test('revoke all signs this device out too', () async {
    final h = _harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    h.requests.clear();
    expect(await h.cubit.revokeAllSessions(), isTrue);
    final logout = h.requests.singleWhere(
      (r) => r.url.path.endsWith('/auth/v1/logout'),
    );
    expect(logout.url.queryParameters['scope'], 'global');
    expect(h.cubit.state.isLoggedIn, isFalse);
    await h.cubit.close();
  });

  test('failed revoke reports false and keeps local state', () async {
    final h = _harness(failLogout: true);
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    expect(await h.cubit.revokeOtherSessions(), isFalse);
    expect(h.cubit.state.isLoggedIn, isTrue);
    expect(await h.cubit.revokeAllSessions(), isFalse);
    expect(h.cubit.state.isLoggedIn, isTrue);
    await h.cubit.close();
  });
}
