/// Fondasi kebijakan adopsi `workmanager` iOS (PubDev ronde 19).
///
/// Hari ini tugas latar iOS Hutatsu sudah hidup tanpa plugin
/// Flutter `workmanager`: BGTaskScheduler native (ronde 74)
/// mendaftarkan `com.hutatsu.app.refresh` (BGAppRefreshTask, cek
/// langganan episode/chapter baru) dan `com.hutatsu.app.processing`
/// (BGProcessingTask, lanjut unduhan pintar/HLS), dengan mode
/// `fetch` + `processing` di Info.plist dan gate privasi
/// fail-closed yang dibaca live saat run. Plugin `workmanager`
/// (pin sama persis ronde 18, kandidat 0.10.x exact belum
/// ditentukan) di iOS juga menumpang BGTaskScheduler: ia butuh
/// identifier sendiri di `BGTaskSchedulerPermittedIdentifiers`,
/// registrasi handler sebelum `didFinishLaunching` selesai, dan
/// callback Dart headless — FlutterEngine kedua yang harus
/// membangun ulang gate identitas/incognito di luar boot flow.
///
/// Perbedaan jujur dari Android yang kebijakan ini kunci:
/// iOS yang menentukan apakah dan kapan tugas berjalan.
/// `earliestBeginDate` hanya batas paling awal, bukan jadwal
/// periodik dan bukan janji tepat waktu; Background App Refresh
/// mati, Low Power Mode, force-quit, atau aplikasi jarang dibuka
/// bisa berarti tugas tidak pernah jalan. Jendela refresh hanya
/// ~30 detik termasuk boot; jendela processing berakhir saat iOS
/// bilang selesai lewat expiration handler. Tidak ada expedited,
/// tidak ada backoff OS, dan retry berarti menjadwalkan jendela
/// berikutnya — bukan mencoba lagi sekarang.
///
/// Ronde ini TIDAK menambah dependency, TIDAK mengubah
/// BGTaskScheduler/plist/AppDelegate yang berjalan, dan TIDAK
/// mengaktifkan tugas apa pun. Yang dibangun hanya kebijakan
/// murni fail-closed yang wajib dipenuhi adopsi nanti:
///
/// - registry tugas tertutup yang sama dengan ronde 18 (cek
///   episode, cek update ekstensi, sync cloud) dengan identifier
///   BGTask deterministik sendiri; identifier existing ronde 74
///   tidak boleh dipakai ulang/ditabrak;
/// - tipe tugas per jenis: cek episode dan sync cloud hanya
///   app-refresh (fetch kecil), cek update ekstensi hanya
///   processing (unduh paket); flag `requiresNetworkConnectivity`
///   / `requiresExternalPower` hanya ada di BGProcessingTask —
///   refresh yang memintanya ditolak, processing wajib jaringan;
/// - `earliestBeginDate` 15 menit–7 hari dari sekarang, tanpa
///   klaim periodik/tepat waktu;
/// - anggaran kerja per tipe (refresh ≤ 20 detik, processing
///   ≤ 4 menit, sama dengan anggaran service existing) dan
///   expiration handler wajib menyelesaikan tugas, bukan
///   mengabaikan tenggat OS;
/// - input data allowlist per jenis, primitif kecil saja, tanpa
///   URL/judul/token/identitas profil — input plugin tersimpan
///   di penyimpanan aplikasi dan terbaca di luar gate;
/// - gate konteks: identitas belum termuat, incognito, atau
///   opt-in mati = tahan/batalkan, bukan jadwalkan diam-diam;
/// - gerbang adopsi plugin tertutup bawaan sampai pin exact
///   0.10.x yang sama dengan ronde 18 terbukti resolve baseline,
///   lisensi terverifikasi, identifier plist + mode latar
///   ditinjau, registrasi AppDelegate sebelum launch selesai
///   terbukti, migrasi identifier ronde 74 ditinjau (tidak
///   dobel), callback headless terbukti membangun ulang gate,
///   dan uji perangkat iOS lolos.
library;

import 'workmanager_android_policy.dart'
    show BackgroundTaskContext, BackgroundTaskKind;

/// Identifier BGTask yang sudah dimiliki jalur native existing
/// (ronde 74). Plugin tidak boleh mendaftar/menjadwalkan/
/// membatalkan identifier ini; migrasi kepemilikan hanya lewat
/// peninjauan eksplisit di gerbang adopsi.
const Set<String> reservedIosBgIdentifiers = {
  'com.hutatsu.app.refresh',
  'com.hutatsu.app.processing',
};

