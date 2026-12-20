import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';

void main() {
  test('VPS placeholder defaults to the live sync Worker host', () {
    // Boot probes this host for connectivity and the injector
    // validates it, so the default must resolve; the VPS features
    // themselves stay gated off (vpsSyncConfigured below).
    expect(
      Environment.vpsSyncUrl,
      'https://hutatsu-sync.njirlah.workers.dev',
    );
    expect(Uri.parse(Environment.vpsSyncUrl).host, isNot(endsWith('.invalid')));
  });

  // R61: sign-in defaults to the owner's Supabase project. Only the host is
  // asserted; the key is checked by shape, never by value.
  test('auth defaults to the owner Supabase project', () {
    final uri = Uri.parse(Environment.supabaseUrl);
    expect(uri.scheme, 'https');
    expect(uri.host, 'zibmauudqtmuxfudfuyc.supabase.co');
    expect(uri.path, isEmpty);
    expect(uri.hasQuery, isFalse);
    expect(uri.hasFragment, isFalse);
  });

  test('default auth key is publishable, never secret', () {
    expect(Environment.supabaseAnonKey, startsWith('sb_publishable_'));
    expect(Environment.supabaseAnonKey, isNot(startsWith('sb_secret_')));
  });

  test('cloud auth route carries the owner defaults', () {
    expect(AuthRoute.cloud.url, Environment.supabaseUrl);
    expect(AuthRoute.cloud.anonKey, Environment.supabaseAnonKey);
    expect(AuthRoute.cloud.authority, 'cloud');
    expect(AuthRoute.cloud.generation, 0);
  });

  test('cloud sync defaults to the hutatsu-sync Worker (C5)', () {
    // This test process runs without --dart-define: sign-in is the
    // owner project and the production Worker trusts exactly that
    // project's tokens, so sync is available. The previous
    // backend's VPS stays unconfigured, so the profile PIN lock
    // that still lives there remains honestly unavailable.
    expect(Environment.hasSupabaseOverride, isFalse);
    expect(Environment.hasSupabaseKeyOverride, isFalse);
    expect(
      Environment.syncWorkerUrl,
      'https://hutatsu-sync.njirlah.workers.dev',
    );
    expect(Environment.cloudSyncAvailable, isTrue);
    expect(Environment.vpsSyncConfigured, isFalse);
  });
}
