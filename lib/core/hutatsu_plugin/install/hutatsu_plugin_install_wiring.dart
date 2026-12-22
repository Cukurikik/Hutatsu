/// Wiring katalog/hub -> install manager 2.1.
///
/// Consumer seam untuk UI katalog (phone/TV) dan hub:
/// katalog menyerahkan kandidat (manifest + sumber + pin
/// entrySha256 dari index terverifikasi), UI menampilkan
/// presentasi kandidat, pengguna memberi konfirmasi, lalu
/// wiring ini memanggil [HutatsuManagedInstallManager].
/// Wiring tidak mengunduh apa pun sendiri dan tidak pernah
/// menjalankan kode pihak ketiga: byte artefak/entry hanya
/// datang dari fetcher terinjeksi host, dan entry tetap
/// dokumen deklaratif yang diverifikasi manager/seam.
///
/// Jalur sumber:
/// - resmi (`officialIndex`) = terkelola otomatis: kandidat
///   boleh langsung lanjut sesudah consent binding manifest
///   + pin yang ditampilkan disetujui; tidak ada langkah
///   unduh manual dan tidak ada label belum terverifikasi.
/// - komunitas/sideload (sumber lain) = manual dan selalu
///   belum terverifikasi: wajib konfirmasi eksplisit yang
///   mengakui label belum terverifikasi, selain consent
///   binding + pin persis. Sideload juga wajib peringatan +
///   consent eksplisit + hash artefak yang diharapkan.
///   Memuat/menyegarkan katalog tidak pernah memasang.
///
/// Gate fail-closed sebelum fetcher dipanggil: identitas
/// belum termuat, Kids, incognito, NSFW tanpa toggle 18+,
/// pin rusak, binding tidak cocok, pin belum disetujui,
/// dan konfirmasi komunitas/sideload yang kurang semuanya
/// menolak tanpa fetch dan tanpa menyentuh manager.
/// Konteks dibaca ulang sesudah fetch (profil bisa berubah
/// selama menunggu) dan rencana dievaluasi ulang sebelum
/// manager dipanggil. Install yang lolos selalu mulai
/// nonaktif semua profil; aktivasi tetap aksi eksplisit
/// per profil lewat [HutatsuPluginInstallWiring.enable].
///
/// Pin wajib berasal dari index/manifest terverifikasi
/// yang ditampilkan; pemanggil tidak boleh menghitung pin
/// dari byte yang baru diunduh (anti-TOFU, sama manager).
/// Provenance official/community tetap klaim pemanggil
/// katalog terverifikasi (caveat fondasi); wiring tidak
/// memberi kelonggaran gate untuk jalur resmi.
library;

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_url.dart';
import 'hutatsu_plugin_install_manager.dart';

enum HutatsuPluginInstallChannel {
  /// Resmi per-situs/index resmi: terkelola otomatis.
  officialAutomatic,

  /// Komunitas/sideload: manual, belum terverifikasi.
  communityManualUnverified,
}

HutatsuPluginInstallChannel hutatsuPluginInstallChannelFor(
  HutatsuPluginSource source,
) {
  return source == HutatsuPluginSource.officialIndex
      ? HutatsuPluginInstallChannel.officialAutomatic
      : HutatsuPluginInstallChannel.communityManualUnverified;
}