/// Identifier BGTask deterministik per jenis untuk plugin.
/// Awalan bundle yang sama, akhiran berbeda dari identifier
/// existing supaya antrean plugin dan native tidak pernah
/// tertukar.
extension BackgroundTaskKindIosIdentifier on BackgroundTaskKind {
  String get iosBgIdentifier => switch (this) {
    BackgroundTaskKind.episodeCheck => 'com.hutatsu.app.wm.episode-check',
    BackgroundTaskKind.extensionUpdateCheck =>
      'com.hutatsu.app.wm.extension-update-check',
    BackgroundTaskKind.cloudSync => 'com.hutatsu.app.wm.cloud-sync',
  };

  static BackgroundTaskKind? fromIosBgIdentifier(Object? value) {
    for (final kind in BackgroundTaskKind.values) {
      if (kind.iosBgIdentifier == value) return kind;
    }
    return null;
  }
}

/// Kelas BGTask iOS. Refresh = fetch kecil jendela ~30 detik;
/// processing = kerja berat yang bisa menunggu jaringan/daya.
enum IosBgTaskClass { appRefresh, processing }

enum IosBgTaskDecision { schedule, holdGate, cancelExisting, rejectInvalid }

enum IosBgRunOutcome {
  /// Selesai di dalam jendela; jadwalkan jendela berikutnya.
  success,

  /// Gagal transien: jadwalkan ulang jendela berikutnya saja.
  /// iOS tidak punya retry/backoff sekarang juga.
  rescheduleNextWindow,

  /// Gagal permanen, attempt habis, atau kedaluwarsa OS:
  /// berhenti jujur, jangan ajari iOS menjadwalkan lebih jarang
  /// dengan melaporkan sukses palsu.
  failure,
}

/// Spesifikasi satu tugas iOS yang diusulkan ke plugin.
class IosBgTaskSpec {
  const IosBgTaskSpec({
    required this.kind,
    required this.taskClass,
    this.earliestBeginDelay = const Duration(hours: 6),
    this.requiresNetworkConnectivity = false,
    this.requiresExternalPower = false,
    this.workBudget = const Duration(seconds: 20),
    this.expirationHandlerCompletesTask = true,
    this.expectsExactSchedule = false,
    this.maxAttempts = 3,
    this.inputData = const {},
  });

  final BackgroundTaskKind kind;
  final IosBgTaskClass taskClass;

  /// Batas paling awal iOS boleh menjalankan tugas. Bukan
  /// periodik, bukan tepat waktu: OS yang memutuskan.
  final Duration earliestBeginDelay;

  /// Hanya BGProcessingTask yang mengenal flag ini.
  final bool requiresNetworkConnectivity;
  final bool requiresExternalPower;

  /// Anggaran kerja Dart di dalam jendela OS.
  final Duration workBudget;

  /// Expiration handler wajib menandai tugas selesai sebelum
  /// tenggat OS; mengabaikannya membuat iOS memotong proses.
  final bool expirationHandlerCompletesTask;

  /// Klaim jadwal tepat/periodik di iOS adalah kebohongan
  /// produk; spesifikasi yang mengharapkannya ditolak.
  final bool expectsExactSchedule;
  final int maxAttempts;
  final Map<String, Object?> inputData;

  String get identifier => kind.iosBgIdentifier;
}

/// Batas BGTaskScheduler dan anggaran existing yang mengikat
/// kebijakan ini.
abstract final class IosBgTaskLimits {
  static const Duration minEarliestBeginDelay = Duration(minutes: 15);
  static const Duration maxEarliestBeginDelay = Duration(days: 7);

  /// Jendela refresh ~30 detik termasuk boot; anggaran kerja
  /// existing 20 detik menyisakan ruang boot + penyelesaian.
  static const Duration maxRefreshWorkBudget = Duration(seconds: 20);

  /// Anggaran processing existing 4 menit; jendela OS bisa
  /// lebih pendek dan expiration handler yang menentukan.
  static const Duration maxProcessingWorkBudget = Duration(minutes: 4);
  static const int maxAttemptsCap = 5;
  static const int maxInputEntries = 4;
  static const int maxInputStringLength = 32;
}

