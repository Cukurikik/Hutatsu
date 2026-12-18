/// Keputusan promosi karantina paket ekstensi komunitas
/// (Ekstensi Terkelola 6.3).
///
/// Paket komunitas masuk prefix karantina pipeline
/// publish (R2.2) dengan `verified: false` dan masa
/// karantina 7 hari. Modul ini adalah seam keputusan
/// MURNI yang menentukan apakah satu paket karantina
/// sudah layak TAMPIL dan DIPILIH SENDIRI oleh pengguna
/// dari aplikasi. Promosi BUKAN verifikasi resmi dan
/// tidak mengubah paket komunitas menjadi resmi:
/// keputusan yang lolos tetap berlabel belum
/// terverifikasi, `verified` tetap false, dan tidak
/// pernah memicu unduhan atau pemasangan otomatis.
/// Pasang tetap hanya lewat ketukan eksplisit pengguna
/// per item di jalur katalog komunitas.
///
/// Fail-closed, tiga hasil:
/// * `blocked` — blokir keras: identitas rusak/duplikat,
///   konflik dengan paket resmi, sumber blacklist,
///   klaim terverifikasi/resmi palsu, penandatangan
///   berubah/tidak konsisten/hilang, hash hilang/rusak/
///   tidak cocok, catatan karantina tanpa waktu mulai.
/// * `held` — ditahan sementara: masa karantina 7 hari
///   belum lewat (termasuk waktu mulai di masa depan),
///   pindai dasar gagal/menunggu/belum diketahui, atau
///   gerbang tampil menahan (identitas belum termuat,
///   profil Kids, incognito, NSFW/tidak ditandai tanpa
///   toggle 18+).
/// * `promoted` — layak tampil/dipilih pengguna sendiri,
///   tetap belum terverifikasi dan tidak otomatis.
///
/// Semua alasan yang berlaku dikumpulkan sebagai enum
/// terstruktur (bukan pesan mentah dari pipeline/index,
/// yang bisa memuat URL atau teks tak tepercaya), dalam
/// urutan prioritas tetap. Modul ini tidak mengunduh,
/// tidak menjalankan, dan tidak memasang apa pun; ia
/// hanya membaca metadata yang diserahkan pemanggil.
library;

/// Masa karantina wajib paket komunitas sebelum boleh
/// dipromosikan tampil (R2.2: karantina 7 hari).
const Duration hutatsuQuarantinePromotionPeriod =
    Duration(days: 7);

/// Batas jumlah kandidat per evaluasi batch; di atas
/// ini seluruh batch diblokir agar index raksasa tidak
/// bisa membanjiri keputusan promosi.
const int hutatsuQuarantinePromotionMaxBatch = 512;

/// Hasil keputusan promosi karantina.
enum HutatsuQuarantinePromotionOutcome {
  /// Layak tampil dan dipilih sendiri oleh pengguna;
  /// tetap belum terverifikasi, tidak otomatis.
  promoted,

  /// Ditahan sementara; bisa lolos sesudah syarat
  /// sementara (waktu/pindai/gerbang tampil) terpenuhi.
  held,

  /// Diblokir keras; tidak boleh tampil sebagai
  /// pilihan pasang dalam keadaan metadata ini.
  blocked,
}

/// Alasan terstruktur keputusan promosi. Urutan
/// deklarasi adalah urutan prioritas laporan.
enum HutatsuQuarantinePromotionReason {
  /// Batch melebihi batas jumlah kandidat.
  batchTooLarge,

  /// Identitas paket kosong/rusak.
  malformedIdentity,

  /// Identitas sama muncul lebih dari sekali dalam
  /// batch atau sudah ada sebagai paket komunitas
  /// lain yang terpromosi.
  duplicateIdentity,

  /// Identitas paket/situs bertabrakan dengan paket
  /// resmi terkelola; komunitas tidak boleh menyamar
  /// atau menimpa jalur resmi.
  officialIdentityConflict,

  /// Sumber masuk blacklist (animeindo.cloud,
  /// myanimeku.com) — ditolak, tidak di-retry.
  blacklistedSource,

