import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';

/// In-app account deletion, full data export, and the local
/// tombstone that keeps a deleted account from resurrecting.
///
/// Everything here is fail-closed: incognito mode, an
/// identity that has not loaded for the signed-in
/// account, a session that still owes a reconnect or an MFA
/// challenge — none of them can export or delete. Deletion
/// additionally needs a fresh re-authentication (password, plus
/// a TOTP code when MFA is enabled) and the account email typed
/// back exactly. The server is the authority: until the
/// delete-account Edge Function confirms, nothing local is
/// purged and the account is honestly reported as NOT deleted.

enum AccountDataBlock {
  signedOut,
  identityNotLoaded,
  incognito,
  needsReconnect,
  mfaChallengePending,
  missingIdentity,
}

/// Live viewer/account context, re-read at every step so a
/// profile or identity flip mid-flow stops the flow.
class AccountDataGateContext {
  const AccountDataGateContext({
    required this.signedIn,
    required this.identityLoaded,
    required this.incognito,
    required this.needsReconnect,
    required this.mfaChallengePending,
    required this.accountId,
    required this.email,
  });

  final bool signedIn;
  final bool identityLoaded;
  final bool incognito;
  final bool needsReconnect;
  final bool mfaChallengePending;
  final String? accountId;
  final String? email;
}

