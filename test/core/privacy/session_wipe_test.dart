import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hutatsu/core/privacy/session_wipe.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';

// A2 T-LOGOUT: logout must wipe linked-account credentials, not only the
// Supabase session, and must do so even when signOut fails offline.

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

SupabaseClient _client(http.Response Function(http.Request) respond) {
  return SupabaseClient(
    'https://auth.test',
    'test-only-key',
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    httpClient: MockClient((request) async => respond(request)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('run wipes every step and reports clean', () async {
    final wiped = <String>[];
    final wipe = SessionWipe([
      SessionWiper('a', () async => wiped.add('a')),
      SessionWiper('b', () async => wiped.add('b')),
    ]);
    final report = await wipe.run();
    expect(wiped, ['a', 'b']);
    expect(report.clean, isTrue);
    expect(wipe.names, ['a', 'b']);
  });

  test('a failing wiper does not stop the rest and never throws', () async {
    final wiped = <String>[];
    final wipe = SessionWipe([
      SessionWiper('broken', () async => throw StateError('store gone')),
      SessionWiper('after', () async => wiped.add('after')),
    ]);
    final report = await wipe.run();
    expect(wiped, ['after']);
    expect(report.failed, ['broken']);
    expect(report.clean, isFalse);
  });

  test('empty wipe is clean', () async {
    expect((await SessionWipe(const []).run()).clean, isTrue);
  });

  test('logout runs the wipe and ends unauthenticated', () async {
    final wiped = <String>[];
    final client = _client(
      (_) => http.Response(jsonEncode({}), 204),
    );
    final cubit = AuthCubit(
      _Service(client),
      sessionWipe: SessionWipe([
        SessionWiper('tracker', () async => wiped.add('tracker')),
        SessionWiper('chat', () async => wiped.add('chat')),
      ]),
    );
    await cubit.logout();
    expect(wiped, ['tracker', 'chat']);
    expect(cubit.state.status, AuthStatus.unauthenticated);
    await cubit.close();
    await client.dispose();
  });

  test('logout wipes even when signOut fails (offline)', () async {
    final wiped = <String>[];
    final client = _client(
      (_) => throw http.ClientException('offline'),
    );
    final cubit = AuthCubit(
      _Service(client),
      sessionWipe: SessionWipe([
        SessionWiper('tracker', () async => wiped.add('tracker')),
      ]),
    );
    await cubit.logout();
    expect(wiped, ['tracker']);
    expect(cubit.state.status, AuthStatus.unauthenticated);
    await cubit.close();
    await client.dispose();
  });
}
