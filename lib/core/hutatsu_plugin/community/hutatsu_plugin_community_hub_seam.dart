/// Seam komunitas hub Ekstensi Terkelola.
///
/// Kontrak antara sumber kandidat komunitas (loader
/// record/fetcher wilayahnya, di luar file ini) dan hub
/// phone/TV. Jalur komunitas — Aniyomi/Mihon,
/// CloudStream, LNReader/Shosetsu, Hayase, Shiru, dan
/// repo komunitas lain — selalu **belum terverifikasi**,
/// betapa pun lengkap ceknya, dan tidak pernah
/// terpasang otomatis: memuat/menyegarkan katalog hanya
/// menghasilkan tampilan, sedangkan rencana pasang
/// hanya lahir dari ketukan eksplisit pengguna yang
/// mengakui label belum terverifikasi
/// ([HutatsuCommunityHubSeam.planExplicitInstall]).
///
/// Sebelum entri boleh tampil sebagai pilihan pasang,
/// seam ini memeriksa fail-closed:
/// - gate profil: identitas belum termuat / Kids /
///   incognito menyembunyikan seluruh katalog komunitas
///   (nama tidak dirender, hitungan tidak dibocorkan);
/// - NSFW: terdeklarasi 18+ **dan** tidak terdeklarasi
///   sama-sama disembunyikan tanpa toggle 18+;
///   deklarasi yang bertentangan dengan manifest
///   ditahan;
/// - tanda tangan: hanya penandatangan konsisten
///   dengan sidik jari tercantum yang lolos —
///   berubah/belum dicek/hilang ditahan;
/// - hash: SHA-256 artefak manifest dan pin entry
///   wajib 64 hex huruf kecil;
/// - pindai dasar + karantina singkat: hanya status
///   pindai lolos dan masa karantina yang sudah lewat
///   yang lolos — menunggu/gagal/karantina/baru
///   ditahan dan dihitung jujur tanpa nama;
/// - kandidat resmi tidak dilabel ulang komunitas,
///   duplikat id pertama menang, dan katalog dibatasi
///   [hutatsuCommunityHubMaxEntries] entri.
///
/// Seam ini tidak mengunduh, tidak memasang, dan tidak
/// menjalankan kode arbitrer apa pun. Hasil rencana
/// yang siap hanya menyerahkan kandidat + konfirmasi
/// terikat pin ke installer host; installer wajib
/// memvalidasi ulang gate + cek terkini tepat sebelum
/// mengambil byte (keadaan bisa berubah selama dialog
/// terbuka) dan byte tetap melewati gerbang
/// hash/tanda tangan ekosistemnya sebelum muat.
/// Status pindai/tanda tangan di sini adalah klaim
/// index/pipeline komunitas yang diserahkan loader —
/// seam memeriksa konsistensinya, bukan membuktikan
/// sumbernya tepercaya, jadi label belum terverifikasi
/// tidak pernah dicabut oleh cek ini.
library;

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../install/hutatsu_plugin_install_wiring.dart';

/// Batas entri komunitas yang dievaluasi hub sekali
/// muat; sisanya ditahan dan dihitung, bukan dirender
/// tanpa batas dari loader yang tidak tepercaya.
const int hutatsuCommunityHubMaxEntries = 200;

enum HutatsuCommunityEcosystem {
  aniyomiMihon,
  cloudStream,
  lnReaderShosetsu,
  hayase,
  shiru,
  other,
}

extension HutatsuCommunityEcosystemLabel
    on HutatsuCommunityEcosystem {
  String get label => switch (this) {
    HutatsuCommunityEcosystem.aniyomiMihon =>
      'Aniyomi/Mihon',
    HutatsuCommunityEcosystem.cloudStream =>
      'CloudStream',
    HutatsuCommunityEcosystem.lnReaderShosetsu =>
      'LNReader/Shosetsu',
    HutatsuCommunityEcosystem.hayase => 'Hayase',
    HutatsuCommunityEcosystem.shiru => 'Shiru',
    HutatsuCommunityEcosystem.other => 'Komunitas lain',
  };
}

