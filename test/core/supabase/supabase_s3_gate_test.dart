import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract test for round S3 (Supabase backup + tracker secrets).
///
/// Behaviour is proven by test/server/backup_supabase_to_b2_test.py
/// (fake B2: fail-closed, checksum round-trip, retention floor) and
/// supabase/functions/pair-tv/secrets.test.ts (deno: exchange gate).
/// This guards the fail-closed shape from being edited away silently:
/// no hardcoded tracker secret, exchange refuses before calling the
/// tracker when the owner has not installed the secret, and the backup
/// script refuses to run without the B2 application key.
void main() {
  final pairTv = File(
    'supabase/functions/pair-tv/index.ts',
  ).readAsStringSync();
  final secrets = File(
    'supabase/functions/pair-tv/secrets.ts',
  ).readAsStringSync();
  final backup = File(
    'supabase/backup/backup_supabase_to_b2.py',
  ).readAsStringSync();
  final service = File(
    'supabase/backup/hutatsu-supabase-backup.service',
  ).readAsStringSync();
  final timer = File(
    'supabase/backup/hutatsu-supabase-backup.timer',
  ).readAsStringSync();

  test('pair-tv exchange is gated fail-closed on tracker secrets', () {
    expect(pairTv, contains('trackerExchangeGate'));
    expect(pairTv, contains('missingEnv'));
    expect(pairTv, contains('503'));
    expect(secrets, contains('tracker_secret_missing'));
    // The old fail-open shape (empty secret sent upstream) is gone.
    final failOpen = RegExp(r'''env\.get\("[A-Z_]+"\) \?\? ""''');
    expect(failOpen.hasMatch(pairTv), isFalse);
    expect(secrets, contains('ANILIST_TV_CLIENT_SECRET'));
    expect(secrets, contains('SIMKL_CLIENT_SECRET'));
  });

  test('no tracker secret is hardcoded in pair-tv', () {
    final literalSecret = RegExp(r'''client_secret:\s*["']''');
    expect(literalSecret.hasMatch(pairTv), isFalse);
    expect(literalSecret.hasMatch(secrets), isFalse);
    // Secrets come from the environment, by exact owner-facing name.
    expect(pairTv, contains('Deno.env.get'));
  });

  test('backup fails closed without the B2 application key', () {
    expect(backup, contains('B2_APPLICATION_KEY_ID'));
    expect(backup, contains('B2_APPLICATION_KEY'));
    expect(backup, contains('hutatsu-backup'));
    expect(backup, contains('BackupConfigError'));
    // No credential value is baked into the script.
    final literalKey = RegExp(r'''B2_APPLICATION_KEY\s*=\s*["'][^"']+''');
    expect(literalKey.hasMatch(backup), isFalse);
    final literalPassword = RegExp(r'''PGPASSWORD\s*=\s*["'][^"']+''');
    expect(literalPassword.hasMatch(backup), isFalse);
  });

  test('backup verifies checksum and prunes with a keep floor', () {
    expect(backup, contains('sha256'));
    expect(backup, contains('b2_delete_file_version'));
    expect(backup, contains('backup_keep_min'));
    expect(backup, contains('pg_restore'));
    // Password via environment only, never argv.
    expect(backup, contains('"PGPASSWORD": config["pgpassword"]'));
  });

  test('schedule is a hardened systemd timer with an env file', () {
    expect(service, contains('EnvironmentFile=/etc/hutatsu-backup/'));
    expect(service, contains('NoNewPrivileges=true'));
    expect(timer, contains('OnCalendar='));
    expect(timer, contains('Persistent=true'));
  });
}
