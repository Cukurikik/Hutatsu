import 'dart:convert';

import 'package:crypto/crypto.dart';

/// BE2 — Scheduled Backblaze B2 backup + restore-drill evidence:
/// PURE policy foundation.
///
/// Nothing here uploads, downloads, schedules, or restores anything.
/// The destination registry is EMPTY by default and the gate is
/// CLOSED: until the owner supplies a B2 application key (owner gate)
/// and an activation round wires a real runner, every run decision
/// is a refusal, so shipping this file changes no behaviour. The
/// existing user-facing backup (`backup_service.dart` and friends)
/// is a different surface and is not duplicated here: this is the
/// operator-side scheduled backup of server data to B2 plus the
/// proof that a restore actually works.
///
/// Rules baked in:
/// * Credentials are referenced by secret NAME only. A key value,
///   bucket URL with embedded credentials, or signed URL can never
///   enter a destination, manifest, or audit event.
/// * Encryption before upload is mandatory; a plaintext snapshot is
///   refused at planning time, not merely warned about.
/// * One run at a time. A missed window catches up at most once;
///   overlapping or back-to-back catch-up runs are refused so a
///   sick scheduler cannot hammer the database or the bucket.
/// * Retention is grandfather-father-son and conservative: the last
///   VERIFIED snapshot is never deleted, a snapshot under legal
///   hold is never deleted, and nothing is deleted while the most
///   recent restore drill is missing, failed, or stale — deleting
///   old backups on the strength of an unproven restore is how
///   backups turn out to be fiction.
/// * A restore drill only ever targets an ISOLATED scratch target,
///   never production. Evidence expires: a drill older than the
///   freshness window proves nothing about today's backups.
/// * Audit events carry only hashes, never table contents, row
///   data, e-mail addresses, or object keys with user identifiers.

/// Owner activation gate. Closed unless explicitly opened by an
/// activation round after the owner supplies the B2 application key.
class B2BackupGate {
  const B2BackupGate({this.open = false});

  final bool open;
}

enum B2Refusal {
  gateClosed,
  noDestination,
  invalidDestination,
  plaintextRefused,
  runAlreadyActive,
  tooSoonAfterLastRun,
  emptySnapshot,
  invalidManifest,
  restoreTargetNotIsolated,
  drillEvidenceStale,
  lastVerifiedProtected,
  legalHold,
  retentionBlockedByDrill,
}

/// A B2 destination the owner has approved. [keySecretName] is the
/// NAME of the secret holding the application key, never its value.
class B2Destination {
  const B2Destination({
    required this.bucket,
    required this.prefix,
    required this.keySecretName,
    required this.encryptionKeyFingerprint,
    this.objectLockDays = 30,
  });

  final String bucket;
  final String prefix;
  final String keySecretName;

  /// SHA-256 hex of the client-side encryption key identity. The
  /// key itself never appears here.
  final String encryptionKeyFingerprint;
  final int objectLockDays;

  static final RegExp _bucketPattern =
      RegExp(r'^[a-z0-9][a-z0-9-]{4,48}[a-z0-9]$');
  static final RegExp _secretNamePattern =
      RegExp(r'^[A-Z][A-Z0-9_]{2,63}$');
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

  bool get isValid =>
      _bucketPattern.hasMatch(bucket) &&
      prefix.isNotEmpty &&
      !prefix.contains('..') &&
      !prefix.startsWith('/') &&
      _secretNamePattern.hasMatch(keySecretName) &&
      _sha256Pattern.hasMatch(encryptionKeyFingerprint) &&
      objectLockDays >= 7;
}

/// Registry of owner-approved destinations. Empty by default: with
/// no destination every run is refused, which is the shipped state
/// until the owner provides the application key.
class B2DestinationRegistry {
  const B2DestinationRegistry([this.destinations = const []]);

  final List<B2Destination> destinations;

  B2Destination? get active =>
      destinations.where((d) => d.isValid).firstOrNull;
}

/// Schedule: one run per day inside a UTC window, with a
/// deterministic jitter derived from the bucket name so fleets do
/// not stampede at the same minute, and a hard minimum gap between
/// runs regardless of what the scheduler asks for.
class B2SchedulePolicy {
  const B2SchedulePolicy({
    this.windowStartHourUtc = 2,
    this.windowHours = 4,
    this.minGap = const Duration(hours: 20),
    this.maxRunDuration = const Duration(hours: 3),
    this.maxAttempts = 3,
  });

  final int windowStartHourUtc;
  final int windowHours;
  final Duration minGap;
  final Duration maxRunDuration;
  final int maxAttempts;

