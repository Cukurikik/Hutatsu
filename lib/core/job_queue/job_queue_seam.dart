/// BE14 — seam antrean job: antarmuka + deskriptor RPC berparameter.
///
/// Seam ini TIDAK membuka koneksi apa pun. Implementasi produksi (worker
/// server-side memanggil fungsi wrapper di migrasi pgmq) hanya boleh hidup
/// sesudah gerbang BE1 + perintah owner; bawaan di aplikasi adalah
/// [DisabledJobQueueGateway] yang fail-closed. Payload selalu parameter,
/// tidak pernah diinterpolasi ke teks SQL/nama fungsi.
library;

import 'pgmq_job_policy.dart';

/// Satu panggilan RPC wrapper pgmq yang siap dikirim transport server-side.
class PgmqRpcCall {
  const PgmqRpcCall(this.functionName, this.params);

  final String functionName;
  final Map<String, Object?> params;
}

/// Deskriptor murni untuk fungsi wrapper di migrasi BE14. Nama fungsi dan
/// nama queue hanya dari enum tertutup; envelope invalid → nol panggilan.
abstract final class PgmqRpc {
  static PgmqRpcCall? enqueue(PgmqJobEnvelope envelope,
      Map<String, Object?> payload) {
    if (!envelope.isValid) return null;
    return PgmqRpcCall('hutatsu_job_enqueue', {
      'p_queue': envelope.kind.queueName,
      'p_idempotency_key': envelope.idempotencyKey,
      'p_payload': payload,
      'p_priority': envelope.priority,
      'p_delay_seconds': envelope.delaySeconds,
      'p_ordering_key': envelope.orderingKey,
    });
  }

  static PgmqRpcCall claim(PgmqJobKind kind, int batch) =>
      PgmqRpcCall('hutatsu_job_claim', {
        'p_queue': kind.queueName,
        'p_visibility_timeout_seconds': kind.visibilityTimeoutSeconds,
        'p_batch': clampClaimBatch(batch),
      });

  static PgmqRpcCall ack(PgmqJobKind kind, int messageId) =>
      PgmqRpcCall('hutatsu_job_ack', {
        'p_queue': kind.queueName,
        'p_message_id': messageId,
      });

  /// Nack: retry menunda visibilitas sebesar backoff kebijakan; dead-letter
  /// mengarsipkan ke queue `<queue>_dlq` lewat wrapper yang sama.
  static PgmqRpcCall nack({
    required PgmqJobEnvelope envelope,
    required int messageId,
    required int attempt,
    required bool permanentError,
    PgmqRetryPolicy policy = const PgmqRetryPolicy(),
  }) {
    final decision = policy.decide(
        kind: envelope.kind,
        attempt: attempt,
        permanentError: permanentError);
    return PgmqRpcCall('hutatsu_job_nack', {
      'p_queue': envelope.kind.queueName,
      'p_message_id': messageId,
      'p_dead_letter': decision == PgmqRetryDecision.deadLetter,
      'p_retry_delay_seconds': decision == PgmqRetryDecision.retry
          ? policy.backoffSeconds(
              idempotencyKey: envelope.idempotencyKey, attempt: attempt)
          : 0,
    });
  }
}

/// Hasil claim tervalidasi dari baris wire pgmq. Baris rusak dibuang,
/// tidak pernah diteruskan ke handler sebagai job setengah jadi.
class PgmqClaimedJob {
  const PgmqClaimedJob({
    required this.messageId,
    required this.readCount,
    required this.payload,
  });

  final int messageId;
  final int readCount;
  final Map<String, Object?> payload;

  static PgmqClaimedJob? fromWire(Object? row) {
    if (row is! Map) return null;
    final id = row['msg_id'];
    final reads = row['read_ct'];
    final message = row['message'];
    if (id is! int || id <= 0) return null;
    if (reads is! int || reads < 0) return null;
    if (message is! Map) return null;
    return PgmqClaimedJob(
      messageId: id,
      readCount: reads,
      payload: message.map((k, v) => MapEntry('$k', v)),
    );
  }
}

/// Antarmuka transport antrean. Hanya worker server-side yang kelak
/// mengimplementasikan ini; aplikasi klien tidak pernah memegang kredensial
/// service-role.
abstract interface class JobQueueGateway {
  Future<bool> enqueue(
      PgmqJobEnvelope envelope, Map<String, Object?> payload);
  Future<List<PgmqClaimedJob>> claim(PgmqJobKind kind, int batch);
  Future<void> ack(PgmqJobKind kind, int messageId);
  Future<void> nack(PgmqJobEnvelope envelope, int messageId,
      {required int attempt, required bool permanentError});
}

/// Bawaan fail-closed: gerbang BE1 belum dibuka owner, jadi enqueue
/// menolak, claim kosong, ack/nack no-op. Tidak ada jalur diam-diam ke
/// produksi dari seam ini.
class DisabledJobQueueGateway implements JobQueueGateway {
  const DisabledJobQueueGateway();

  @override
  Future<bool> enqueue(
          PgmqJobEnvelope envelope, Map<String, Object?> payload) async =>
      false;

  @override
  Future<List<PgmqClaimedJob>> claim(PgmqJobKind kind, int batch) async =>
      const [];

  @override
  Future<void> ack(PgmqJobKind kind, int messageId) async {}

  @override
  Future<void> nack(PgmqJobEnvelope envelope, int messageId,
      {required int attempt, required bool permanentError}) async {}
}