  /// Host sumber hilang/tidak bisa diurai; asal paket
  /// tidak bisa dibuktikan bukan blacklist.
  sourceMissing,

  /// Paket komunitas mengaku terverifikasi/resmi.
  /// Promosi tidak pernah mengabulkan klaim itu.
  falseVerificationClaim,

  /// Waktu mulai karantina tidak tercatat.
  quarantineStartMissing,

  /// Waktu mulai karantina berada di masa depan
  /// terhadap jam keputusan; masa belum bisa dibuktikan
  /// lewat.
  quarantineStartInFuture,

  /// Masa karantina 7 hari belum lewat.
  quarantinePeriodNotElapsed,

  /// Fingerprint penandatangan hilang/rusak.
  signerMissing,

  /// Penandatangan berubah dari pin pertama tercatat.
  signerChanged,

  /// Riwayat penandatangan tidak konsisten atau belum
  /// terbukti konsisten.
  signerInconsistent,

  /// Hash yang diharapkan dan/atau hash aktual hilang.
  hashMissing,

  /// Hash bukan SHA-256 hex 64 karakter yang sah.
  hashMalformed,

  /// Hash aktual tidak sama dengan hash yang
  /// diharapkan dari index/manifest.
  hashMismatch,

  /// Pindai dasar gagal.
  scanFailed,

  /// Pindai dasar menunggu atau statusnya belum
  /// diketahui.
  scanPending,

  /// Identitas profil belum termuat; gerbang tampil
  /// tidak bisa dibuktikan aman.
  identityNotLoaded,

  /// Profil Kids aktif; katalog komunitas tidak tampil.
  kidsProfile,

  /// Mode incognito aktif; katalog komunitas tidak
  /// tampil.
  incognitoProfile,

  /// Paket terdeklarasi NSFW atau tidak ditandai,
  /// sedangkan toggle 18+ mati.
  nsfwWithoutAdultToggle,
}

extension HutatsuQuarantinePromotionReasonInfo
    on HutatsuQuarantinePromotionReason {
  /// True bila alasan ini blokir keras; false bila
  /// hanya menahan sementara.
  bool get isBlocking => switch (this) {
        HutatsuQuarantinePromotionReason.batchTooLarge ||
        HutatsuQuarantinePromotionReason.malformedIdentity ||
        HutatsuQuarantinePromotionReason.duplicateIdentity ||
        HutatsuQuarantinePromotionReason
            .officialIdentityConflict ||
        HutatsuQuarantinePromotionReason.blacklistedSource ||
        HutatsuQuarantinePromotionReason.sourceMissing ||
        HutatsuQuarantinePromotionReason
            .falseVerificationClaim ||
        HutatsuQuarantinePromotionReason
            .quarantineStartMissing ||
        HutatsuQuarantinePromotionReason.signerMissing ||
        HutatsuQuarantinePromotionReason.signerChanged ||
        HutatsuQuarantinePromotionReason.signerInconsistent ||
        HutatsuQuarantinePromotionReason.hashMissing ||
        HutatsuQuarantinePromotionReason.hashMalformed ||
        HutatsuQuarantinePromotionReason.hashMismatch =>
          true,
        HutatsuQuarantinePromotionReason
            .quarantineStartInFuture ||
        HutatsuQuarantinePromotionReason
            .quarantinePeriodNotElapsed ||
        HutatsuQuarantinePromotionReason.scanFailed ||
        HutatsuQuarantinePromotionReason.scanPending ||
        HutatsuQuarantinePromotionReason.identityNotLoaded ||
        HutatsuQuarantinePromotionReason.kidsProfile ||
        HutatsuQuarantinePromotionReason.incognitoProfile ||
        HutatsuQuarantinePromotionReason
            .nsfwWithoutAdultToggle =>
          false,
      };
}

/// Status pindai dasar dari pipeline publish.
enum HutatsuQuarantineScanStatus {
  passed,
  failed,
  pending,
  unknown,
}

