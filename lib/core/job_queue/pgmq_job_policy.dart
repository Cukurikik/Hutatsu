/// BE14: pgmq job-queue policy (pure core foundation).
///
/// Hutatsu's server-side background work (account cleanup, backup
/// snapshots, catalog indexing, push fan-out, extension-index
/// publishing) is planned on pgmq, the Postgres message queue that
/// ships with Supabase. This file is the client-side policy contract
/// for that queue: which job kinds exist, what a valid envelope
/// looks like, how retries back off, when a job is dead-lettered,
/// and the exact parameterized pgmq statements a future server
/// worker will run.
///
/// Nothing here talks to a server. Applying the pgmq migration and
/// enabling workers in production stays behind the BE1 gate plus an
/// explicit owner order; this policy only makes sure that when that
/// day comes, envelopes are bounded, idempotent, and free of
/// personal data by construction:
///
/// * Job kinds are a closed enum; an unknown kind string from the
///   wire is rejected, never queued.
/// * Payloads are size-capped and carry opaque ids only. The
///   idempotency key must be a hash-shaped token, so an email
///   address, URL, or title can never become a queue key.
/// * Retry backoff is deterministic (jitter derived from the
///   idempotency key, never `Random`), so a redelivered job's next
///   attempt time is reproducible in tests and logs.
/// * SQL is described as a statement template plus bound parameters;
///   payload values are never interpolated into SQL text.
library;

/// Closed set of server job kinds. Adding a kind is a code change
/// with its own queue, attempt budget, and visibility timeout.
enum PgmqJobKind {
  accountCleanup,
  backupSnapshot,
  catalogIndex,
  pushFanout,
  extensionIndexPublish,
}

/// Per-kind queue contract.
class PgmqKindSpec {
  const PgmqKindSpec({
    required this.queueName,
    required this.maxAttempts,
    required this.visibilityTimeout,
    required this.maxPayloadBytes,
  });

  /// pgmq queue identifier. Always `hutatsu_<snake_kind>`; validated
  /// again before it is ever placed in a statement template.
  final String queueName;

  /// Total delivery attempts before dead-lettering (first try
  /// included). Bounded so a poison job cannot loop forever.
  final int maxAttempts;

  /// How long a claimed job stays invisible to other workers. Must
  /// cover the job's worst honest runtime; expiry means redelivery,
  /// which is safe only because handlers are idempotent.
  final Duration visibilityTimeout;

  /// Hard payload cap in bytes. Jobs carry ids, not content.
  final int maxPayloadBytes;
}

const Map<PgmqJobKind, PgmqKindSpec> pgmqKindSpecs = {
  PgmqJobKind.accountCleanup: PgmqKindSpec(
    queueName: 'hutatsu_account_cleanup',
    maxAttempts: 5,
    visibilityTimeout: Duration(minutes: 10),
    maxPayloadBytes: 4096,
  ),
  PgmqJobKind.backupSnapshot: PgmqKindSpec(
    queueName: 'hutatsu_backup_snapshot',
    maxAttempts: 4,
    visibilityTimeout: Duration(minutes: 30),
    maxPayloadBytes: 4096,
  ),
  PgmqJobKind.catalogIndex: PgmqKindSpec(
    queueName: 'hutatsu_catalog_index',
    maxAttempts: 6,
    visibilityTimeout: Duration(minutes: 5),
    maxPayloadBytes: 16384,
  ),
  PgmqJobKind.pushFanout: PgmqKindSpec(
    queueName: 'hutatsu_push_fanout',
    maxAttempts: 3,
    visibilityTimeout: Duration(minutes: 2),
    maxPayloadBytes: 8192,
  ),
  PgmqJobKind.extensionIndexPublish: PgmqKindSpec(
    queueName: 'hutatsu_extension_index_publish',
    maxAttempts: 4,
    visibilityTimeout: Duration(minutes: 15),
    maxPayloadBytes: 8192,
  ),
};

/// Parses a wire kind name. Unknown names return null (fail closed):
/// a newer server must never silently queue work this build does
/// not understand.
PgmqJobKind? pgmqKindFromWire(String wire) {
  for (final kind in PgmqJobKind.values) {
    if (kind.name == wire) return kind;
  }
  return null;
}

