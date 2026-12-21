import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/auth_guard.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/features/auth/mfa_totp.dart';
import 'package:hutatsu/features/auth/tv_pair_screen.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

String _jwt(String id) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none', 'typ': 'JWT'})}.'
      '${part({'sub': id, 'role': 'authenticated', 'aal': 'aal2', 'exp': 4102444800})}.'
      'signature';
}

Map<String, dynamic> _sessionJson(String id, String email,
        {List<String> providers = const []}) =>
    {
  'access_token': _jwt(id),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-$id',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': email,
    'factors': [
      {
        'id': 'factor-1',
        'friendly_name': 'Hutatsu',
        'factor_type': 'totp',
        'status': 'verified',
        'created_at': '2026-12-19T00:00:00Z',
        'updated_at': '2026-12-19T00:00:00Z',
      },
    ],
    'app_metadata': <String, dynamic>{
      if (providers.isNotEmpty) 'provider': providers.first,
      if (providers.isNotEmpty) 'providers': providers,
    },
    'user_metadata': {'name': id},
    'created_at': '2026-12-19T00:00:00Z',
  },
};

/// Recording mock backend. The token endpoint answers per email:
/// the attacker always gets a session (that is how a forged
/// deep-link session arrives), the real user succeeds unless
/// [failUser], and can be held open with [holdUser] to keep a
/// password flow busy while a foreign callback lands.
class _Harness {
  _Harness({
    TurnstileConfig config = const TurnstileConfig(siteKey: '', hostname: ''),
    this.failUser = false,
    this.holdUser,
    this.signupNoSession = false,
    bool provider = false,
    this.sessionProviders = const [],
  }) {
    client = SupabaseClient(
      'https://auth.test',
      'test-only-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/auth/v1/token')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          // listFactors() refreshes the session first; that
          // refresh belongs to the signed-in user and succeeds
          // even while password attempts are set to fail.
          if (request.url.queryParameters['grant_type'] ==
              'refresh_token') {
            return http.Response(
              jsonEncode(_sessionJson('user-1', 'user@example.com')),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final email = body['email'] as String? ?? '';
          if (email.startsWith('attacker')) {
            return http.Response(
              jsonEncode(_sessionJson('attacker-1', email,
                  providers: sessionProviders)),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (holdUser != null) await holdUser!.future;
          if (failUser) {
            return http.Response(
              jsonEncode({
                'code': 'invalid_credentials',
                'msg': 'Invalid login credentials',
              }),
              400,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(_sessionJson('user-1', email)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path.endsWith('/auth/v1/signup')) {
          if (signupNoSession) {
            return http.Response(
              jsonEncode(_sessionJson('user-1', 'user@example.com')['user']),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(_sessionJson('user-1', 'user@example.com')),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path.endsWith('/auth/v1/logout')) {
          return http.Response('', 204);
        }
        if (path.contains('/rest/v1/profiles')) {
          return http.Response(
            jsonEncode([
              {'display_name': 'User'},
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    cubit = AuthCubit(
      _Service(client),
      turnstileConfig: config,
      mfaGateContext: () => const MfaGateContext(
        identityLoaded: true,
        incognito: false,
      ),
      providerResultLoader: provider
          ? () async => const LoginProvidersResult(
              providers: [LoginProvider.github],
            )
          : null,
    );
  }

  final List<String> sessionProviders;
  bool failUser;
  final Completer<void>? holdUser;
  final bool signupNoSession;
  final requests = <http.Request>[];
  late final SupabaseClient client;
  late final AuthCubit cubit;

  /// A session for another account arriving outside the cubit,
  /// exactly like a forged hutatsu:// deep link: supabase stores
  /// it and fires signedIn; the cubit must purge, never adopt.
  Future<void> foreignCallback() async {
    await client.auth.signInWithPassword(
      email: 'attacker@example.com',
      password: 'whatever',
    );
    // Let the listener + purge settle.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  void expectPurged() {
    expect(client.auth.currentSession, isNull, reason: 'session purged');
    expect(cubit.state.user?.id.value, isNot('attacker-1'));
    expect(cubit.state.isLoggedIn, isFalse);
  }

  Future<void> dispose() async {
    await cubit.close();
    await client.dispose();
  }
}

const _configured = TurnstileConfig(
  siteKey: '0x4AAAAAAAExampleSiteKey',
  hostname: 'hutatsu.example.com',
);

void main() {
  test('AY2: CAPTCHA refusal closes the adoption window', () async {
    final h = _Harness(config: _configured);
    expect(await h.cubit.login('user@example.com', 'password'), isFalse);
    expect(h.requests, isEmpty);
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('AY2: wrong password closes the adoption window', () async {
    final h = _Harness(failUser: true);
    expect(await h.cubit.login('user@example.com', 'wrong'), isFalse);
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('AY2: sign-up without a session closes the window', () async {
    final h = _Harness(signupNoSession: true);
    expect(
      await h.cubit.signUp('User', 'user@example.com', 'password'),
      isFalse,
    );
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('AY2: foreign callback while password flow busy is purged, '
      'the real flow still lands', () async {
    final hold = Completer<void>();
    final h = _Harness(holdUser: hold);
    final login = h.cubit.login('user@example.com', 'password');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(h.cubit.state.busy, isTrue);
    await h.foreignCallback();
    expect(
      h.client.auth.currentSession,
      isNull,
      reason: 'foreign session purged even while busy',
    );
    expect(h.cubit.state.user?.id.value, isNot('attacker-1'));
    hold.complete();
    expect(await login, isTrue);
    expect(h.cubit.state.user?.id.value, 'user-1');
    await h.dispose();
  });

  test('AY2: successful password login still adopts its own session',
      () async {
    final h = _Harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    expect(h.cubit.state.user?.id.value, 'user-1');
    expect(h.client.auth.currentSession?.user.id, 'user-1');
    // And the window is spent: a later foreign callback purges.
    await h.foreignCallback();
    expect(h.client.auth.currentSession, isNull);
    expect(h.cubit.state.user?.id.value, 'user-1');
    expect(h.cubit.state.needsReconnect, isTrue);
    await h.dispose();
  });

  test('AY2: provider launch failure clears the pending window', () async {
    final directory = await Directory.systemTemp.createTemp('ay2_provider');
    Hive.init(directory.path);
    await Hive.openBox(AuthCubit.cacheBoxName);
    final h = _Harness(provider: true);
    // No url_launcher platform in the test: the launch fails,
    // which is exactly the refusal that must not leave the
    // 10-minute provider window open for a forged callback.
    expect(await h.cubit.loginWithProvider(LoginProvider.github), isFalse);
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('AY2: failed reconnect closes the window, cached user stays',
      () async {
    final h = _Harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    h.failUser = true;
    expect(await h.cubit.reconnect('wrong'), isFalse);
    await h.foreignCallback();
    expect(h.client.auth.currentSession, isNull);
    expect(h.cubit.state.user?.id.value, 'user-1');
    expect(h.cubit.state.needsReconnect, isTrue);
    await h.dispose();
  });

  test('AY11 jarum: disableTotp wrong password closes the window',
      () async {
    final h = _Harness();
    expect(await h.cubit.login('user@example.com', 'password'), isTrue);
    h.failUser = true;
    final result = await h.cubit.disableTotp(
      password: 'wrong',
      code: '123456',
    );
    expect(result.ok, isFalse);
    expect(result.failure, MfaFailure.wrongPassword);
    await h.foreignCallback();
    expect(h.client.auth.currentSession, isNull,
        reason: 'foreign session purged after disableTotp failure');
    expect(h.cubit.state.user?.id.value, 'user-1');
    expect(h.cubit.state.needsReconnect, isTrue);
    await h.dispose();
  });

  test('AY11 jarum: TV pairing error closes the unbound window', () async {
    final h = _Harness();
    final err = await runTvPairSignInAttempt(
      h.cubit,
      () async => 'pairing failed',
    );
    expect(err, 'pairing failed');
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('AY11 jarum: TV pairing throw closes the unbound window', () async {
    final h = _Harness();
    final err = await runTvPairSignInAttempt(
      h.cubit,
      () async => throw StateError('boom'),
    );
    expect(err, isNotNull);
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('AY2: password refusal does not cancel a launched provider window',
      () async {
    final directory = await Directory.systemTemp.createTemp('ay2_keep');
    Hive.init(directory.path);
    final cache = await Hive.openBox(AuthCubit.cacheBoxName);
    // A provider sign-in the user really launched: its persisted
    // window (fixed far-future deadline, 2100-01-01 UTC ms)
    // must survive an unrelated password refusal.
    await cache.put('pending_provider_until', 4102444800000);
    final h = _Harness(config: _configured);
    expect(await h.cubit.login('user@example.com', 'password'), isFalse);
    await h.foreignCallback();
    expect(h.cubit.state.user?.id.value, 'attacker-1');
    await h.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S41: unbound expectSignIn does not widen a bound window', () async {
    final h = _Harness();
    // A bound password window is live; a later unbound call (TV
    // pairing shape) must not erase its identity binding.
    h.cubit.expectSignIn(
        const Duration(minutes: 2), 'user@example.com', 'user-1');
    h.cubit.expectSignIn();
    await h.foreignCallback();
    h.expectPurged();
    await h.dispose();
  });

  test('S41: pending provider window is bound to the launched provider',
      () async {
    final directory = await Directory.systemTemp.createTemp('s41_provider');
    Hive.init(directory.path);
    final cache = await Hive.openBox(AuthCubit.cacheBoxName);
    await cache.put('pending_provider_until', 4102444800000);
    await cache.put('pending_provider_id', 'github');
    // Session arriving with no github identity (email/password
    // shape) inside a github-pending window: forged, purge it,
    // and keep the pending window for the real callback.
    final h = _Harness();
    await h.foreignCallback();
    h.expectPurged();
    expect(cache.get('pending_provider_id'), 'github',
        reason: 'real provider callback may still land');
    await h.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S41: pending provider window adopts the launched provider',
      () async {
    final directory = await Directory.systemTemp.createTemp('s41_provider2');
    Hive.init(directory.path);
    final cache = await Hive.openBox(AuthCubit.cacheBoxName);
    await cache.put('pending_provider_until', 4102444800000);
    await cache.put('pending_provider_id', 'github');
    final h = _Harness(sessionProviders: const ['email', 'github']);
    await h.foreignCallback();
    expect(h.cubit.state.user?.id.value, 'attacker-1',
        reason: 'github identity inside github-pending window adopts');
    expect(cache.get('pending_provider_id'), isNull,
        reason: 'pending window spent on adoption');
    await h.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });
}
