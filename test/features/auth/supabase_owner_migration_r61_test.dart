import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hutatsu/core/profiles/profile_lock_remote.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';

// R61: sign-in moved to the owner's Supabase project. Fixture-only tests:
// GoTrue responses are imitated locally, no real account or project is
// contacted, and fixture credentials must never surface in state/errors.

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

const _email = 'fixture-user@example.com';
const _password = 'fixture-only-password';

SupabaseClient _client(
  List<Uri> requests,
  http.Response Function(http.Request request) respond,
) {
  return SupabaseClient(
    'https://auth.test',
    'test-only-key',
    // Implicit flow avoids the PKCE async-storage requirement in fixtures;
    // production initializes with FlutterAuthClientOptions + storage.
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    httpClient: MockClient((request) async {
      requests.add(request.url);
      return respond(request);
    }),
  );
}

http.Response _goTrueError(String errorCode, String msg, [int status = 400]) {
  return http.Response(
    jsonEncode({'code': status, 'error_code': errorCode, 'msg': msg}),
    status,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    // signUp generates a PKCE challenge stored via SharedPreferences.
    SharedPreferences.setMockInitialValues({});
  });

  test('unconfirmed email is distinguished from wrong credentials', () async {
    final requests = <Uri>[];
    final client = _client(
      requests,
      (_) => _goTrueError('email_not_confirmed', 'Email not confirmed'),
    );
    final cubit = AuthCubit(_Service(client));
    expect(await cubit.login(_email, _password), isFalse);
    expect(requests, hasLength(1));
    expect(requests.single.path, '/auth/v1/token');
    expect(cubit.state.busy, isFalse);
    expect(
      cubit.state.error,
      'Please confirm your email first, then sign in.',
    );
    expect(cubit.state.error, isNot(contains(_email)));
    expect(cubit.state.error, isNot(contains(_password)));
    await cubit.close();
    await client.dispose();
  });

  test('wrong credentials stay generic and leak nothing', () async {
    final requests = <Uri>[];
    final client = _client(
      requests,
      (_) =>
          _goTrueError('invalid_credentials', 'Invalid login credentials'),
    );
    final cubit = AuthCubit(_Service(client));
    expect(await cubit.login(_email, _password), isFalse);
    expect(cubit.state.error, 'Invalid email or password');
    expect(cubit.state.error, isNot(contains(_email)));
    expect(cubit.state.error, isNot(contains(_password)));
    await cubit.close();
    await client.dispose();
  });

  test('sign-up awaiting confirmation says check email, not failed', () async {
    final requests = <Uri>[];
    final client = _client(
      requests,
      (_) => http.Response(
        jsonEncode({
          'id': 'fixture-user-id',
          'aud': 'authenticated',
          'role': 'authenticated',
          'email': _email,
          'email_confirmed_at': null,
          'app_metadata': {'provider': 'email', 'providers': ['email']},
          'user_metadata': {'name': 'Fixture'},
          'identities': [
            {
              'identity_id': 'fixture-identity-id',
              'id': 'fixture-user-id',
              'user_id': 'fixture-user-id',
              'identity_data': {'sub': 'fixture-user-id', 'email': _email},
              'provider': 'email',
              'created_at': '2026-12-15T00:00:00Z',
              'updated_at': '2026-12-15T00:00:00Z',
            },
          ],
          'created_at': '2026-12-15T00:00:00Z',
          'updated_at': '2026-12-15T00:00:00Z',
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    final cubit = AuthCubit(_Service(client));
    expect(await cubit.signUp('Fixture', _email, _password), isFalse);
    expect(cubit.state.isLoggedIn, isFalse);
    expect(cubit.state.busy, isFalse);
    expect(
      cubit.state.error,
      'Check your email to confirm your account, then sign in.',
    );
    // No session yet, so no profiles upsert may be attempted.
    expect(
      requests.where((u) => u.path.startsWith('/rest/v1/profiles')),
      isEmpty,
    );
    await cubit.close();
    await client.dispose();
  });

  test('sign-up with an existing email gets a safe message', () async {
    final requests = <Uri>[];
    final client = _client(
      requests,
      (_) => _goTrueError(
        'user_already_exists',
        'User already registered',
        422,
      ),
    );
    final cubit = AuthCubit(_Service(client));
    expect(await cubit.signUp('Fixture', _email, _password), isFalse);
    expect(
      cubit.state.error,
      'An account with this email may already exist. Try signing in.',
    );
    expect(cubit.state.error, isNot(contains(_email)));
    await cubit.close();
    await client.dispose();
  });

  test(
    'cached account from the old backend asks to reconnect, cache intact',
    () async {
      final directory = await Directory.systemTemp.createTemp('r61_auth');
      Hive.init(directory.path);
      final cache = await Hive.openBox(AuthCubit.cacheBoxName);
      await cache.put(
        'user',
        jsonEncode({
          'id': 'old-backend-user',
          'name': 'User',
          'email': _email,
        }),
      );
      // No stored session on the owner project: the old session is not read
      // back (pinned key changed), so restore must flag needsReconnect
      // without wiping the cached account or the local library.
      final client = SupabaseClient('https://auth.test', 'test-only-key');
      final cubit = AuthCubit(_Service(client));
      await cubit.restore();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cubit.state.isLoggedIn, isTrue);
      expect(cubit.state.needsReconnect, isTrue);
      expect(cache.containsKey('user'), isTrue);
      await cubit.close();
      await client.dispose();
      await Hive.close();
      await directory.delete(recursive: true);
    },
  );

  test('cloud sync gate fails closed while signed out (C5 engine)',
      () async {
    var transportCalls = 0;
    final engine = SyncEngine(
      transport: _CountingTransport(() => transportCalls++),
      store: MemorySyncStateStore(),
      gate: () => const SyncGateState(
        userId: null,
        hasAccessToken: false,
        identityLoaded: false,
        isKids: false,
        incognito: false,
        isGuest: true,
      ),
    );
    await expectLater(
      engine.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'title': 'A'},
      ),
      throwsA(
        isA<SyncException>().having(
          (error) => error.code,
          'code',
          'sign_in_required',
        ),
      ),
    );
    final result = await engine.syncNow();
    expect(result.block, SyncGateBlock.signInRequired);
    expect(transportCalls, 0);
  });

  test('profile lock gate reports sync_unavailable, not sign-in', () async {
    final remote = PostgrestProfileLockRemote(
      PostgrestClient('http://127.0.0.1:1'),
      () => 'fixture-token',
      syncAvailable: false,
    );
    await expectLater(
      remote.request('status'),
      throwsA(
        isA<ProfileLockException>().having(
          (error) => error.code,
          'code',
          'sync_unavailable',
        ),
      ),
    );
  });

  test('override URL and key must be provided as a pair', () {
    final source = File('lib/core/boot/auth_boot.dart').readAsStringSync();
    expect(source, contains('hasSupabaseOverride'));
    expect(source, contains('hasSupabaseKeyOverride'));
    expect(
      source,
      contains('SUPABASE_URL and SUPABASE_ANON_KEY must be provided together'),
    );
  });

  test('both initialize paths still pin the session key', () {
    final bootSource =
        File('lib/core/boot/app_boot.dart').readAsStringSync() +
        File('lib/core/boot/auth_boot.dart').readAsStringSync();
    expect(
      'persistSessionKey: Environment.supabaseSessionStorageKey'
          .allMatches(bootSource)
          .length,
      2,
    );
    expect(
      bootSource,
      contains('detectSessionInUri: !appleTv'),
      reason: 'tvOS must keep detectSessionInUri off',
    );
  });
}


class _CountingTransport implements SyncTransport {
  _CountingTransport(this._onCall);

  final void Function() _onCall;

  @override
  Future<SyncPushResponse> push(List<SyncMutation> chunk) async {
    _onCall();
    throw const SyncException('online_required');
  }

  @override
  Future<SyncPullResponse> pull({
    required int sinceSeq,
    required int limit,
  }) async {
    _onCall();
    throw const SyncException('online_required');
  }
}
