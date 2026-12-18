/// Katalog ekstensi komunitas (Ekstensi Terkelola, jalur komunitas).
///
/// Desain owner (18 Des 2026): ekstensi resmi per-situs terkelola
/// otomatis, tetapi jalur komunitas (Aniyomi/Mihon, CloudStream,
/// LNReader/Shosetsu, Hayase, Shiru, dan repo lain) TIDAK pernah
/// terpasang otomatis. Pengguna memilih sendiri item yang diunduh dan
/// dipasang dari aplikasi, setiap item berlabel belum terverifikasi,
/// dan cek tanda tangan konsisten / hash / pindai dasar / karantina
/// berjalan sebelum item boleh dipasang.
///
/// Irisan ini murni logika + seam: tidak mengunduh, tidak memasang,
/// dan tidak menjalankan ekstensi apa pun. Aksi pasang hanya lahir
/// dari ketukan eksplisit pengguna per item lewat
/// [CommunityInstallPlanner.planExplicitInstall]; memuat katalog
/// tidak pernah menghasilkan aksi pasang. Pemasangan nyata tetap
/// milik manajer per ekosistem (gerbang DEX dsb.) yang dihubungkan
/// lewat callback UI pada ronde wiring.
library;

/// Jalur komunitas yang dikenal katalog. [other] menampung repo
/// komunitas di luar ekosistem bernama; ia tidak lebih dipercaya
/// daripada yang lain — semuanya belum terverifikasi.
enum CommunityEcosystem {
  aniyomiMihon,
  cloudstream,
  lnreaderShosetsu,
  hayase,
  shiru,
  other,
}

/// Hasil pindai dasar paket sebelum item boleh tampil untuk dipasang.
///
/// [quarantined] dan [failed] menyembunyikan item dari katalog
/// (dihitung, bukan ditampilkan sebagai bisa dipasang);
/// [notScanned] tampil dengan status jujur tetapi tidak bisa
/// dipasang sampai pindai lolos.
enum CommunityScanStatus { notScanned, passed, quarantined, failed }

/// Satu entri katalog komunitas dari index komunitas (fixture/index
/// sendiri pada irisan ini; tidak ada isi ekstensi yang diunduh).
class CommunityExtensionEntry {
  const CommunityExtensionEntry({
    required this.id,
    required this.name,
    required this.ecosystem,
    required this.version,
    required this.sourceRepoLabel,
    this.nsfwDeclared,
    this.packageSha256,
    this.signerFingerprint,
    this.signerConsistent,
    this.scanStatus = CommunityScanStatus.notScanned,
  });

  /// Identitas stabil dalam katalog (ekosistem + paket/plugin).
  final String id;
  final String name;
  final CommunityEcosystem ecosystem;
  final String version;

  /// Nama repo asal sebagaimana dinyatakan index (bukan bukti asal).
  final String sourceRepoLabel;

  /// Deklarasi NSFW index: true = 18+, false = dinyatakan aman,
  /// null = tidak ditandai. Null diperlakukan fail-closed sama
  /// seperti true selama toggle 18+ mati.
  final bool? nsfwDeclared;

  /// Hash SHA-256 paket menurut index, bila dinyatakan. Kehadiran
  /// hash bukan verifikasi: ia hanya bahan cek saat unduh nyata.
  final String? packageSha256;

  /// Fingerprint penandatangan menurut index, bila dinyatakan.
  final String? signerFingerprint;

  /// Konsistensi penandatangan terhadap pin/index sebelumnya:
  /// true konsisten, false berubah, null belum dicek. Berubah =
  /// tidak bisa dipasang dari jalur ini.
  final bool? signerConsistent;

  final CommunityScanStatus scanStatus;

  /// Selalu true: jalur komunitas tidak pernah diklaim terverifikasi,
  /// betapa pun lengkap hash/tanda tangan/pindainya.
  bool get unverified => true;

