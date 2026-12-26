/// Gerbang persiapan uji perangkat — fail-closed, fakta saja.
///
/// Modul ini TIDAK menguji perangkat apa pun dan tidak pernah boleh
/// dipakai mengklaim perangkat sudah teruji. Ia hanya menilai dua hal
/// dari snapshot fakta yang dicatat manusia:
///
/// 1. Apakah artefak yang akan diuji teridentifikasi persis dan aman
///    mulai diuji di perangkat fisik (version code persis, satu
///    aplikasi `com.hutatsu.app`, APK split per ABI (satu ABI saja),
///    signing debug/release yang jujur, aplikasi lama sudah
///    di-uninstall manual, boot ketukan tanpa auto-Continue, gate
///    Kids/incognito/NSFW fail-closed).
/// 2. Apakah hasil uji yang dicatat per permukaan benar-benar cukup
///    untuk menyebut device-green: setiap cek wajib lulus dengan
///    bukti tertulis untuk version code yang sama persis.
///
/// Aturan yang dikunci:
/// - Server-green tidak pernah cukup untuk device-green. Suite hijau
///   di server tidak masuk rumus device-green sama sekali.
/// - Cek yang gagal tidak bisa dicuci jadi lulus: hasil ganda untuk
///   permukaan+cek yang sama adalah pemblokir, dan satu kegagalan
///   menahan device-green sampai artefak baru diuji ulang.
/// - Bukti dari version code lain (build lama) tidak berlaku.
/// - Aplikasi lama tidak pernah tertimpa oleh
///   `com.hutatsu.app`; mengklaim tertimpa adalah pemblokir keras.
/// - Signing debug boleh diuji di perangkat, tetapi tidak pernah
///   boleh diklaim sebagai rilis.
/// - APK per ABI terpisah (keputusan owner 2026-12-26): artefak yang
///   diuji adalah satu split APK berisi persis satu dari armeabi-v7a /
///   arm64-v8a / x86_64. APK universal (3 ABI dalam satu file) bukan
///   artefak yang dikirim dan memblokir. x86 32-bit tidak punya engine
///   rilis Flutter; folder lib/x86 tidak boleh ikut.
library;

/// Satu-satunya applicationId yang boleh diuji sebagai Hutatsu.
const String deviceTestApplicationId = 'com.hutatsu.app';


/// ABI yang sah untuk satu split APK: artefak wajib berisi persis
/// satu ABI dari himpunan ini.
const Set<String> deviceTestSplitAbis = <String>{
  'armeabi-v7a',
  'arm64-v8a',
  'x86_64',
};

enum DeviceTestSigning { unknown, debug, release }

enum DeviceSurface { phone, tv, ios }

/// Cek wajib per permukaan. Tidak semua cek berlaku di semua
/// permukaan: D-pad hanya TV, ekstensi resmi otomatis hanya
/// Android (iOS tanpa dynamic loading, jadi yang diuji di iOS
/// adalah label jujur tidak-tersedia), satu-aplikasi hanya Android.
enum DeviceCheck {
  singleAppInstall,
  bootTapGate,
  player,
  reader,
  echoLyrics,
  officialExtensionsAuto,
  communityExtensionsManual,
  extensionsHonestUnavailable,
  kidsIncognitoNsfwGates,
  deepLink,
  twoDeviceSync,
  tvDpad,
}

/// Status jujur per cek. Belum diuji adalah keadaan awal yang sah;
/// ia hanya menahan device-green, bukan kesalahan.
enum DeviceCheckStatus { notTested, failed, passed }

