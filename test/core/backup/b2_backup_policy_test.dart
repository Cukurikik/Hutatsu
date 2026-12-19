import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/b2_backup_policy.dart';

const _hash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

B2Destination _destination() => const B2Destination(
      bucket: 'hutatsu-backup',
      prefix: 'supabase/daily',
      keySecretName: 'B2_APPLICATION_KEY',
      encryptionKeyFingerprint: _hash,
    );

B2RunPlanner _openPlanner() => B2RunPlanner(
      gate: const B2BackupGate(open: true),
      registry: B2DestinationRegistry([_destination()]),
    );

B2SnapshotManifest _snapshot(
  String id,
  DateTime at, {
  bool verified = true,
  bool legalHold = false,
  bool encrypted = true,
}) =>
    B2SnapshotManifest(
      snapshotId: id,
      createdAtUtc: at,
      schemaVersion: 3,
      surfaces: const ['supabase:public'],
      byteSize: 1024,
      sha256Hex: _hash,
      encrypted: encrypted,
      verified: verified,
      legalHold: legalHold,
    );

B2RestoreDrillEvidence _drill(DateTime at, {bool passed = true}) =>
    B2RestoreDrillEvidence(
      snapshotId: 'snap',
      completedAtUtc: at,
      targetIsolated: true,
      checksumMatched: passed,
      surfaceRowCounts: const {'supabase:public': 10},
      expectedSurfaceRowCounts: const {'supabase:public': 10},
    );

