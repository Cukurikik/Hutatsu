import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract test for migration 20261218010000 (Cloudflare C4 lease).
/// The live behaviour is proven against Supabase and by
/// test/server/profile_lease_test.sql; this guards the shape that
/// makes the lease safe from being edited away silently. The
/// two-session assert-lock behaviour (FOR SHARE blocking a competing
/// writer) cannot be exercised through the single-session
/// Management API query used for live checks, so it is pinned here
/// textually: `for share` + `clock_timestamp()` in the assert, and
/// lock_not_available handling in every writer.
void main() {
  final sql = File(
    'supabase/migrations/20261218010000_profile_sync_lease.sql',
  ).readAsStringSync();
  final dart = File(
    'lib/core/profiles/profile_sync_lease_remote.dart',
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
    // Expiry judged at real time, including after a lock wait.
    expect(acquire, contains('lease.expires_at <= clock_timestamp()'));
    expect(acquire, contains('lease.owner_device = excluded.owner_device'));
    // Held answer must not reveal the holder.
    expect(acquire, contains("'error', 'lease_held'"));
    expect(acquire, contains("'retry_after'"));
    expect(acquire, contains("'server_now'"));
    final held = acquire.substring(acquire.lastIndexOf("'lease_held'"));
    expect(held, isNot(contains('owner_device')));
  });

  test('writers answer lease_held instead of raising lock errors', () {
    // A competing assert FOR SHARE (protected-write transaction)
    // makes acquire/heartbeat/release wait up to lock_timeout; the
    // timeout must surface as a lease_held jsonb with retry_after 2,
    // never as a raw lock_not_available exception to the client.
    for (final name in [
      'profile_lease_acquire',
      'profile_lease_heartbeat',
      'profile_lease_release',
    ]) {
      final body = functionBody(name);
      expect(
        body,
        contains('exception when lock_not_available then'),
        reason: name,
      );
      expect(body, contains("'error', 'lease_held'"), reason: name);
      expect(body, contains("'retry_after', 2"), reason: name);
      expect(body, contains("'server_now'"), reason: name);
    }
  });

  test('heartbeat cannot resurrect or shorten a lease', () {
    final heartbeat = functionBody('profile_lease_heartbeat');
    expect(heartbeat, contains('lease.expires_at > clock_timestamp()'));
    expect(heartbeat, contains('lease.fencing_token = p_fencing_token'));
    expect(heartbeat, contains("'error', 'lease_lost'"));
    // Never moves expiry backwards, even with a smaller TTL.
    expect(
      heartbeat,
      contains(
        'expires_at = greatest(\n'
        '             lease.expires_at,\n'
        '             clock_timestamp() + make_interval(secs => v_ttl))',
      ),
    );
    expect(heartbeat, contains("'server_now'"));
  });

  test('release expires in place and keeps the token', () {
    final release = functionBody('profile_lease_release');
    expect(
      release,
      contains('expires_at = least(lease.expires_at, clock_timestamp())'),
    );
    expect(release, isNot(contains('fencing_token + 1')));
    expect(release, contains("'server_now'"));
  });

  test('assert locks FOR SHARE and documents advisory standalone use', () {
    expect(sql, contains('SAME database'));
    expect(sql, contains('transaction as the assert'));
    expect(sql, contains('standalone RPC'));
    expect(sql, contains('advisory only'));
    final assertFn = functionBody('profile_lease_assert');
    expect(assertFn, contains('lease.expires_at > clock_timestamp()'));
    // The share lock is what makes a competing writer wait for the
    // protected-write transaction instead of interleaving with it.
    expect(assertFn, contains('for share'));
    expect(assertFn, contains("'server_now'"));
    // No transaction-start now() anywhere in the lease functions:
    // after a lock wait it would judge expiry against stale time.
    for (final name in [
      'profile_lease_acquire',
      'profile_lease_heartbeat',
      'profile_lease_release',
      'profile_lease_assert',
    ]) {
      expect(functionBody(name), isNot(contains(' now()')), reason: name);
      expect(functionBody(name), contains('clock_timestamp()'), reason: name);
    }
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
      // Whitespace-padded ids are rejected, never trimmed silently.
      expect(
        body,
        contains('btrim(p_profile_id) <> p_profile_id'),
        reason: name,
      );
      expect(
        body,
        contains('btrim(p_device_id) <> p_device_id'),
        reason: name,
      );
    }
    expect(
      'revoke all on function'.allMatches(sql).length,
      greaterThanOrEqualTo(4),
    );
    expect(sql, contains('from public, anon;'));
    expect('to authenticated;'.allMatches(sql).length, 4);
    // No explicit grant to public or anon anywhere. (A plain
    // 'to public' substring would false-positive on
    // 'insert into public.…', hence the grant-anchored pattern.)
    expect(
      sql,
      isNot(matches(RegExp(r'grant execute[^;]*\bto (public|anon)\b'))),
    );
    expect(sql, isNot(contains('grant all')));
  });

  test('ttl bounds and PIN profile_lock are untouched', () {
    expect(sql, contains('v_ttl not between 15 and 300'));
    expect(sql, contains('p_ttl_seconds integer default 90'));
    expect(sql, isNot(contains('function public.profile_lock')));
    expect(sql, contains('NOT a global sync mutex'));
    expect(sql, contains('No sync client uses this yet; wiring is C5.'));
  });

  test('endpoint is owner Supabase directly, seam has no VPS gate', () {
    expect(sql, contains("owner's own"));
    expect(sql, contains('Supabase project'));
    expect(sql, contains('NOT served by the'));
    // The Dart seam must not reintroduce the VPS sync gate: the RPCs
    // live on the owner Supabase project, so availability defaults
    // to true and exists only as a degradation/test switch.
    expect(dart, isNot(contains('cloudSyncAvailable')));
    expect(dart, isNot(contains('VPS_SYNC_URL')));
    expect(dart, isNot(contains('vpsClient')));
    expect(dart, isNot(contains('syncAvailable')));
    expect(dart, isNot(contains('environment.dart')));
    expect(dart, contains('bool available = true'));
    expect(dart, contains("owner's Supabase project"));
    expect(dart, contains('advisory pre-check'));
    expect(dart, contains('serialize lease'));
  });
}