  /// Deterministic jitter in minutes within the first hour of the
  /// window, stable per bucket.
  int jitterMinutes(String bucket) {
    final digest = sha256.convert(utf8.encode(bucket)).bytes;
    return (digest[0] << 8 | digest[1]) % 60;
  }

  bool isInWindow(DateTime nowUtc) {
    final start = windowStartHourUtc % 24;
    final hour = nowUtc.toUtc().hour;
    for (var i = 0; i < windowHours; i++) {
      if (hour == (start + i) % 24) return true;
    }
    return false;
  }

  /// Exponential backoff between attempts, capped. Attempt is
  /// 1-based; attempts beyond [maxAttempts] are refused by the
  /// planner, never silently retried forever.
  Duration backoffForAttempt(int attempt) {
    if (attempt < 1) return Duration.zero;
    final minutes = 5 << (attempt - 1);
    return Duration(minutes: minutes > 120 ? 120 : minutes);
  }
}

/// One planned snapshot. [surfaces] names the data surfaces covered
/// (for example `supabase:public`, `storage:avatars`); row data
/// itself never enters the manifest.
class B2SnapshotManifest {
  const B2SnapshotManifest({
    required this.snapshotId,
    required this.createdAtUtc,
    required this.schemaVersion,
    required this.surfaces,
    required this.byteSize,
    required this.sha256Hex,
    required this.encrypted,
    this.verified = false,
    this.legalHold = false,
  });

  final String snapshotId;
  final DateTime createdAtUtc;
  final int schemaVersion;
  final List<String> surfaces;
  final int byteSize;
  final String sha256Hex;
  final bool encrypted;
  final bool verified;
  final bool legalHold;

  bool get isWellFormed =>
      snapshotId.isNotEmpty &&
      schemaVersion > 0 &&
      surfaces.isNotEmpty &&
      surfaces.every((s) => s.isNotEmpty && !s.contains('@')) &&
      byteSize > 0 &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256Hex);
}

class B2RunDecision {
  const B2RunDecision.allow() : refusal = null;
  const B2RunDecision.refuse(this.refusal);

  final B2Refusal? refusal;
  bool get allowed => refusal == null;
}

/// Decides whether a scheduled run may start. Pure: callers pass
/// the observed state, this returns the verdict.
class B2RunPlanner {
  const B2RunPlanner({
    this.gate = const B2BackupGate(),
    this.registry = const B2DestinationRegistry(),
    this.schedule = const B2SchedulePolicy(),
  });

  final B2BackupGate gate;
  final B2DestinationRegistry registry;
  final B2SchedulePolicy schedule;

  B2RunDecision planRun({
    required DateTime nowUtc,
    required bool runActive,
    required DateTime? lastRunStartedUtc,
    required bool encrypted,
    int attempt = 1,
  }) {
    if (!gate.open) return const B2RunDecision.refuse(B2Refusal.gateClosed);
    final destination = registry.active;
    if (destination == null) {
      return const B2RunDecision.refuse(B2Refusal.noDestination);
    }
    if (!encrypted) {
      return const B2RunDecision.refuse(B2Refusal.plaintextRefused);
    }
    if (runActive) {
      return const B2RunDecision.refuse(B2Refusal.runAlreadyActive);
    }
    if (attempt < 1 || attempt > schedule.maxAttempts) {
      return const B2RunDecision.refuse(B2Refusal.tooSoonAfterLastRun);
    }
    if (lastRunStartedUtc != null &&
        attempt == 1 &&
        nowUtc.difference(lastRunStartedUtc) < schedule.minGap) {
      return const B2RunDecision.refuse(B2Refusal.tooSoonAfterLastRun);
    }
    return const B2RunDecision.allow();
  }

  /// A finished upload only counts once size and hash match the
  /// manifest exactly; anything else stays unverified and therefore
  /// protected from retention deletion as a possible last copy.
  B2Refusal? verifyUpload(
    B2SnapshotManifest manifest, {
    required int uploadedBytes,
    required String uploadedSha256Hex,
  }) {
    if (!manifest.isWellFormed) return B2Refusal.invalidManifest;
    if (!manifest.encrypted) return B2Refusal.plaintextRefused;
    if (uploadedBytes != manifest.byteSize ||
        uploadedSha256Hex != manifest.sha256Hex) {
      return B2Refusal.invalidManifest;
    }
    return null;
  }
}

/// Grandfather-father-son retention with hard protections.
class B2RetentionPolicy {
  const B2RetentionPolicy({
    this.keepDaily = 7,
    this.keepWeekly = 4,
    this.keepMonthly = 6,
    this.drillFreshness = const Duration(days: 35),
  });

  final int keepDaily;
  final int keepWeekly;
  final int keepMonthly;
  final Duration drillFreshness;

