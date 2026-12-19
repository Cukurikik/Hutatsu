import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for the account-deletion server artifacts.
/// The migration and Edge Function are repo artifacts until the
/// owner deploys them (no production mutation from the app
/// round); these pin the fail-closed shape so it cannot be
/// edited away silently: tombstone-first order, RLS with no
/// client policy, revoked grants, fresh-reauth decision, and
/// no service-role key anywhere in client code.
void main() {
  final migration = File(
    'supabase/migrations/20261219000000_account_deletion_tombstones.sql',
  ).readAsStringSync();
  final decide = File(
    'supabase/functions/delete-account/decide.ts',
  ).readAsStringSync();
  final index = File(
    'supabase/functions/delete-account/index.ts',
  ).readAsStringSync();

  test('tombstone table is RLS-on with no policy and revoked grants', () {
    expect(
      migration,
      contains(
        'alter table public.account_tombstones '
        'enable row level security;',
      ),
    );
    expect(migration, isNot(contains('create policy')));
    expect(
      migration,
      contains(
        'revoke all on public.account_tombstones '
        'from public, anon, authenticated;',
      ),
    );
    // Email kept only as a hash.
    expect(migration, contains('email_hash'));
    expect(migration, isNot(contains('email text')));
  });

  test('sync writes for tombstoned accounts are refused by trigger', () {
    expect(migration, contains('sync_items_reject_tombstoned'));
    expect(migration, contains('sync_mutations_reject_tombstoned'));
    expect(migration, contains("raise exception 'account_deleted'"));
    expect(migration, contains("set search_path = ''"));
    expect(
      migration,
      contains(
        'revoke all on function '
        'public.reject_tombstoned_sync_write()',
      ),
    );
  });

  test('decision requires typed email, aal2 with MFA, fresh amr', () {
    expect(decide, contains('confirmation_mismatch'));
    expect(decide, contains('mfa_required'));
    expect(decide, contains('reauth_required'));
    expect(decide, contains('MAX_REAUTH_AGE_SECONDS = 600'));
  });

  test('edge function order: tombstone, rows, auth user last', () {
    final tombstone = index.indexOf('.from("account_tombstones")');
    final rows = index.indexOf('for (const table of USER_KEY_TABLES)');
    final authDelete = index.indexOf('admin.deleteUser');
    expect(tombstone, isNonNegative);
    expect(rows, greaterThan(tombstone));
    expect(authDelete, greaterThan(rows));
    // Verified caller identity, never a body-supplied user id.
    expect(index, contains('admin.auth.getUser(token)'));
    expect(index, isNot(contains('body.user_id')));
    expect(index, isNot(contains('body.userId')));
  });

  test('no service-role key in client code', () {
    final client = [
      File('lib/core/privacy/account_data.dart').readAsStringSync(),
      File(
        'lib/features/auth/account_data_actions.dart',
      ).readAsStringSync(),
    ].join('\n');
    expect(client, isNot(contains('SERVICE_ROLE')));
    expect(client, isNot(contains('service_role')));
    expect(client, contains("'delete-account'"));
  });
}