/// Deklarasi NSFW paket. `undeclared` diperlakukan
/// sama seperti NSFW oleh gerbang 18+ (fail-closed),
/// sejalan katalog komunitas.
enum HutatsuQuarantineNsfwDeclaration {
  declaredNsfw,
  declaredSafe,
  undeclared,
}

/// Satu kandidat paket komunitas di karantina.
/// Metadata saja; bukan paket dan bukan kode.
class HutatsuQuarantineCandidate {
  const HutatsuQuarantineCandidate({
    required this.packageId,
    this.siteId,
    this.sourceHost,
    this.quarantinedAt,
    this.signerFingerprint,
    this.pinnedSignerFingerprint,
    this.signerHistoryConsistent,
    this.expectedSha256,
    this.actualSha256,
    this.scanStatus = HutatsuQuarantineScanStatus.unknown,
    this.nsfwDeclaration =
        HutatsuQuarantineNsfwDeclaration.undeclared,
    this.claimsVerified = false,
    this.claimsOfficial = false,
  });

  /// Identitas paket komunitas (mis. package id
  /// ekosistem asal). Dinormalisasi huruf kecil saat
  /// dibandingkan.
  final String packageId;

  /// Id situs yang dilayani paket, bila ada; dipakai
  /// untuk konflik dengan situs resmi.
  final String? siteId;

  /// Host sumber paket (atau URL sumber; host-nya yang
  /// diambil) untuk cek blacklist.
  final String? sourceHost;

  /// Waktu paket masuk karantina. Null berarti tidak
  /// tercatat dan memblokir promosi.
  final DateTime? quarantinedAt;

  /// Fingerprint SHA-256 penandatangan paket saat ini
  /// (hex, boleh berpisah titik dua).
  final String? signerFingerprint;

  /// Fingerprint penandatangan pertama tercatat (pin).
  /// Beda dari [signerFingerprint] berarti berubah.
  final String? pinnedSignerFingerprint;

  /// Riwayat penandatangan konsisten di seluruh versi
  /// tercatat. Null berarti belum terbukti dan
  /// memblokir (fail-closed).
  final bool? signerHistoryConsistent;

  /// SHA-256 yang diharapkan dari index/manifest.
  final String? expectedSha256;

  /// SHA-256 aktual paket sebagaimana dihitung
  /// pipeline; modul ini tidak mengunduh paket.
  final String? actualSha256;

  final HutatsuQuarantineScanStatus scanStatus;
  final HutatsuQuarantineNsfwDeclaration nsfwDeclaration;

  /// Klaim paket/index bahwa paket ini terverifikasi.
  /// Untuk komunitas klaim ini selalu ditolak.
  final bool claimsVerified;

  /// Klaim paket/index bahwa paket ini resmi.
  /// Untuk komunitas klaim ini selalu ditolak.
  final bool claimsOfficial;
}

/// Konteks keputusan: jam, gerbang tampil profil, dan
/// himpunan identitas pembanding. Semua himpunan
/// disalin tak bisa diubah.
class HutatsuQuarantinePromotionContext {
  HutatsuQuarantinePromotionContext({
    required this.now,
    this.identityLoaded = false,
    this.isKidsProfile = false,
    this.isIncognito = false,
    this.adultToggleEnabled = false,
    Set<String> officialPackageIds = const {},
    Set<String> officialSiteIds = const {},
    Set<String> promotedCommunityPackageIds = const {},
  })  : officialPackageIds = Set.unmodifiable(
          officialPackageIds.map(_normalizeId),
        ),
        officialSiteIds = Set.unmodifiable(
          officialSiteIds.map(_normalizeId),
        ),
        promotedCommunityPackageIds = Set.unmodifiable(
          promotedCommunityPackageIds.map(_normalizeId),
        );

  /// Jam keputusan; diserahkan pemanggil agar seam
  /// murni dan bisa diuji pada batas 7 hari.
  final DateTime now;

  /// Identitas profil sudah termuat. Bawaan false
  /// (fail-closed): belum termuat menahan tampil.
  final bool identityLoaded;
  final bool isKidsProfile;
  final bool isIncognito;