/// Konsistensi penandatangan terhadap pin yang sudah
/// dikenal untuk ekstensi ini. Hanya [consistent]
/// yang boleh tampil sebagai pilihan pasang.
enum HutatsuCommunitySignerStatus {
  consistent,
  changed,
  unchecked,
  missing,
}

/// Status pindai dasar pipeline komunitas. Hanya
/// [passed] yang boleh tampil sebagai pilihan pasang.
enum HutatsuCommunityScanStatus {
  passed,
  pending,
  failed,
  quarantined,
  unknown,
}

/// Deklarasi NSFW dari index komunitas. [undeclared]
/// diperlakukan sebagai 18+ (fail-closed), bukan aman.
enum HutatsuCommunityNsfwDeclaration {
  declaredSafe,
  declaredAdult,
  undeclared,
}

/// Satu entri katalog komunitas siap dievaluasi hub.
///
/// [candidate] wajib jalur komunitas/sideload
/// (belum terverifikasi); kandidat resmi ditahan seam
/// supaya tidak dilabel ulang atau ditawarkan pasang
/// manual. [quarantineUntil] adalah akhir karantina
/// singkat sesudah entri pertama muncul/berubah:
/// sebelum waktu itu entri ditahan walau pindai lolos.
class HutatsuCommunityHubEntry {
  const HutatsuCommunityHubEntry({
    required this.candidate,
    required this.ecosystem,
    required this.signerStatus,
    required this.scanStatus,
    required this.nsfwDeclaration,
    this.signerFingerprint,
    this.quarantineUntil,
  });

  final HutatsuPluginCatalogCandidate candidate;
  final HutatsuCommunityEcosystem ecosystem;
  final HutatsuCommunitySignerStatus signerStatus;
  final HutatsuCommunityScanStatus scanStatus;
  final HutatsuCommunityNsfwDeclaration nsfwDeclaration;

  /// Sidik jari penandatangan tercantum (ditampilkan
  /// apa adanya di dialog; bukan bukti terverifikasi).
  final String? signerFingerprint;
  final DateTime? quarantineUntil;

  HutatsuPluginManifest get manifest => candidate.manifest;
  String get id => manifest.id;

  /// Selalu true: cek seam tidak pernah menaikkan
  /// komunitas menjadi terverifikasi.
  bool get unverified => true;

  /// 18+ efektif fail-closed: manifest NSFW,
  /// terdeklarasi dewasa, atau tidak terdeklarasi.
  bool get effectiveNsfw =>
      manifest.nsfw ||
      nsfwDeclaration !=
          HutatsuCommunityNsfwDeclaration.declaredSafe;
}

enum HutatsuCommunityHubBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  nsfwDeclarationMismatch,
  officialCandidate,
  duplicateId,
  catalogCapExceeded,
  signerChanged,
  signerUnchecked,
  signerMissing,
  signerFingerprintMissing,
  artifactHashMalformed,
  entryPinMalformed,
  scanPending,
  scanFailed,
  scanQuarantined,
  scanUnknown,
  quarantineActive,
}

/// Hasil evaluasi katalog untuk satu konteks profil.
class HutatsuCommunityHubView {
  const HutatsuCommunityHubView({
    required this.visible,
    required this.withheldCount,
    required this.hiddenNsfwCount,
    required this.gateBlocked,
  });

  /// Entri yang boleh tampil berlabel belum
  /// terverifikasi dan ditawarkan pasang eksplisit.
  final List<HutatsuCommunityHubEntry> visible;

  /// Entri ditahan cek tanda tangan/hash/pindai/
  /// karantina/duplikat/batas katalog. Dihitung jujur
  /// tanpa nama; selalu 0 saat gate profil tertutup
  /// supaya hitungan tidak membocorkan katalog.
  final int withheldCount;

