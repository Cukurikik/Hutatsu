/// BE1: production migration-apply gate policy (pure core foundation).
///
/// Several Hutatsu server features (pgmq jobs, catalog FTS, signed
/// backup URLs, realtime broadcast, ...) ship their SQL as repo
/// migrations but must not be applied to the production Supabase
/// project until the owner gives an explicit order through a safe
/// path. This file is that safe path as a policy contract: what a
/// valid apply plan looks like, which evidence must exist before
/// anything may run, how checksum drift is detected, and how
/// post-apply verification decides between "done", "roll back" and
/// "forward-fix only".
///
/// Nothing here talks to a server, holds a credential, or applies
/// anything. The gate is closed by construction:
///
/// * A plan without an owner approval bound to the exact plan
///   fingerprint is blocked, always.
/// * A plan without a fresh backup whose restore was drill-verified,
///   and without a passing dry-run of the same fingerprint, is
///   blocked.
/// * Migration ids, versions and SHA-256 checksums are validated;
///   duplicate ids, duplicate versions, out-of-order versions and
///   checksum drift against already-applied migrations block.
/// * Destructive migrations need reversibility or an explicit
///   destructive acknowledgement on top of the backup evidence.
/// * Post-apply probes are a closed set; a missing or failed
///   required probe never reads as success.
library;

/// Closed set of migration kinds. Adding a kind is a code change
/// with its own evidence requirements below.
enum MigrationKind {
  schema,
  rowLevelSecurity,
  storage,
  realtime,
  cron,
  vault,
  dbIndex,
  data,
}

/// Wire parsing fails closed on unknown kinds.
MigrationKind? migrationKindFromWire(String wire) {
  for (final kind in MigrationKind.values) {
    if (kind.name == wire) return kind;
  }
  return null;
}

/// One repo migration as the gate sees it. [id] is the file stem
/// (`<version>_<snake_name>`), [checksumSha256] the hex digest of
/// the file bytes, computed by tooling outside this policy.
class MigrationDescriptor {
  const MigrationDescriptor({
    required this.id,
    required this.kind,
    required this.checksumSha256,
    this.destructive = false,
    this.reversible = true,
    this.secretName,
    this.scheduleName,
  });

  final String id;
  final MigrationKind kind;
  final String checksumSha256;

  /// Drops or rewrites existing data/objects.
  final bool destructive;

  /// A tested down-migration exists.
  final bool reversible;

  /// Vault migrations reference a secret by name only; a value must
  /// never travel inside a plan.
  final String? secretName;

  /// Cron migrations name their schedule so it can be probed.
  final String? scheduleName;

  /// Numeric version prefix before the first underscore, or null
  /// when the id is malformed.
  String? get version {
    final cut = id.indexOf('_');
    if (cut <= 0) return null;
    final head = id.substring(0, cut);
    return RegExp(r'^\d+$').hasMatch(head) ? head : null;
  }
}

final _idPattern = RegExp(r'^\d{4,14}_[a-z][a-z0-9_]{2,63}$');
final _checksumPattern = RegExp(r'^[0-9a-f]{64}$');
final _namePattern = RegExp(r'^[a-z][a-z0-9_]{2,63}$');

bool isValidMigrationId(String id) => _idPattern.hasMatch(id);
bool isValidChecksum(String checksum) => _checksumPattern.hasMatch(checksum);

