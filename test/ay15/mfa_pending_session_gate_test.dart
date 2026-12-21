// AY15: a TOTP-pending (aal1) session must not be usable for
// sync, TV pairing approval, or session revocation, and a
// remote signedOut (revoked device) must surface as
// needsReconnect instead of silently staying "signed in".
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    hide AuthState, AuthUser;

import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/pair_tv_screen.dart';
import 'package:hutatsu/features/auth/reconnect.dart';
import 'package:hutatsu/features/auth/tv_pairing_service.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

const _user = AuthUser(
  id: EntityId('user-1'),
  name: 'User',
  email: 'user@example.com',
);

Map<String, dynamic> _factor() => {
  'id': 'factor-1',
  'friendly_name': 'Hutatsu',
  'factor_type': 'totp',
  'status': 'verified',
  'created_at': '2026-12-19T00:00:00Z',
  'updated_at': '2026-12-19T00:00:00Z',
};

class _Harness {
  _Harness() {
    client = SupabaseClient(
      'https://auth.test',
      'test-only-key',
      httpClient: MockClient(_handle),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    cubit = AuthCubit(_Service(client));
  }

  late final SupabaseClient client;
  late final AuthCubit cubit;
  final List<http.Request> requests = [];
  List<Map<String, dynamic>> factors = [];

  String _jwt() {
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    return '${part({'alg': 'none', 'typ': 'JWT'})}.'
        '${part({
          'sub': 'user-1',
          'role': 'authenticated',
          'exp': 9999999999,
          'aal': 'aal1',
        })}.'
        'signature';
  }

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (path.endsWith('/auth/v1/token')) {
      return http.Response(
        jsonEncode({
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
            'factors': factors,
          },
        }),
        200,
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
      );
    }
    return http.Response('{}', 200);
  }

  int get logoutRequests =>
      requests.where((r) => r.url.path.endsWith('/auth/v1/logout')).length;
}

