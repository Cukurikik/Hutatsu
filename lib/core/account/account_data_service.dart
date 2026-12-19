import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../sync/sync_types.dart';
import '../time/clock.dart';

/// B16: in-app account deletion + full data export + sync tombstones.
///
/// Built on the existing seams only: Supabase auth (via
/// [AccountRemote]), the C5 [SyncGateState] gate, the sync engine's
/// tombstone mutations (via [AccountSyncSink]) and the backup bundles
/// (injected as a payload builder). No second auth or sync model.
///
/// Fail-closed everywhere: Kids profile, incognito, guest, identity
/// not loaded yet, or no live session blocks both export and
/// deletion before anything is read or destroyed. Deletion also
/// requires password re-authentication for the SAME account id, a
/// server preflight proving the delete RPC exists (so data is never
/// tombstoned for an account that then cannot be deleted), and a
/// clean sync flush of every tombstone before the auth user goes.
///
/// Nothing here logs: passwords, tokens and payloads never reach a
/// log line, an error message, or the export file (secret-looking
/// keys are redacted recursively).

enum AccountDataError {
  gateBlocked,
  reauthFailed,
  identityMismatch,
  deleteUnavailable,
  syncIncomplete,
  remoteFailed,
  exportFailed,
}

class AccountDataException implements Exception {
  const AccountDataException(this.code, {this.block});

  final AccountDataError code;
  final SyncGateBlock? block;

  /// Safe to show: never carries a password, token, email or payload.
  String get message => switch (code) {
    AccountDataError.gateBlocked => switch (block) {
      SyncGateBlock.kidsProfile =>
        'Account data actions are not available on a Kids profile.',
      SyncGateBlock.incognito =>
        'Turn off incognito mode to manage account data.',
      SyncGateBlock.identityNotLoaded =>
        'Your profile is still loading. Try again in a moment.',
      SyncGateBlock.guest =>
        'Account data actions are not available for guest data.',
      _ => 'Sign in to manage account data.',
    },
    AccountDataError.reauthFailed =>
      'Password confirmation failed. Your account was not deleted.',
    AccountDataError.identityMismatch =>
      'That password belongs to a different account. '
          'Your account was not deleted.',
    AccountDataError.deleteUnavailable =>
      'Account deletion is not available on the server yet. '
          'Nothing was deleted.',
    AccountDataError.syncIncomplete =>
      'Your synced data could not be fully removed yet. '
          'Check your connection and try again; your account '
          'was not deleted.',
    AccountDataError.remoteFailed =>
      'The server could not finish deleting your account. '
          'Try again; nothing else was changed.',
    AccountDataError.exportFailed =>
      'Your data export could not be created. Try again.',
  };

  @override
  String toString() => 'AccountDataException(${code.name})';
}

/// The signed-in account as the export/deletion flow needs it.
typedef AccountIdentity = ({
  String id,
  String email,
  String name,
  String? avatarPath,
});

/// Remote (Supabase) seam. Implementations must never log the
/// password or any token.
abstract interface class AccountRemote {
  /// Re-authenticates with [password]; returns the user id the
  /// password actually belongs to, or null when it was refused.
  Future<String?> reauthenticate({
    required String email,
    required String password,
  });

  /// True only when the server-side delete function exists and
  /// accepts this session (dry run: deletes nothing).
  Future<bool> preflightDelete();

  /// Deletes the `profiles` row and avatar objects for [userId].
  Future<void> deleteProfileData(String userId);

  /// Deletes the auth user itself (server RPC, own account only).
  Future<void> deleteAuthUser();
}

/// One sync item as export/tombstone planning sees it.
class AccountSyncItem {
  const AccountSyncItem({
    required this.collection,
    required this.itemId,
    required this.deleted,
    this.payload,
    this.version = 0,
  });

  final String collection;
  final String itemId;
  final bool deleted;
  final Map<String, dynamic>? payload;
  final int version;
}

typedef AccountSyncFlush = ({
  int pending,
  int conflicts,
  String? errorCode,
});

/// Sync-engine seam: the existing C5 engine, nothing new.
abstract interface class AccountSyncSink {
  /// Push + pull so the mirror reflects the server before planning.
  Future<AccountSyncFlush> refresh();

  /// Effective items (mirror + queue + conflicts) of every
  /// collection, tombstones included.
  Future<List<AccountSyncItem>> items();

  /// Queues a tombstone for one item (no payload on the wire).
  Future<void> enqueueTombstone(String collection, String itemId);

  /// Resolves conflicts whose local side is now a tombstone by
  /// keeping the local side: account deletion is the explicit
  /// owner resolution those conflicts were waiting for.
  Future<void> resolveTombstoneConflicts();

  /// Pushes the queue; reports what is still outstanding.
  Future<AccountSyncFlush> flush();

  /// Drops this account's local sync state after deletion.
  Future<void> clearLocal();
}

class AccountExport {
  const AccountExport({
    required this.payload,
    required this.json,
    required this.fileName,
    required this.sha256,
    required this.counts,
    required this.syncRefreshed,
  });

