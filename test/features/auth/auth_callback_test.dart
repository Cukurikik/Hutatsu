import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_callback.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';

class _Service extends SupabaseService {
  _Service(this.connection);
  final SupabaseClient connection;
  @override
  SupabaseClient get client => connection;
}

void main() {
  group('auth callback parsing', () {
    test('only the exact scheme+host is a callback', () {
      expect(
        isAuthCallbackUri(Uri.parse('hutatsu://auth-callback?code=x')),
        isTrue,
      );
      expect(isAuthCallbackUri(Uri.parse('hutatsu://open?code=x')), isFalse);
      expect(
        isAuthCallbackUri(Uri.parse('https://auth-callback?code=x')),
        isFalse,
      );
    });

    test('code and fragment tokens are session payloads', () {
      expect(
        authCallbackHasSessionPayload(
          Uri.parse('hutatsu://auth-callback?code=abc'),
        ),
        isTrue,
      );
      expect(
        authCallbackHasSessionPayload(
          Uri.parse('hutatsu://auth-callback#access_token=t&refresh_token=r'),
        ),
        isTrue,
      );
      expect(
        authCallbackHasSessionPayload(Uri.parse('hutatsu://auth-callback')),
        isFalse,
      );
    });

    test('error surfaces only the machine code, never description', () {
      final uri = Uri.parse(
        'hutatsu://auth-callback#error=server_error'
        '&error_description=secret+details',
      );
      expect(authCallbackError(uri), 'server_error');
      expect(
        authCallbackError(
          Uri.parse('hutatsu://auth-callback?error=<script>'),
        ),
        'unknown_error',
      );
      expect(
        authCallbackError(Uri.parse('hutatsu://auth-callback?code=abc')),
        isNull,
      );
    });
  });

  group('AuthCubit callback fallback', () {
    AuthCubit build({
      required Future<void> Function(Uri) exchange,
    }) {
      return AuthCubit(
        _Service(SupabaseClient('https://auth.test', 'test-only-key')),
        exchangeAuthCallback: exchange,
        authCallbackFallbackDelay: Duration.zero,
      );
    }

    test('error callback emits a visible error', () async {
      final cubit = build(exchange: (_) async {});
      addTearDown(cubit.close);
      await cubit.handleAuthCallbackUri(
        Uri.parse('hutatsu://auth-callback#error=access_denied'),
      );
      expect(cubit.state.error, contains('access_denied'));
      expect(cubit.state.busy, isFalse);
    });

    test('code callback exchanges when no session landed', () async {
      final exchanged = <Uri>[];
      final cubit = build(exchange: (uri) async => exchanged.add(uri));
      addTearDown(cubit.close);
      final uri = Uri.parse('hutatsu://auth-callback?code=abc');
      await cubit.handleAuthCallbackUri(uri);
      // Initial link + stream delivering the same callback must
      // not exchange the single-use code twice.
      await cubit.handleAuthCallbackUri(uri);
      expect(exchanged, [uri]);
    });

    test('failed exchange emits a visible error', () async {
      final cubit = build(
        exchange: (_) async => throw const AuthException('bad code'),
      );
      addTearDown(cubit.close);
      await cubit.handleAuthCallbackUri(
        Uri.parse('hutatsu://auth-callback?code=abc'),
      );
      expect(cubit.state.error, 'Provider sign-in failed');
    });

    test('non-callback links are ignored', () async {
      var calls = 0;
      final cubit = build(exchange: (_) async => calls++);
      addTearDown(cubit.close);
      await cubit.handleAuthCallbackUri(
        Uri.parse('hutatsu://open?code=abc'),
      );
      expect(calls, 0);
      expect(cubit.state.error, isNull);
    });
  });
}
