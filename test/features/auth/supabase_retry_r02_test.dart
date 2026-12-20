import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hutatsu/core/supabase/supabase_init_gate.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

String _jwt() {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  // Fixed far-future expiry (2100-01-01 UTC): the session only
  // has to be unexpired, and a wall-clock read here breaks the
  // flake determinism gate inventory.
  const exp = 4102444800;
  return '${part({'alg': 'none', 'typ': 'JWT'})}.'
      '${part({'sub': 'cold-user', 'aud': 'authenticated', 'role': 'authenticated', 'aal': 'aal1', 'exp': exp})}.'
      'signature';
}

Map<String, Object?> _sessionJson() => {
  'access_token': _jwt(),
  'refresh_token': 'refresh-token',
  'expires_in': 3600,
  'token_type': 'bearer',
  'user': {
    'id': 'cold-user',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'cold@example.test',
    'app_metadata': {'provider': 'github', 'providers': ['github']},
    'user_metadata': {'user_name': 'Cold User'},
    'created_at': '2026-12-20T00:00:00Z',
  },
};

SupabaseClient _sessionClient(List<Uri> requests) => SupabaseClient(
  'https://auth.test',
  'test-only-key',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient((request) async {
    requests.add(request.url);
    if (request.url.path == '/auth/v1/token') {
      return http.Response(
        jsonEncode(_sessionJson()),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/rest/v1/profiles') {
      return http.Response(
        'null',
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/auth/v1/logout') {
      return http.Response('', 204);
    }
    return http.Response('{}', 404);
  }),
);

void main() {
  group('SupabaseInitGate', () {
    test('timeout is not success; retry joins the same attempt', () async {
      final completer = Completer<void>();
      var calls = 0;
      final gate = SupabaseInitGate(
        initialize: () {
          calls++;
          return completer.future;
        },
      );
      expect(
        await gate.attempt(timeout: const Duration(milliseconds: 10)),
        isFalse,
      );
      expect(gate.phase, SupabaseInitPhase.running);
      completer.complete();
      expect(await gate.attempt(), isTrue);
      expect(gate.phase, SupabaseInitPhase.ready);
      expect(await gate.attempt(), isTrue);
      expect(calls, 1, reason: 'initialize must run exactly once');
    });

    test('thrown initialization stays failed, never fake success', () async {
      var calls = 0;
      final gate = SupabaseInitGate(
        initialize: () async {
          calls++;
          throw StateError('auth init died');
        },
      );
      expect(await gate.attempt(), isFalse);
      expect(gate.phase, SupabaseInitPhase.failed);
      expect(gate.failure, isA<StateError>());
      expect(await gate.attempt(), isFalse);
      expect(calls, 1);
    });
  });

  group('provider settings load', () {
    test('failure is reported and retry recovers without restart', () async {
      var loads = 0;
      final client = SupabaseClient(
        'https://auth.test',
        'test-only-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final cubit = AuthCubit(
        _Service(client),
        providerResultLoader: () async {
          loads++;
          if (loads == 1) {
            return const LoginProvidersResult(
              providers: [],
              failure: 'offline',
            );
          }
          return const LoginProvidersResult(
            providers: [LoginProvider.github],
          );
        },
      );
      final first = await cubit.loginProvidersResult();
      expect(first.failed, isTrue);
      expect(first.providers, isEmpty);
      // The section's Try again path: a second load must refetch,
      // not serve the failed empty list cached for the launch.
      final second = await cubit.loginProvidersResult();
      expect(second.failed, isFalse);
      expect(second.providers, [LoginProvider.github]);
      expect(await cubit.enabledLoginProviders(), [LoginProvider.github]);
      expect(loads, 2, reason: 'success is cached, failure was not');
      await cubit.close();
      await client.dispose();
    });

    test('fetchLoginProviders reports failure distinct from empty', () async {
      final failed = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(failed.failed, isTrue);
      final recovered = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'external': {
                'apple': false,
                'discord': false,
                'github': true,
                'gitlab': false,
                'kakao': false,
                'spotify': false,
                'twitch': false,
                'x': false,
                'unknown_provider': true,
              },
            }),
            200,
          ),
        ),
      );
      expect(recovered.failed, isFalse);
      expect(recovered.providers, [LoginProvider.github]);
    });
  });

  group('restore before Supabase init', () {
    test('cached identity shows with reconnect, no throw', () async {
      final directory = await Directory.systemTemp.createTemp('r02_auth');
      Hive.init(directory.path);
      final cache = await Hive.openBox(AuthCubit.cacheBoxName);
      await cache.put(
        'user',
        jsonEncode({
          'id': 'cached-user',
          'name': 'Cached',
          'email': 'cached@example.test',
          'avatarPath': 'cached/avatar.png',
        }),
      );
      // Real SupabaseService: the singleton was never initialized
      // in this test process, exactly like a boot init failure.
      final cubit = AuthCubit(SupabaseService());
      await cubit.restore();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.isLoggedIn, isTrue);
      expect(cubit.state.needsReconnect, isTrue);
      expect(cubit.state.avatarUrl, isNull);
      expect(cubit.hasLiveSession, isFalse);
      expect(await cubit.ensureFreshSession(), isFalse);
      await cubit.close();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    test('no cache stays unknown instead of firing the wipe', () async {
      final directory = await Directory.systemTemp.createTemp('r02_auth2');
      Hive.init(directory.path);
      await Hive.openBox(AuthCubit.cacheBoxName);
      final cubit = AuthCubit(SupabaseService());
      await cubit.restore();
      expect(cubit.state.status, AuthStatus.unknown);
      await cubit.close();
      await Hive.close();
      await directory.delete(recursive: true);
    });
  });

  group('cold-start auth-callback adoption', () {
    Future<({AuthCubit cubit, SupabaseClient client, Directory dir})>
    coldStart({required bool expected}) async {
      final directory = await Directory.systemTemp.createTemp('r02_cold');
      Hive.init(directory.path);
      final cache = await Hive.openBox(AuthCubit.cacheBoxName);
      if (expected) {
        // Fixed far-future deadline (2100-01-01 UTC, ms): the
        // provider window only has to be open; see _jwt.
        await cache.put('pending_provider_until', 4102444800000);
      }
      final requests = <Uri>[];
      final client = _sessionClient(requests);
      // Session lands during initialize, before any cubit exists:
      // the warm signedIn listener never sees it.
      await client.auth.recoverSession(jsonEncode(_sessionJson()));
      final cubit = AuthCubit(_Service(client));
      return (cubit: cubit, client: client, dir: directory);
    }

    test('unsolicited cold-start session is purged, not adopted', () async {
      final setup = await coldStart(expected: false);
      await setup.cubit.restore();
      expect(setup.cubit.state.isLoggedIn, isFalse);
      expect(setup.cubit.state.status, AuthStatus.unauthenticated);
      expect(setup.client.auth.currentSession, isNull);
      await setup.cubit.close();
      await setup.client.dispose();
      await Hive.close();
      await setup.dir.delete(recursive: true);
    });

    test('cold session for another account keeps cached identity',
        () async {
      final directory = await Directory.systemTemp.createTemp('r02_cold2');
      Hive.init(directory.path);
      final cache = await Hive.openBox(AuthCubit.cacheBoxName);
      await cache.put(
        'user',
        jsonEncode({
          'id': 'cached-user',
          'name': 'Cached',
          'email': 'cached@example.test',
        }),
      );
      final requests = <Uri>[];
      final client = _sessionClient(requests);
      await client.auth.recoverSession(jsonEncode(_sessionJson()));
      final cubit = AuthCubit(_Service(client));
      await cubit.restore();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cubit.state.user?.id.value, 'cached-user');
      expect(cubit.state.needsReconnect, isTrue);
      expect(cache.containsKey('user'), isTrue);
      expect(client.auth.currentSession, isNull);
      await cubit.close();
      await client.dispose();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    test('expected provider callback cold-start is adopted', () async {
      final setup = await coldStart(expected: true);
      await setup.cubit.restore();
      expect(setup.cubit.state.isLoggedIn, isTrue);
      expect(setup.cubit.state.user?.id.value, 'cold-user');
      await setup.cubit.close();
      await setup.client.dispose();
      await Hive.close();
      await setup.dir.delete(recursive: true);
    });
  });
}