  /// Toggle 18+ pengguna menyala.
  final bool adultToggleEnabled;

  /// Identitas paket resmi terkelola.
  final Set<String> officialPackageIds;

  /// Id situs resmi terkelola.
  final Set<String> officialSiteIds;

  /// Identitas paket komunitas yang sudah terpromosi;
  /// kandidat baru dengan id sama adalah duplikat.
  final Set<String> promotedCommunityPackageIds;
}

/// Keputusan promosi satu kandidat; tak bisa diubah.
///
/// Invarian yang tidak bisa dilanggar pemanggil:
/// [verified] selalu false, [automatic] selalu false,
/// [unverifiedLabelRequired] selalu true, dan promosi
/// tidak pernah memicu unduhan/pemasangan.
class HutatsuQuarantinePromotionDecision {
  HutatsuQuarantinePromotionDecision({
    required this.packageId,
    required List<HutatsuQuarantinePromotionReason> reasons,
    this.eligibleAt,
  })  : reasons = List.unmodifiable(reasons),
        outcome = reasons.any((r) => r.isBlocking)
            ? HutatsuQuarantinePromotionOutcome.blocked
            : reasons.isEmpty
                ? HutatsuQuarantinePromotionOutcome.promoted
                : HutatsuQuarantinePromotionOutcome.held;

  final String packageId;
  final HutatsuQuarantinePromotionOutcome outcome;

  /// Seluruh alasan yang berlaku, urutan prioritas
  /// enum. Kosong hanya bila [outcome] promoted.
  final List<HutatsuQuarantinePromotionReason> reasons;

  /// Waktu masa karantina selesai, bila waktu mulai
  /// tercatat; untuk status jujur "ditahan sampai".
  final DateTime? eligibleAt;

  /// Layak tampil di katalog komunitas.
  bool get eligibleForDisplay =>
      outcome == HutatsuQuarantinePromotionOutcome.promoted;

  /// Layak dipilih sendiri oleh pengguna. Sama dengan
  /// [eligibleForDisplay]: tampil tidak pernah berarti
  /// terpasang.
  bool get eligibleForUserSelection => eligibleForDisplay;

  /// Promosi bukan verifikasi resmi.
  bool get verified => false;

  /// Komunitas tidak pernah terpasang/terupdate
  /// otomatis, termasuk sesudah promosi.
  bool get automatic => false;

  /// Label belum terverifikasi wajib tampil.
  bool get unverifiedLabelRequired => true;

  /// Promosi tidak memicu unduhan.
  bool get triggersDownload => false;

  /// Promosi tidak memicu pemasangan.
  bool get triggersInstall => false;

  /// Pasang hanya lewat ketukan eksplisit pengguna.
  bool get requiresExplicitUserSelection => true;
}

/// Host blacklist yang ditolak promosi dan tidak
/// di-retry (aturan owner: animeindo.cloud blacklist,
/// myanimeku DEMO palsu).
const Set<String> hutatsuQuarantineBlacklistedHosts = {
  'animeindo.cloud',
  'myanimeku.com',
};

final RegExp _packageIdPattern =
    RegExp(r'^[a-z0-9][a-z0-9._-]{2,127}$');
final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

String _normalizeId(String raw) => raw.trim().toLowerCase();

String? _normalizeFingerprint(String? raw) {
  if (raw == null) return null;
  final cleaned =
      raw.replaceAll(':', '').replaceAll(' ', '').toLowerCase();
  return _sha256Pattern.hasMatch(cleaned) ? cleaned : null;
}

String? _normalizeHash(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.trim().toLowerCase();
  return _sha256Pattern.hasMatch(cleaned) ? cleaned : null;
}

/// Perbandingan hash tanpa keluar lebih awal pada
/// beda pertama, agar posisi beda tidak bocor lewat
/// waktu proses.
bool _hashEquals(String a, String b) {
  var diff = a.length ^ b.length;
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final ca = i < a.length ? a.codeUnitAt(i) : 0;
    final cb = i < b.length ? b.codeUnitAt(i) : 0;
    diff |= ca ^ cb;
  }
  return diff == 0;
}

