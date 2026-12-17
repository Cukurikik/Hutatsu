import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract test for migration 20261218020000 (Cloudflare C3 sync
/// merge). Live behaviour is proven against Supabase and by
/// test/server/sync_merge_test.sql (idempotent replay, base_version
/// conflict, tombstone pull, cross-user, anon denied); this guards
/// the shape that makes the merge fail-closed from being edited away
/// silently. Concurrent-push serialization (per-user state row
/// FOR UPDATE) cannot be exercised through the single-session
/// Management API, so it is pinned here textually.
void main() {
  final sql = File(
    'supabase/migrations/20261218020000_sync_merge.sql',
  ).readAsStringSync();
  final wrangler = File(
    'cloudflare/sync-jwt/wrangler.toml',
  ).readAsStringSync();

  String functionBody(String name) {
    final start = sql.indexOf('create or replace function public.$name');
    expect(start, isNonNegative, reason: '$name missing');
    final end = sql.indexOf('\n\$\$;', start);
    expect(end, greaterThan(start), reason: '$name unterminated');
    return sql.substring(start, end);
  }

  test('tables are RLS-on with no policy and no direct grants', () {
    for (final table in [
      'sync_items',
      'sync_user_state',
      'sync_mutations',
    ]) {
      expect(
        sql,
        contains(
          'alter table public.$table enable row level security;',
        ),
      );
      expect(
        sql,
        contains(
          'revoke all on public.$table from public, anon, authenticated;',
        ),
      );
    }
    expect(sql, isNot(contains('create policy')));
  });

  test('RPCs are security definer, safe search_path, auth.uid only', () {
    for (final name in ['sync_push', 'sync_pull']) {
      final body = functionBody(name);
      expect(body, contains('security definer'));
      expect(body, contains("set search_path = ''"));
      expect(body, contains('auth.uid()'));
      expect(body, contains("'sign_in_required'"));
    }
    // Identity never comes from the batch.
    expect(sql, isNot(contains("->> 'user_id'")));
  });

  test('execute is authenticated-only, anon and public revoked', () {
    expect(
      sql,
      contains(
        'revoke all on function public.sync_push(jsonb) from public, anon;',
      ),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.sync_push(jsonb) '
        'to authenticated;',
      ),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.sync_pull(bigint, integer, text)\n'
        '  to authenticated;',
      ),
    );
  });

  test('collection allowlist covers the 8 sync remotes, fail-closed', () {
    for (final collection in [
      'mylist',
      'history',
      'reading_history',
      'viewer_profiles',
      'categories',
      'series_groups',
      'subscriptions',
      'notifications',
      'backups',
    ]) {
      expect(sql, contains("'$collection'"), reason: collection);
    }
  });

  test('limits mirror the C2 worker: 50 mutations, 32 KB, pull 100', () {
    final push = functionBody('sync_push');
    expect(push, contains('between 1 and 50'));
    expect(push, contains('> 32768'));
    final pull = functionBody('sync_pull');
    expect(pull, contains('between 1 and 100'));
  });

  test('merge is optimistic and explicit, never silent overwrite', () {
    final push = functionBody('sync_push');
    expect(push, contains("'base_version_conflict'"));
    expect(push, contains("'mutation_id_reused'"));
    expect(push, contains("'replayed', true"));
    // Per-user seq serialization for the whole batch.
    expect(push, contains('from public.sync_user_state'));
    expect(push, contains('for update'));
    // Tombstone: delete keeps the row, payload cleared.
    expect(push, contains('deleted_at'));
  });

  test('worker is wired to the live RPC names', () {
    expect(wrangler, contains('SYNC_RPC_PUSH = "sync_push"'));
    expect(wrangler, contains('SYNC_RPC_PULL = "sync_pull"'));
  });
}
