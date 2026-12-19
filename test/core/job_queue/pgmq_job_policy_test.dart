import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/job_queue/pgmq_job_policy.dart';

void main() {
  const key = 'a1b2c3d4e5f6a7b8';

  group('kind specs', () {
    test('every kind has a valid bounded spec', () {
      for (final kind in PgmqJobKind.values) {
        final spec = pgmqKindSpecs[kind]!;
        expect(isValidQueueName(spec.queueName), isTrue, reason: '$kind');
        expect(spec.maxAttempts, inInclusiveRange(1, 10));
        expect(spec.visibilityTimeout, greaterThan(Duration.zero));
        expect(spec.maxPayloadBytes, inInclusiveRange(1, 65536));
      }
      final queues = pgmqKindSpecs.values.map((s) => s.queueName).toSet();
      expect(queues.length, PgmqJobKind.values.length);
    });

    test('wire parsing fails closed on unknown kinds', () {
      expect(pgmqKindFromWire('catalogIndex'), PgmqJobKind.catalogIndex);
      expect(pgmqKindFromWire('dropEverything'), isNull);
      expect(pgmqKindFromWire(''), isNull);
    });
  });

  group('envelope validation', () {
    PgmqJobEnvelope env({
      String idempotencyKey = key,
      int payloadBytes = 128,
      int priority = 5,
      Duration delay = Duration.zero,
      String? orderingKey,
      PgmqJobKind kind = PgmqJobKind.catalogIndex,
    }) => PgmqJobEnvelope(
      kind: kind,
      idempotencyKey: idempotencyKey,
      payloadBytes: payloadBytes,
      priority: priority,
      delay: delay,
      orderingKey: orderingKey,
    );

    test('valid envelope passes', () {
      expect(env().validate(), isNull);
      expect(env(orderingKey: 'index-main').validate(), isNull);
    });

    test('personal-data-shaped keys are rejected', () {
      for (final bad in [
        'user@example.com-1234',
        'https://example.com/x',
        'my favourite title here',
        'short',
        'a' * 129,
      ]) {
        expect(
          env(idempotencyKey: bad).validate(),
          PgmqRejectReason.badIdempotencyKey,
          reason: bad,
        );
      }
    });

    test('payload cap is per kind', () {
      expect(
        env(payloadBytes: 16384).validate(),
        isNull,
      );
      expect(
        env(payloadBytes: 16385).validate(),
        PgmqRejectReason.payloadTooLarge,
      );
      expect(
        env(kind: PgmqJobKind.accountCleanup, payloadBytes: 4097).validate(),
        PgmqRejectReason.payloadTooLarge,
      );
      expect(env(payloadBytes: -1).validate(),
          PgmqRejectReason.payloadTooLarge);
    });

    test('priority and delay bounds', () {
      expect(env(priority: -1).validate(), PgmqRejectReason.badPriority);
      expect(env(priority: 10).validate(), PgmqRejectReason.badPriority);
      expect(env(delay: const Duration(days: 7)).validate(), isNull);
      expect(
        env(delay: const Duration(days: 7, seconds: 1)).validate(),
        PgmqRejectReason.delayTooLong,
      );
      expect(
        env(delay: const Duration(seconds: -1)).validate(),
        PgmqRejectReason.delayTooLong,
      );
    });

    test('ordering key token rules', () {
      expect(env(orderingKey: 'ab').validate(),
          PgmqRejectReason.badOrderingKey);
      expect(env(orderingKey: 'has space key').validate(),
          PgmqRejectReason.badOrderingKey);
    });
  });

  group('retry policy', () {
    test('backoff doubles, is capped, jitter deterministic', () {
      PgmqRetryDecision at(int attempts) => pgmqRetryDecision(
        kind: PgmqJobKind.catalogIndex,
        idempotencyKey: key,
        attemptsSoFar: attempts,
        errorClass: PgmqErrorClass.transient,
      );
      final first = at(1);
      final second = at(2);
      expect(first.action, PgmqFailureAction.retry);
      expect(first.backoff, greaterThanOrEqualTo(const Duration(seconds: 30)));
      expect(first.backoff, lessThanOrEqualTo(const Duration(seconds: 60)));
      expect(second.backoff - first.backoff, const Duration(seconds: 30));
      // Same inputs, same schedule (no Random).
      expect(at(1).backoff, first.backoff);
      expect(at(5).backoff,
          lessThanOrEqualTo(const Duration(hours: 6, seconds: 30)));
    });

    test('attempt budget exhausted dead-letters', () {
      final spec = pgmqKindSpecs[PgmqJobKind.pushFanout]!;
      final d = pgmqRetryDecision(
        kind: PgmqJobKind.pushFanout,
        idempotencyKey: key,
        attemptsSoFar: spec.maxAttempts,
        errorClass: PgmqErrorClass.transient,
      );
      expect(d.action, PgmqFailureAction.deadLetter);
      expect(d.backoff, Duration.zero);
    });

    test('permanent errors dead-letter immediately', () {
      final d = pgmqRetryDecision(
        kind: PgmqJobKind.catalogIndex,
        idempotencyKey: key,
        attemptsSoFar: 1,
        errorClass: PgmqErrorClass.permanent,
      );
      expect(d.action, PgmqFailureAction.deadLetter);
    });
  });

  group('dedupe', () {
    final now = DateTime.utc(2026, 12, 20, 5);
    test('no twin accepts, recent twin suppresses, old twin accepts', () {
      expect(
        pgmqDedupeDecision(now: now, lastSubmittedAt: null),
        PgmqDedupeDecision.accept,
      );
      expect(
        pgmqDedupeDecision(
          now: now,
          lastSubmittedAt: now.subtract(const Duration(hours: 1)),
        ),
        PgmqDedupeDecision.suppressDuplicate,
      );
      expect(
        pgmqDedupeDecision(
          now: now,
          lastSubmittedAt: now.subtract(pgmqDedupeWindow),
        ),
        PgmqDedupeDecision.accept,
      );
    });

    test('future twin (clock skew) suppresses rather than duplicates', () {
      expect(
        pgmqDedupeDecision(
          now: now,
          lastSubmittedAt: now.add(const Duration(minutes: 5)),
        ),
        PgmqDedupeDecision.suppressDuplicate,
      );
    });
  });

  group('statements', () {
    test('send binds payload as parameter, never interpolates', () {
      final stmt = pgmqSendStatement(
        const PgmqJobEnvelope(
          kind: PgmqJobKind.catalogIndex,
          idempotencyKey: key,
          payloadBytes: 64,
          delay: Duration(minutes: 5),
        ),
        payloadJson: '{"id":"x\'); drop table users; --"}',
      )!;
      expect(stmt.sql, contains(r'$2::jsonb'));
      expect(stmt.sql, isNot(contains('drop table')));
      expect(stmt.parameters[0], 'hutatsu_catalog_index');
      expect(stmt.parameters[2], 300);
    });

    test('invalid envelope describes no statement', () {
      expect(
        pgmqSendStatement(
          const PgmqJobEnvelope(
            kind: PgmqJobKind.catalogIndex,
            idempotencyKey: 'bad key with spaces!!',
            payloadBytes: 64,
          ),
          payloadJson: '{}',
        ),
        isNull,
      );
    });

    test('read clamps batch and uses kind visibility timeout', () {
      final stmt = pgmqReadStatement(PgmqJobKind.pushFanout, batch: 999);
      expect(stmt.parameters, ['hutatsu_push_fanout', 120, pgmqMaxClaimBatch]);
      expect(pgmqClaimBatch(0), 1);
      expect(pgmqClaimBatch(3), 3);
    });

    test('archive binds queue and message id', () {
      final stmt = pgmqArchiveStatement(PgmqJobKind.backupSnapshot, msgId: 42);
      expect(stmt.sql, contains('pgmq.archive'));
      expect(stmt.parameters, ['hutatsu_backup_snapshot', 42]);
    });

    test('queue name validation rejects injection shapes', () {
      expect(isValidQueueName('hutatsu_catalog_index'), isTrue);
      expect(isValidQueueName('hutatsu_x; drop'), isFalse);
      expect(isValidQueueName('other_queue'), isFalse);
    });
  });
}