/// Cek wajib untuk satu permukaan, urutan uji yang aman:
/// instalasi dan boot dulu, permukaan inti, ekstensi, gate
/// keamanan, deep link, sync dua perangkat terakhir.
List<DeviceCheck> requiredDeviceChecks(DeviceSurface surface) {
  switch (surface) {
    case DeviceSurface.phone:
      return List<DeviceCheck>.unmodifiable(const <DeviceCheck>[
        DeviceCheck.singleAppInstall,
        DeviceCheck.bootTapGate,
        DeviceCheck.player,
        DeviceCheck.reader,
        DeviceCheck.echoLyrics,
        DeviceCheck.officialExtensionsAuto,
        DeviceCheck.communityExtensionsManual,
        DeviceCheck.kidsIncognitoNsfwGates,
        DeviceCheck.deepLink,
        DeviceCheck.twoDeviceSync,
      ]);
    case DeviceSurface.tv:
      return List<DeviceCheck>.unmodifiable(const <DeviceCheck>[
        DeviceCheck.singleAppInstall,
        DeviceCheck.bootTapGate,
        DeviceCheck.player,
        DeviceCheck.officialExtensionsAuto,
        DeviceCheck.communityExtensionsManual,
        DeviceCheck.kidsIncognitoNsfwGates,
        DeviceCheck.deepLink,
        DeviceCheck.twoDeviceSync,
        DeviceCheck.tvDpad,
      ]);
    case DeviceSurface.ios:
      return List<DeviceCheck>.unmodifiable(const <DeviceCheck>[
        DeviceCheck.bootTapGate,
        DeviceCheck.player,
        DeviceCheck.reader,
        DeviceCheck.echoLyrics,
        DeviceCheck.extensionsHonestUnavailable,
        DeviceCheck.kidsIncognitoNsfwGates,
        DeviceCheck.deepLink,
        DeviceCheck.twoDeviceSync,
      ]);
  }
}

/// Satu hasil uji tercatat. [evidence] adalah catatan bukti manusia
/// (mis. langkah + hasil terlihat + jam); lulus/gagal tanpa bukti
/// tidak dihitung. [artifactVersionCode] mengikat bukti ke artefak
/// persis yang diuji.
class DeviceCheckResult {
  const DeviceCheckResult({
    required this.surface,
    required this.check,
    required this.status,
    this.evidence = '',
    this.artifactVersionCode,
  });

  final DeviceSurface surface;
  final DeviceCheck check;
  final DeviceCheckStatus status;
  final String evidence;
  final int? artifactVersionCode;
}

/// Fakta persiapan + hasil tercatat. Default semuanya kosong/false:
/// snapshot kosong berarti belum ada artefak teridentifikasi dan
/// belum ada perangkat teruji — keadaan jujur hari ini.
///
/// Satu snapshot mengikat satu version code: ABI/signing di sini
/// adalah artefak Android (satu split APK per ABI), sedangkan hasil iOS
/// dicatat untuk build iOS dengan version code yang sama persis.
class DeviceTestSnapshot {
  const DeviceTestSnapshot({
    this.expectedVersionCode,
    this.artifactVersionCode,
    this.applicationId,
    this.artifactAbis = const <String>{},
    this.abiSplitsPresent = false,
    this.signing = DeviceTestSigning.unknown,
    this.claimedAsRelease = false,
    this.legacyAppInstalled = false,
    this.legacyManuallyUninstalled = false,
    this.claimedLegacyOverwritten = false,
    this.bootTapGatePresent = false,
    this.bootAutoContinuePresent = false,
    this.kidsGateFailClosed = false,
    this.incognitoGateFailClosed = false,
    this.nsfwGateFailClosed = false,
    this.serverSuiteGreen = false,
    this.results = const <DeviceCheckResult>[],
  });

  /// Version code yang direncanakan untuk diuji.
  final int? expectedVersionCode;

  /// Version code artefak yang benar-benar ada di tangan penguji.
  final int? artifactVersionCode;

  /// applicationId artefak; wajib persis [deviceTestApplicationId].
  final String? applicationId;

  /// Folder ABI di dalam artefak; wajib persis satu ABI dari
  /// [deviceTestSplitAbis] untuk split APK Android.
  final Set<String> artifactAbis;

  /// True bila artefak adalah hasil ABI splits (satu APK per ABI).
  /// False memblokir: yang diuji harus artefak yang dikirim, dan
  /// artefak yang dikirim adalah split per ABI, bukan universal.
  final bool abiSplitsPresent;