/// Satu kandidat katalog siap ditampilkan/dipasang.
///
/// [entrySha256Pin] adalah pin dari index terverifikasi,
/// bukan hash byte hasil unduhan. Kandidat belum tentu
/// boleh dipasang: lihat presentasi/rencana wiring.
class HutatsuPluginCatalogCandidate {
  const HutatsuPluginCatalogCandidate({
    required this.manifest,
    required this.source,
    required this.entrySha256Pin,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuPluginSource source;
  final String entrySha256Pin;

  HutatsuPluginInstallChannel get channel =>
      hutatsuPluginInstallChannelFor(source);

  /// Komunitas/sideload selalu belum terverifikasi, betapa
  /// pun lengkap cek katalognya (konsisten ekspor 2.3).
  bool get unverified =>
      channel ==
      HutatsuPluginInstallChannel.communityManualUnverified;

  bool get requiresExplicitUnverifiedConfirmation => unverified;
}

/// Konfirmasi pengguna atas kandidat yang benar-benar
/// ditampilkan UI katalog/hub.
///
/// UI wajib membangun ini hanya sesudah pengguna menekan
/// aksi pasang pada presentasi kandidat itu (untuk
/// komunitas: dialog label belum terverifikasi juga sudah
/// diakui). Wiring memverifikasi binding + pin persis
/// terhadap kandidat; konfirmasi kandidat lain ditolak.
class HutatsuPluginInstallConfirmation {
  const HutatsuPluginInstallConfirmation({
    required this.consentBinding,
    required this.approvedEntrySha256,
    this.unverifiedAcknowledged = false,
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
    this.approvedSensitiveCapabilities = const {},
    this.consentProfileKey,
  });

  /// Dari kandidat yang ditampilkan dan disetujui pengguna.
  /// Jangan panggil untuk katalog yang hanya dimuat/di-refresh
  /// atau untuk jalur komunitas sebelum pengakuan eksplisit.
  factory HutatsuPluginInstallConfirmation.fromDisplayedCandidate(
    HutatsuPluginCatalogCandidate candidate, {
    bool unverifiedAcknowledged = false,
    bool sideloadWarningAcknowledged = false,
    bool sideloadExplicitConsent = false,
    String? sideloadExpectedSha256,
    Set<HutatsuPluginCapability>
        approvedSensitiveCapabilities = const {},
    String? consentProfileKey,
  }) {
    return HutatsuPluginInstallConfirmation(
      consentBinding: HutatsuPluginConsentBinding.fromManifest(
        candidate.manifest,
      ),
      approvedEntrySha256: candidate.entrySha256Pin,
      unverifiedAcknowledged: unverifiedAcknowledged,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
      approvedSensitiveCapabilities:
          approvedSensitiveCapabilities,
      consentProfileKey: consentProfileKey,
    );
  }

  /// Salinan dengan grant consent sensitif per profil
  /// dari layar consent (binding/pin tetap persis).
  HutatsuPluginInstallConfirmation withSensitiveConsent({
    required Set<HutatsuPluginCapability> approved,
    required String profileKey,
  }) {
    return HutatsuPluginInstallConfirmation(
      consentBinding: consentBinding,
      approvedEntrySha256: approvedEntrySha256,
      unverifiedAcknowledged: unverifiedAcknowledged,
      sideloadWarningAcknowledged:
          sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
      approvedSensitiveCapabilities: approved,
      consentProfileKey: profileKey,
    );
  }

  final HutatsuPluginConsentBinding consentBinding;
  final String approvedEntrySha256;

  /// Pengakuan eksplisit label belum terverifikasi
  /// (wajib jalur komunitas/sideload).
  final bool unverifiedAcknowledged;
  final bool sideloadWarningAcknowledged;
  final bool sideloadExplicitConsent;
  final String? sideloadExpectedSha256;

  /// Izin sensitif yang disetujui satu per satu di
  /// layar consent untuk manifest persis ini.
  final Set<HutatsuPluginCapability>
      approvedSensitiveCapabilities;

  /// Scope akun+profil yang menyetujui; null =
  /// consent sensitif tidak sah (fail-closed).
  final String? consentProfileKey;
}

/// Byte yang diserahkan fetcher host. Wiring/manager
/// memverifikasi hash artefak + pin entry sendiri; byte
/// tidak pernah dijalankan sebagai kode.
class HutatsuPluginInstallBytes {
  HutatsuPluginInstallBytes({
    required List<int> artifactBytes,
    required List<int> entryBytes,
  }) : artifactBytes = List<int>.unmodifiable(artifactBytes),
       entryBytes = List<int>.unmodifiable(entryBytes);

  final List<int> artifactBytes;
  final List<int> entryBytes;
}

class HutatsuPluginInstallFetchException implements Exception {
  const HutatsuPluginInstallFetchException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sumber byte kandidat. Implementasi nyata (index/R2
/// terverifikasi) disuntikkan host saat merge; wiring ini
/// tidak punya network sendiri. Implementasi WAJIB
/// membatasi byte selama membaca (artefak
/// [hutatsuPluginInstallArtifactMaxBytes], entry
/// [hutatsuPluginInstallEntryMaxBytes]), bukan sesudahnya,
/// dan hanya mengambil URL manifest kandidat yang sudah
/// lolos rencana wiring.
typedef HutatsuPluginInstallBytesFetcher =
    Future<HutatsuPluginInstallBytes> Function(
      HutatsuPluginCatalogCandidate candidate,
    );

/// Fetcher bawaan: jujur menolak, tidak mengarang
/// index/artefak. Katalog boleh tampil, pasang ditahan.
Future<HutatsuPluginInstallBytes>
hutatsuPluginInstallBytesUnavailable(
  HutatsuPluginCatalogCandidate candidate,
) async {
  throw const HutatsuPluginInstallFetchException(
    'Sumber paket ekstensi terkelola belum terhubung, '
    'jadi ekstensi belum bisa dipasang.',
  );
}

enum HutatsuPluginInstallPlanDecision {
  readyOfficialAutomatic,
  readyCommunityManual,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  manifestInvalid,
  appVersionTooOld,
  sensitiveCapabilityNotApproved,
  entryPinMalformed,
  confirmationMissing,
  consentBindingMismatch,
  entryPinNotApproved,
  unverifiedNotAcknowledged,
  sideloadConfirmationMissing,
  alreadyInstalled,
  alreadyInstalledDifferentVersion,
  republishRejected,
}

extension HutatsuPluginInstallPlanDecisionInfo
    on HutatsuPluginInstallPlanDecision {
  bool get isReady =>
      this ==
          HutatsuPluginInstallPlanDecision.readyOfficialAutomatic ||
      this == HutatsuPluginInstallPlanDecision.readyCommunityManual;
}

/// Presentasi kandidat untuk UI katalog/hub: cukup untuk
/// label jalur, badge belum terverifikasi/18+, kemampuan
/// sensitif, dan pin yang wajib ikut ditampilkan sebelum
/// konfirmasi. [visible] false berarti permukaan pasang
/// tertutup untuk konteks ini (identitas/Kids/incognito,
/// atau NSFW tanpa toggle 18+); UI tidak menawarkan aksi
/// pasang dan tidak membocorkan kandidat NSFW ke Kids.
class HutatsuPluginInstallPresentation {
  const HutatsuPluginInstallPresentation({
    required this.candidate,
    required this.visible,
    required this.blockedDecision,
  });

  final HutatsuPluginCatalogCandidate candidate;
  final bool visible;

  /// Alasan permukaan tertutup (konteks, manifest/URL
  /// tidak sah, versi aplikasi, pin rusak), null bila
  /// [visible]. Konfirmasi yang belum diberikan tidak
  /// menyembunyikan kandidat: UI menampilkannya untuk
  /// dimintai konfirmasi.
  final HutatsuPluginInstallPlanDecision? blockedDecision;

  HutatsuPluginInstallChannel get channel => candidate.channel;
  bool get unverified => candidate.unverified;
  bool get requiresExplicitUnverifiedConfirmation =>
      candidate.requiresExplicitUnverifiedConfirmation;
  String get pluginId => candidate.manifest.id;
  String get name => candidate.manifest.name;
  String get version => candidate.manifest.version;
  bool get nsfw => candidate.manifest.nsfw;
  String get entrySha256Pin => candidate.entrySha256Pin;
  String get artifactSha256 => candidate.manifest.sha256;
  Set<HutatsuPluginCapability> get sensitiveCapabilities =>
      candidate.manifest.sensitiveCapabilities;
}

enum HutatsuPluginInstallWiringDecision {
  installed,
  alreadyInstalled,
  blocked,
  fetchUnavailable,
  managerRejected,
}

class HutatsuPluginInstallWiringResult {
  const HutatsuPluginInstallWiringResult(
    this.decision, {
    required this.planDecision,
    this.installResult,
    this.fetchError,
  });

  final HutatsuPluginInstallWiringDecision decision;

  /// Rencana terakhir yang dievaluasi (sesudah fetch bila
  /// konteks berubah di tengah jalan).
  final HutatsuPluginInstallPlanDecision planDecision;
  final HutatsuManagedInstallResult? installResult;

  /// Pesan gagal ambil generik dari wiring; pesan mentah
  /// fetcher host tidak diteruskan (bisa memuat URL index).
  final String? fetchError;

  bool get isInstalled =>
      decision == HutatsuPluginInstallWiringDecision.installed ||
      decision == HutatsuPluginInstallWiringDecision.alreadyInstalled;

  /// True hanya untuk install baru yang terbukti mulai
  /// nonaktif semua profil. Record lama yang sudah aktif
  /// tidak diklaim nonaktif.
  bool get startsDisabled =>
      decision == HutatsuPluginInstallWiringDecision.installed &&
      (installResult?.record?.enabledProfileKeys.isEmpty ?? false);
}

/// Wiring katalog/hub di atas satu install manager.
/// Satu manager = satu keadaan terpasang device-local;
/// penyimpanan state manager adalah kewajiban host merge
/// (di luar backup, sama caveat 2.1/2.3).
class HutatsuPluginInstallWiring {
  HutatsuPluginInstallWiring({
    required this.manager,
    HutatsuPluginInstallBytesFetcher fetcher =
        hutatsuPluginInstallBytesUnavailable,
  }) : _fetcher = fetcher;

  final HutatsuManagedInstallManager manager;
  final HutatsuPluginInstallBytesFetcher _fetcher;

  HutatsuPluginInstallPresentation presentation(
    HutatsuPluginGateContext context,
    HutatsuPluginCatalogCandidate candidate,
  ) {
    final blocked = _candidateBlock(context, candidate);
    return HutatsuPluginInstallPresentation(
      candidate: candidate,
      visible: blocked == null,
      blockedDecision: blocked,
    );
  }

  /// Rencana pasang tanpa fetch dan tanpa mengubah
  /// keadaan. UI memakai ini untuk mengaktifkan/menahan
  /// tombol; [install] mengevaluasi ulang rencana yang
  /// sama sebelum dan sesudah fetch.
  HutatsuPluginInstallPlanDecision plan(
    HutatsuPluginGateContext context,
    HutatsuPluginCatalogCandidate candidate, {
    HutatsuPluginInstallConfirmation? confirmation,
  }) {
    final blocked = _candidateBlock(context, candidate);
    if (blocked != null) return blocked;
    if (confirmation == null) {
      return HutatsuPluginInstallPlanDecision.confirmationMissing;
    }
    if (!confirmation.consentBinding.matches(candidate.manifest)) {
      return HutatsuPluginInstallPlanDecision.consentBindingMismatch;
    }
    if (confirmation.approvedEntrySha256 !=
        candidate.entrySha256Pin) {
      return HutatsuPluginInstallPlanDecision.entryPinNotApproved;
    }
    if (candidate.unverified &&
        !confirmation.unverifiedAcknowledged) {
      return HutatsuPluginInstallPlanDecision
          .unverifiedNotAcknowledged;
    }
    if (candidate.source == HutatsuPluginSource.manualSideload &&
        (!confirmation.sideloadWarningAcknowledged ||
            !confirmation.sideloadExplicitConsent ||
            confirmation.sideloadExpectedSha256 !=
                candidate.manifest.sha256)) {
      return HutatsuPluginInstallPlanDecision
          .sideloadConfirmationMissing;
    }
    final existing = manager.recordFor(candidate.manifest.id);
    if (existing != null) {
      final sameVersion =
          hutatsuPluginCompareSemver(
            existing.manifest.version,
            candidate.manifest.version,
          ) ==
          0;
      if (!sameVersion) {
        return HutatsuPluginInstallPlanDecision
            .alreadyInstalledDifferentVersion;
      }
      final identical =
          existing.manifest.sha256 == candidate.manifest.sha256 &&
          existing.entrySha256 == candidate.entrySha256Pin &&
          existing.source == candidate.source &&
          HutatsuPluginConsentBinding.fromManifest(
            existing.manifest,
          ).matches(candidate.manifest);
      return identical
          ? HutatsuPluginInstallPlanDecision.alreadyInstalled
          : HutatsuPluginInstallPlanDecision.republishRejected;
    }
    final sensitive =
        candidate.manifest.sensitiveCapabilities;
    final grantCovers = sensitive.isEmpty ||
        (confirmation.consentProfileKey != null &&
            hutatsuPluginIsValidProfileKey(
              confirmation.consentProfileKey!,
            ) &&
            sensitive.every(
              confirmation
                  .approvedSensitiveCapabilities.contains,
            ));
    if (!grantCovers &&
        sensitive
            .difference(context.approvedCapabilities)
            .isNotEmpty) {
      return HutatsuPluginInstallPlanDecision
          .sensitiveCapabilityNotApproved;
    }
    return candidate.channel ==
            HutatsuPluginInstallChannel.officialAutomatic
        ? HutatsuPluginInstallPlanDecision.readyOfficialAutomatic
        : HutatsuPluginInstallPlanDecision.readyCommunityManual;
  }

  /// Pasang kandidat sesudah konfirmasi. Konteks dibaca
  /// dari [contextProvider] sebelum rencana, lalu dibaca
  /// ulang sesudah fetch: perubahan ke Kids/incognito/
  /// identitas lepas/NSFW tanpa toggle membatalkan sebelum
  /// manager dipanggil. Fetcher hanya dipanggil bila
  /// rencana siap; kegagalan fetcher tidak mencatat apa
  /// pun. Install lolos mulai nonaktif semua profil.
  Future<HutatsuPluginInstallWiringResult> install({
    required HutatsuPluginGateContext Function() contextProvider,
    required HutatsuPluginCatalogCandidate candidate,
    required HutatsuPluginInstallConfirmation? confirmation,
  }) async {
    final firstPlan = plan(
      contextProvider(),
      candidate,
      confirmation: confirmation,
    );
    if (firstPlan ==
        HutatsuPluginInstallPlanDecision.alreadyInstalled) {
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision.alreadyInstalled,
        planDecision: firstPlan,
      );
    }
    if (!firstPlan.isReady) {
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision.blocked,
        planDecision: firstPlan,
      );
    }
    final HutatsuPluginInstallBytes bytes;
    try {
      bytes = await _fetcher(candidate);
    } catch (_) {
      // Pesan mentah fetcher tidak diteruskan ke UI: bisa
      // memuat URL index/internal host.
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision.fetchUnavailable,
        planDecision: firstPlan,
        fetchError:
            'Paket ekstensi tidak bisa diambil, '
            'pemasangan ditahan.',
      );
    }
    final freshContext = contextProvider();
    final freshPlan = plan(
      freshContext,
      candidate,
      confirmation: confirmation,
    );
    if (freshPlan ==
        HutatsuPluginInstallPlanDecision.alreadyInstalled) {
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision.alreadyInstalled,
        planDecision: freshPlan,
      );
    }
    if (!freshPlan.isReady) {
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision.blocked,
        planDecision: freshPlan,
      );
    }
    final approved = confirmation!;
    final result = manager.install(
      freshContext,
      HutatsuPluginInstallRequest(
        manifest: candidate.manifest,
        source: candidate.source,
        artifactBytes: bytes.artifactBytes,
        entryBytes: bytes.entryBytes,
        entrySha256Pin: candidate.entrySha256Pin,
        consentBinding: approved.consentBinding,
        approvedEntrySha256: approved.approvedEntrySha256,
        sideloadWarningAcknowledged:
            approved.sideloadWarningAcknowledged,
        sideloadExplicitConsent: approved.sideloadExplicitConsent,
        sideloadExpectedSha256: approved.sideloadExpectedSha256,
        approvedSensitiveCapabilities:
            approved.approvedSensitiveCapabilities,
        consentProfileKey: approved.consentProfileKey,
      ),
    );
    return HutatsuPluginInstallWiringResult(
      switch (result.decision) {
        HutatsuManagedInstallDecision.installed =>
          HutatsuPluginInstallWiringDecision.installed,
        HutatsuManagedInstallDecision.alreadyInstalled =>
          HutatsuPluginInstallWiringDecision.alreadyInstalled,
        _ => HutatsuPluginInstallWiringDecision.managerRejected,
      },
      planDecision: freshPlan,
      installResult: result,
    );
  }

  /// Status untuk profil pemanggil. Kunci profil tidak
  /// sah/kosong tidak pernah diklaim aktif.
  HutatsuPluginInstallStatus statusFor(
    HutatsuPluginGateContext context,
    String pluginId,
    String? profileKey,
  ) {
    if (profileKey == null ||
        !hutatsuPluginIsValidProfileKey(profileKey)) {
      final record = manager.recordFor(pluginId);
      if (record == null ||
          (record.manifest.nsfw &&
              (!context.identityLoaded || context.isKids))) {
        return HutatsuPluginInstallStatus.notInstalled;
      }
      return HutatsuPluginInstallStatus.installedDisabled;
    }
    return manager.status(context, pluginId, profileKey);
  }

  /// Aktivasi eksplisit per profil (tidak pernah otomatis
  /// sesudah install). Gate + seam load diulang manager.
  HutatsuPluginEnableResult enable(
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    return manager.enable(context, pluginId, profileKey);
  }

  /// Arah aman: selalu boleh, termasuk Kids/incognito.
  bool disable(String pluginId, String profileKey) {
    return manager.disable(pluginId, profileKey);
  }

  HutatsuPluginInstallPlanDecision? _contextBlock(
    HutatsuPluginGateContext context,
    HutatsuPluginCatalogCandidate candidate,
  ) {
    if (!context.identityLoaded) {
      return HutatsuPluginInstallPlanDecision.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuPluginInstallPlanDecision.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuPluginInstallPlanDecision.incognito;
    }
    if (candidate.manifest.nsfw && !context.adultToggle18) {
      return HutatsuPluginInstallPlanDecision
          .nsfwNeedsAdultToggle;
    }
    return null;
  }

  /// Blokir kandidat sebelum fetch: konteks, struktur
  /// manifest, versi aplikasi, URL kanonik/non-blacklist,
  /// dan pin. Fetcher tidak pernah dipanggil untuk
  /// kandidat yang gate fondasi pasti tolak, jadi host
  /// tidak mengambil URL blacklist/non-kanonik.
  HutatsuPluginInstallPlanDecision? _candidateBlock(
    HutatsuPluginGateContext context,
    HutatsuPluginCatalogCandidate candidate,
  ) {
    final contextBlock = _contextBlock(context, candidate);
    if (contextBlock != null) return contextBlock;
    final manifest = candidate.manifest;
    if (hutatsuPluginValidateManifestStructure(manifest) !=
        null) {
      return HutatsuPluginInstallPlanDecision.manifestInvalid;
    }
    final versionCompare = hutatsuPluginCompareSemver(
      context.currentAppVersion,
      manifest.minAppVersion,
    );
    if (versionCompare == null) {
      return HutatsuPluginInstallPlanDecision.manifestInvalid;
    }
    if (versionCompare < 0) {
      return HutatsuPluginInstallPlanDecision.appVersionTooOld;
    }
    final urls = <(String, HutatsuPluginUrlRole)>[
      (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
      (
        manifest.artifactUrl,
        HutatsuPluginUrlRole.entryOrArtifact,
      ),
      if (manifest.homepageUrl != null)
        (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
    ];
    for (final url in urls) {
      if (hutatsuPluginClassifyUrl(url.$1, role: url.$2) !=
              HutatsuPluginUrlClass.ok ||
          hutatsuPluginCanonicalHttpsUrl(url.$1, role: url.$2) !=
              url.$1) {
        return HutatsuPluginInstallPlanDecision.manifestInvalid;
      }
    }
    if (!hutatsuPluginIsSha256(candidate.entrySha256Pin)) {
      return HutatsuPluginInstallPlanDecision.entryPinMalformed;
    }
    return null;
  }
}
