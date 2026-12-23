/// AY72: kontrak degradasi disk/backend/jam + kuota/ruang/
/// planner payload. Policy murni tanpa I/O: pemanggil
/// (boot/Home/sync/player wilayah pemiliknya) menerapkan
/// keputusan ini; berkas ini tidak menyentuh wilayah itu.
enum DiskFailureKind { outOfSpace, corrupt, unknown }

class DiskFailureDecision {
  const DiskFailureDecision(
    this.kind, {
    required this.quarantineBox,
    required this.deleteRescueCopyFirst,
  });

  final DiskFailureKind kind;

  /// ENOSPC bukan korupsi: box sehat tidak dikarantina.
  final bool quarantineBox;

  /// Salinan penyelamat tidak pernah dihapus duluan.
  final bool deleteRescueCopyFirst;
}

DiskFailureDecision classifyDiskFailure(String message) {
  final m = message.toLowerCase();
  if (m.contains('no space left') ||
      m.contains('enospc') ||
      m.contains('disk full') ||
      m.contains('not enough space')) {
    return const DiskFailureDecision(
      DiskFailureKind.outOfSpace,
      quarantineBox: false,
      deleteRescueCopyFirst: false,
    );
  }
  if (m.contains('hiveerror') ||
      m.contains('unknown typeid') ||
      m.contains('corrupt')) {
    return const DiskFailureDecision(
      DiskFailureKind.corrupt,
      quarantineBox: true,
      deleteRescueCopyFirst: false,
    );
  }
  return const DiskFailureDecision(
    DiskFailureKind.unknown,
    quarantineBox: false,
    deleteRescueCopyFirst: false,
  );
}

/// Umur negatif (jam mundur) adalah basi, bukan segar.
bool isCacheFresh({required Duration age, required Duration ttl}) =>
    !age.isNegative && age < ttl;

/// Stamp masa depan (jam maju/LWW racun) di-clamp ke now.
int clampFutureStampMs(int stampMs, {required int nowMs}) =>
    stampMs > nowMs ? nowMs : stampMs;

class BackendOutageDecision {
  const BackendOutageDecision({required this.serveCache, this.retryAfter});

  /// Cache bagus tidak dibuang saat backend mati.
  final bool serveCache;

  /// Retry terjadwal terbatas; null = berhenti mencoba.
  final Duration? retryAfter;
}

BackendOutageDecision backendOutageDecision({
  required bool hasCache,
  required int attempt,
}) {
  const delays = [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 10),
  ];
  return BackendOutageDecision(
    serveCache: hasCache,
    retryAfter: attempt >= 0 && attempt < delays.length
        ? delays[attempt]
        : null,
  );
}

/// Satu potong payload sync/backup. [id] deterministik dari
/// identitas+indeks+total: kirim ulang potong yang sama
/// idempoten, identitas tidak menyeberang akun/profil
/// karena pemanggil wajib menyertakannya di [identity].
class PayloadChunk {
  const PayloadChunk({required this.id, required this.index, required this.bytes});

  final String id;
  final int index;
  final int bytes;
}

/// Batas mutasi sync yang ada di sync_types.dart (32 KB);
/// planner memecah, bukan memotong diam-diam.
const int payloadChunkLimitBytes = 32 * 1024;

List<PayloadChunk> planPayloadChunks({
  required String identity,
  required int totalBytes,
  int limitBytes = payloadChunkLimitBytes,
}) {
  if (totalBytes <= 0 || limitBytes <= 0) return const [];
  final chunks = <PayloadChunk>[];
  var remaining = totalBytes;
  var index = 0;
  while (remaining > 0) {
    final bytes = remaining > limitBytes ? limitBytes : remaining;
    chunks.add(PayloadChunk(
      id: '$identity#$index/$totalBytes',
      index: index,
      bytes: bytes,
    ));
    remaining -= bytes;
    index++;
  }
  return chunks;
}

class QuotaStatement {
  const QuotaStatement({
    required this.usedBytes,
    required this.limitBytes,
    required this.incomingBytes,
  });

  final int usedBytes;
  final int limitBytes;
  final int incomingBytes;

  int get remainingBytes =>
      limitBytes - usedBytes < 0 ? 0 : limitBytes - usedBytes;
  bool get fits => incomingBytes <= remainingBytes;
}

/// Plafon dinyatakan SEBELUM unggah/unduh, bukan saat gagal.
QuotaStatement quotaStatement({
  required int usedBytes,
  required int limitBytes,
  required int incomingBytes,
}) =>
    QuotaStatement(
      usedBytes: usedBytes,
      limitBytes: limitBytes,
      incomingBytes: incomingBytes,
    );

class StorageSlice {
  const StorageSlice({required this.name, required this.bytes});

  final String name;

  /// Null = ukuran tidak diketahui, dihitung jujur terpisah.
  final int? bytes;
}

class StorageAccounting {
  const StorageAccounting({required this.knownBytes, required this.unknownCount});

  final int knownBytes;
  final int unknownCount;
}

StorageAccounting storageAccounting(List<StorageSlice> slices) {
  var known = 0;
  var unknown = 0;
  for (final s in slices) {
    final b = s.bytes;
    if (b == null) {
      unknown++;
    } else {
      known += b;
    }
  }
  return StorageAccounting(knownBytes: known, unknownCount: unknown);
}
