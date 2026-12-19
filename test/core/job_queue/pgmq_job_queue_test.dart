import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/job_queue/job_queue_seam.dart';
import 'package:hutatsu/core/job_queue/pgmq_job_policy.dart';

PgmqJobEnvelope envelope({
  PgmqJobKind kind = PgmqJobKind.pushFanout,
  String key = 'job_0123456789abcdef',
  int payloadBytes = 128,
  int priority = 0,
  int delaySeconds = 0,
  String? orderingKey,
}) =>
    PgmqJobEnvelope(
      kind: kind,
      idempotencyKey: key,
      payloadBytes: payloadBytes,
      priority: priority,
      delaySeconds: delaySeconds,
      orderingKey: orderingKey,
    );

void main() {
  group('PgmqJobKind', () {
    test('wire tak dikenal ditolak fail-closed', () {
      expect(PgmqJobKind.fromWire('push_fanout'), PgmqJobKind.pushFanout);
      expect(PgmqJobKind.fromWire('hapus_semua'), isNull);
      expect(PgmqJobKind.fromWire(''), isNull);
    });

    test('queue unik berawalan hutatsu_ dan anggaran masuk akal', () {
      final queues = PgmqJobKind.values.map((k) => k.queueName).toSet();
      expect(queues.length, PgmqJobKind.values.length);
      for (final kind in PgmqJobKind.values) {
        expect(kind.queueName, startsWith('hutatsu_'));
        expect(kind.maxAttempts, inInclusiveRange(3, 6));
        expect(kind.visibilityTimeoutSeconds, inInclusiveRange(120, 1800));
        expect(kind.maxPayloadBytes, inInclusiveRange(4096, 16384));
      }
    });
  });

  group('envelope', () {
    test('envelope sah lolos', () {
      expect(envelope().isValid, isTrue);
      expect(envelope(orderingKey: 'user_42').isValid, isTrue);
    });

    test('kunci berisi data pribadi ditolak', () {
      expect(envelope(key: 'user@example.com').rejection,
          'idempotency_key_invalid');
      expect(envelope(key: 'https://example.com/x').isValid, isFalse);
      expect(envelope(key: 'pendek').isValid, isFalse);
      expect(envelope(key: 'a' * 129).isValid, isFalse);
    });

    test('plafon payload per jenis ditegakkan', () {
      expect(envelope(payloadBytes: 8192).isValid, isTrue);
      expect(envelope(payloadBytes: 8193).rejection, 'payload_too_large');
      expect(envelope(payloadBytes: 0).isValid, isFalse);
    });

    test('prioritas dan delay di luar rentang ditolak', () {
      expect(envelope(priority: 9).isValid, isTrue);
      expect(envelope(priority: 10).isValid, isFalse);
      expect(envelope(delaySeconds: 7 * 24 * 3600).isValid, isTrue);
      expect(envelope(delaySeconds: 7 * 24 * 3600 + 1).isValid, isFalse);
      expect(envelope(orderingKey: 'ada spasi').isValid, isFalse);
    });
  });

  group('retry', () {
    const policy = PgmqRetryPolicy();

    test('anggaran habis atau error permanen -> dead-letter', () {
      expect(
          policy.decide(
              kind: PgmqJobKind.pushFanout,
              attempt: 2,
              permanentError: false),
          PgmqRetryDecision.retry);
      expect(
          policy.decide(
              kind: PgmqJobKind.pushFanout,
              attempt: 3,
              permanentError: false),
          PgmqRetryDecision.deadLetter);
      expect(
          policy.decide(
              kind: PgmqJobKind.pushFanout,
              attempt: 1,
              permanentError: true),
          PgmqRetryDecision.deadLetter);
    });

    test('backoff berlipat, ter-cap, jitter deterministik', () {
      final key = 'job_0123456789abcdef';
      final first = policy.backoffSeconds(idempotencyKey: key, attempt: 1);
      expect(first, inInclusiveRange(30, 60));
      expect(policy.backoffSeconds(idempotencyKey: key, attempt: 1), first);
      final later = policy.backoffSeconds(idempotencyKey: key, attempt: 3);
      expect(later, greaterThan(first));
      final capped =
          policy.backoffSeconds(idempotencyKey: key, attempt: 99);
      expect(capped, inInclusiveRange(6 * 3600, 6 * 3600 + 30));
    });
  });

  group('dedupe dan claim', () {
    test('jendela 24 jam suppress, termasuk clock skew masa depan', () {
      final now = DateTime.utc(2026, 12, 20, 6);
      expect(shouldSuppressDuplicate(lastEnqueuedAt: null, now: now),
          isFalse);
      expect(
          shouldSuppressDuplicate(
              lastEnqueuedAt: now.subtract(const Duration(hours: 23)),
              now: now),
          isTrue);
      expect(
          shouldSuppressDuplicate(
              lastEnqueuedAt: now.subtract(const Duration(hours: 25)),
              now: now),
          isFalse);
      expect(
          shouldSuppressDuplicate(
              lastEnqueuedAt: now.add(const Duration(hours: 1)), now: now),
          isTrue);
    });

    test('batch claim di-clamp 1..10', () {
      expect(clampClaimBatch(0), 1);
      expect(clampClaimBatch(5), 5);
      expect(clampClaimBatch(500), 10);
    });
  });

  group('seam RPC', () {
    test('enqueue sah jadi deskriptor berparameter, payload utuh', () {
      final call = PgmqRpc.enqueue(envelope(), {'episode': 7});
      expect(call, isNotNull);
      expect(call!.functionName, 'hutatsu_job_enqueue');
      expect(call.params['p_queue'], 'hutatsu_push_fanout');
      expect(call.params['p_payload'], {'episode': 7});
    });

    test('envelope invalid -> nol panggilan', () {
      expect(PgmqRpc.enqueue(envelope(key: 'x'), const {}), isNull);
    });

    test('claim memakai visibility timeout jenis dan batch ter-clamp', () {
      final call = PgmqRpc.claim(PgmqJobKind.backupSnapshot, 99);
      expect(call.params['p_visibility_timeout_seconds'], 1800);
      expect(call.params['p_batch'], 10);
    });

    test('nack retry membawa backoff, dead-letter membawa flag', () {
      final retry = PgmqRpc.nack(
          envelope: envelope(),
          messageId: 5,
          attempt: 1,
          permanentError: false);
      expect(retry.params['p_dead_letter'], isFalse);
      expect(retry.params['p_retry_delay_seconds'], greaterThan(0));
      final dead = PgmqRpc.nack(
          envelope: envelope(),
          messageId: 5,
          attempt: 3,
          permanentError: false);
      expect(dead.params['p_dead_letter'], isTrue);
      expect(dead.params['p_retry_delay_seconds'], 0);
    });

    test('baris claim rusak dibuang, baris sah terparse', () {
      final ok = PgmqClaimedJob.fromWire(
          {'msg_id': 9, 'read_ct': 2, 'message': {'payload': 1}});
      expect(ok?.messageId, 9);
      expect(ok?.readCount, 2);
      expect(PgmqClaimedJob.fromWire(null), isNull);
      expect(PgmqClaimedJob.fromWire({'msg_id': 0, 'read_ct': 0, 'message': {}}),
          isNull);
      expect(
          PgmqClaimedJob.fromWire({'msg_id': 9, 'read_ct': 0, 'message': 'x'}),
          isNull);
    });

    test('gateway bawaan fail-closed selama gerbang BE1 tertutup', () async {
      const gateway = DisabledJobQueueGateway();
      expect(await gateway.enqueue(envelope(), const {}), isFalse);
      expect(await gateway.claim(PgmqJobKind.pushFanout, 5), isEmpty);
    });
  });

  group('kontrak migrasi siap-apply', () {
    final sql = File('supabase/migrations/20261220000000_pgmq_job_queue.sql')
        .readAsStringSync();

    test('gerbang BE1 tertulis dan apply tidak diklaim', () {
      expect(sql, contains('GERBANG BE1'));
      expect(sql, contains('BELUM DI-APPLY'));
    });

    test('semua queue kebijakan ada di migrasi beserta DLQ-nya', () {
      for (final kind in PgmqJobKind.values) {
        expect(sql, contains("'${kind.queueName}'"),
            reason: kind.queueName);
      }
      expect(sql, contains("'_dlq'"));
      expect(sql, contains('create extension if not exists pgmq'));
    });

    test('wrapper seam ada, klien nol akses, hanya service_role', () {
      for (final fn in [
        'hutatsu_job_enqueue',
        'hutatsu_job_claim',
        'hutatsu_job_ack',
        'hutatsu_job_nack',
      ]) {
        expect(sql, contains('function public.$fn'), reason: fn);
      }
      expect(sql, contains('security definer'));
      expect(sql, contains('set search_path'));
      expect(sql, contains('from public, anon, authenticated'));
      expect(sql, contains('to service_role'));
      expect(sql, isNot(contains('to authenticated')));
      expect(sql, isNot(contains('to anon')));
      expect(sql, contains('enable row level security'));
    });

    test('dedupe 24 jam dan clamp batch ada di sisi server', () {
      expect(sql, contains("interval '24 hours'"));
      expect(sql, contains('least(greatest(p_batch, 1), 10)'));
    });
  });
}
