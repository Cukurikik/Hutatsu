import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract test for migration 20261218010000 (Cloudflare C4 lease).
/// The live behaviour is proven against Supabase and by
/// test/server/profile_lease_test.sql; this guards the shape that
/// makes the lease safe from being edited away silently.
void main() {
  final sql = File(
    'supabase/migrations/20261218010000_profile_sync_lease.sql',
  ).readAsStringSync();

  String functionBody(String name) {
    final start = sql.indexOf('create or replace function public.$name');
    expect(start, isNonNegative, reason: '$name missing');
    final end = sql.indexOf('\n\$\$;', start);
    expect(end, greaterThan(start), reason: '$name unterminated');
    return sql.substring(start, end);
  }

  test('table is RLS-on with no policy and no direct grants', () {
    expect(
      sql,
      contains(
        'alter table public.profile_sync_leases enable row level security;',
      ),
    );
    expect(sql, isNot(contains('create policy')));
    expect(
      sql,
      contains(
        'revoke all on public.profile_sync_leases '
        'from public, anon, authenticated;',
      ),
    );
    expect(sql, contains('primary key (user_id, profile_id)'));
    expect(sql, contains('references auth.users(id) on delete cascade'));
    expect(sql, contains('fencing_token bigint not null default 0'));
  });

  test('lease row is never deleted, fencing only rises', () {
    expect(sql, isNot(contains('delete from public.profile_sync_leases')));
    final acquire = functionBody('profile_lease_acquire');
    expect(acquire, contains('fencing_token = lease.fencing_token + 1'));
    expect(acquire, contains('on conflict (user_id, profile_id) do update'));
    expect(acquire, contains('lease.expires_at <= now()'));
    expect(acquire, contains('lease.owner_device = excluded.owner_device'));
    // Held answer must not reveal the holder.
    expect(acquire, contains("'error', 'lease_held'"));
    expect(acquire, contains("'retry_after'"));
    final held = acquire.substring(acquire.indexOf("'lease_held'"));
    expect(held, isNot(contains('owner_device')));
  });

  test('heartbeat cannot resurrect an expired lease', () {
    final heartbeat = functionBody('profile_lease_heartbeat');
    expect(heartbeat, contains('lease.expires_at > now()'));
    expect(heartbeat, contains('lease.fencing_token = p_fencing_token'));
    expect(heartbeat, contains("'error', 'lease_lost'"));
  });

  test('release expires in place and keeps the token', () {
    final release = functionBody('profile_lease_release');
    expect(
      release,
      contains('expires_at = least(lease.expires_at, now())'),
    );
    expect(release, isNot(contains('fencing_token + 1')));
  });

  test('assert documents the same-transaction requirement', () {
    expect(sql, contains('SAME database'));
    expect(sql, contains('transaction as the protected write'));
    final assertFn = functionBody('profile_lease_assert');
    expect(assertFn, contains('lease.expires_at > now()'));
  });

  test('every RPC is definer-scoped, validated and authenticated-only', () {
    for (final name in [
      'profile_lease_acquire',
      'profile_lease_heartbeat',
      'profile_lease_release',
      'profile_lease_assert',
    ]) {
      final body = functionBody(name);
      expect(body, contains('security definer'), reason: name);
      expect(body, contains("set search_path = ''"), reason: name);
      expect(body, contains("set lock_timeout = '2s'"), reason: name);
      expect(body, contains('auth.uid()'), reason: name);
      expect(body, contains("'sign_in_required'"), reason: name);
      expect(body, contains("'invalid_request'"), reason: name);
    }
    expect(
      'revoke all on function'.allMatches(sql).length,
      greaterThanOrEqualTo(4),
    );
    expect(sql, contains('from public, anon;'));
    expect('to authenticated;'.allMatches(sql).length, 4);
    expect(sql, isNot(contains('to anon')));
  });

  test('ttl bounds and PIN profile_lock are untouched', () {
    expect(sql, contains('v_ttl not between 15 and 300'));
    expect(sql, contains('p_ttl_seconds integer default 90'));
    expect(sql, isNot(contains('function public.profile_lock')));
    expect(sql, contains('NOT a global sync mutex'));
    expect(sql, contains('No sync client uses this yet; wiring is C5.'));
  });
}