  bool get hasWellFormedHash {
    final hash = packageSha256;
    if (hash == null) return false;
    return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash.trim());
  }

  bool get hasSigner =>
      signerFingerprint != null && signerFingerprint!.trim().isNotEmpty;
}

/// Konteks gerbang saat katalog ditampilkan / aksi direncanakan.
///
/// Semua default fail-closed: identitas belum termuat, Kids, dan
/// incognito memblokir; NSFW mati menyembunyikan item 18+ maupun
/// yang tidak ditandai.
class CommunityGateContext {
  const CommunityGateContext({
    this.identityLoaded = false,
    this.isKids = false,
    this.incognito = false,
    this.nsfwAllowed = false,
  });

  /// Identitas profil/akun sudah termuat untuk pengguna saat ini
  /// (padanan `isLoadedForCurrentUser`); sebelum itu tidak ada
  /// katalog komunitas yang tampil atau bisa dipasang.
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Toggle 18+ pengguna (padanan `PlaybackPrefs.nsfwSources`).
  final bool nsfwAllowed;
}

/// Alasan sebuah item tidak bisa dipasang sekarang. Urutan enum =
/// urutan prioritas pelaporan (gerbang identitas/profil dulu).
enum CommunityBlockReason {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNotAllowed,
  nsfwUnmarked,
  quarantined,
  scanFailed,
  scanPending,
  signerChanged,
  signerUnchecked,
  hashMissing,
  notExplicit,
  installerUnavailable,
}

/// Keputusan untuk satu item: boleh direncanakan pasang, atau
/// terblokir dengan alasan jujur untuk ditampilkan.
class CommunityInstallDecision {
  const CommunityInstallDecision.allow()
      : allowed = true,
        reason = null;
  const CommunityInstallDecision.block(this.reason) : allowed = false;

  final bool allowed;
  final CommunityBlockReason? reason;
}

/// Keadaan muat katalog untuk UI: gagal dan kosong adalah status
/// jujur yang tampil, bukan layar kosong diam-diam.
sealed class CommunityCatalogState {
  const CommunityCatalogState();
}

class CommunityCatalogLoading extends CommunityCatalogState {
  const CommunityCatalogLoading();
}

class CommunityCatalogReady extends CommunityCatalogState {
  const CommunityCatalogReady(this.entries);
  final List<CommunityExtensionEntry> entries;
}

class CommunityCatalogFailed extends CommunityCatalogState {
  const CommunityCatalogFailed(this.message);
  final String message;
}

/// Hasil saring katalog untuk satu konteks gerbang.
class CommunityCatalogView {
  const CommunityCatalogView({
    required this.visible,
    required this.hiddenNsfwCount,
    required this.quarantinedCount,
    required this.catalogHidden,
  });

  /// Item yang tampil (termasuk yang terblokir pindai/tanda tangan,
  /// dengan alasannya). Item karantina/gagal pindai tidak tampil.
  final List<CommunityExtensionEntry> visible;

  /// Item disembunyikan filter 18+ (terdeklarasi atau tak ditandai).
  final int hiddenNsfwCount;

  /// Item dikarantina / gagal pindai: dihitung untuk status jujur,
  /// tidak ditampilkan sebagai pilihan pasang.
  final int quarantinedCount;

  /// True bila seluruh katalog disembunyikan gerbang profil
  /// (identitas belum termuat / Kids / incognito).
  final bool catalogHidden;
}

/// Perencana murni katalog + aksi pasang komunitas. Tanpa I/O,
/// tanpa unduhan: ia hanya memutuskan apa yang tampil dan apakah
/// ketukan eksplisit pengguna boleh diteruskan ke pemasang nyata.
abstract final class CommunityInstallPlanner {
  static bool _catalogHidden(CommunityGateContext gate) =>
      !gate.identityLoaded || gate.isKids || gate.incognito;

