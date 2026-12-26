/// Gerbang audit rilis akhir — fail-closed, fakta saja, tanpa secret.
///
/// Mengagregasi gerbang yang sudah ada (signing Paket 5, APK split per
/// ABI, cutover platform, uji perangkat) menjadi satu verdict rilis stabil.
/// Modul ini tidak memegang nilai secret, tidak menjalankan build, dan
/// tidak pernah mengubah konfigurasi live: pemanggil menyerahkan fakta
/// yang diverifikasi manusia/CI, gerbang menyebut pemblokirnya.
///
/// Aturan yang dikunci:
/// - Rilis stabil hanya untuk artefak persis: version code sama dengan
///   rencana merge final, version name SemVer rilis (bukan build
///   internal), satu aplikasi, split APK per ABI (persis satu ABI dari
///   armeabi-v7a/arm64-v8a/x86_64 per artefak; universal memblokir).
/// - Signing wajib kunci owner terbukti dan fingerprint penanda tangan
///   cocok dengan keystore owner serta bukan kunci debug. Debug-signed
///   tidak pernah lolos sebagai rilis, sehijau apa pun suite-nya.
/// - Suite penuh + Analyze hijau wajib pada head yang sama persis
///   dengan artefak; hijau di head lain tidak berlaku.
/// - Device-green wajib untuk version code yang sama; server-green
///   tidak pernah menggantikannya.
/// - Changelog rilis wajib ada di repo dengan seksi bertanggal dan
///   riwayat utuh; Unreleased saja belum rilis.
/// - Workflow rilis wajib pin action ke SHA penuh; pin tag bisa
///   berpindah dan memblokir rilis stabil.
/// - Nol secret terlacak git, izin sensitif terdeklarasi alasannya,
///   klaim publik (README/store) terverifikasi terhadap artefak.
/// - Push/merge final hanya atas perintah owner eksplisit, dan
///   artefak rilis sebelumnya wajib dipertahankan untuk rollback.
library;

/// ABI split yang benar-benar bisa jalan di rilis Flutter:
/// armeabi-v7a, arm64-v8a, x86_64 -- satu per split APK (keputusan
/// owner 2026-12-26). x86 32-bit tidak punya engine rilis dan
/// kehadirannya memblokir.
const Set<String> finalReleaseSplitAbis = <String>{
  'armeabi-v7a',
  'arm64-v8a',
  'x86_64',
};

const String finalReleaseApplicationId = 'com.hutatsu.app';

/// Fakta rilis yang diverifikasi di luar aplikasi. Semua bool adalah
/// kehadiran/keputusan terbukti, bukan nilai secret. Default kosong =
/// belum siap rilis, dan itu keadaan yang jujur hari ini.
class FinalReleaseSnapshot {
  const FinalReleaseSnapshot({
    this.plannedVersionCode,
    this.artifactVersionCode,
    this.artifactVersionName,
    this.releaseVersionName,
    this.applicationId,
    this.artifactAbis = const <String>{},
    this.hasAbiSplits = false,
    this.ownerKeystorePresent = false,
    this.releaseSigningSecretsPresent = false,
    this.signerFingerprintMatchesOwner = false,
    this.signerIsDebugKey = true,
    this.releaseChannelDecided = false,
    this.fullSuiteGreenOnArtifactHead = false,
    this.analyzeCleanOnArtifactHead = false,
    this.legacyTraceGateGreen = false,
    this.deviceGreenOnArtifactVersionCode = false,
    this.platformCutoverReady = false,
    this.changelogInRepoWithDatedRelease = false,
    this.changelogHistoryIntact = false,
    this.workflowActionsPinnedToSha = false,
    this.noTrackedSecrets = false,
    this.sensitivePermissionsJustified = false,
    this.publicClaimsVerified = false,
    this.previousReleaseRetainedForRollback = false,
    this.ownerExplicitlyOrderedRelease = false,
  });

  /// Version code final urutan merge; artefak wajib sama persis.
  final int? plannedVersionCode;
  final int? artifactVersionCode;

  /// Version name artefak wajib sama dengan SemVer rilis yang
  /// diputuskan (mis. usulan 2.4.0), bukan build internal lama.
  final String? artifactVersionName;
  final String? releaseVersionName;

  final String? applicationId;

  /// Folder ABI artefak; wajib persis satu dari [finalReleaseSplitAbis].
  final Set<String> artifactAbis;

  /// True bila artefak adalah split APK per ABI. False (universal)
  /// memblokir rilis stabil.
  final bool hasAbiSplits;

  /// Gerbang owner Paket 5: kehadiran + bukti, bukan nilai.
  final bool ownerKeystorePresent;
  final bool releaseSigningSecretsPresent;
  final bool signerFingerprintMatchesOwner;
  final bool signerIsDebugKey;
  final bool releaseChannelDecided;

  /// Bukti pada head artefak yang sama persis.
  final bool fullSuiteGreenOnArtifactHead;
  final bool analyzeCleanOnArtifactHead;
  final bool legacyTraceGateGreen;

  /// Device-green version code artefak; server-green tidak cukup.
  final bool deviceGreenOnArtifactVersionCode;

  /// Verdict gerbang cutover platform sudah bersih.
  final bool platformCutoverReady;

