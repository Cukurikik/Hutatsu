import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/migration_gate/migration_apply_policy.dart';

const sumA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const sumB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const sumC =
    'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';

MigrationDescriptor mig(
  String id, {
  MigrationKind kind = MigrationKind.schema,
  String checksum = sumA,
  bool destructive = false,
  bool reversible = true,
  String? secretName,
  String? scheduleName,
}) => MigrationDescriptor(
  id: id,
  kind: kind,
  checksumSha256: checksum,
  destructive: destructive,
  reversible: reversible,
  secretName: secretName,
  scheduleName: scheduleName,
);

MigrationApplyEvidence fullEvidence(
  List<MigrationDescriptor> plan, {
  bool rls = true,
  bool destructiveAck = true,
}) => MigrationApplyEvidence(
  ownerApprovalFingerprint: migrationPlanFingerprint(plan),
  backupId: 'backup-20261220',
  backupAge: const Duration(hours: 2),
  restoreDrillVerified: true,
  dryRunFingerprint: migrationPlanFingerprint(plan),
  dryRunAge: const Duration(days: 1),
  rlsPolicyTestsPassed: rls,
  destructiveAcknowledged: destructiveAck,
);

void main() {
  group('wire and formats fail closed', () {
    test('unknown kind rejected', () {
      expect(migrationKindFromWire('schema'), MigrationKind.schema);
      expect(migrationKindFromWire('dropEverything'), isNull);
      expect(migrationKindFromWire(''), isNull);
    });

    test('id and checksum shapes', () {
      expect(isValidMigrationId('20261220000000_add_index'), isTrue);
      expect(isValidMigrationId('0001_schema'), isTrue);
      expect(isValidMigrationId('Add Index'), isFalse);
      expect(isValidMigrationId('add_index'), isFalse);
      expect(isValidChecksum(sumA), isTrue);
      expect(isValidChecksum('xyz'), isFalse);
      expect(isValidChecksum(sumA.toUpperCase()), isFalse);
    });
  });

  group('gate closed by default', () {
    final plan = [mig('20261220000000_add_index', kind: MigrationKind.dbIndex)];

    test('no evidence at all blocks with every reason', () {
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: const MigrationApplyEvidence(),
      );
      expect(v.mayApply, isFalse);
      expect(v.pending, isEmpty);
      expect(
        v.blockReasons,
        containsAll([
          MigrationBlockReason.ownerApprovalMissing,
          MigrationBlockReason.backupMissing,
          MigrationBlockReason.restoreDrillUnverified,
          MigrationBlockReason.dryRunMissing,
        ]),
      );
    });

    test('full evidence opens exactly the pending set', () {
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(plan),
      );
      expect(v.mayApply, isTrue);
      expect(v.pending.map((m) => m.id), ['20261220000000_add_index']);
    });

    test('approval for a different fingerprint blocks', () {
      final other = [mig('20261220000000_add_index', checksum: sumB)];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(other),
      );
      expect(v.mayApply, isFalse);
      expect(
        v.blockReasons,
        contains(MigrationBlockReason.ownerApprovalMismatch),
      );
    });

    test('stale backup and stale dry-run block', () {
      final fp = migrationPlanFingerprint(plan);
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: MigrationApplyEvidence(
          ownerApprovalFingerprint: fp,
          backupId: 'backup-old',
          backupAge: const Duration(hours: 25),
          restoreDrillVerified: true,
          dryRunFingerprint: fp,
          dryRunAge: const Duration(days: 8),
        ),
      );
      expect(
        v.blockReasons,
        containsAll([
          MigrationBlockReason.backupStale,
          MigrationBlockReason.dryRunStale,
        ]),
      );
    });

    test('empty plan blocks', () {
      final v = evaluateMigrationPlan(
        plan: const [],
        alreadyApplied: const {},
        evidence: const MigrationApplyEvidence(),
      );
      expect(v.blockReasons, contains(MigrationBlockReason.emptyPlan));
      expect(v.mayApply, isFalse);
    });
  });

  group('structural validation', () {
    test('duplicate version prefix blocks (real 0003 case)', () {
      final plan = [
        mig('0003_realtime', kind: MigrationKind.realtime),
        mig('0003_storage', kind: MigrationKind.storage, checksum: sumB),
      ];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(plan),
      );
      expect(
        v.blockReasons,
        contains(MigrationBlockReason.duplicateVersion),
      );
      expect(v.mayApply, isFalse);
    });

    test('out-of-order versions block across widths', () {
      final plan = [
        mig('20261220000000_newer'),
        mig('0007_older', checksum: sumB),
      ];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(plan),
      );
      expect(
        v.blockReasons,
        contains(MigrationBlockReason.versionOutOfOrder),
      );
    });

    test('checksum drift against applied blocks', () {
      final plan = [mig('0001_schema', checksum: sumB)];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {'0001_schema': sumA},
        evidence: fullEvidence(plan),
      );
      expect(v.blockReasons, contains(MigrationBlockReason.checksumDrift));
      expect(v.mayApply, isFalse);
    });

    test('already applied with same checksum is a no-op success', () {
      final plan = [mig('0001_schema')];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {'0001_schema': sumA},
        evidence: const MigrationApplyEvidence(),
      );
      expect(v.alreadyApplied, isTrue);
      expect(v.mayApply, isFalse);
      expect(v.blockReasons, isEmpty);
    });

    test('vault secret must be a bare name, never a value', () {
      final valuePlan = [
        mig(
          '20261220000000_vault_key',
          kind: MigrationKind.vault,
          secretName: 'sk_live_1234567890abcdef',
        ),
      ];
      // snake_case-shaped values are indistinguishable from names;
      // URL/JWT-shaped values must be refused.
      final urlPlan = [
        mig(
          '20261220000000_vault_key',
          kind: MigrationKind.vault,
          secretName: 'https://example.invalid/secret',
        ),
      ];
      final missingPlan = [
        mig('20261220000000_vault_key', kind: MigrationKind.vault),
      ];
      expect(
        evaluateMigrationPlan(
          plan: urlPlan,
          alreadyApplied: const {},
          evidence: fullEvidence(urlPlan),
        ).blockReasons,
        contains(MigrationBlockReason.vaultSecretValuePresent),
      );
      expect(
        evaluateMigrationPlan(
          plan: missingPlan,
          alreadyApplied: const {},
          evidence: fullEvidence(missingPlan),
        ).blockReasons,
        contains(MigrationBlockReason.vaultSecretNameMissing),
      );
      expect(
        evaluateMigrationPlan(
          plan: valuePlan,
          alreadyApplied: const {},
          evidence: fullEvidence(valuePlan),
        ).mayApply,
        isTrue,
      );
    });

    test('cron needs a schedule name', () {
      final plan = [mig('20261220000000_cleanup', kind: MigrationKind.cron)];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(plan),
      );
      expect(
        v.blockReasons,
        contains(MigrationBlockReason.cronScheduleMissing),
      );
    });

    test('rls plan needs policy test evidence', () {
      final plan = [
        mig('20261220000000_rls_tighten', kind: MigrationKind.rowLevelSecurity),
      ];
      final v = evaluateMigrationPlan(
        plan: plan,
        alreadyApplied: const {},
        evidence: fullEvidence(plan, rls: false),
      );
      expect(
        v.blockReasons,
        contains(MigrationBlockReason.rlsPolicyTestsMissing),
      );
    });

    test('destructive needs acknowledgement; irreversible destructive '
        'always blocks', () {
      final ackPlan = [mig('20261220000000_drop_old', destructive: true)];
      expect(
        evaluateMigrationPlan(
          plan: ackPlan,
          alreadyApplied: const {},
          evidence: fullEvidence(ackPlan, destructiveAck: false),
        ).blockReasons,
        contains(MigrationBlockReason.destructiveUnacknowledged),
      );
      final irreversible = [
        mig(
          '20261220000000_drop_old',
          destructive: true,
          reversible: false,
        ),
      ];
      expect(
        evaluateMigrationPlan(
          plan: irreversible,
          alreadyApplied: const {},
          evidence: fullEvidence(irreversible),
        ).blockReasons,
        contains(MigrationBlockReason.destructiveIrreversible),
      );
    });

    test('fingerprint changes when any descriptor changes', () {
      final a = [mig('0001_schema')];
      final b = [mig('0001_schema', checksum: sumC)];
      expect(
        migrationPlanFingerprint(a),
        isNot(migrationPlanFingerprint(b)),
      );
      expect(migrationPlanFingerprint(a), migrationPlanFingerprint(a));
    });
  });

  group('post-apply outcome', () {
    test('all required probes pass means verified', () {
      final applied = [
        mig('20261220000000_rls_tighten', kind: MigrationKind.rowLevelSecurity),
      ];
      final outcome = evaluateMigrationOutcome(
        applied: applied,
        probeResults: const {
          '20261220000000_rls_tighten': {
            MigrationProbeKind.schemaVersionRecorded: true,
            MigrationProbeKind.rowLevelSecurityEnabled: true,
          },
        },
      );
      expect(outcome, MigrationOutcome.verified);
    });

    test('missing probe counts as failure, reversible rolls back', () {
      final applied = [mig('20261220000000_add_index', kind: MigrationKind.dbIndex)];
      final outcome = evaluateMigrationOutcome(
        applied: applied,
        probeResults: const {
          '20261220000000_add_index': {
            MigrationProbeKind.schemaVersionRecorded: true,
          },
        },
      );
      expect(outcome, MigrationOutcome.rollbackRequired);
    });

    test('failed irreversible migration is forward-fix only', () {
      final applied = [
        mig('20261220000000_backfill', kind: MigrationKind.data, reversible: false),
      ];
      final outcome = evaluateMigrationOutcome(
        applied: applied,
        probeResults: const {},
      );
      expect(outcome, MigrationOutcome.forwardFixOnly);
    });
  });
}
