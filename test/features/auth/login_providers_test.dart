import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/auth_screens.dart';
import 'package:hutatsu/features/auth/login_providers.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

/// Widget-test cubit: no Supabase client, so no realtime or
/// auto-refresh timers leak into the fake-async zone.
class _FakeCubit extends AuthCubit {
  _FakeCubit(this.enabled) : super(SupabaseService());
  final List<LoginProvider> enabled;
  @override
  Future<List<LoginProvider>> enabledLoginProviders() async => enabled;
}

User _user(Map<String, dynamic>? metadata, {String? email}) => User(
      id: 'user-1',
      appMetadata: const {},
      userMetadata: metadata,
      aud: 'authenticated',
      email: email,
      createdAt: '2026-12-19T00:00:00Z',
    );

void main() {
  group('registry', () {
    test('offers exactly the eight verified providers, in order', () {
      expect(
        LoginProvider.values.map((p) => p.id).toList(),
        ['apple', 'discord', 'github', 'gitlab', 'kakao', 'spotify', 'twitch', 'x'],
      );
      expect(
        LoginProvider.values.map((p) => p.oauthProvider.name).toList(),
        ['apple', 'discord', 'github', 'gitlab', 'kakao', 'spotify', 'twitch', 'x'],
      );
    });

    test('redirect is the fixed app callback', () {
      expect(loginProviderRedirectTo, 'hutatsu://auth-callback');
    });
  });

  group('parseEnabledLoginProviders', () {
    test('keeps enabled registry providers in registry order', () {
      expect(
        parseEnabledLoginProviders({
          'external': {'x': true, 'discord': true, 'apple': false},
        }),
        [LoginProvider.discord, LoginProvider.x],
      );
    });

    test('ignores providers outside the registry', () {
      expect(
        parseEnabledLoginProviders({
          'external': {'unknown_provider': true, 'github': true},
        }),
        [LoginProvider.github],
      );
    });

    test('fails closed on malformed payloads', () {
      expect(parseEnabledLoginProviders(null), isEmpty);
      expect(parseEnabledLoginProviders('nope'), isEmpty);
      expect(parseEnabledLoginProviders({}), isEmpty);
      expect(parseEnabledLoginProviders({'external': 'yes'}), isEmpty);
      expect(
        parseEnabledLoginProviders({
          'external': {'discord': 'true', 'twitch': 1},
        }),
        isEmpty,
      );
    });
  });

  group('fetchEnabledLoginProviders', () {
    test('reads the settings endpoint with the publishable key', () async {
      late http.Request seen;
      final providers = await fetchEnabledLoginProviders(
        authBaseUrl: 'https://auth.test',
        publishableKey: 'test-only-key',
        client: MockClient((request) async {
          seen = request;
          return http.Response(
            jsonEncode({
              'external': {'apple': true, 'twitch': true},
            }),
            200,
          );
        }),
      );
      expect(providers, [LoginProvider.apple, LoginProvider.twitch]);
      expect(seen.url.toString(), 'https://auth.test/auth/v1/settings');
      expect(seen.headers['apikey'], 'test-only-key');
    });

    test('fails closed on error status, bad body, and transport failure',
        () async {
      Future<List<LoginProvider>> run(MockClient client) =>
          fetchEnabledLoginProviders(
            authBaseUrl: 'https://auth.test',
            publishableKey: 'test-only-key',
            client: client,
          );
      expect(
        await run(MockClient((_) async => http.Response('{}', 500))),
        isEmpty,
      );
      expect(
        await run(MockClient((_) async => http.Response('not json', 200))),
        isEmpty,
      );
      expect(
        await run(MockClient((_) async => throw Exception('offline'))),
        isEmpty,
      );
    });
  });

  group('fetchLoginProviders authorize probe', () {
    // Live project shape (21 Dec 2026): settings lists every
    // registry provider except `x`, yet authorize?provider=x
    // answers 302. Absence from `external` must not hide X.
    MockClient clientWith({
      required Map<String, Object?> external,
      required int probeStatus,
      List<http.Request>? probes,
    }) {
      return MockClient((request) async {
        if (request.url.path == '/auth/v1/settings') {
          return http.Response(jsonEncode({'external': external}), 200);
        }
        probes?.add(request);
        return http.Response('', probeStatus);
      });
    }

    Map<String, Object?> liveExternal() => {
          'apple': false,
          'discord': false,
          'github': true,
          'gitlab': true,
          'kakao': true,
          'spotify': true,
          'twitch': false,
          'twitter': false,
        };

    test('provider absent from settings is probed and shown on 302',
        () async {
      final probes = <http.Request>[];
      final result = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: clientWith(
          external: liveExternal(),
          probeStatus: 302,
          probes: probes,
        ),
      );
      expect(result.failed, isFalse);
      expect(result.providers, [
        LoginProvider.github,
        LoginProvider.gitlab,
        LoginProvider.kakao,
        LoginProvider.spotify,
        LoginProvider.x,
      ]);
      expect(probes, hasLength(1));
      expect(probes.single.url.path, '/auth/v1/authorize');
      expect(probes.single.url.queryParameters['provider'], 'x');
      expect(
        probes.single.url.queryParameters['redirect_to'],
        'hutatsu://auth-callback',
      );
      expect(probes.single.followRedirects, isFalse);
    });

    test('absent provider answering 400 stays hidden, load succeeds',
        () async {
      final result = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: clientWith(external: liveExternal(), probeStatus: 400),
      );
      expect(result.failed, isFalse);
      expect(result.providers, isNot(contains(LoginProvider.x)));
      expect(result.providers, hasLength(4));
    });

    test('inconclusive probe is a load failure, not a hidden button',
        () async {
      final result = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: clientWith(external: liveExternal(), probeStatus: 500),
      );
      expect(result.failed, isTrue);
      expect(result.providers, isEmpty);
    });

    test('providers present in settings are never probed', () async {
      final probes = <http.Request>[];
      final external = liveExternal()..['x'] = false;
      final result = await fetchLoginProviders(
        base: Uri.parse('https://auth.test'),
        anonKey: 'test-only-key',
        client: clientWith(
          external: external,
          probeStatus: 302,
          probes: probes,
        ),
      );
      expect(result.failed, isFalse);
      expect(result.providers, isNot(contains(LoginProvider.x)));
      expect(probes, isEmpty);
    });
  });

  group('AuthCubit provider sign-in', () {
    test('refuses to launch a provider the project has not enabled',
        () async {
      final requests = <Uri>[];
      final client = SupabaseClient(
        'https://auth.test',
        'test-only-key',
        httpClient: MockClient((request) async {
          requests.add(request.url);
          return http.Response('{}', 200);
        }),
      );
      final cubit = AuthCubit(
        _Service(client),
        providerLoader: () async => [LoginProvider.discord],
      );
      expect(await cubit.loginWithProvider(LoginProvider.github), isFalse);
      expect(cubit.state.error, 'Provider sign-in is not available');
      expect(cubit.state.busy, isFalse);
      expect(requests, isEmpty);
      await cubit.close();
      await client.dispose();
    });

    test('enabled providers are loaded once and cached', () async {
      var loads = 0;
      final client = SupabaseClient(
        'https://auth.test',
        'test-only-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final cubit = AuthCubit(
        _Service(client),
        providerLoader: () async {
          loads++;
          return [LoginProvider.apple];
        },
      );
      expect(await cubit.enabledLoginProviders(), [LoginProvider.apple]);
      expect(await cubit.enabledLoginProviders(), [LoginProvider.apple]);
      expect(loads, 1);
      await cubit.close();
      await client.dispose();
    });

    test('a failing loader hides every provider', () async {
      final client = SupabaseClient(
        'https://auth.test',
        'test-only-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final cubit = AuthCubit(
        _Service(client),
        providerLoader: () async => throw Exception('offline'),
      );
      expect(await cubit.enabledLoginProviders(), isEmpty);
      await cubit.close();
      await client.dispose();
    });
  });

  group('AuthUser provider metadata', () {
    test('falls back through provider name keys', () {
      expect(
        AuthUser.fromSupabase(_user({'full_name': 'Full Name'}), null).name,
        'Full Name',
      );
      expect(
        AuthUser.fromSupabase(_user({'user_name': 'handle'}), null).name,
        'handle',
      );
      expect(
        AuthUser.fromSupabase(
          _user({'preferred_username': 'pref'}),
          null,
        ).name,
        'pref',
      );
      expect(
        AuthUser.fromSupabase(
          _user({'name': '  ', 'full_name': 'Real'}),
          null,
        ).name,
        'Real',
      );
    });

    test('profile display name still wins over metadata', () {
      expect(
        AuthUser.fromSupabase(
          _user({'name': 'Meta'}),
          {'display_name': 'Profile'},
        ).name,
        'Profile',
      );
    });
  });

  group('login screen provider buttons', () {
    setUp(() => sl.registerSingleton<AppMode>(const AppMode(isTv: false)));
    tearDown(() => sl.unregister<AppMode>());

    Future<_FakeCubit> pumpLogin(
      WidgetTester tester,
      List<LoginProvider> enabled,
    ) async {
      final cubit = _FakeCubit(enabled);
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: cubit,
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();
      return cubit;
    }

    testWidgets('shows only enabled providers beside email sign-in',
        (tester) async {
      final cubit = await pumpLogin(
        tester,
        [LoginProvider.discord, LoginProvider.x],
      );
      expect(find.text('Continue with Discord'), findsOneWidget);
      expect(find.text('Continue with X'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Continue with GitHub'), findsNothing);
      expect(find.text('Continue with Twitch'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await cubit.close();
    });

    testWidgets('shows no provider buttons when none are enabled',
        (tester) async {
      final cubit = await pumpLogin(tester, const []);
      expect(find.textContaining('Continue with'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await cubit.close();
    });
  });
}