String? _hostOf(String? raw) {
  if (raw == null) return null;
  var value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  if (value.contains('://')) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return '';
    value = uri.host;
  } else {
    value = value.split('/').first;
    // Buang userinfo: host asli ada sesudah '@' terakhir,
    // mis. "evil@animeindo.cloud" tetap host blacklist.
    if (value.contains('@')) value = value.split('@').last;
    value = value.split(':').first;
  }
  if (value.endsWith('.')) {
    value = value.substring(0, value.length - 1);
  }
  if (value.startsWith('www.')) value = value.substring(4);
  return value;
}

bool _isBlacklistedHost(String? raw) {
  final host = _hostOf(raw);
  if (host == null || host.isEmpty) return false;
  for (final blocked in hutatsuQuarantineBlacklistedHosts) {
    if (host == blocked || host.endsWith('.$blocked')) {
      return true;
    }
  }
  return false;
}

/// Penilai promosi karantina; murni, tanpa I/O.
abstract final class HutatsuQuarantinePromotion {
  /// Nilai satu kandidat. Duplikat di dalam batch
  /// hanya terdeteksi lewat [evaluateAll]; duplikat
  /// terhadap paket yang sudah terpromosi terdeteksi
  /// dari konteks.
  static HutatsuQuarantinePromotionDecision evaluate(
    HutatsuQuarantineCandidate candidate,
    HutatsuQuarantinePromotionContext context,
  ) {
    return _evaluate(candidate, context, duplicateInBatch: false);
  }

  /// Nilai batch kandidat dalam urutan masukan.
  /// Identitas yang muncul lebih dari sekali (sesudah
  /// normalisasi) diblokir semuanya — bukan yang
  /// pertama menang — agar index yang bertabrakan
  /// tidak bisa menyelundupkan satu pemenang.
  static List<HutatsuQuarantinePromotionDecision> evaluateAll(
    List<HutatsuQuarantineCandidate> candidates,
    HutatsuQuarantinePromotionContext context,
  ) {
    if (candidates.length >
        hutatsuQuarantinePromotionMaxBatch) {
      return List.unmodifiable([
        for (final candidate in candidates)
          HutatsuQuarantinePromotionDecision(
            packageId: candidate.packageId,
            reasons: const [
              HutatsuQuarantinePromotionReason.batchTooLarge,
            ],
          ),
      ]);
    }
    final counts = <String, int>{};
    for (final candidate in candidates) {
      final id = _normalizeId(candidate.packageId);
      counts[id] = (counts[id] ?? 0) + 1;
    }
    return List.unmodifiable([
      for (final candidate in candidates)
        _evaluate(
          candidate,
          context,
          duplicateInBatch:
              (counts[_normalizeId(candidate.packageId)] ?? 0) > 1,
        ),
    ]);
  }