  final DeviceTestSigning signing;

  /// True bila artefak diklaim/dikirim sebagai rilis. Klaim ini
  /// hanya sah dengan signing release owner.
  final bool claimedAsRelease;

  /// Aplikasi lama masih terpasang di perangkat uji.
  final bool legacyAppInstalled;

  /// Penguji sudah meng-uninstall aplikasi lama manual lewat
  /// dialog sistem dan memverifikasi ia hilang.
  final bool legacyManuallyUninstalled;

  /// Klaim bahwa memasang Hutatsu menimpa aplikasi lama. Selalu
  /// salah (applicationId berbeda) dan selalu pemblokir.
  final bool claimedLegacyOverwritten;

  /// Boot berhenti di ketukan Retry/Lanjutkan untuk tahap gagal.
  final bool bootTapGatePresent;

  /// Ada timeout yang melanjutkan boot sendiri. Keputusan owner:
  /// tidak boleh ada.
  final bool bootAutoContinuePresent;

  final bool kidsGateFailClosed;
  final bool incognitoGateFailClosed;

  /// NSFW tersaring secara bawaan; hanya toggle 18+ eksplisit yang
  /// membukanya, dan tidak pernah di profil Kids/incognito.
  final bool nsfwGateFailClosed;

  /// Suite server hijau. Dicatat hanya untuk kejujuran laporan;
  /// tidak pernah membuat device-green.
  final bool serverSuiteGreen;

  final List<DeviceCheckResult> results;
}

enum DeviceTestBlocker {
  expectedVersionCodeMissing,
  artifactVersionCodeMissing,
  versionCodeMismatch,
  applicationIdMismatch,
  splitAbiInvalid,
  x86_32BitPresent,
  abiSplitsMissing,
  signingUnknown,
  debugClaimedAsRelease,
  legacyClaimedOverwritten,
  legacyStillInstalled,
  bootTapGateMissing,
  bootAutoContinuePresent,
  kidsGateMissing,
  incognitoGateMissing,
  nsfwGateMissing,
  checkNotTested,
  checkFailed,
  checkEvidenceMissing,
  checkResultForWrongArtifact,
  duplicateCheckResult,
  checkNotRequiredForSurface,
}

class DeviceTestVerdict {
  const DeviceTestVerdict({
    required this.readinessBlockers,
    required this.outcomeBlockers,
  });

  /// Pemblokir sebelum uji boleh dimulai (artefak + prasyarat).
  final List<DeviceTestBlocker> readinessBlockers;

  /// Pemblokir klaim device-green dari hasil tercatat.
  final List<DeviceTestBlocker> outcomeBlockers;

  /// Uji perangkat boleh dimulai hanya bila artefak persis dan
  /// semua prasyarat aman beres.
  bool get mayStartDeviceTest => readinessBlockers.isEmpty;

  /// Device-green hanya bila siap uji DAN setiap cek wajib di
  /// semua permukaan lulus berbukti untuk artefak yang sama.
  /// Server-green tidak ikut dihitung di sini, sengaja.
  bool get deviceGreen =>
      readinessBlockers.isEmpty && outcomeBlockers.isEmpty;
}