/// Why an envelope was rejected. Rejection is total: a rejected
/// envelope is never partially queued.
enum PgmqRejectReason {
  badIdempotencyKey,
  payloadTooLarge,
  badPriority,
  delayTooLong,
  badOrderingKey,
}

/// A validated job envelope, ready to be described as a pgmq send.
class PgmqJobEnvelope {
  const PgmqJobEnvelope({
    required this.kind,
    required this.idempotencyKey,
    required this.payloadBytes,
    this.priority = 5,
    this.delay = Duration.zero,
    this.orderingKey,
  });

  final PgmqJobKind kind;

  /// Hash-shaped dedupe token (see [isValidIdempotencyKey]).
  final String idempotencyKey;

  /// Serialized payload size; the payload itself lives server-side.
  final int payloadBytes;

  /// 0 (lowest) .. 9 (highest). pgmq itself is FIFO per queue, so
  /// priority is a worker-side claim ordering hint only.
  final int priority;

  /// Scheduled delay before first visibility, capped at 7 days so a
  /// typo cannot park a job for a year.
  final Duration delay;

  /// Optional ordering group: at most one in-flight job per group,
  /// for work that must not run concurrently with itself (for
  /// example two index publishes). Same token rules as the
  /// idempotency key, shorter bound.
  final String? orderingKey;

  PgmqKindSpec get spec => pgmqKindSpecs[kind]!;

  static const Duration maxDelay = Duration(days: 7);

  /// Returns the rejection reason, or null when the envelope is
  /// valid for its kind.
  PgmqRejectReason? validate() {
    if (!isValidIdempotencyKey(idempotencyKey)) {
      return PgmqRejectReason.badIdempotencyKey;
    }
    if (payloadBytes < 0 || payloadBytes > spec.maxPayloadBytes) {
      return PgmqRejectReason.payloadTooLarge;
    }
    if (priority < 0 || priority > 9) {
      return PgmqRejectReason.badPriority;
    }
    if (delay.isNegative || delay > maxDelay) {
      return PgmqRejectReason.delayTooLong;
    }
    final ordering = orderingKey;
    if (ordering != null && !isValidOrderingKey(ordering)) {
      return PgmqRejectReason.badOrderingKey;
    }
    return null;
  }
}

final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9_-]+$');

/// An idempotency key is an opaque token: 16..128 chars of
/// `[A-Za-z0-9_-]`. Anything email-, URL-, or title-shaped (spaces,
/// `@`, `/`, `.`) is rejected, so personal data cannot become a
/// queue key by accident.
bool isValidIdempotencyKey(String key) =>
    key.length >= 16 && key.length <= 128 && _tokenPattern.hasMatch(key);

bool isValidOrderingKey(String key) =>
    key.length >= 4 && key.length <= 64 && _tokenPattern.hasMatch(key);

/// Queue identifiers placed in statement templates must match this
/// exactly; anything else is a programming error, not user input.
bool isValidQueueName(String name) =>
    RegExp(r'^hutatsu_[a-z_]+$').hasMatch(name) && name.length <= 48;

/// What to do with a failed delivery.
enum PgmqFailureAction {
  /// Requeue after [PgmqRetryDecision.backoff].
  retry,

  /// Move to the dead-letter archive for owner inspection; never
  /// redeliver automatically.
  deadLetter,
}

class PgmqRetryDecision {
  const PgmqRetryDecision(this.action, this.backoff);

  final PgmqFailureAction action;

  /// Zero for dead-letter.
  final Duration backoff;
}

/// Error classes a worker can report. [permanent] errors (bad
/// payload shape, revoked permission) dead-letter immediately;
/// retrying them only burns the attempt budget.
enum PgmqErrorClass { transient, permanent }

/// Deterministic retry policy: exponential backoff from 30 s,
/// doubling per attempt, capped at 6 h, plus a stable jitter of
/// 0..30 s derived from the idempotency key so a fleet of jobs
/// failing together does not retry in lockstep, yet any single
/// job's schedule is reproducible.
PgmqRetryDecision pgmqRetryDecision({
  required PgmqJobKind kind,
  required String idempotencyKey,
  required int attemptsSoFar,
  required PgmqErrorClass errorClass,
}) {
  final spec = pgmqKindSpecs[kind]!;
  if (errorClass == PgmqErrorClass.permanent ||
      attemptsSoFar >= spec.maxAttempts) {
    return const PgmqRetryDecision(PgmqFailureAction.deadLetter, Duration.zero);
  }
  const base = Duration(seconds: 30);
  const cap = Duration(hours: 6);
  final shift = attemptsSoFar < 1 ? 0 : attemptsSoFar - 1;
  var backoff = base * (1 << (shift > 10 ? 10 : shift));
  if (backoff > cap) backoff = cap;
  final jitter = Duration(seconds: _stableHash(idempotencyKey) % 31);
  return PgmqRetryDecision(PgmqFailureAction.retry, backoff + jitter);
}