  static HutatsuQuarantinePromotionDecision _evaluate(
    HutatsuQuarantineCandidate candidate,
    HutatsuQuarantinePromotionContext context, {
    required bool duplicateInBatch,
  }) {
    final found = <HutatsuQuarantinePromotionReason>{};
    final packageId = _normalizeId(candidate.packageId);
    final siteId = candidate.siteId == null
        ? null
        : _normalizeId(candidate.siteId!);

    if (!_packageIdPattern.hasMatch(packageId)) {
      found.add(
        HutatsuQuarantinePromotionReason.malformedIdentity,
      );
    }
    if (duplicateInBatch ||
        context.promotedCommunityPackageIds.contains(packageId)) {
      found.add(
        HutatsuQuarantinePromotionReason.duplicateIdentity,
      );
    }
    if (context.officialPackageIds.contains(packageId) ||
        (siteId != null &&
            siteId.isNotEmpty &&
            context.officialSiteIds.contains(siteId))) {
      found.add(
        HutatsuQuarantinePromotionReason
            .officialIdentityConflict,
      );
    }
    final sourceHost = _hostOf(candidate.sourceHost);
    if (sourceHost == null || sourceHost.isEmpty) {
      found.add(HutatsuQuarantinePromotionReason.sourceMissing);
    } else if (_isBlacklistedHost(candidate.sourceHost)) {
      found.add(
        HutatsuQuarantinePromotionReason.blacklistedSource,
      );
    }
    if (candidate.claimsVerified || candidate.claimsOfficial) {
      found.add(
        HutatsuQuarantinePromotionReason.falseVerificationClaim,
      );
    }

    DateTime? eligibleAt;
    final quarantinedAt = candidate.quarantinedAt;
    if (quarantinedAt == null) {
      found.add(
        HutatsuQuarantinePromotionReason.quarantineStartMissing,
      );
    } else {
      eligibleAt =
          quarantinedAt.toUtc().add(hutatsuQuarantinePromotionPeriod);
      final now = context.now.toUtc();
      if (quarantinedAt.toUtc().isAfter(now)) {
        found.add(
          HutatsuQuarantinePromotionReason
              .quarantineStartInFuture,
        );
      } else if (now.isBefore(eligibleAt)) {
        found.add(
          HutatsuQuarantinePromotionReason
              .quarantinePeriodNotElapsed,
        );
      }
    }

    final signer = _normalizeFingerprint(
      candidate.signerFingerprint,
    );
    final pinned = _normalizeFingerprint(
      candidate.pinnedSignerFingerprint,
    );
    if (signer == null || pinned == null) {
      found.add(HutatsuQuarantinePromotionReason.signerMissing);
    } else if (!_hashEquals(signer, pinned)) {
      found.add(HutatsuQuarantinePromotionReason.signerChanged);
    }
    if (candidate.signerHistoryConsistent != true) {
      found.add(
        HutatsuQuarantinePromotionReason.signerInconsistent,
      );
    }

    final expectedRaw = candidate.expectedSha256;
    final actualRaw = candidate.actualSha256;
    if (expectedRaw == null ||
        expectedRaw.trim().isEmpty ||
        actualRaw == null ||
        actualRaw.trim().isEmpty) {
      found.add(HutatsuQuarantinePromotionReason.hashMissing);
    } else {
      final expected = _normalizeHash(expectedRaw);
      final actual = _normalizeHash(actualRaw);
      if (expected == null || actual == null) {
        found.add(
          HutatsuQuarantinePromotionReason.hashMalformed,
        );
      } else if (!_hashEquals(expected, actual)) {
        found.add(
          HutatsuQuarantinePromotionReason.hashMismatch,
        );
      }
    }

    switch (candidate.scanStatus) {
      case HutatsuQuarantineScanStatus.passed:
        break;
      case HutatsuQuarantineScanStatus.failed:
        found.add(HutatsuQuarantinePromotionReason.scanFailed);
      case HutatsuQuarantineScanStatus.pending:
      case HutatsuQuarantineScanStatus.unknown:
        found.add(HutatsuQuarantinePromotionReason.scanPending);
    }

    if (!context.identityLoaded) {
      found.add(
        HutatsuQuarantinePromotionReason.identityNotLoaded,
      );
    }
    if (context.isKidsProfile) {
      found.add(HutatsuQuarantinePromotionReason.kidsProfile);
    }
    if (context.isIncognito) {
      found.add(
        HutatsuQuarantinePromotionReason.incognitoProfile,
      );
    }
    if (candidate.nsfwDeclaration !=
            HutatsuQuarantineNsfwDeclaration.declaredSafe &&
        !context.adultToggleEnabled) {
      found.add(
        HutatsuQuarantinePromotionReason
            .nsfwWithoutAdultToggle,
      );
    }

    final reasons = [
      for (final reason
          in HutatsuQuarantinePromotionReason.values)
        if (found.contains(reason)) reason,
    ];
    return HutatsuQuarantinePromotionDecision(
      packageId: candidate.packageId,
      reasons: reasons,
      eligibleAt: eligibleAt,
    );
  }
}