/// Deterministic plan fingerprint (FNV-1a 64-bit, hex) over the
/// ordered descriptors. Approval and dry-run evidence bind to this
/// value, so changing any migration after approval re-closes the
/// gate. Not a security hash; checksums above carry integrity.
String migrationPlanFingerprint(List<MigrationDescriptor> plan) {
  var hash = 0xcbf29ce484222325;
  void mix(String s) {
    for (final unit in s.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    hash ^= 0x2f;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }

  for (final m in plan) {
    mix(m.id);
    mix(m.kind.name);
    mix(m.checksumSha256);
    mix(m.destructive ? 'destructive' : 'additive');
    mix(m.reversible ? 'reversible' : 'irreversible');
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// Evidence that must exist before a plan may apply. Every field
/// defaults to "absent", and absent evidence blocks.
class MigrationApplyEvidence {
  const MigrationApplyEvidence({
    this.ownerApprovalFingerprint,
    this.backupId,
    this.backupAge,
    this.restoreDrillVerified = false,
    this.dryRunFingerprint,
    this.dryRunAge,
    this.rlsPolicyTestsPassed = false,
    this.destructiveAcknowledged = false,
  });

  /// Fingerprint the owner explicitly approved. Null = no order.
  final String? ownerApprovalFingerprint;

  /// Opaque backup identifier (never a URL or credential).
  final String? backupId;
  final Duration? backupAge;

  /// A restore of that backup was actually drill-verified.
  final bool restoreDrillVerified;

  /// Fingerprint that passed a dry-run against a scratch project.
  final String? dryRunFingerprint;
  final Duration? dryRunAge;

  /// Required when the plan touches row-level security.
  final bool rlsPolicyTestsPassed;

  /// Extra explicit acknowledgement for destructive migrations.
  final bool destructiveAcknowledged;
}

/// Why a plan is blocked. Closed set; UI/log wording maps from
/// these, never from raw server errors.
enum MigrationBlockReason {
  emptyPlan,
  invalidMigrationId,
  invalidChecksum,
  duplicateMigrationId,
  duplicateVersion,
  versionOutOfOrder,
  checksumDrift,
  vaultSecretValuePresent,
  vaultSecretNameMissing,
  cronScheduleMissing,
  ownerApprovalMissing,
  ownerApprovalMismatch,
  backupMissing,
  backupStale,
  restoreDrillUnverified,
  dryRunMissing,
  dryRunMismatch,
  dryRunStale,
  rlsPolicyTestsMissing,
  destructiveUnacknowledged,
  destructiveIrreversible,
}

class MigrationGateVerdict {
  const MigrationGateVerdict({
    required this.pending,
    required this.blockReasons,
    required this.fingerprint,
  });

  /// Migrations not yet applied, in apply order. Empty when blocked
  /// for a structural reason or when everything already applied.
  final List<MigrationDescriptor> pending;

  final List<MigrationBlockReason> blockReasons;
  final String fingerprint;

  bool get mayApply => blockReasons.isEmpty && pending.isNotEmpty;
  bool get alreadyApplied => blockReasons.isEmpty && pending.isEmpty;
}

const maxBackupAge = Duration(hours: 24);
const maxDryRunAge = Duration(days: 7);
const maxPlanSize = 64;

/// Evaluate [plan] against [alreadyApplied] (id -> checksum of
/// migrations the production project reports as applied) and the
/// [evidence]. Pure and deterministic; never throws on bad input.
MigrationGateVerdict evaluateMigrationPlan({
  required List<MigrationDescriptor> plan,
  required Map<String, String> alreadyApplied,
  required MigrationApplyEvidence evidence,
}) {
  final fingerprint = migrationPlanFingerprint(plan);
  final reasons = <MigrationBlockReason>[];
  void block(MigrationBlockReason r) {
    if (!reasons.contains(r)) reasons.add(r);
  }

  if (plan.isEmpty || plan.length > maxPlanSize) {
    block(MigrationBlockReason.emptyPlan);
  }

  final seenIds = <String>{};
  final seenVersions = <String>{};
  String? previousVersion;
  for (final m in plan) {
    if (!isValidMigrationId(m.id)) {
      block(MigrationBlockReason.invalidMigrationId);
    }
    if (!isValidChecksum(m.checksumSha256)) {
      block(MigrationBlockReason.invalidChecksum);
    }
    if (!seenIds.add(m.id)) {
      block(MigrationBlockReason.duplicateMigrationId);
    }
    final version = m.version;
    if (version != null) {
      if (!seenVersions.add(version)) {
        block(MigrationBlockReason.duplicateVersion);
      }
      // Versions compare as zero-padded numeric strings of possibly
      // different widths (0003 vs 20261215000000): compare by
      // length first, then lexically.
      if (previousVersion != null &&
          _compareVersions(version, previousVersion) < 0) {
        block(MigrationBlockReason.versionOutOfOrder);
      }
      previousVersion = version;
    }
    final appliedChecksum = alreadyApplied[m.id];
    if (appliedChecksum != null && appliedChecksum != m.checksumSha256) {
      block(MigrationBlockReason.checksumDrift);
    }
    if (m.kind == MigrationKind.vault) {
      final name = m.secretName;
      if (name == null || name.isEmpty) {
        block(MigrationBlockReason.vaultSecretNameMissing);
      } else if (!_namePattern.hasMatch(name)) {
        // Anything that is not a bare snake_case name (a value, a
        // URL, a JWT-shaped string) must never ride in a plan.
        block(MigrationBlockReason.vaultSecretValuePresent);
      }
    }
    if (m.kind == MigrationKind.cron &&
        (m.scheduleName == null ||
            !_namePattern.hasMatch(m.scheduleName!))) {
      block(MigrationBlockReason.cronScheduleMissing);
    }
    if (m.destructive && !m.reversible) {
      block(MigrationBlockReason.destructiveIrreversible);
    }
  }

  final pending = plan
      .where((m) => !alreadyApplied.containsKey(m.id))
      .toList(growable: false);

  if (pending.isNotEmpty) {
    if (evidence.ownerApprovalFingerprint == null) {
      block(MigrationBlockReason.ownerApprovalMissing);
    } else if (evidence.ownerApprovalFingerprint != fingerprint) {
      block(MigrationBlockReason.ownerApprovalMismatch);
    }
    if (evidence.backupId == null || evidence.backupId!.isEmpty) {
      block(MigrationBlockReason.backupMissing);
    } else if (evidence.backupAge == null ||
        evidence.backupAge! > maxBackupAge ||
        evidence.backupAge!.isNegative) {
      block(MigrationBlockReason.backupStale);
    }
    if (!evidence.restoreDrillVerified) {
      block(MigrationBlockReason.restoreDrillUnverified);
    }
    if (evidence.dryRunFingerprint == null) {
      block(MigrationBlockReason.dryRunMissing);
    } else if (evidence.dryRunFingerprint != fingerprint) {
      block(MigrationBlockReason.dryRunMismatch);
    } else if (evidence.dryRunAge == null ||
        evidence.dryRunAge! > maxDryRunAge ||
        evidence.dryRunAge!.isNegative) {
      block(MigrationBlockReason.dryRunStale);
    }
    if (pending.any((m) => m.kind == MigrationKind.rowLevelSecurity) &&
        !evidence.rlsPolicyTestsPassed) {
      block(MigrationBlockReason.rlsPolicyTestsMissing);
    }
    if (pending.any((m) => m.destructive) &&
        !evidence.destructiveAcknowledged) {
      block(MigrationBlockReason.destructiveUnacknowledged);
    }
  }

  return MigrationGateVerdict(
    pending: reasons.isEmpty ? pending : const [],
    blockReasons: List.unmodifiable(reasons),
    fingerprint: fingerprint,
  );
}

int _compareVersions(String a, String b) {
  final trimmedA = a.replaceFirst(RegExp(r'^0+'), '');
  final trimmedB = b.replaceFirst(RegExp(r'^0+'), '');
  if (trimmedA.length != trimmedB.length) {
    return trimmedA.length.compareTo(trimmedB.length);
  }
  return trimmedA.compareTo(trimmedB);
}

/// Closed set of post-apply verification probes.
enum MigrationProbeKind {
  schemaVersionRecorded,
  rowLevelSecurityEnabled,
  indexExists,
  cronScheduled,
  storageBucketExists,
  realtimePublicationIncludes,
  vaultSecretPresent,
}

/// Probes a migration kind must pass after apply before the round
/// may be called done.
Set<MigrationProbeKind> requiredProbesFor(MigrationKind kind) {
  switch (kind) {
    case MigrationKind.schema:
      return {MigrationProbeKind.schemaVersionRecorded};
    case MigrationKind.rowLevelSecurity:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.rowLevelSecurityEnabled,
      };
    case MigrationKind.storage:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.storageBucketExists,
      };
    case MigrationKind.realtime:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.realtimePublicationIncludes,
      };
    case MigrationKind.cron:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.cronScheduled,
      };
    case MigrationKind.vault:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.vaultSecretPresent,
      };
    case MigrationKind.dbIndex:
      return {
        MigrationProbeKind.schemaVersionRecorded,
        MigrationProbeKind.indexExists,
      };
    case MigrationKind.data:
      return {MigrationProbeKind.schemaVersionRecorded};
  }
}

enum MigrationOutcome { verified, rollbackRequired, forwardFixOnly }

/// Decide the outcome from probe results keyed by migration id.
/// A missing result for a required probe counts as failed, never
/// as passed. Rollback is only offered when every failed migration
/// is reversible; otherwise the honest outcome is forward-fix.
MigrationOutcome evaluateMigrationOutcome({
  required List<MigrationDescriptor> applied,
  required Map<String, Map<MigrationProbeKind, bool>> probeResults,
}) {
  var anyFailure = false;
  var allFailuresReversible = true;
  for (final m in applied) {
    final results = probeResults[m.id] ?? const {};
    for (final probe in requiredProbesFor(m.kind)) {
      if (results[probe] != true) {
        anyFailure = true;
        if (!m.reversible) allFailuresReversible = false;
      }
    }
  }
  if (!anyFailure) return MigrationOutcome.verified;
  return allFailuresReversible
      ? MigrationOutcome.rollbackRequired
      : MigrationOutcome.forwardFixOnly;
}