/// Tipe tugas yang sah per jenis: fetch kecil tidak boleh
/// menyamar jadi processing, unduh paket tidak boleh memaksa
/// jendela refresh 30 detik.
const Map<BackgroundTaskKind, IosBgTaskClass> _requiredClass = {
  BackgroundTaskKind.episodeCheck: IosBgTaskClass.appRefresh,
  BackgroundTaskKind.cloudSync: IosBgTaskClass.appRefresh,
  BackgroundTaskKind.extensionUpdateCheck: IosBgTaskClass.processing,
};

/// Kunci input yang boleh menyeberang ke penyimpanan plugin per
/// jenis, sama tertutupnya dengan ronde 18.
const Map<BackgroundTaskKind, Map<String, Set<String>>> _allowedInputStrings =
    {
      BackgroundTaskKind.episodeCheck: {
        'scope': {'followed', 'all'},
      },
      BackgroundTaskKind.extensionUpdateCheck: {
        'channel': {'official'},
      },
      BackgroundTaskKind.cloudSync: {
        'direction': {'push', 'pull', 'both'},
      },
    };

bool _inputDataValid(IosBgTaskSpec spec) {
  final data = spec.inputData;
  if (data.length > IosBgTaskLimits.maxInputEntries) return false;
  final allowed = _allowedInputStrings[spec.kind]!;
  for (final entry in data.entries) {
    if (entry.key == 'schemaVersion') {
      final value = entry.value;
      if (value is! int || value < 1 || value > 99) return false;
      continue;
    }
    final allowedValues = allowed[entry.key];
    if (allowedValues == null) return false;
    final value = entry.value;
    if (value is! String) return false;
    if (value.length > IosBgTaskLimits.maxInputStringLength) return false;
    // Nilai tertutup persis: URL, judul, token, email, dan id
    // profil tidak pernah sama dengan enum scope yang sah.
    if (!allowedValues.contains(value)) return false;
  }
  return true;
}

/// Validasi bentuk spesifikasi, tanpa konteks gate. Mengembalikan
/// daftar alasan penolakan tertutup; kosong berarti sah.
List<String> validateIosBgTaskSpec(IosBgTaskSpec spec) {
  final reasons = <String>[];
  if (reservedIosBgIdentifiers.contains(spec.identifier)) {
    reasons.add('reserved_existing_identifier');
  }
  if (_requiredClass[spec.kind] != spec.taskClass) {
    reasons.add('task_class_mismatch');
  }
  if (spec.earliestBeginDelay < IosBgTaskLimits.minEarliestBeginDelay) {
    reasons.add('earliest_begin_below_15m');
  }
  if (spec.earliestBeginDelay > IosBgTaskLimits.maxEarliestBeginDelay) {
    reasons.add('earliest_begin_above_7d');
  }
  if (spec.expectsExactSchedule) {
    reasons.add('exact_schedule_not_promised_on_ios');
  }
  if (spec.taskClass == IosBgTaskClass.appRefresh) {
    // BGAppRefreshTaskRequest hanya mengenal earliestBeginDate.
    if (spec.requiresNetworkConnectivity || spec.requiresExternalPower) {
      reasons.add('refresh_has_no_requirement_flags');
    }
    if (spec.workBudget.isNegative ||
        spec.workBudget > IosBgTaskLimits.maxRefreshWorkBudget) {
      reasons.add('refresh_budget_above_20s');
    }
  } else {
    // Semua jenis registry ini mengambil data jaringan; tugas
    // processing tanpa jaringan tidak punya alasan hidup.
    if (!spec.requiresNetworkConnectivity) {
      reasons.add('processing_network_required');
    }
    if (spec.workBudget.isNegative ||
        spec.workBudget > IosBgTaskLimits.maxProcessingWorkBudget) {
      reasons.add('processing_budget_above_4m');
    }
  }
  if (!spec.expirationHandlerCompletesTask) {
    reasons.add('expiration_handler_must_complete');
  }
  if (spec.maxAttempts < 1 || spec.maxAttempts > IosBgTaskLimits.maxAttemptsCap) {
    reasons.add('max_attempts_out_of_range');
  }
  if (!_inputDataValid(spec)) reasons.add('input_data_not_allowlisted');
  return reasons;
}

