import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract test for migration 20261219000000 (S1 database hygiene:
/// pg_cron cleanup, advisor indexes, Vault door for Edge Functions).
/// Live behaviour is proven by test/server/db_hygiene_test.sql
/// (expired/consumed pairings, stale/orphan rooms, orphan accounts,
/// legacy-key preservation, role denial, second-pass zero); this
/// guards the fail-closed shape from being edited away silently.
void main() {
  final sql = File(
    'supabase/migrations/20261219000000_db_hygiene_cron_vault.sql',
  ).readAsStringSync();

  String functionBody(String name) {
    final start = sql.indexOf('create or replace function public.$name');
    expect(start, isNonNegative, reason: '$name missing');
    final end = sql.indexOf('\n\$\$;', start);
    expect(end, greaterThan(start), reason: '$name unterminated');
    return sql.substring(start, end);
  }

  test('extensions are guarded and warn instead of failing silently', () {
    expect(sql, contains('pg_available_extensions'));
    expect(sql, contains("'pg_cron'"));
    expect(sql, contains("'supabase_vault'"));
    expect(sql, contains('raise warning'));
    // No secret value is ever created by the migration itself.
    expect(sql, isNot(contains('vault.create_secret')));
    expect(sql, isNot(contains('create_secret(')));
  });

  test('advisor indexes exist and are table-guarded', () {
    for (final index in [
      'idx_tv_pairings_code_status',
      'idx_tv_pairings_expires_at',
      'idx_tv_pairings_consumed_created',
      'idx_watch_rooms_host_key',
      'idx_watch_rooms_updated_at',
      'idx_profile_mylist_categories_category',
    ]) {
      expect(sql, contains(index), reason: index);
    }
    expect(sql, contains('to_regclass(spec.table_name)'));
    expect(sql, contains('create index if not exists'));
    // Composite covers code-only lookups; the old index is dropped.
    expect(
      sql,
      contains('drop index if exists public.idx_tv_pairings_code'),
    );
    // Client never writes watch_rooms.updated_at; trigger maintains it
    // so stale means inactive, not merely old.
    expect(sql, contains('touch_watch_rooms_updated_at'));
    expect(sql, contains('before update on public.watch_rooms'));
  });

  test('cleanup is security definer, locked, batch-limited', () {
    final body = functionBody('hutatsu_db_cleanup');
    expect(body, contains('security definer'));
    expect(body, contains("set search_path = ''"));
    expect(body, contains('pg_try_advisory_xact_lock'));
    expect(body, contains('batch constant integer := 5000'));
    expect(body, contains('limit batch'));
  });

  test('cleanup predicates stay conservative', () {
    final body = functionBody('hutatsu_db_cleanup');
    // Pairings: 1 h past expiry, consumed older than 15 minutes.
    expect(body, contains('expires_at < now_ms - 3600000'));
    expect(body, contains("interval '15 minutes'"));
    // Rooms: 7 days untouched or host account gone.
    expect(body, contains("interval '7 days'"));
    // Orphan rows: UUID keys only, legacy ids never touched.
    expect(body, contains('uuid_re'));
    expect(body, contains('t.user_key ~ \$1'));
    // Orphan accounts: unconfirmed, never signed in, 30 days,
    // profile holders protected.
    expect(body, contains('email_confirmed_at is null'));
    expect(body, contains('last_sign_in_at is null'));
    expect(body, contains("interval ''30 days''"));
    expect(body, contains('public.profiles'));
    // Ledgers that must never be pruned here.
    expect(body, isNot(contains('delete from public.sync_mutations')));
    expect(body, isNot(contains('delete from public.profile_sync_leases')));
    expect(body, isNot(contains('storage.objects')));
  });

  test('vault door is allowlisted and fail-closed', () {
    final body = functionBody('edge_secret');
    expect(body, contains('security definer'));
    expect(body, contains("set search_path = ''"));
    expect(body, contains("'pair_tv_anilist_client_secret'"));
    expect(body, contains("'pair_tv_simkl_client_secret'"));
    expect(body, contains('vault.decrypted_secrets'));
    expect(body, contains('return null'));
  });

  test('execute is service_role only, API roles revoked', () {
    expect(
      sql,
      contains(
        'revoke all on function public.hutatsu_db_cleanup()\n'
        '  from public, anon, authenticated;',
      ),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.hutatsu_db_cleanup() '
        'to service_role;',
      ),
    );
    expect(
      sql,
      contains(
        'revoke all on function public.edge_secret(text)\n'
        '  from public, anon, authenticated;',
      ),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.edge_secret(text) '
        'to service_role;',
      ),
    );
    expect(sql, isNot(contains('to anon')));
    expect(sql, isNot(contains('grant execute on function public.edge_secret(text) to authenticated')));
  });

  test('daily cron schedule is idempotent by job name', () {
    expect(sql, contains("'hutatsu-db-cleanup'"));
    expect(sql, contains("'17 3 * * *'"));
    expect(sql, contains('cron.unschedule'));
    expect(sql, contains('cron.schedule'));
    expect(sql, contains("to_regclass('cron.job')"));
  });
}
