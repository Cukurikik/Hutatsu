import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_provider_section.dart';
import 'package:hutatsu/features/auth/login_providers.dart';

/// Settings payload shaped like the live project answer probed
/// 2026-12-20: GitHub/GitLab/Kakao/Spotify enabled, Apple/Discord/
/// Twitch/X not yet enabled there, plus keys the registry must ignore.
Map<String, dynamic> liveSettings() => {
  'external': {
    'apple': false,
    'discord': false,
    'github': true,
    'gitlab': true,
    'kakao': true,
    'spotify': true,
    'twitch': false,
    'twitter': false,
    'email': true,
    'phone': false,
  },
};

void main() {
  group('registry', () {
    test('is exactly the approved providers in display order', () {
      expect(loginProviderRegistry.map((p) => p.id), [
        'apple',
        'discord',
        'github',
        'gitlab',
        'kakao',
        'spotify',
        'twitch',
        'twitter',
      ]);
      expect(
        loginProviderRegistry.map((p) => p.label),
        containsAll(['Apple', 'Discord', 'GitHub', 'GitLab', 'Kakao',
            'Spotify', 'Twitch', 'X']),
      );
    });

    test('X maps to the twitter settings key and OAuth provider', () {
      final x = loginProviderRegistry.singleWhere((p) => p.label == 'X');
      expect(x.id, 'twitter');
      expect(x.oauth.name, 'twitter');
    });

    test('redirect is the allowlisted deep link', () {
      expect(loginProviderRedirect, 'hutatsu://auth-callback');
    });
  });

  group('parseEnabledLoginProviders', () {
    test('keeps only enabled registry providers, ignoring other keys', () {
      final enabled = parseEnabledLoginProviders(liveSettings());
      expect(enabled.map((p) => p.id), ['github', 'gitlab', 'kakao', 'spotify']);
    });

    test('enabling Apple/Discord/Twitch/X server-side surfaces them', () {
      final settings = liveSettings();
      (settings['external']! as Map<String, bool>).addAll({
        'apple': true,
        'discord': true,
        'twitch': true,
        'twitter': true,
      });
      expect(parseEnabledLoginProviders(settings).map((p) => p.label), [
        'Apple',
        'Discord',
        'GitHub',
        'GitLab',
        'Kakao',
        'Spotify',
        'Twitch',
        'X',
      ]);
    });

    test('non-boolean values do not enable a provider', () {
      expect(
        parseEnabledLoginProviders({
          'external': {'github': 'true', 'gitlab': 1},
        }),
        isEmpty,
      );
    });

    test('malformed payloads throw instead of reading as none enabled', () {
      expect(() => parseEnabledLoginProviders(null), throwsFormatException);
      expect(() => parseEnabledLoginProviders([]), throwsFormatException);
      expect(
        () => parseEnabledLoginProviders({'external': 'yes'}),
        throwsFormatException,
      );
      expect(() => parseEnabledLoginProviders({}), throwsFormatException);
    });
  });

  group('fetchLoginProviders', () {
    final base = Uri.parse('https://example.supabase.co');

    test('200 maps the settings answer', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/auth/v1/settings');
        expect(request.headers['apikey'], 'publishable-key');
        return http.Response(jsonEncode(liveSettings()), 200);
      });
      final result = await fetchLoginProviders(
        base: base,
        anonKey: 'publishable-key',
        client: client,
      );
      expect(result.failed, isFalse);
      expect(result.providers.map((p) => p.id),
          ['github', 'gitlab', 'kakao', 'spotify']);
    });

    test('non-200 is a failure, not an empty success', () async {
      final result = await fetchLoginProviders(
        base: base,
        anonKey: 'k',
        client: MockClient((_) async => http.Response('nope', 401)),
      );
      expect(result.failed, isTrue);
      expect(result.providers, isEmpty);
    });

    test('malformed body is a failure', () async {
      final result = await fetchLoginProviders(
        base: base,
        anonKey: 'k',
        client: MockClient((_) async => http.Response('not json', 200)),
      );
      expect(result.failed, isTrue);
    });

    test('transport error is a failure', () async {
      final result = await fetchLoginProviders(
        base: base,
        anonKey: 'k',
        client: MockClient((_) async => throw http.ClientException('down')),
      );
      expect(result.failed, isTrue);
    });
  });

  group('LoginProvidersLoader', () {
    test('caches success but never caches failure, so retry refetches',
        () async {
      var calls = 0;
      final loader = LoginProvidersLoader(() async {
        calls++;
        if (calls == 1) {
          return const LoginProvidersResult(providers: [], failure: 'down');
        }
        return LoginProvidersResult(
          providers: parseEnabledLoginProviders(liveSettings()),
        );
      });
      expect((await loader.load()).failed, isTrue);
      final retried = await loader.load(force: true);
      expect(retried.failed, isFalse);
      expect(calls, 2);
      await loader.load();
      expect(calls, 2, reason: 'success is served from cache');
    });
  });

  group('LoginProviderSection', () {
    Future<void> show(
      WidgetTester tester,
      LoginProvidersLoader loader, {
      Future<bool> Function(LoginProvider)? onProvider,
    }) => tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<AuthCubit>.value(
          value: AuthCubit(SupabaseService()),
          child: Scaffold(
            body: LoginProviderSection(loader: loader, onProvider: onProvider),
          ),
        ),
      ),
    );

    testWidgets('shows a button per enabled provider and reports taps',
        (tester) async {
      LoginProvider? tapped;
      await show(
        tester,
        LoginProvidersLoader(
          () async => LoginProvidersResult(
            providers: parseEnabledLoginProviders(liveSettings()),
          ),
        ),
        onProvider: (p) async {
          tapped = p;
          return true;
        },
      );
      await tester.pumpAndSettle();
      for (final label in ['GitHub', 'GitLab', 'Kakao', 'Spotify']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final label in ['Apple', 'Discord', 'Twitch', 'X']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      await tester.tap(find.text('GitLab'));
      await tester.pumpAndSettle();
      expect(tapped?.id, 'gitlab');
    });

    testWidgets('failed load is honest and retry can recover',
        (tester) async {
      var calls = 0;
      await show(
        tester,
        LoginProvidersLoader(() async {
          calls++;
          if (calls == 1) {
            return const LoginProvidersResult(providers: [], failure: 'down');
          }
          return LoginProvidersResult(
            providers: parseEnabledLoginProviders(liveSettings()),
          );
        }),
        onProvider: (_) async => true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Could not load other sign-in options.'),
          findsOneWidget);
      expect(find.text('GitHub'), findsNothing);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load other sign-in options.'), findsNothing);
      expect(find.text('GitHub'), findsOneWidget);
      expect(calls, 2);
    });

    testWidgets('none enabled hides the section without an error',
        (tester) async {
      await show(
        tester,
        LoginProvidersLoader(
          () async => const LoginProvidersResult(providers: []),
        ),
        onProvider: (_) async => true,
      );
      await tester.pumpAndSettle();
      expect(find.text('or continue with'), findsNothing);
      expect(find.text('Could not load other sign-in options.'), findsNothing);
      expect(find.text('Try again'), findsNothing);
    });
  });
}