  final bool changelogInRepoWithDatedRelease;
  final bool changelogHistoryIntact;
  final bool workflowActionsPinnedToSha;
  final bool noTrackedSecrets;
  final bool sensitivePermissionsJustified;
  final bool publicClaimsVerified;
  final bool previousReleaseRetainedForRollback;

  /// Push/merge/tag rilis hanya atas perintah owner eksplisit.
  final bool ownerExplicitlyOrderedRelease;
}

enum FinalReleaseBlocker {
  plannedVersionCodeMissing,
  artifactVersionCodeMismatch,
  versionNameNotRelease,
  applicationIdMismatch,
  splitAbiInvalid,
  abiSplitsMissing,
  ownerKeystoreMissing,
  releaseSigningSecretsMissing,
  signerFingerprintUnproven,
  signerIsDebugKey,
  releaseChannelUndecided,
  fullSuiteNotGreenOnArtifactHead,
  analyzeNotCleanOnArtifactHead,
  legacyTraceGateNotGreen,
  deviceNotGreen,
  platformCutoverNotReady,
  changelogMissingOrUndated,
  changelogHistoryBroken,
  workflowActionsNotPinnedToSha,
  trackedSecretsPresent,
  sensitivePermissionsUnjustified,
  publicClaimsUnverified,
  rollbackArtifactMissing,
  ownerReleaseOrderMissing,
}

class FinalReleaseVerdict {
  const FinalReleaseVerdict(this.blockers);

  final List<FinalReleaseBlocker> blockers;

  /// Satu-satunya jalan menyebut rilis stabil: nol pemblokir.
  bool get mayReleaseStable => blockers.isEmpty;
}

bool _isReleaseSemver(String? value) {
  if (value == null) return false;
  return RegExp(r'^\d+\.\d+\.\d+$').hasMatch(value);
}

FinalReleaseVerdict evaluateFinalRelease(FinalReleaseSnapshot s) {
  final blockers = <FinalReleaseBlocker>[];
  void block(bool condition, FinalReleaseBlocker blocker) {
    if (condition) blockers.add(blocker);
  }

  block(
    s.plannedVersionCode == null || s.plannedVersionCode! <= 0,
    FinalReleaseBlocker.plannedVersionCodeMissing,
  );
  block(
    s.plannedVersionCode != null &&
        s.artifactVersionCode != s.plannedVersionCode,
    FinalReleaseBlocker.artifactVersionCodeMismatch,
  );
  block(
    !_isReleaseSemver(s.releaseVersionName) ||
        s.artifactVersionName != s.releaseVersionName,
    FinalReleaseBlocker.versionNameNotRelease,
  );
  block(
    s.applicationId != finalReleaseApplicationId,
    FinalReleaseBlocker.applicationIdMismatch,
  );
  block(
    s.artifactAbis.length != 1 ||
        !finalReleaseSplitAbis.containsAll(s.artifactAbis),
    FinalReleaseBlocker.splitAbiInvalid,
  );
  block(!s.hasAbiSplits, FinalReleaseBlocker.abiSplitsMissing);
  block(!s.ownerKeystorePresent, FinalReleaseBlocker.ownerKeystoreMissing);
  block(
    !s.releaseSigningSecretsPresent,
    FinalReleaseBlocker.releaseSigningSecretsMissing,
  );
  block(
    !s.signerFingerprintMatchesOwner,
    FinalReleaseBlocker.signerFingerprintUnproven,
  );
  block(s.signerIsDebugKey, FinalReleaseBlocker.signerIsDebugKey);
  block(!s.releaseChannelDecided, FinalReleaseBlocker.releaseChannelUndecided);
  block(
    !s.fullSuiteGreenOnArtifactHead,
    FinalReleaseBlocker.fullSuiteNotGreenOnArtifactHead,
  );
  block(
    !s.analyzeCleanOnArtifactHead,
    FinalReleaseBlocker.analyzeNotCleanOnArtifactHead,
  );
  block(
    !s.legacyTraceGateGreen,
    FinalReleaseBlocker.legacyTraceGateNotGreen,
  );
  block(!s.deviceGreenOnArtifactVersionCode, FinalReleaseBlocker.deviceNotGreen);
  block(
    !s.platformCutoverReady,
    FinalReleaseBlocker.platformCutoverNotReady,
  );
  block(
    !s.changelogInRepoWithDatedRelease,
    FinalReleaseBlocker.changelogMissingOrUndated,
  );
  block(
    !s.changelogHistoryIntact,
    FinalReleaseBlocker.changelogHistoryBroken,
  );
  block(
    !s.workflowActionsPinnedToSha,
    FinalReleaseBlocker.workflowActionsNotPinnedToSha,
  );
  block(!s.noTrackedSecrets, FinalReleaseBlocker.trackedSecretsPresent);
  block(
    !s.sensitivePermissionsJustified,
    FinalReleaseBlocker.sensitivePermissionsUnjustified,
  );
  block(
    !s.publicClaimsVerified,
    FinalReleaseBlocker.publicClaimsUnverified,
  );
  block(
    !s.previousReleaseRetainedForRollback,
    FinalReleaseBlocker.rollbackArtifactMissing,
  );
  block(
    !s.ownerExplicitlyOrderedRelease,
    FinalReleaseBlocker.ownerReleaseOrderMissing,
  );
  return FinalReleaseVerdict(blockers);
}
