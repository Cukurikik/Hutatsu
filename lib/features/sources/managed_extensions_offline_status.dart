import '../../l10n/app_localizations.dart';

/// Asal index katalog terkelola yang sedang tampil,
/// mengikuti rantai ketahanan offline: origin utama →
/// cermin cadangan → cache terakhir bagus → index
/// bawaan aplikasi. [none] berarti tidak ada index
/// yang lolos verifikasi (semua gagal) atau host
/// belum melaporkan apa pun — UI tidak boleh
/// mengarang asal.
enum ManagedExtIndexProvenance {
  livePrimary,
  liveMirror,
  cache,
  bundled,
  none,
}

/// Jenis kegagalan rantai index terakhir. Hanya jenis
/// tertutup ini yang sampai UI; pesan mentah kegagalan
/// (bisa memuat URL index) tidak pernah ditampilkan.
enum ManagedExtIndexFailure {
  none,
  network,
  invalidIndex,
  rollbackRejected,
  staleOrInvalidCache,
  noSource,
}

/// Status offline index dari host (ronde fetch/R2).
/// Layar hanya membaca status ini; ia tidak pernah
/// mengambil index sendiri. Retry manual diteruskan
/// ke seam host lewat callback layar, dan backoff
/// host ([retryAt]) dihormati UI: tombol retry tidak
/// menembak sebelum waktunya.
class ManagedExtensionsOfflineStatus {
  const ManagedExtensionsOfflineStatus({
    this.provenance = ManagedExtIndexProvenance.none,
    this.failure = ManagedExtIndexFailure.none,
    this.indexGeneratedAt,
    this.retryAt,
    this.loading = false,
    this.quarantinedCount = 0,
  });

  /// Host belum melaporkan status: UI tidak mengklaim
  /// asal apa pun.
  static const unknown = ManagedExtensionsOfflineStatus();

  final ManagedExtIndexProvenance provenance;
  final ManagedExtIndexFailure failure;

  /// Waktu index dibuat menurut host; umur katalog
  /// dihitung UI dari sini. Di masa depan (jam miring)
  /// umur tidak ditampilkan, bukan diklaim segar.
  final DateTime? indexGeneratedAt;

  /// Batas backoff retry berikutnya dari host
  /// (termasuk Retry-After server). Null = tidak ada
  /// backoff tercatat.
  final DateTime? retryAt;

  /// Rantai fetch sedang berjalan; katalog cache yang
  /// ada tetap tampil, retry manual dijeda.
  final bool loading;

  /// Jumlah entri dikarantina pipeline (gagal pindai/
  /// tanda tangan). Hanya hitungan yang tampil, tidak
  /// pernah nama entri karantina.
  final int quarantinedCount;

  bool get isLive =>
      provenance == ManagedExtIndexProvenance.livePrimary ||
      provenance == ManagedExtIndexProvenance.liveMirror;

  /// Semua lapis rantai gagal: tidak ada katalog yang
  /// boleh tampil, hanya status jujur + retry.
  bool get allFailed =>
      provenance == ManagedExtIndexProvenance.none &&
      failure != ManagedExtIndexFailure.none;

  /// Umur index; null bila tidak diketahui atau jam
  /// host di masa depan.
  Duration? ageAt(DateTime now) {
    final generated = indexGeneratedAt;
    if (generated == null) return null;
    final age = now.difference(generated);
    return age.isNegative ? null : age;
  }

  /// Basi untuk peringatan UI: katalog bukan live dan
  /// umurnya lewat sehari, atau umurnya tidak
  /// diketahui padahal bukan live. Cache/bawaan segar
  /// tetap dinyatakan asalnya tanpa klaim basi.
  bool isStaleAt(DateTime now) {
    if (isLive) return false;
    if (provenance == ManagedExtIndexProvenance.none) {
      return false;
    }
    final age = ageAt(now);
    return age == null || age > const Duration(hours: 24);
  }

  /// Sisa backoff; null bila retry boleh sekarang.
  Duration? retryWaitAt(DateTime now) {
    final at = retryAt;
    if (at == null) return null;
    final wait = at.difference(now);
    return wait.isNegative || wait == Duration.zero
        ? null
        : wait;
  }

  bool retryDueAt(DateTime now) =>
      !loading && retryWaitAt(now) == null;

  /// Ada yang perlu dinyatakan ke pengguna selain
  /// katalog live segar dari origin utama.
  bool get hasNotice =>
      loading ||
      failure != ManagedExtIndexFailure.none ||
      quarantinedCount > 0 ||
      provenance == ManagedExtIndexProvenance.liveMirror ||
      provenance == ManagedExtIndexProvenance.cache ||
      provenance == ManagedExtIndexProvenance.bundled;
}

/// Baris status jujur untuk banner katalog. Urutan:
/// memuat → asal katalog → kegagalan → umur/basi →
/// karantina → jadwal retry otomatis. Tidak ada nama
/// sumber, URL, atau pesan mentah di sini.
List<String> managedExtOfflineStatusLines(
  AppLocalizations l10n,
  ManagedExtensionsOfflineStatus status,
  DateTime now,
) {
  final lines = <String>[];
  if (status.loading) lines.add(l10n.managedExtIndexLoading);
  switch (status.provenance) {
    case ManagedExtIndexProvenance.livePrimary:
      lines.add(l10n.managedExtIndexLive);
    case ManagedExtIndexProvenance.liveMirror:
      lines.add(l10n.managedExtIndexMirror);
    case ManagedExtIndexProvenance.cache:
      lines.add(l10n.managedExtIndexCache);
    case ManagedExtIndexProvenance.bundled:
      lines.add(l10n.managedExtIndexBundled);
    case ManagedExtIndexProvenance.none:
      if (status.allFailed) {
        lines.add(l10n.managedExtIndexAllFailed);
      }
  }
  switch (status.failure) {
    case ManagedExtIndexFailure.none:
      break;
    case ManagedExtIndexFailure.network:
      lines.add(l10n.managedExtFailureNetwork);
    case ManagedExtIndexFailure.invalidIndex:
      lines.add(l10n.managedExtFailureInvalid);
    case ManagedExtIndexFailure.rollbackRejected:
      lines.add(l10n.managedExtFailureRollback);
    case ManagedExtIndexFailure.staleOrInvalidCache:
      lines.add(l10n.managedExtFailureStaleCache);
    case ManagedExtIndexFailure.noSource:
      lines.add(l10n.managedExtFailureNoSource);
  }
  final age = status.ageAt(now);
  if (age != null && !status.isLive) {
    if (age.inDays >= 1) {
      lines.add(l10n.managedExtIndexAgeDays(age.inDays));
    } else if (age.inHours >= 1) {
      lines.add(l10n.managedExtIndexAgeHours(age.inHours));
    }
  }
  if (status.isStaleAt(now)) {
    lines.add(l10n.managedExtIndexStale);
  }
  if (status.quarantinedCount > 0) {
    lines.add(
      l10n.managedExtQuarantinedCount(status.quarantinedCount),
    );
  }
  final wait = status.retryWaitAt(now);
  if (wait != null) {
    lines.add(
      wait.inHours >= 1
          ? l10n.managedExtRetryInHours(
              (wait.inMinutes / 60).ceil(),
            )
          : l10n.managedExtRetryInMinutes(
              wait.inMinutes < 1 ? 1 : wait.inMinutes,
            ),
    );
    lines.add(l10n.managedExtRetryAutomatic);
  }
  return lines;
}