class _FakeAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _FakeAuthCubit(super.state);
  int logouts = 0;
  @override
  bool get hasLiveSession => true;
  @override
  Future<void> logout() async => logouts++;
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHistory implements WatchHistory {
  int pushCount = 0;
  @override
  List<HistoryEntry> all() => [
    HistoryEntry(
      sourceId: SourceId('test'),
      showId: ShowId('show'),
      showTitle: 'Test show',
      showUrl: ShowUrl(''),
      category: 'anime',
      episodeId: EpisodeId('episode'),
      episodeNumber: 1,
      episodeUrl: EpisodeUrl(''),
      position: Duration.zero,
      duration: Duration.zero,
      updatedAt: 1,
    ),
  ];
  @override
  Future<({int pushed, int failed})> pushAllLocalToCloud() async {
    pushCount++;
    return (pushed: 1, failed: 0);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMyListStore implements MyListStore {
  int pullCount = 0;
  @override
  List<MediaItem> all() => const [];
  @override
  Future<({int pushed, int failed})> pushAllLocalToCloud() async =>
      (pushed: 0, failed: 0);
  @override
  Future<void> retryPending() async {}
  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    pullCount++;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('hasUsableSession excludes pending TOTP, keeps isLoggedIn', () {
    const pending = AuthState(
      status: AuthStatus.authenticated,
      user: _user,
      needsReconnect: true,
      mfaPendingFactorId: 'factor-1',
    );
    expect(pending.isLoggedIn, isTrue);
    expect(pending.hasUsableSession, isFalse);
    const usable = AuthState(
      status: AuthStatus.authenticated,
      user: _user,
    );
    expect(usable.hasUsableSession, isTrue);
    const unknown = AuthState(mfaPendingFactorId: 'factor-1');
    expect(unknown.hasUsableSession, isFalse);
  });

  group('localSyncUserId MFA gate', () {
    test('cached identity with pending TOTP owns no sync identity', () {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
        needsReconnect: true,
        mfaPendingFactorId: 'factor-1',
      );
      expect(localSyncUserId(state, UserId('user-1')), isNull);
    });

    test('fresh login pending TOTP (unknown) owns no sync identity', () {
      const state = AuthState(
        status: AuthStatus.unknown,
        mfaPendingFactorId: 'factor-1',
      );
      expect(localSyncUserId(state, UserId('user-1')), isNull);
    });

    test('cached identity without pending TOTP keeps local ownership', () {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
        needsReconnect: true,
      );
      expect(localSyncUserId(state, null), 'user-1');
    });
  });

  test('revoke refuses while TOTP challenge is pending', () async {
    final h = _Harness();
    expect(await h.cubit.login('user@example.com', 'pw'), isTrue);
    // Factor enrolled elsewhere: next password sign-in is aal1
    // with the cached identity still visible.
    h.factors = [_factor()];
    expect(await h.cubit.login('user@example.com', 'pw'), isFalse);
    expect(h.cubit.state.isLoggedIn, isTrue);
    expect(h.cubit.state.mfaChallengeRequired, isTrue);
    h.requests.clear();
    expect(await h.cubit.revokeOtherSessions(), isFalse);
    expect(await h.cubit.revokeAllSessions(), isFalse);
    expect(h.logoutRequests, 0);
    await h.cubit.close();
  });

  test('remote signedOut surfaces needsReconnect, keeps cached user',
      () async {
    final h = _Harness();
    expect(await h.cubit.login('user@example.com', 'pw'), isTrue);
    expect(h.cubit.state.needsReconnect, isFalse);
    // Session dies outside this cubit (revoked on another
    // device / dead refresh token): supabase emits signedOut.
    await h.client.auth.signOut(scope: SignOutScope.local);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(h.cubit.state.isLoggedIn, isTrue);
    expect(h.cubit.state.needsReconnect, isTrue);
    expect(h.cubit.state.mfaChallengeRequired, isFalse);
    await h.cubit.close();
  });

  group('app sync MFA gate', () {
    tearDown(() async {
      await sl.reset();
    });

    Future<int> pullCountFor(AuthState state) async {
      await sl.reset();
      final store = _FakeMyListStore();
      sl.registerSingleton<AuthCubit>(_FakeAuthCubit(state));
      sl.registerSingleton<MyListStore>(store);
      HutatsuAppSyncController().syncLibrary(maxAge: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      return store.pullCount;
    }

    test('pending TOTP does not pull library sync', () async {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
        needsReconnect: true,
        mfaPendingFactorId: 'factor-1',
      );
      expect(await pullCountFor(state), 0);
    });

    test('usable session still pulls library sync', () async {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
      );
      expect(await pullCountFor(state), 1);
    });
  });

  testWidgets('backup before logout does not push while TOTP pending',
      (tester) async {
    await sl.reset();
    const state = AuthState(
      status: AuthStatus.authenticated,
      user: _user,
      needsReconnect: true,
      mfaPendingFactorId: 'factor-1',
    );
    final auth = _FakeAuthCubit(state);
    final history = _FakeHistory();
    sl.registerSingleton<AuthCubit>(auth);
    sl.registerSingleton<WatchHistory>(history);
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    addTearDown(() async => sl.reset());
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => safeLogout(context),
              child: const Text('Log out'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(history.pushCount, 0);
    expect(auth.logouts, 0);
    // Honest warn dialog instead of a silent aal1 backup push.
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  group('pair TV MFA gate', () {
    tearDown(() async {
      await sl.reset();
    });

    Future<void> pumpPair(WidgetTester tester, AuthState state) async {
      await sl.reset();
      final h = _Harness();
      sl.registerSingleton<TvPairingService>(
        TvPairingService(_Service(h.client)),
      );
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: _FakeAuthCubit(state),
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: PairTvScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('pending TOTP cannot approve pairing', (tester) async {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
        needsReconnect: true,
        mfaPendingFactorId: 'factor-1',
      );
      await pumpPair(tester, state);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('usable session can enter pairing code', (tester) async {
      const state = AuthState(
        status: AuthStatus.authenticated,
        user: _user,
      );
      await pumpPair(tester, state);
      expect(find.byType(TextField), findsOneWidget);
    });
  });
}
