// jarum152: AuthCubit atas box auth_cache yang terbuka
// tipe asing/tertutup tidak boleh throw HiveError mentah.
// Doc: sesi unsolicited dipurge fail-closed, S41 pending
// provider bound fail-closed, cache user never throws.
// Tulis ke box asing zero-write, box asing utuh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/features/auth/mfa_totp.dart';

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

Map<String, dynamic> _sessionJson(String id, String email) => {
      'access_token': _jwt(id),
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'refresh-$id',
      'user': {
        'id': id,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': email,
        'app_metadata': <String, dynamic>{},
        'user_metadata': {'name': id},
        'created_at': '2026-12-19T00:00:00Z',
      },
    };

class _Harness {
  _Harness() {
    client = SupabaseClient(
      'https://auth.test',
      'test-only-key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/auth/v1/token')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final email = body['email'] as String? ?? '';
          return http.Response(
            jsonEncode(_sessionJson('attacker-1', email)),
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
      mfaGateContext: () => const MfaGateContext(
        identityLoaded: true,
        incognito: false,
      ),
      providerResultLoader: () async => const LoginProvidersResult(
        providers: [LoginProvider.github],
      ),
    );
  }

  late final SupabaseClient client;
  late final AuthCubit cubit;

  Future<void> foreignCallback() async {
    await client.auth.signInWithPassword(
      email: 'attacker@example.com',
      password: 'whatever',
    );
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum152');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum152 auth cache box tipe asing fail-closed', () {
    test('Box<String> asing: callback asing dipurge, box utuh', () async {
      final foreign = await Hive.openBox<String>(AuthCubit.cacheBoxName);
      await foreign.put('foreign', 'keep');
      final h = _Harness();
      addTearDown(h.dispose);

      await h.foreignCallback();

      h.expectPurged();
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('Box<Object?> pending terbaca: provider tak cocok dipurge',
        () async {
      final box = await Hive.openBox<Object?>(AuthCubit.cacheBoxName);
      final until =
          DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
      await box.put('pending_provider_until', until);
      await box.put('pending_provider_id', 'github');
      final h = _Harness();
      addTearDown(h.dispose);

      await h.foreignCallback();

      h.expectPurged();
      expect(box.get('pending_provider_until'), until);
      expect(box.get('pending_provider_id'), 'github');
    });

    test('tertutup: callback asing dipurge tanpa throw', () async {
      final h = _Harness();
      addTearDown(h.dispose);

      await h.foreignCallback();

      h.expectPurged();
      expect(Hive.isBoxOpen(AuthCubit.cacheBoxName), isFalse);
    });

    test('dynamic pending terbaca + Box<Object> tertulis-terhapus',
        () async {
      final box = await Hive.openBox(AuthCubit.cacheBoxName);
      final until =
          DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
      await box.put('pending_provider_until', until);
      await box.put('pending_provider_id', 'github');
      var h = _Harness();
      await h.foreignCallback();
      h.expectPurged();
      expect(box.get('pending_provider_until'), until);
      await box.delete('pending_provider_until');
      await box.delete('pending_provider_id');
      await h.dispose();
      await Hive.close();
      Hive.init(dir.path);

      final objBox = await Hive.openBox<Object>(AuthCubit.cacheBoxName);
      h = _Harness();
      addTearDown(h.dispose);
      // Launch gagal di test (tanpa url_launcher): pending yang
      // tertulis harus dibersihkan, bukan tertinggal terbuka.
      expect(await h.cubit.loginWithProvider(LoginProvider.github), isFalse);
      expect(objBox.get('pending_provider_until'), isNull);
      expect(objBox.get('pending_provider_id'), isNull);
      await h.foreignCallback();
      h.expectPurged();
    });
  });
}