void main() {
  final now = DateTime.utc(2026, 12, 20, 3);

  group('gate and registry defaults', () {
    test('closed gate refuses even with a destination', () {
      final planner = B2RunPlanner(
        registry: B2DestinationRegistry([_destination()]),
      );
      final d = planner.planRun(
          nowUtc: now, runActive: false, lastRunStartedUtc: null,
          encrypted: true);
      expect(d.refusal, B2Refusal.gateClosed);
    });

    test('empty registry (shipped state) refuses', () {
      const planner = B2RunPlanner(gate: B2BackupGate(open: true));
      final d = planner.planRun(
          nowUtc: now, runActive: false, lastRunStartedUtc: null,
          encrypted: true);
      expect(d.refusal, B2Refusal.noDestination);
    });

    test('invalid destination is not active', () {
      const bad = B2Destination(
        bucket: 'Bad_Bucket!',
        prefix: 'x',
        keySecretName: 'not a secret name',
        encryptionKeyFingerprint: 'xyz',
      );
      expect(const B2DestinationRegistry([bad]).active, isNull);
      expect(_destination().isValid, isTrue);
    });

    test('object lock under a week is invalid', () {
      const short = B2Destination(
        bucket: 'hutatsu-backup',
        prefix: 'x',
        keySecretName: 'B2_APPLICATION_KEY',
        encryptionKeyFingerprint: _hash,
        objectLockDays: 3,
      );
      expect(short.isValid, isFalse);
    });
  });

  group('run planner', () {
    test('plaintext refused', () {
      final d = _openPlanner().planRun(
          nowUtc: now, runActive: false, lastRunStartedUtc: null,
          encrypted: false);
      expect(d.refusal, B2Refusal.plaintextRefused);
    });

    test('overlap refused', () {
      final d = _openPlanner().planRun(
          nowUtc: now, runActive: true, lastRunStartedUtc: null,
          encrypted: true);
      expect(d.refusal, B2Refusal.runAlreadyActive);
    });

    test('catch-up inside minimum gap refused, after gap allowed', () {
      final planner = _openPlanner();
      final last = now.subtract(const Duration(hours: 5));
      expect(
        planner
            .planRun(nowUtc: now, runActive: false,
                lastRunStartedUtc: last, encrypted: true)
            .refusal,
        B2Refusal.tooSoonAfterLastRun,
      );
      expect(
        planner
            .planRun(
                nowUtc: now.add(const Duration(hours: 16)),
                runActive: false,
                lastRunStartedUtc: last,
                encrypted: true)
            .allowed,
        isTrue,
      );
    });

    test('attempt beyond cap refused, retry inside gap allowed', () {
      final planner = _openPlanner();
      final last = now.subtract(const Duration(hours: 1));
      expect(
        planner
            .planRun(nowUtc: now, runActive: false,
                lastRunStartedUtc: last, encrypted: true, attempt: 4)
            .allowed,
        isFalse,
      );
      expect(
        planner
            .planRun(nowUtc: now, runActive: false,
                lastRunStartedUtc: last, encrypted: true, attempt: 2)
            .allowed,
        isTrue,
      );
    });

    test('verifyUpload requires exact size and hash', () {
      final planner = _openPlanner();
      final manifest = _snapshot('s1', now);
      expect(
          planner.verifyUpload(manifest,
              uploadedBytes: 1024, uploadedSha256Hex: _hash),
          isNull);
      expect(
          planner.verifyUpload(manifest,
              uploadedBytes: 1023, uploadedSha256Hex: _hash),
          B2Refusal.invalidManifest);
      expect(
          planner.verifyUpload(_snapshot('s2', now, encrypted: false),
              uploadedBytes: 1024, uploadedSha256Hex: _hash),
          B2Refusal.plaintextRefused);
    });
  });

  group('schedule', () {
    test('jitter deterministic and inside first hour', () {
      const schedule = B2SchedulePolicy();
      expect(schedule.jitterMinutes('hutatsu-backup'),
          schedule.jitterMinutes('hutatsu-backup'));
      expect(schedule.jitterMinutes('hutatsu-backup'),
          inInclusiveRange(0, 59));
    });

    test('window wraps midnight', () {
      const schedule =
          B2SchedulePolicy(windowStartHourUtc: 22, windowHours: 4);
      expect(schedule.isInWindow(DateTime.utc(2026, 1, 1, 23)), isTrue);
      expect(schedule.isInWindow(DateTime.utc(2026, 1, 1, 1)), isTrue);
      expect(schedule.isInWindow(DateTime.utc(2026, 1, 1, 12)), isFalse);
    });

    test('backoff grows and caps', () {
      const schedule = B2SchedulePolicy();
      expect(schedule.backoffForAttempt(1), const Duration(minutes: 5));
      expect(schedule.backoffForAttempt(2), const Duration(minutes: 10));
      expect(schedule.backoffForAttempt(9), const Duration(minutes: 120));
    });
  });

  group('retention', () {
    List<B2SnapshotManifest> daily(int days) => [
          for (var i = 0; i < days; i++)
            _snapshot('s$i', now.subtract(Duration(days: i))),
        ];

    test('no drill evidence deletes nothing', () {
      const policy = B2RetentionPolicy();
      expect(policy.deletable(daily(60), nowUtc: now, latestDrill: null),
          isEmpty);
    });

    test('failed or stale drill deletes nothing', () {
      const policy = B2RetentionPolicy();
      expect(
          policy.deletable(daily(60),
              nowUtc: now, latestDrill: _drill(now, passed: false)),
          isEmpty);
      expect(
          policy.deletable(daily(60),
              nowUtc: now,
              latestDrill:
                  _drill(now.subtract(const Duration(days: 40)))),
          isEmpty);
    });

    test('fresh drill allows GFS pruning, newest kept', () {
      const policy = B2RetentionPolicy();
      final gone = policy.deletable(daily(90),
          nowUtc: now, latestDrill: _drill(now));
      expect(gone, isNotEmpty);
      expect(gone.map((s) => s.snapshotId), isNot(contains('s0')));
      // Daily keep: the 7 newest days survive.
      for (var i = 0; i < 7; i++) {
        expect(gone.map((s) => s.snapshotId), isNot(contains('s$i')));
      }
    });

    test('legal hold and last verified are never deleted', () {
      const policy = B2RetentionPolicy(
          keepDaily: 1, keepWeekly: 1, keepMonthly: 1);
      final snapshots = [
        _snapshot('newest', now, verified: false),
        _snapshot('held', now.subtract(const Duration(days: 90)),
            legalHold: true, verified: false),
        _snapshot('last-verified',
            now.subtract(const Duration(days: 120))),
        _snapshot('plain-old', now.subtract(const Duration(days: 150)),
            verified: false),
      ];
      final gone = policy
          .deletable(snapshots, nowUtc: now, latestDrill: _drill(now))
          .map((s) => s.snapshotId);
      expect(gone, contains('plain-old'));
      expect(gone, isNot(contains('held')));
      expect(gone, isNot(contains('last-verified')));
    });
  });

  group('restore drill', () {
    test('production target refused outright', () {
      const planner =
          B2RestoreDrillPlanner(gate: B2BackupGate(open: true));
      final d = planner.planDrill(_snapshot('s1', now),
          targetIsolated: false);
      expect(d.refusal, B2Refusal.restoreTargetNotIsolated);
    });

    test('unverified or plaintext snapshot cannot be drilled', () {
      const planner =
          B2RestoreDrillPlanner(gate: B2BackupGate(open: true));
      expect(
          planner
              .planDrill(_snapshot('s1', now, verified: false),
                  targetIsolated: true)
              .allowed,
          isFalse);
      expect(
          planner
              .planDrill(_snapshot('s2', now, encrypted: false),
                  targetIsolated: true)
              .refusal,
          B2Refusal.plaintextRefused);
      expect(
          planner
              .planDrill(_snapshot('s3', now), targetIsolated: true)
              .allowed,
          isTrue);
    });

    test('evidence passes only on exact counts, isolated, checksum', () {
      expect(_drill(now).passed, isTrue);
      final mismatch = B2RestoreDrillEvidence(
        snapshotId: 's',
        completedAtUtc: now,
        targetIsolated: true,
        checksumMatched: true,
        surfaceRowCounts: {'supabase:public': 9},
        expectedSurfaceRowCounts: {'supabase:public': 10},
      );
      expect(mismatch.passed, isFalse);
    });

    test('audit event carries hash only', () {
      final event = B2AuditEvent(kind: 'run', snapshotId: 'secret-id');
      expect(event.toJson().values.join(), isNot(contains('secret-id')));
      expect(event.snapshotHash.length, 64);
    });
  });
}