  /// Snapshots eligible for deletion, oldest first. Returns an
  /// empty list (deleting nothing) whenever the latest restore
  /// drill is missing, failed, or stale.
  List<B2SnapshotManifest> deletable(
    List<B2SnapshotManifest> snapshots, {
    required DateTime nowUtc,
    required B2RestoreDrillEvidence? latestDrill,
  }) {
    if (latestDrill == null ||
        !latestDrill.passed ||
        nowUtc.difference(latestDrill.completedAtUtc) > drillFreshness) {
      return const [];
    }
    final sorted = [...snapshots]
      ..sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
    final verified = sorted.where((s) => s.verified).toList();
    final lastVerifiedId = verified.firstOrNull?.snapshotId;

    final keep = <String>{};
    // Daily: newest snapshot of each of the last [keepDaily] days.
    final seenDays = <String>{};
    for (final s in sorted) {
      final day = _dayKey(s.createdAtUtc);
      if (seenDays.add(day) && seenDays.length <= keepDaily) {
        keep.add(s.snapshotId);
      }
    }
    // Weekly / monthly: newest snapshot of each recent period.
    _keepNewestPerPeriod(sorted, keep, keepWeekly, _weekKey);
    _keepNewestPerPeriod(sorted, keep, keepMonthly, _monthKey);

    return sorted.reversed
        .where((s) =>
            !keep.contains(s.snapshotId) &&
            s.snapshotId != lastVerifiedId &&
            !s.legalHold)
        .toList();
  }

  void _keepNewestPerPeriod(
    List<B2SnapshotManifest> sortedDesc,
    Set<String> keep,
    int periods,
    String Function(DateTime) keyOf,
  ) {
    final seen = <String>{};
    for (final s in sortedDesc) {
      if (seen.add(keyOf(s.createdAtUtc)) && seen.length <= periods) {
        keep.add(s.snapshotId);
      }
    }
  }

  String _dayKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  String _weekKey(DateTime t) {
    final monday = t.subtract(Duration(days: t.weekday - 1));
    return _dayKey(monday);
  }

  String _monthKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}';
}

/// Evidence that a restore drill ran against an isolated target.
/// Counts are per surface; no row data is recorded.
class B2RestoreDrillEvidence {
  const B2RestoreDrillEvidence({
    required this.snapshotId,
    required this.completedAtUtc,
    required this.targetIsolated,
    required this.checksumMatched,
    required this.surfaceRowCounts,
    required this.expectedSurfaceRowCounts,
  });

  final String snapshotId;
  final DateTime completedAtUtc;

  /// Must be true: a drill against production is not a drill, it
  /// is an incident.
  final bool targetIsolated;
  final bool checksumMatched;
  final Map<String, int> surfaceRowCounts;
  final Map<String, int> expectedSurfaceRowCounts;

  bool get passed =>
      targetIsolated &&
      checksumMatched &&
      expectedSurfaceRowCounts.isNotEmpty &&
      expectedSurfaceRowCounts.entries.every(
        (e) => surfaceRowCounts[e.key] == e.value,
      );

  bool isFresh(DateTime nowUtc, Duration freshness) =>
      passed && nowUtc.difference(completedAtUtc) <= freshness;
}

/// Plans a restore drill. Refuses production targets outright and
/// refuses to drill from an unverified or plaintext snapshot.
class B2RestoreDrillPlanner {
  const B2RestoreDrillPlanner({this.gate = const B2BackupGate()});

  final B2BackupGate gate;

  B2RunDecision planDrill(
    B2SnapshotManifest snapshot, {
    required bool targetIsolated,
  }) {
    if (!gate.open) return const B2RunDecision.refuse(B2Refusal.gateClosed);
    if (!targetIsolated) {
      return const B2RunDecision.refuse(
          B2Refusal.restoreTargetNotIsolated);
    }
    if (!snapshot.isWellFormed) {
      return const B2RunDecision.refuse(B2Refusal.invalidManifest);
    }
    if (!snapshot.encrypted) {
      return const B2RunDecision.refuse(B2Refusal.plaintextRefused);
    }
    if (!snapshot.verified) {
      return const B2RunDecision.refuse(B2Refusal.invalidManifest);
    }
    return const B2RunDecision.allow();
  }
}

/// Audit event: hashes and enums only, safe to log anywhere.
class B2AuditEvent {
  B2AuditEvent({required this.kind, required String snapshotId})
      : snapshotHash =
            sha256.convert(utf8.encode(snapshotId)).toString();

  final String kind;
  final String snapshotHash;

  Map<String, String> toJson() => {'kind': kind, 'snapshot': snapshotHash};
}