/// Null means the gate is open. Order matters only for which
/// reason is reported; every non-null value blocks.
AccountDataBlock? evaluateAccountDataGate(AccountDataGateContext ctx) {
  if (!ctx.signedIn) return AccountDataBlock.signedOut;
  if (ctx.accountId == null ||
      ctx.accountId!.trim().isEmpty ||
      ctx.email == null ||
      ctx.email!.trim().isEmpty) {
    return AccountDataBlock.missingIdentity;
  }
  if (!ctx.identityLoaded) return AccountDataBlock.identityNotLoaded;
  if (ctx.incognito) return AccountDataBlock.incognito;
  if (ctx.needsReconnect) return AccountDataBlock.needsReconnect;
  if (ctx.mfaChallengePending) {
    return AccountDataBlock.mfaChallengePending;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Export sanitisation
// ---------------------------------------------------------------------------

/// Key fragments that never leave the device in an export.
/// Matched on the normalised key (lowercase, non-alphanumerics
/// removed), so `access_token`, `accessToken` and
/// `Access-Token` all hit `accesstoken`.
const List<String> kExportSecretKeyFragments = [
  'password',
  'passwd',
  'secret',
  'token',
  'apikey',
  'authorization',
  'cookie',
  'credential',
  'privatekey',
  'sessionkey',
  'refreshtoken',
  'accesstoken',
  'clientsecret',
  'totp',
  'otpseed',
  'authkey',
  'signingkey',
  'encryptionkey',
  'masterkey',
];

String _normaliseKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool isExportSecretKey(String key) {
  final normalised = _normaliseKey(key);
  return kExportSecretKeyFragments.any(normalised.contains);
}

final RegExp _jwtPattern = RegExp(
  r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}',
);
final RegExp _bearerPattern = RegExp(
  r'bearer\s+[A-Za-z0-9._~+/=-]{8,}',
  caseSensitive: false,
);
final RegExp _secretQueryPattern = RegExp(
  r'([?&](?:token|access_token|refresh_token|api_key|apikey|secret|password|key)=)[^&\s]+',
  caseSensitive: false,
);

/// Scrubs credential-shaped substrings out of a free-text value
/// (a URL with a token query, a pasted bearer header, a JWT).
String scrubExportString(String value) => value
    .replaceAll(_jwtPattern, '[redacted]')
    .replaceAll(_bearerPattern, 'Bearer [redacted]')
    .replaceAllMapped(_secretQueryPattern, (m) => '${m[1]}[redacted]');

class SanitisedExport {
  const SanitisedExport(this.value, this.omittedKeys);
  final Object? value;

  /// Sorted, de-duplicated names of secret keys that were
  /// removed, so the export says what it left out.
  final List<String> omittedKeys;
}

/// Deep-copies [value] dropping every secret-named key and
/// scrubbing credential-shaped strings. Non-JSON values are
/// stringified through [Object.toString] only for num/bool/
/// String/null leaves; anything else becomes its type name so
/// an unexpected object can never leak its fields.
SanitisedExport sanitiseExportValue(Object? value, {int depth = 0}) {
  final omitted = <String>{};
  Object? walk(Object? v, int d) {
    if (d > 12) return '[truncated: nesting too deep]';
    if (v == null || v is num || v is bool) return v;
    if (v is String) return scrubExportString(v);
    if (v is Map) {
      final out = <String, Object?>{};
      for (final entry in v.entries) {
        final key = entry.key.toString();
        if (isExportSecretKey(key)) {
          omitted.add(key);
          continue;
        }
        out[key] = walk(entry.value, d + 1);
      }
      return out;
    }
    if (v is Iterable) {
      return [for (final item in v) walk(item, d + 1)];
    }
    return '[omitted: ${v.runtimeType}]';
  }

  final result = walk(value, depth);
  return SanitisedExport(result, omitted.toList()..sort());
}

/// Builds the export envelope. [sections] is the caller's
/// collected account data (profiles, library, history,
/// settings, …); every section is sanitised here, so a caller
/// that accidentally includes a token cannot leak it.
Map<String, Object?> buildAccountExport({
  required String accountId,
  required String email,
  required Map<String, Object?> sections,
  required DateTime exportedAt,
}) {
  final omitted = <String>{};
  final cleanSections = <String, Object?>{};
  for (final entry in sections.entries) {
    if (isExportSecretKey(entry.key)) {
      omitted.add(entry.key);
      continue;
    }
    final clean = sanitiseExportValue(entry.value);
    omitted.addAll(clean.omittedKeys);
    cleanSections[entry.key] = clean.value;
  }
  return {
    'format': 'hutatsu-account-export',
    'version': 1,
    'exported_at': exportedAt.toUtc().toIso8601String(),
    'account': {'id': accountId, 'email': email},
    'sections': cleanSections,
    'omitted_secret_keys': omitted.toList()..sort(),
    'note':
        'Passwords, tokens and secrets are never included in '
        'this export.',
  };
}

// ---------------------------------------------------------------------------
// Deletion confirmation + fresh re-auth
// ---------------------------------------------------------------------------

enum DeletionConfirmationFailure {
  emailMismatch,
  passwordMissing,
  mfaCodeMissing,
  mfaCodeMalformed,
}

bool isWellFormedMfaCode(String raw) =>
    RegExp(r'^\d{6}$').hasMatch(raw.replaceAll(RegExp(r'\s'), ''));

/// The explicit confirmation: the account email typed back,
/// a password present for the fresh re-auth, and a well-formed
/// TOTP code when MFA is enabled on the account.
DeletionConfirmationFailure? validateDeletionConfirmation({
  required String accountEmail,
  required String typedEmail,
  required String password,
  required bool mfaEnabled,
  required String? mfaCode,
}) {
  if (typedEmail.trim().toLowerCase() !=
      accountEmail.trim().toLowerCase()) {
    return DeletionConfirmationFailure.emailMismatch;
  }
  if (password.isEmpty) {
    return DeletionConfirmationFailure.passwordMissing;
  }
  if (mfaEnabled) {
    if (mfaCode == null || mfaCode.trim().isEmpty) {
      return DeletionConfirmationFailure.mfaCodeMissing;
    }
    if (!isWellFormedMfaCode(mfaCode)) {
      return DeletionConfirmationFailure.mfaCodeMalformed;
    }
  }
  return null;
}

/// Proof that re-authentication just succeeded for one exact
/// account. Deletion refuses a stale or foreign proof.
class ReauthProof {
  const ReauthProof({
    required this.accountId,
    required this.verifiedAt,
    required this.usedMfa,
  });

  static const Duration maxAge = Duration(minutes: 5);

  final String accountId;
  final DateTime verifiedAt;
  final bool usedMfa;

  bool isFreshFor(String expectedAccountId, DateTime now) =>
      accountId == expectedAccountId &&
      !verifiedAt.isAfter(now.add(const Duration(seconds: 30))) &&
      now.difference(verifiedAt) <= maxAge;
}

// ---------------------------------------------------------------------------
// Tombstone
// ---------------------------------------------------------------------------

/// Hash of a deleted account id. The raw id/email of a deleted
/// account is not kept on the device; the hash is enough to
/// recognise (and refuse) the same identity if a stale session
/// or a queued sync tries to bring it back.
String accountTombstoneHash(String accountId) => sha256
    .convert(utf8.encode('hutatsu-account-tombstone:$accountId'))
    .toString();

class AccountTombstone {
  const AccountTombstone({required this.accountHash, required this.deletedAt});

  final String accountHash;
  final DateTime deletedAt;

  Map<String, Object?> toJson() => {
    'account_hash': accountHash,
    'deleted_at': deletedAt.toUtc().toIso8601String(),
  };

  static AccountTombstone? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final hash = raw['account_hash'];
    final at = raw['deleted_at'];
    if (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      return null;
    }
    if (at is! String) return null;
    final parsed = DateTime.tryParse(at);
    if (parsed == null) return null;
    return AccountTombstone(accountHash: hash, deletedAt: parsed);
  }
}

