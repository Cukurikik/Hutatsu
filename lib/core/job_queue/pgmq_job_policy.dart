/// BE14 — pgmq antrean job Postgres: kebijakan murni (tanpa I/O).
///
/// Fondasi saja: migrasi `supabase/migrations/20261220000000_pgmq_job_queue.sql`
/// SIAP apply tetapi TIDAK di-apply dari ronde ini — apply produksi adalah
/// gerbang BE1 + perintah owner. Nol worker/UI/produksi diaktifkan di sini.
/// Supabase saja, tanpa Google, tanpa gate umur.
library;

/// Jenis job tertutup. Wire name tak dikenal ditolak fail-closed.
enum PgmqJobKind {
  accountCleanup('account_cleanup', 'hutatsu_account_cleanup', 6, 600, 4096),
  backupSnapshot('backup_snapshot', 'hutatsu_backup_snapshot', 4, 1800, 16384),
  catalogIndex('catalog_index', 'hutatsu_catalog_index', 5, 900, 16384),
  pushFanout('push_fanout', 'hutatsu_push_fanout', 3, 120, 8192),
  extensionIndexPublish(
      'extension_index_publish', 'hutatsu_extension_index', 4, 900, 8192);

  const PgmqJobKind(this.wireName, this.queueName, this.maxAttempts,
      this.visibilityTimeoutSeconds, this.maxPayloadBytes);

  final String wireName;
  final String queueName;
  final int maxAttempts;
  final int visibilityTimeoutSeconds;
  final int maxPayloadBytes;

  static PgmqJobKind? fromWire(String wire) {
    for (final kind in values) {
      if (kind.wireName == wire) return kind;
    }
    return null;
  }
}

final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]+$');

/// Token buram: kunci idempotensi/ordering tidak boleh membawa data pribadi
/// (email, URL, judul) — hanya `[A-Za-z0-9_-]` dalam batas panjang.
bool isOpaqueToken(String value, {required int min, required int max}) =>
    value.length >= min &&
    value.length <= max &&
    _tokenPattern.hasMatch(value);

class PgmqJobEnvelope {
  const PgmqJobEnvelope({
    required this.kind,
    required this.idempotencyKey,
    required this.payloadBytes,
    this.priority = 0,
    this.delaySeconds = 0,
    this.orderingKey,
  });

  final PgmqJobKind kind;
  final String idempotencyKey;
  final int payloadBytes;
  final int priority;
  final int delaySeconds;
  final String? orderingKey;

  static const maxDelaySeconds = 7 * 24 * 3600;

  /// Alasan penolakan, atau null bila envelope layak antre.
  String? get rejection {
    if (!isOpaqueToken(idempotencyKey, min: 16, max: 128)) {
      return 'idempotency_key_invalid';
    }
    if (payloadBytes <= 0 || payloadBytes > kind.maxPayloadBytes) {
      return 'payload_too_large';
    }
    if (priority < 0 || priority > 9) return 'priority_out_of_range';
    if (delaySeconds < 0 || delaySeconds > maxDelaySeconds) {
      return 'delay_out_of_range';
    }
    final ordering = orderingKey;
    if (ordering != null && !isOpaqueToken(ordering, min: 1, max: 64)) {
      return 'ordering_key_invalid';
    }
    return null;
  }

  bool get isValid => rejection == null;
}

/// Keputusan sesudah satu percobaan gagal.
enum PgmqRetryDecision { retry, deadLetter }

/// Backoff eksponensial 30 dtk berlipat, cap 6 jam, + jitter deterministik
/// 0–30 dtk dari hash FNV-1a kunci idempotensi (nol Random: dapat diuji dan
/// stabil antar-proses). Anggaran habis / error permanen → dead-letter.
class PgmqRetryPolicy {
  const PgmqRetryPolicy();

  static const baseSeconds = 30;
  static const capSeconds = 6 * 3600;

  PgmqRetryDecision decide({
    required PgmqJobKind kind,
    required int attempt,
    required bool permanentError,
  }) {
    if (permanentError) return PgmqRetryDecision.deadLetter;
    if (attempt >= kind.maxAttempts) return PgmqRetryDecision.deadLetter;
    return PgmqRetryDecision.retry;
  }

  int backoffSeconds({required String idempotencyKey, required int attempt}) {
    var seconds = baseSeconds;
    for (var i = 1; i < attempt && seconds < capSeconds; i++) {
      seconds *= 2;
    }
    if (seconds > capSeconds) seconds = capSeconds;
    return seconds + _jitter(idempotencyKey);
  }

  int _jitter(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash % 31;
  }
}

/// Dedupe jendela 24 jam: kunci sama dalam jendela = suppress. Timestamp
/// masa depan (clock skew) juga suppress, tidak pernah meloloskan dobel.
bool shouldSuppressDuplicate({
  required DateTime? lastEnqueuedAt,
  required DateTime now,
}) {
  if (lastEnqueuedAt == null) return false;
  return now.difference(lastEnqueuedAt) < const Duration(hours: 24);
}

/// Batch claim di-clamp 1–10 agar satu worker tidak mengunci antrean.
int clampClaimBatch(int requested) =>
    requested < 1 ? 1 : (requested > 10 ? 10 : requested);

/// Retensi arsip + dead-letter sebelum purge terjadwal (gerbang BE1).
const pgmqArchiveRetentionDays = 30;