/// Keputusan jadwal: bentuk tidak sah ditolak lebih dulu; gate
/// tertutup menahan tugas baru dan membatalkan jadwal lama
/// sejenis (mis. incognito menyala / opt-in dimatikan), supaya
/// jadwal basi tidak berjalan atas nama konteks berikutnya.
IosBgTaskDecision planIosBgTask(
  IosBgTaskSpec spec,
  BackgroundTaskContext context, {
  required bool hasExistingSchedule,
}) {
  if (validateIosBgTaskSpec(spec).isNotEmpty) {
    return IosBgTaskDecision.rejectInvalid;
  }
  if (!context.gateOpen) {
    return hasExistingSchedule
        ? IosBgTaskDecision.cancelExisting
        : IosBgTaskDecision.holdGate;
  }
  return IosBgTaskDecision.schedule;
}

/// Klasifikasi hasil satu jendela. Kedaluwarsa OS adalah failure
/// jujur (bukan sukses palsu yang mengajari iOS menjadwalkan
/// lebih jarang, bukan retry sekarang yang tidak ada di iOS);
/// retry transien hanya menjadwalkan jendela berikutnya di bawah
/// plafon attempt.
IosBgRunOutcome classifyIosBgRun({
  required bool succeeded,
  required bool transientFailure,
  required bool expiredBySystem,
  required int attempt,
  required int maxAttempts,
}) {
  if (succeeded && !expiredBySystem) return IosBgRunOutcome.success;
  if (!expiredBySystem &&
      transientFailure &&
      attempt >= 1 &&
      attempt < maxAttempts) {
    return IosBgRunOutcome.rescheduleNextWindow;
  }
  return IosBgRunOutcome.failure;
}

/// Gerbang adopsi plugin `workmanager` iOS. Tertutup bawaan:
/// semua bukti harus ada sebelum dependency/plist/native
/// disentuh. Pin wajib sama persis dengan ronde 18 Android.
class WorkmanagerIosAdoptionGate {
  const WorkmanagerIosAdoptionGate({
    this.exactPin,
    this.samePinAsAndroidRound = false,
    this.resolveProvenOnBaseline = false,
    this.licenseVerified = false,
    this.plistIdentifiersReviewed = false,
    this.appDelegateRegistrationReviewed = false,
    this.existingBgTaskMigrationReviewed = false,
    this.headlessCallbackGateReviewed = false,
    this.iosDeviceTestPassed = false,
  });

  /// Pin exact 0.10.x yang akan dipasang, mis. `0.10.2`.
  final String? exactPin;

  /// Bukti pin ini sama persis dengan pin ronde 18 Android;
  /// dua platform tidak boleh memakai versi plugin berbeda.
  final bool samePinAsAndroidRound;
  final bool resolveProvenOnBaseline;
  final bool licenseVerified;

  /// Bukti identifier plugin masuk
  /// `BGTaskSchedulerPermittedIdentifiers` dan mode `fetch` /
  /// `processing` tetap benar, tanpa menghapus identifier
  /// existing ronde 74.
  final bool plistIdentifiersReviewed;

  /// Bukti handler terdaftar sebelum `didFinishLaunching`
  /// selesai; registrasi terlambat membuat iOS menolak tugas.
  final bool appDelegateRegistrationReviewed;

  /// Bukti identifier existing (`com.hutatsu.app.refresh` /
  /// `.processing`) tidak didobel/dibatalkan plugin dan
  /// kepemilikannya jelas.
  final bool existingBgTaskMigrationReviewed;

  /// Bukti callback headless membangun ulang gate
  /// identitas/incognito/opt-in sebelum menyentuh jaringan,
  /// bukan mengandalkan state proses UI yang sudah mati.
  final bool headlessCallbackGateReviewed;

  /// Uji perangkat iOS nyata: jadwal OS tidak bisa dibuktikan
  /// dari simulator/unit test saja.
  final bool iosDeviceTestPassed;

  static final RegExp _pinPattern = RegExp(r'^0\.10\.\d+$');

  bool get isOpen =>
      exactPin != null &&
      _pinPattern.hasMatch(exactPin!) &&
      samePinAsAndroidRound &&
      resolveProvenOnBaseline &&
      licenseVerified &&
      plistIdentifiersReviewed &&
      appDelegateRegistrationReviewed &&
      existingBgTaskMigrationReviewed &&
      headlessCallbackGateReviewed &&
      iosDeviceTestPassed;
}