/// Fail-closed view of the tombstone box (siklus192).
/// When the box is already open with a foreign value type,
/// reads default to no tombstone and writes are zero-write,
/// so a damaged or foreign box degrades instead of
/// throwing. Gate checks above this layer are untouched.
class _TombstoneBox {
  const _TombstoneBox(this._raw);
  final Box _raw;
  static _TombstoneBox of<T>(Box<T> box) => _TombstoneBox(box);
  int length() => _raw.length;
  Iterable<dynamic> values() => _raw.values;
  dynamic get(dynamic key) => _raw.get(key);
  Future<void> put(dynamic key, dynamic value) => _raw.put(key, value);
  Future<void> delete(dynamic key) => _raw.delete(key);
}

/// Persistent local tombstones (Hive). Survives logout purge:
/// it lives in its own box that no account wipe clears.
class AccountTombstoneStore {
  AccountTombstoneStore([Box<dynamic>? box]) : _boxOverride = box;

  static const String boxName = 'account_tombstones';
  static const int maxTombstones = 1000;

  final Box<dynamic>? _boxOverride;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// Whitelist adapter: a box already open as dynamic,
  /// Object? or Object (another path opened it first) stays
  /// readable/writable; a foreign-typed or closed box is
  /// fail-closed (null here) instead of `Hive.box`
  /// throwing into isTombstoned/all/record. A foreign box
  /// is never touched, reopened or quarantined.
  _TombstoneBox? get _boxOrNull {
    final override = _boxOverride;
    if (override != null) {
      return override.isOpen ? _TombstoneBox.of(override) : null;
    }
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_TombstoneBox Function()>[
      () => _TombstoneBox.of(Hive.box<dynamic>(boxName)),
      () => _TombstoneBox.of(Hive.box<Object?>(boxName)),
      () => _TombstoneBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  bool isTombstoned(String accountId) {
    final box = _boxOrNull;
    if (box == null) return false;
    final hash = accountTombstoneHash(accountId);
    // A mistyped/corrupt entry under the hash is not a
    // tombstone: only a valid record for this hash counts.
    return AccountTombstone.fromJson(box.get(hash))?.accountHash ==
        hash;
  }

  List<AccountTombstone> get all {
    final box = _boxOrNull;
    if (box == null) return const [];
    return [
      for (final raw in box.values()) ?AccountTombstone.fromJson(raw),
    ];
  }

  Future<void> record(String accountId, DateTime deletedAt) async {
    var box = _boxOrNull;
    if (box == null) {
      // Closed box: reopen as init() would. Foreign-typed
      // open box: isBoxOpen stays true, adapter stays null,
      // zero-write below.
      if (_boxOverride != null || Hive.isBoxOpen(boxName)) return;
      await init();
      box = _boxOrNull;
      if (box == null) return;
    }
    final tombstone = AccountTombstone(
      accountHash: accountTombstoneHash(accountId),
      deletedAt: deletedAt,
    );
    await box.put(tombstone.accountHash, tombstone.toJson());
    if (box.length() > maxTombstones) {
      final sorted = all
        ..sort((a, b) => a.deletedAt.compareTo(b.deletedAt));
      for (final old in sorted.take(box.length() - maxTombstones)) {
        await box.delete(old.accountHash);
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Orchestration
// ---------------------------------------------------------------------------

class ServerDeletionResult {
  const ServerDeletionResult.ok() : ok = true, errorCode = null;
  const ServerDeletionResult.failed(this.errorCode) : ok = false;

  final bool ok;

  /// Machine-readable, secret-free failure code from the
  /// server (or `server_unavailable` when the delete-account
  /// function cannot be reached / is not deployed yet).
  final String? errorCode;
}

enum AccountExportFailure { gateBlocked, collectFailed }

class AccountExportResult {
  const AccountExportResult.ok(this.json)
    : failure = null,
      block = null;
  const AccountExportResult.failed(this.failure, {this.block})
    : json = null;

  final String? json;
  final AccountExportFailure? failure;
  final AccountDataBlock? block;
  bool get ok => json != null;
}

enum AccountDeletionFailure {
  gateBlocked,
  confirmationInvalid,
  mfaStatusUnknown,
  reauthFailed,
  identityChanged,
  serverFailed,
}

class AccountDeletionResult {
  const AccountDeletionResult({
    required this.deleted,
    this.failure,
    this.block,
    this.confirmationFailure,
    this.serverErrorCode,
    this.purgeFailures = const [],
    this.tombstoneRecorded = false,
  });

  /// True only when the server confirmed the deletion. A
  /// server failure always leaves this false and local data
  /// untouched — never claim a clean delete that did not happen.
  final bool deleted;
  final AccountDeletionFailure? failure;
  final AccountDataBlock? block;
  final DeletionConfirmationFailure? confirmationFailure;
  final String? serverErrorCode;

  /// Local purge steps that failed AFTER the server confirmed.
  /// Non-empty means: account deleted, this device may still
  /// hold leftovers until the next sign-out wipe.
  final List<String> purgeFailures;
  final bool tombstoneRecorded;
}

/// Ports are injected so the whole flow is testable without a
/// network, a session, or a real account.
class AccountDataService {
  AccountDataService({
    required AccountDataGateContext Function() gateContext,
    required Future<Map<String, Object?>> Function() collectExportSections,
    required Future<bool?> Function() mfaEnabled,
    required Future<bool> Function(String password, String? mfaCode)
    reauthenticate,
    required Future<ServerDeletionResult> Function(String confirmEmail)
    requestServerDeletion,
    required Future<void> Function(String accountId) recordTombstone,
    required Future<List<String>> Function() purgeLocal,
    required Future<void> Function() signOut,
    DateTime Function()? clock,
  }) : _gateContext = gateContext,
       _collectExportSections = collectExportSections,
       _mfaEnabled = mfaEnabled,
       _reauthenticate = reauthenticate,
       _requestServerDeletion = requestServerDeletion,
       _recordTombstone = recordTombstone,
       _purgeLocal = purgeLocal,
       _signOut = signOut,
       _clock = clock ?? DateTime.now;

  final AccountDataGateContext Function() _gateContext;
  final Future<Map<String, Object?>> Function() _collectExportSections;

  /// Null = status unknown; deletion fails closed on unknown
  /// rather than guessing MFA is off.
  final Future<bool?> Function() _mfaEnabled;
  final Future<bool> Function(String password, String? mfaCode)
  _reauthenticate;
  final Future<ServerDeletionResult> Function(String confirmEmail)
  _requestServerDeletion;
  final Future<void> Function(String accountId) _recordTombstone;
  final Future<List<String>> Function() _purgeLocal;
  final Future<void> Function() _signOut;
  final DateTime Function() _clock;

  Future<AccountExportResult> exportData() async {
    final ctx = _gateContext();
    final block = evaluateAccountDataGate(ctx);
    if (block != null) {
      return AccountExportResult.failed(
        AccountExportFailure.gateBlocked,
        block: block,
      );
    }
    final Map<String, Object?> sections;
    try {
      sections = await _collectExportSections();
    } catch (_) {
      return const AccountExportResult.failed(
        AccountExportFailure.collectFailed,
      );
    }
    // Identity flip while collecting: the sections may belong
    // to another account now. Refuse rather than export them
    // under the wrong name.
    final after = _gateContext();
    if (after.accountId != ctx.accountId ||
        evaluateAccountDataGate(after) != null) {
      return const AccountExportResult.failed(
        AccountExportFailure.gateBlocked,
        block: AccountDataBlock.identityNotLoaded,
      );
    }
    final envelope = buildAccountExport(
      accountId: ctx.accountId!,
      email: ctx.email!,
      sections: sections,
      exportedAt: _clock(),
    );
    return AccountExportResult.ok(
      const JsonEncoder.withIndent('  ').convert(envelope),
    );
  }

  Future<AccountDeletionResult> deleteAccount({
    required String password,
    required String typedEmail,
    String? mfaCode,
  }) async {
    final ctx = _gateContext();
    final block = evaluateAccountDataGate(ctx);
    if (block != null) {
      return AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.gateBlocked,
        block: block,
      );
    }
    final mfa = await _mfaEnabled();
    if (mfa == null) {
      return const AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.mfaStatusUnknown,
      );
    }
    final confirmation = validateDeletionConfirmation(
      accountEmail: ctx.email!,
      typedEmail: typedEmail,
      password: password,
      mfaEnabled: mfa,
      mfaCode: mfaCode,
    );
    if (confirmation != null) {
      return AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.confirmationInvalid,
        confirmationFailure: confirmation,
      );
    }

    final reauthed = await _reauthenticate(
      password,
      mfa ? mfaCode : null,
    );
    if (!reauthed) {
      return const AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.reauthFailed,
      );
    }
    final proof = ReauthProof(
      accountId: ctx.accountId!,
      verifiedAt: _clock(),
      usedMfa: mfa,
    );

    // Re-read the gate after re-auth: a profile/identity flip
    // (incognito on, another account adopted)
    // stops deletion before anything reaches the server.
    final after = _gateContext();
    if (after.accountId != ctx.accountId ||
        evaluateAccountDataGate(after) != null ||
        !proof.isFreshFor(ctx.accountId!, _clock())) {
      return const AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.identityChanged,
      );
    }

    final server = await _requestServerDeletion(ctx.email!);
    if (!server.ok) {
      // Honest failure: no tombstone, no purge, no sign-out.
      // The account still exists and the user is told so.
      return AccountDeletionResult(
        deleted: false,
        failure: AccountDeletionFailure.serverFailed,
        serverErrorCode: server.errorCode,
      );
    }

    // Server confirmed. Tombstone first, so even if the purge
    // below dies halfway, this identity can never be adopted
    // or synced back on this device.
    var tombstoneRecorded = true;
    try {
      await _recordTombstone(ctx.accountId!);
    } catch (_) {
      tombstoneRecorded = false;
    }
    List<String> purgeFailures;
    try {
      purgeFailures = await _purgeLocal();
    } catch (_) {
      purgeFailures = const ['purge'];
    }
    try {
      await _signOut();
    } catch (_) {
      purgeFailures = [...purgeFailures, 'sign_out'];
    }
    return AccountDeletionResult(
      deleted: true,
      purgeFailures: purgeFailures,
      tombstoneRecorded: tombstoneRecorded,
    );
  }
}