  /// Entri disembunyikan filter 18+ (nama tidak
  /// dirender). Selalu 0 saat gate profil tertutup.
  final int hiddenNsfwCount;

  /// Identitas belum termuat/Kids/incognito.
  final bool gateBlocked;
}

enum HutatsuCommunityInstallDecision {
  readyExplicitManual,
  notExplicit,
  unverifiedNotAcknowledged,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  withheld,
}

/// Rencana pasang komunitas. Hanya
/// [HutatsuCommunityInstallDecision.readyExplicitManual]
/// yang membawa [confirmation]; rencana lain tidak
/// boleh menyentuh installer.
class HutatsuCommunityInstallPlan {
  const HutatsuCommunityInstallPlan(
    this.decision, {
    this.block,
    this.confirmation,
  });

  final HutatsuCommunityInstallDecision decision;
  final HutatsuCommunityHubBlock? block;
  final HutatsuPluginInstallConfirmation? confirmation;

  bool get isReady =>
      decision ==
          HutatsuCommunityInstallDecision
              .readyExplicitManual &&
      confirmation != null;
}

abstract final class HutatsuCommunityHubSeam {
  static final RegExp _sha256Hex = RegExp(
    r'^[0-9a-f]{64}$',
  );

  static bool _gateBlocked(
    HutatsuPluginGateContext context,
  ) =>
      !context.identityLoaded ||
      context.isKids ||
      context.isIncognito;

  /// Alasan entri ditahan cek katalog, atau null bila
  /// lolos semua cek tanda tangan/hash/pindai/
  /// karantina pada [now]. Gate profil dan filter
  /// 18+ dievaluasi terpisah di [evaluate]/rencana.
  static HutatsuCommunityHubBlock? catalogBlock(
    HutatsuCommunityHubEntry entry, {
    required DateTime now,
  }) {
    if (!entry.candidate.unverified) {
      return HutatsuCommunityHubBlock.officialCandidate;
    }
    final declaration = entry.nsfwDeclaration;
    if (entry.manifest.nsfw &&
        declaration ==
            HutatsuCommunityNsfwDeclaration
                .declaredSafe) {
      return HutatsuCommunityHubBlock
          .nsfwDeclarationMismatch;
    }
    if (!entry.manifest.nsfw &&
        declaration ==
            HutatsuCommunityNsfwDeclaration
                .declaredAdult) {
      return HutatsuCommunityHubBlock
          .nsfwDeclarationMismatch;
    }
    switch (entry.signerStatus) {
      case HutatsuCommunitySignerStatus.changed:
        return HutatsuCommunityHubBlock.signerChanged;
      case HutatsuCommunitySignerStatus.unchecked:
        return HutatsuCommunityHubBlock.signerUnchecked;
      case HutatsuCommunitySignerStatus.missing:
        return HutatsuCommunityHubBlock.signerMissing;
      case HutatsuCommunitySignerStatus.consistent:
        break;
    }
    final fingerprint = entry.signerFingerprint?.trim();
    // Sidik jari dari index komunitas tidak tepercaya:
    // batasi panjang/karakter supaya tidak membanjiri
    // atau memalsukan dialog konfirmasi.
    if (fingerprint == null ||
        fingerprint.isEmpty ||
        fingerprint.length > 128 ||
        fingerprint.contains(RegExp(r'\s'))) {
      return HutatsuCommunityHubBlock
          .signerFingerprintMissing;
    }
    if (!_sha256Hex.hasMatch(entry.manifest.sha256)) {
      return HutatsuCommunityHubBlock
          .artifactHashMalformed;
    }
    if (!_sha256Hex.hasMatch(
      entry.candidate.entrySha256Pin,
    )) {
      return HutatsuCommunityHubBlock.entryPinMalformed;
    }
    switch (entry.scanStatus) {
      case HutatsuCommunityScanStatus.pending:
        return HutatsuCommunityHubBlock.scanPending;
      case HutatsuCommunityScanStatus.failed:
        return HutatsuCommunityHubBlock.scanFailed;
      case HutatsuCommunityScanStatus.quarantined:
        return HutatsuCommunityHubBlock.scanQuarantined;
      case HutatsuCommunityScanStatus.unknown:
        return HutatsuCommunityHubBlock.scanUnknown;
      case HutatsuCommunityScanStatus.passed:
        break;
    }
    final until = entry.quarantineUntil;
    if (until != null && now.isBefore(until)) {
      return HutatsuCommunityHubBlock.quarantineActive;
    }
    return null;
  }