/// Evaluasi fail-closed. Urutan pemblokir deterministik mengikuti
/// urutan runbook DEVICE-TEST.md.
DeviceTestVerdict evaluateDeviceTest(DeviceTestSnapshot s) {
  final readiness = <DeviceTestBlocker>[];
  final expected = s.expectedVersionCode;
  final artifact = s.artifactVersionCode;
  if (expected == null || expected <= 0) {
    readiness.add(DeviceTestBlocker.expectedVersionCodeMissing);
  }
  if (artifact == null || artifact <= 0) {
    readiness.add(DeviceTestBlocker.artifactVersionCodeMissing);
  }
  if (expected != null &&
      artifact != null &&
      expected > 0 &&
      artifact > 0 &&
      expected != artifact) {
    readiness.add(DeviceTestBlocker.versionCodeMismatch);
  }
  if (s.applicationId != deviceTestApplicationId) {
    readiness.add(DeviceTestBlocker.applicationIdMismatch);
  }
  if (s.artifactAbis.contains('x86')) {
    readiness.add(DeviceTestBlocker.x86_32BitPresent);
  }
  if (s.artifactAbis.length != 1 ||
      !deviceTestSplitAbis.containsAll(s.artifactAbis)) {
    readiness.add(DeviceTestBlocker.splitAbiInvalid);
  }
  if (!s.abiSplitsPresent) {
    readiness.add(DeviceTestBlocker.abiSplitsMissing);
  }
  if (s.signing == DeviceTestSigning.unknown) {
    readiness.add(DeviceTestBlocker.signingUnknown);
  }
  if (s.claimedAsRelease && s.signing != DeviceTestSigning.release) {
    readiness.add(DeviceTestBlocker.debugClaimedAsRelease);
  }
  if (s.claimedLegacyOverwritten) {
    readiness.add(DeviceTestBlocker.legacyClaimedOverwritten);
  }
  // Fakta masih-terpasang menang atas klaim sudah-uninstall:
  // kontradiksi berarti belum terverifikasi hilang.
  if (s.legacyAppInstalled) {
    readiness.add(DeviceTestBlocker.legacyStillInstalled);
  }
  if (!s.bootTapGatePresent) {
    readiness.add(DeviceTestBlocker.bootTapGateMissing);
  }
  if (s.bootAutoContinuePresent) {
    readiness.add(DeviceTestBlocker.bootAutoContinuePresent);
  }
  if (!s.kidsGateFailClosed) {
    readiness.add(DeviceTestBlocker.kidsGateMissing);
  }
  if (!s.incognitoGateFailClosed) {
    readiness.add(DeviceTestBlocker.incognitoGateMissing);
  }
  if (!s.nsfwGateFailClosed) {
    readiness.add(DeviceTestBlocker.nsfwGateMissing);
  }

  final outcome = <DeviceTestBlocker>[];
  void addOutcome(DeviceTestBlocker blocker) {
    if (!outcome.contains(blocker)) outcome.add(blocker);
  }

  final seen = <String>{};
  final byKey = <String, DeviceCheckResult>{};
  for (final result in s.results) {
    final key = '${result.surface.name}:${result.check.name}';
    if (!seen.add(key)) {
      // Hasil ganda adalah cara kegagalan dicuci jadi lulus;
      // tolak seluruh klaim sampai catatan dibersihkan jujur.
      addOutcome(DeviceTestBlocker.duplicateCheckResult);
      continue;
    }
    byKey[key] = result;
    if (!requiredDeviceChecks(result.surface).contains(result.check)) {
      addOutcome(DeviceTestBlocker.checkNotRequiredForSurface);
    }
    if (result.status != DeviceCheckStatus.notTested &&
        result.evidence.trim().isEmpty) {
      addOutcome(DeviceTestBlocker.checkEvidenceMissing);
    }
    if (result.status == DeviceCheckStatus.passed &&
        (artifact == null || result.artifactVersionCode != artifact)) {
      // Bukti lulus dari build lain tidak berlaku untuk artefak ini.
      addOutcome(DeviceTestBlocker.checkResultForWrongArtifact);
    }
    if (result.status == DeviceCheckStatus.failed) {
      addOutcome(DeviceTestBlocker.checkFailed);
    }
  }
  for (final surface in DeviceSurface.values) {
    for (final check in requiredDeviceChecks(surface)) {
      final result = byKey['${surface.name}:${check.name}'];
      if (result == null || result.status == DeviceCheckStatus.notTested) {
        addOutcome(DeviceTestBlocker.checkNotTested);
      }
    }
  }

  return DeviceTestVerdict(
    readinessBlockers: List<DeviceTestBlocker>.unmodifiable(readiness),
    outcomeBlockers: List<DeviceTestBlocker>.unmodifiable(outcome),
  );
}