/// FNV-1a over the key: stable across runs and platforms, unlike
/// `String.hashCode`, which is not a cross-run contract.
int _stableHash(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Dedupe decision for a freshly submitted envelope against the
/// last submission of the same idempotency key.
enum PgmqDedupeDecision {
  /// No recent twin: queue it.
  accept,

  /// Same key inside the dedupe window: the earlier job already
  /// covers this work; do not queue a second copy.
  suppressDuplicate,
}

/// How long a completed/queued job suppresses an identical
/// resubmission. After the window the same key may queue again
/// (for example a daily cleanup reusing its schedule key).
const Duration pgmqDedupeWindow = Duration(hours: 24);

PgmqDedupeDecision pgmqDedupeDecision({
  required DateTime now,
  required DateTime? lastSubmittedAt,
}) {
  if (lastSubmittedAt == null) return PgmqDedupeDecision.accept;
  final age = now.difference(lastSubmittedAt);
  // A last-submission time in the future is clock skew; treat it as
  // inside the window rather than queueing a duplicate.
  if (age.isNegative || age < pgmqDedupeWindow) {
    return PgmqDedupeDecision.suppressDuplicate;
  }
  return PgmqDedupeDecision.accept;
}

/// Claim batch bound: a worker never claims more than this many
/// jobs at once, so one slow worker cannot starve the fleet by
/// holding visibility locks.
const int pgmqMaxClaimBatch = 10;

/// Clamps a requested claim batch into `1..pgmqMaxClaimBatch`.
int pgmqClaimBatch(int requested) {
  if (requested < 1) return 1;
  if (requested > pgmqMaxClaimBatch) return pgmqMaxClaimBatch;
  return requested;
}

/// Dead-letter retention: long enough for owner inspection and a
/// manual replay decision, then purged. Successful jobs are
/// archived by pgmq and purged on the same horizon.
const Duration pgmqArchiveRetention = Duration(days: 30);

/// A parameterized pgmq statement: template with `$n` placeholders
/// plus bound parameters. Payload values only ever travel in
/// [parameters], never inside [sql].
class PgmqStatement {
  const PgmqStatement(this.sql, this.parameters);

  final String sql;
  final List<Object?> parameters;
}

/// `pgmq.send` for a validated envelope. Returns null when the
/// envelope is invalid (fail closed; nothing is described for
/// execution). The JSON payload is bound as `$2`; the queue name is
/// a validated identifier from the closed spec table, bound as
/// `$1` as pgmq accepts it as a text argument.
PgmqStatement? pgmqSendStatement(
  PgmqJobEnvelope envelope, {
  required String payloadJson,
}) {
  if (envelope.validate() != null) return null;
  final queue = envelope.spec.queueName;
  if (!isValidQueueName(queue)) return null;
  return PgmqStatement(
    'select pgmq.send(\$1, \$2::jsonb, \$3)',
    [queue, payloadJson, envelope.delay.inSeconds],
  );
}

/// `pgmq.read` claim for a kind, with the kind's visibility timeout
/// and the clamped batch bound.
PgmqStatement pgmqReadStatement(PgmqJobKind kind, {int batch = 1}) {
  final spec = pgmqKindSpecs[kind]!;
  return PgmqStatement(
    'select * from pgmq.read(\$1, \$2, \$3)',
    [spec.queueName, spec.visibilityTimeout.inSeconds, pgmqClaimBatch(batch)],
  );
}

/// `pgmq.archive` for a finished (or dead-lettered) message id.
/// Archiving, not deleting, keeps the audit trail the retention
/// policy above then bounds.
PgmqStatement pgmqArchiveStatement(PgmqJobKind kind, {required int msgId}) {
  final spec = pgmqKindSpecs[kind]!;
  return PgmqStatement(
    'select pgmq.archive(\$1, \$2)',
    [spec.queueName, msgId],
  );
}