  /// Evaluasi katalog untuk ditampilkan hub. Fungsi
  /// ini murni tampilan: tidak menghasilkan aksi
  /// pasang dan tidak menyentuh installer, jadi
  /// memuat/menyegarkan katalog tidak pernah memasang.
  static HutatsuCommunityHubView evaluate(
    List<HutatsuCommunityHubEntry> entries, {
    required HutatsuPluginGateContext context,
    required DateTime now,
  }) {
    if (_gateBlocked(context)) {
      return const HutatsuCommunityHubView(
        visible: [],
        withheldCount: 0,
        hiddenNsfwCount: 0,
        gateBlocked: true,
      );
    }
    final visible = <HutatsuCommunityHubEntry>[];
    final seen = <String>{};
    var withheld = 0;
    var hiddenNsfw = 0;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (i >= hutatsuCommunityHubMaxEntries) {
        withheld++;
        continue;
      }
      if (!seen.add(entry.id)) {
        withheld++;
        continue;
      }
      if (catalogBlock(entry, now: now) != null) {
        withheld++;
        continue;
      }
      if (entry.effectiveNsfw &&
          !context.adultToggle18) {
        hiddenNsfw++;
        continue;
      }
      visible.add(entry);
    }
    return HutatsuCommunityHubView(
      visible: List.unmodifiable(visible),
      withheldCount: withheld,
      hiddenNsfwCount: hiddenNsfw,
      gateBlocked: false,
    );
  }

  /// Rencana pasang hanya dari ketukan eksplisit
  /// pengguna pada entri yang ditampilkan, sesudah
  /// pengakuan label belum terverifikasi. Tanpa
  /// keduanya selalu terblokir — jalur muat/refresh/
  /// retry latar tidak punya cara membuat rencana
  /// siap. Gate dan cek katalog dievaluasi ulang
  /// dengan konteks/[now] segar pemanggil.
  static HutatsuCommunityInstallPlan planExplicitInstall(
    HutatsuCommunityHubEntry entry, {
    required HutatsuPluginGateContext context,
    required DateTime now,
    bool explicitTap = false,
    bool unverifiedAcknowledged = false,
  }) {
    if (!context.identityLoaded) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision
            .identityNotLoaded,
      );
    }
    if (context.isKids) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision.kidsProfile,
      );
    }
    if (context.isIncognito) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision.incognito,
      );
    }
    if (!explicitTap) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision.notExplicit,
      );
    }
    if (!unverifiedAcknowledged) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision
            .unverifiedNotAcknowledged,
      );
    }
    final block = catalogBlock(entry, now: now);
    if (block != null) {
      return HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision.withheld,
        block: block,
      );
    }
    if (entry.effectiveNsfw &&
        !context.adultToggle18) {
      return const HutatsuCommunityInstallPlan(
        HutatsuCommunityInstallDecision
            .nsfwNeedsAdultToggle,
      );
    }
    return HutatsuCommunityInstallPlan(
      HutatsuCommunityInstallDecision
          .readyExplicitManual,
      confirmation:
          HutatsuPluginInstallConfirmation
              .fromDisplayedCandidate(
                entry.candidate,
                unverifiedAcknowledged: true,
              ),
    );
  }
}