  static CommunityCatalogView view(
    List<CommunityExtensionEntry> entries,
    CommunityGateContext gate,
  ) {
    if (_catalogHidden(gate)) {
      return const CommunityCatalogView(
        visible: [],
        hiddenNsfwCount: 0,
        quarantinedCount: 0,
        catalogHidden: true,
      );
    }
    final visible = <CommunityExtensionEntry>[];
    final seenIds = <String>{};
    var hiddenNsfw = 0;
    var quarantined = 0;
    for (final entry in entries) {
      // Entri malformed (id/nama kosong) dan id duplikat tidak
      // pernah tampil sebagai pilihan pasang: yang pertama menang,
      // sisanya dihitung bersama karantina untuk status jujur.
      if (entry.id.trim().isEmpty ||
          entry.name.trim().isEmpty ||
          !seenIds.add(entry.id)) {
        quarantined++;
        continue;
      }
      if (entry.scanStatus == CommunityScanStatus.quarantined ||
          entry.scanStatus == CommunityScanStatus.failed) {
        quarantined++;
        continue;
      }
      if (!gate.nsfwAllowed && entry.nsfwDeclared != false) {
        hiddenNsfw++;
        continue;
      }
      visible.add(entry);
    }
    return CommunityCatalogView(
      visible: List.unmodifiable(visible),
      hiddenNsfwCount: hiddenNsfw,
      quarantinedCount: quarantined,
      catalogHidden: false,
    );
  }

  /// Keputusan tampil-untuk-pasang tanpa ketukan: dipakai UI untuk
  /// mengaktifkan/menonaktifkan tombol beserta alasannya. Ini bukan
  /// izin pasang — izin hanya dari [planExplicitInstall].
  static CommunityInstallDecision assess(
    CommunityExtensionEntry entry,
    CommunityGateContext gate, {
    required bool installerAvailable,
  }) {
    if (!gate.identityLoaded) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.identityNotLoaded,
      );
    }
    if (gate.isKids) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.kidsProfile,
      );
    }
    if (gate.incognito) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.incognito,
      );
    }
    if (!gate.nsfwAllowed && entry.nsfwDeclared == true) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.nsfwNotAllowed,
      );
    }
    if (!gate.nsfwAllowed && entry.nsfwDeclared == null) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.nsfwUnmarked,
      );
    }
    switch (entry.scanStatus) {
      case CommunityScanStatus.quarantined:
        return const CommunityInstallDecision.block(
          CommunityBlockReason.quarantined,
        );
      case CommunityScanStatus.failed:
        return const CommunityInstallDecision.block(
          CommunityBlockReason.scanFailed,
        );
      case CommunityScanStatus.notScanned:
        return const CommunityInstallDecision.block(
          CommunityBlockReason.scanPending,
        );
      case CommunityScanStatus.passed:
        break;
    }
    if (entry.signerConsistent == false) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.signerChanged,
      );
    }
    if (entry.signerConsistent == null || !entry.hasSigner) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.signerUnchecked,
      );
    }
    if (!entry.hasWellFormedHash) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.hashMissing,
      );
    }
    if (!installerAvailable) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.installerUnavailable,
      );
    }
    return const CommunityInstallDecision.allow();
  }

  /// Satu-satunya jalan menuju aksi pasang: ketukan eksplisit
  /// pengguna pada item ini, sesudah konfirmasi label belum
  /// terverifikasi. Tanpa ketukan eksplisit selalu terblokir —
  /// tidak ada jalur otomatis dari memuat/menyegarkan katalog.
  static CommunityInstallDecision planExplicitInstall(
    CommunityExtensionEntry entry,
    CommunityGateContext gate, {
    required bool explicitUserTap,
    required bool installerAvailable,
  }) {
    if (!explicitUserTap) {
      return const CommunityInstallDecision.block(
        CommunityBlockReason.notExplicit,
      );
    }
    return assess(entry, gate, installerAvailable: installerAvailable);
  }
}