  final Map<String, dynamic> payload;
  final String json;
  final String fileName;

  /// SHA-256 of the export content (everything except `manifest`),
  /// also embedded as `manifest.sha256` for verification.
  final String sha256;
  final Map<String, int> counts;

  /// False when the pre-export sync could not run (offline): the
  /// export then holds local + last-mirrored data and says so.
  final bool syncRefreshed;
}

class AccountDeletionResult {
  const AccountDeletionResult({required this.tombstoned});

  /// Live sync items tombstoned and flushed before deletion.
  final int tombstoned;
}

class AccountDataService {
  AccountDataService({
    required SyncGateState Function() gate,
    required AccountIdentity? Function() account,
    required List<Map<String, dynamic>> Function() profiles,
    required Future<Map<String, dynamic>> Function() backupPayload,
    required AccountRemote remote,
    required AccountSyncSink sync,
    required Future<void> Function() onDeletedLocal,
    Clock? clock,
  }) : _gate = gate,
       _account = account,
       _profiles = profiles,
       _backupPayload = backupPayload,
       _remote = remote,
       _sync = sync,
       _onDeletedLocal = onDeletedLocal,
       _clock = clock ?? const SystemClock();

  final SyncGateState Function() _gate;
  final AccountIdentity? Function() _account;
  final List<Map<String, dynamic>> Function() _profiles;
  final Future<Map<String, dynamic>> Function() _backupPayload;
  final AccountRemote _remote;
  final AccountSyncSink _sync;
  final Future<void> Function() _onDeletedLocal;
  final Clock _clock;

  AccountIdentity _requireAllowed() {
    final block = _gate().block;
    if (block != null) {
      throw AccountDataException(
        AccountDataError.gateBlocked,
        block: block,
      );
    }
    final account = _account();
    if (account == null || account.id.isEmpty) {
      throw const AccountDataException(
        AccountDataError.gateBlocked,
        block: SyncGateBlock.signInRequired,
      );
    }
    // The gate and the identity must name the same account; a
    // mid-switch mismatch is treated as identity not loaded.
    if (_gate().userId != account.id) {
      throw const AccountDataException(
        AccountDataError.gateBlocked,
        block: SyncGateBlock.identityNotLoaded,
      );
    }
    return account;
  }

  /// Builds the full export: account, viewer profiles, every backup
  /// bundle, and every sync collection (live payloads plus the
  /// tombstone list), with secret-looking keys redacted.
  Future<AccountExport> exportAll() async {
    final account = _requireAllowed();
    var syncRefreshed = true;
    try {
      final flush = await _sync.refresh();
      syncRefreshed = flush.errorCode == null;
    } catch (_) {
      // Offline export is still the user's data; the manifest
      // records that the sync snapshot may be stale.
      syncRefreshed = false;
    }
    _requireAllowed();

    final List<AccountSyncItem> items;
    final Map<String, dynamic> backup;
    try {
      items = await _sync.items();
      backup = await _backupPayload();
    } on AccountDataException {
      rethrow;
    } catch (_) {
      throw const AccountDataException(AccountDataError.exportFailed);
    }

    var redacted = 0;
    Object? redact(Object? value) {
      if (value is Map) {
        final out = <String, dynamic>{};
        for (final entry in value.entries) {
          final key = '${entry.key}';
          if (_isSecretKey(key)) {
            redacted++;
            out[key] = '[redacted]';
          } else {
            out[key] = redact(entry.value);
          }
        }
        return out;
      }
      if (value is List) return [for (final v in value) redact(v)];
      if (value is String) {
        final scrubbed = _scrubUrlSecrets(value);
        if (scrubbed != value) redacted++;
        return scrubbed;
      }
      return value;
    }

    final collections = <String, dynamic>{};
    var liveItems = 0;
    var tombstones = 0;
    for (final collection in kSyncCollections) {
      final rows = [
        for (final item in items)
          if (item.collection == collection) item,
      ]..sort((a, b) => a.itemId.compareTo(b.itemId));
      collections[collection] = [
        for (final item in rows)
          {
            'itemId': item.itemId,
            'deleted': item.deleted,
            'version': item.version,
            if (!item.deleted) 'payload': redact(item.payload),
          },
      ];
      liveItems += rows.where((i) => !i.deleted).length;
      tombstones += rows.where((i) => i.deleted).length;
    }

    final profiles = _profiles();
    final now = _clock.now().toUtc();
    final content = <String, dynamic>{
      'app': 'hutatsu',
      'kind': 'account-export',
      'version': 1,
      'exportedAt': now.toIso8601String(),
      'account': {
        'id': account.id,
        'email': account.email,
        'name': account.name,
        'avatarPath': account.avatarPath,
      },
      'profiles': redact(profiles),
      'backup': redact(backup),
      'sync': {'collections': collections},
    };
    final counts = <String, int>{
      'profiles': profiles.length,
      'syncLiveItems': liveItems,
      'syncTombstones': tombstones,
      'redactedValues': redacted,
    };
    final checksum = sha256
        .convert(utf8.encode(jsonEncode(content)))
        .toString();
    final payload = <String, dynamic>{
      ...content,
      'manifest': {
        'counts': counts,
        'syncRefreshed': syncRefreshed,
        'sha256': checksum,
      },
    };
    return AccountExport(
      payload: payload,
      json: jsonEncode(payload),
      fileName: accountExportFileName(now),
      sha256: checksum,
      counts: counts,
      syncRefreshed: syncRefreshed,
    );
  }

  /// Deletes the account in an order that can always be retried:
  /// re-auth, server preflight, tombstone + flush every synced
  /// item, profile/avatar data, the auth user, then local state.
  /// Any failure before the auth user is gone leaves the account
  /// intact and the flow safe to run again (tombstones are
  /// idempotent).
  Future<AccountDeletionResult> deleteAccount({
    required String password,
  }) async {
    final account = _requireAllowed();
    if (password.isEmpty || account.email.isEmpty) {
      throw const AccountDataException(AccountDataError.reauthFailed);
    }
    final reauthedId = await _remote.reauthenticate(
      email: account.email,
      password: password,
    );
    if (reauthedId == null) {
      throw const AccountDataException(AccountDataError.reauthFailed);
    }
    if (reauthedId != account.id) {
      throw const AccountDataException(
        AccountDataError.identityMismatch,
      );
    }
    // Mode may have flipped while the password was checked.
    _requireAllowed();

    final bool ready;
    try {
      ready = await _remote.preflightDelete();
    } catch (_) {
      throw const AccountDataException(
        AccountDataError.deleteUnavailable,
      );
    }
    if (!ready) {
      throw const AccountDataException(
        AccountDataError.deleteUnavailable,
      );
    }

    // Pull first: tombstoning only what this device happens to
    // mirror would leave server items alive under a deleted
    // account. A failed refresh aborts before any tombstone.
    final AccountSyncFlush refreshed;
    try {
      refreshed = await _sync.refresh();
    } catch (_) {
      throw const AccountDataException(
        AccountDataError.syncIncomplete,
      );
    }
    if (refreshed.errorCode != null) {
      throw const AccountDataException(
        AccountDataError.syncIncomplete,
      );
    }
    _requireAllowed();

    final List<AccountSyncItem> items;
    try {
      items = await _sync.items();
    } catch (_) {
      throw const AccountDataException(
        AccountDataError.syncIncomplete,
      );
    }
    var tombstoned = 0;
    try {
      for (final item in items) {
        if (item.deleted) continue;
        await _sync.enqueueTombstone(item.collection, item.itemId);
        tombstoned++;
      }
      await _sync.resolveTombstoneConflicts();
    } catch (_) {
      throw const AccountDataException(
        AccountDataError.syncIncomplete,
      );
    }
    final flushed = await _sync.flush();
    if (flushed.pending != 0 ||
        flushed.conflicts != 0 ||
        flushed.errorCode != null) {
      throw const AccountDataException(
        AccountDataError.syncIncomplete,
      );
    }
    _requireAllowed();

    try {
      await _remote.deleteProfileData(account.id);
      await _remote.deleteAuthUser();
    } on AccountDataException {
      rethrow;
    } catch (_) {
      throw const AccountDataException(AccountDataError.remoteFailed);
    }

    // The account is gone; local cleanup is best-effort so a stale
    // cache can never turn a completed deletion into a reported
    // failure (the dead session signs out on next validation).
    try {
      await _sync.clearLocal();
    } catch (_) {}
    try {
      await _onDeletedLocal();
    } catch (_) {}
    return AccountDeletionResult(tombstoned: tombstoned);
  }

  static bool _isSecretKey(String key) {
    final normalized = key.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    const needles = [
      'password',
      'passwd',
      'secret',
      'token',
      'apikey',
      'authorization',
      'credential',
      'privatekey',
      'sessionkey',
      'accesskey',
      'refreshtoken',
    ];
    return needles.any(normalized.contains);
  }

  /// Strips credentials embedded in a URL string (userinfo and
  /// secret-looking query parameters), which key-based redaction
  /// cannot see. Non-URL strings pass through untouched.
  static String _scrubUrlSecrets(String value) {
    if (!value.startsWith('http://') &&
        !value.startsWith('https://')) {
      return value;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return value;
    final query = <String, String>{};
    var changed = uri.userInfo.isNotEmpty;
    for (final entry in uri.queryParameters.entries) {
      if (_isSecretKey(entry.key)) {
        query[entry.key] = '[redacted]';
        changed = true;
      } else {
        query[entry.key] = entry.value;
      }
    }
    if (!changed) return value;
    return uri
        .replace(userInfo: '', queryParameters: query)
        .toString();
  }
}

/// `hutatsu-account-export-20261219-1416.json` (UTC).
String accountExportFileName(DateTime nowUtc) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'hutatsu-account-export-${nowUtc.year}${two(nowUtc.month)}'
      '${two(nowUtc.day)}-${two(nowUtc.hour)}${two(nowUtc.minute)}.json';
}
