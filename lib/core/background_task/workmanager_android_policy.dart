/// Fondasi kebijakan adopsi `workmanager` Android (PubDev ronde 18).
///
/// Hari ini tugas latar Android Hutatsu sudah hidup tanpa plugin
/// Flutter `workmanager`: WorkManager native (androidx.work 2.9.1)
/// menjalankan `SubscriptionWorker` periodik 6 jam dengan nama unik
/// `hutatsu_sub_check` (policy KEEP, constraint jaringan tersambung)
/// plus one-time "cek sekarang", dan iOS memakai BGTaskScheduler
/// sendiri. Plugin `workmanager` (pin kandidat 0.10.x, exact belum
/// ditentukan) menawarkan callback Dart terjadwal untuk cek episode
/// baru, update ekstensi terkelola, dan sync berkala saat aplikasi
/// tertutup — tetapi callback headless berarti FlutterEngine kedua
/// yang harus membangun ulang gate identitas/incognito di luar boot
/// flow, dan ia berbagi antrean WorkManager yang sama dengan worker
/// native yang sudah berjalan.
///
/// Ronde ini TIDAK menambah dependency, TIDAK mengubah worker
/// native/notifikasi/sync yang berjalan, dan TIDAK mengaktifkan
/// tugas apa pun. Yang dibangun hanya kebijakan murni fail-closed
/// yang wajib dipenuhi adopsi nanti:
///
/// - registry tugas tertutup (cek episode, cek update ekstensi,
///   sync cloud) dengan nama unik deterministik; nama unik worker
///   native existing tidak boleh dipakai ulang/ditabrak;
/// - periodik minimal 15 menit (batas WorkManager) dan maksimal
///   7 hari, flex tidak melebihi interval, expedited hanya
///   one-time yang dimulai pengguna;
/// - constraint jaringan/baterai per jenis tugas: semua jenis
///   butuh jaringan, update ekstensi periodik wajib unmetered,
///   periodik wajib baterai tidak kritis, charging-only hanya
///   untuk update ekstensi;
/// - backoff terbatas (10 detik–5 jam, batas WorkManager) dan
///   percobaan ulang hanya untuk kegagalan transien, dengan
///   plafon attempt;
/// - input data allowlist per jenis, primitif kecil saja, tanpa
///   URL/judul/token/identitas profil — WorkManager Data
///   tersimpan di disk OS dan terbaca lewat dumpsys;
/// - gate konteks: identitas belum termuat, incognito, atau
///   opt-in mati = tahan/batalkan, bukan jadwalkan diam-diam;
/// - gerbang adopsi plugin tertutup bawaan sampai pin exact
///   0.10.x terbukti resolve baseline, lisensi terverifikasi,
///   migrasi worker native ditinjau (tidak dobel), callback
///   headless terbukti membangun ulang gate, dan APK universal
///   4 ABI utuh.
library;

/// Jenis tugas latar tertutup yang boleh dipertimbangkan untuk
/// plugin `workmanager`. Jenis lain (unduhan, playback, retry
/// index, langganan CS) sudah punya pemilik native/foreground
/// sendiri dan tidak masuk registry ini.
enum BackgroundTaskKind {
  episodeCheck('hutatsu_episode_check'),
  extensionUpdateCheck('hutatsu_extension_update_check'),
  cloudSync('hutatsu_cloud_sync');

  const BackgroundTaskKind(this.uniqueName);

  /// Nama unik WorkManager deterministik per jenis. Satu jenis =
  /// satu antrean unik; scope tidak mengubah nama supaya dua
  /// jadwal sejenis tidak pernah berjalan bersamaan.
  final String uniqueName;

  static BackgroundTaskKind? fromUniqueName(Object? value) {
    for (final kind in values) {
      if (kind.uniqueName == value) return kind;
    }
    return null;
  }
}

/// Nama unik yang sudah dimiliki worker native existing. Plugin
/// tidak boleh enqueue/cancel nama ini; migrasi kepemilikan hanya
/// lewat peninjauan eksplisit di gerbang adopsi.
const Set<String> reservedNativeUniqueNames = {'hutatsu_sub_check'};

enum BackgroundNetworkRequirement { connected, unmetered, notRequired }

enum BackgroundBackoffPolicy { exponential, linear }

/// Policy tabrakan nama unik. `append` hanya masuk akal untuk
/// one-time berantai; periodik yang di-append adalah bug jadwal.
enum BackgroundExistingWorkPolicy { keep, replace, append }

enum BackgroundTaskDecision {
  schedule,
  holdGate,
  cancelExisting,
  rejectInvalid,
}

enum BackgroundRunOutcome { success, retry, failure }

/// Spesifikasi satu tugas terjadwal yang diusulkan ke plugin.
class BackgroundTaskSpec {
  const BackgroundTaskSpec({
    required this.kind,
    required this.periodic,
    this.interval = const Duration(hours: 6),
    this.flex = Duration.zero,
    this.initialDelay = Duration.zero,
    this.network = BackgroundNetworkRequirement.connected,
    this.requiresBatteryNotLow = true,
    this.requiresCharging = false,
    this.expedited = false,
    this.userInitiated = false,
    this.existingPolicy = BackgroundExistingWorkPolicy.keep,
    this.backoffPolicy = BackgroundBackoffPolicy.exponential,
    this.backoffDelay = const Duration(minutes: 30),
    this.maxAttempts = 3,
    this.inputData = const {},
  });

  final BackgroundTaskKind kind;
  final bool periodic;
  final Duration interval;
  final Duration flex;
  final Duration initialDelay;
  final BackgroundNetworkRequirement network;
  final bool requiresBatteryNotLow;
  final bool requiresCharging;
  final bool expedited;
  final bool userInitiated;
  final BackgroundExistingWorkPolicy existingPolicy;
  final BackgroundBackoffPolicy backoffPolicy;
  final Duration backoffDelay;
  final int maxAttempts;
  final Map<String, Object?> inputData;

  String get uniqueName => kind.uniqueName;
}

/// Konteks gate saat keputusan jadwal diambil. Tanpa gate umur:
/// yang menahan tugas hanya identitas belum termuat, incognito,
/// dan opt-in pengguna per jenis tugas.
class BackgroundTaskContext {
  const BackgroundTaskContext({
    required this.identityLoaded,
    required this.incognito,
    required this.optedIn,
  });

  final bool identityLoaded;
  final bool incognito;
  final bool optedIn;

  bool get gateOpen => identityLoaded && !incognito && optedIn;
}

/// Batas WorkManager yang mengikat kebijakan ini.
abstract final class BackgroundTaskLimits {
  static const Duration minPeriodicInterval = Duration(minutes: 15);
  static const Duration maxPeriodicInterval = Duration(days: 7);
  static const Duration maxInitialDelay = Duration(days: 7);
  static const Duration minBackoffDelay = Duration(seconds: 10);
  static const Duration maxBackoffDelay = Duration(hours: 5);
  static const int maxAttemptsCap = 5;

  /// Plafon kasar WorkManager Data adalah 10240 byte; kebijakan
  /// ini jauh lebih ketat karena input hanya boleh berisi enum
  /// scope dan versi skema.
  static const int maxInputEntries = 4;
  static const int maxInputStringLength = 32;
}

/// Kunci input yang boleh menyeberang ke WorkManager Data per
/// jenis. Nilai string yang sah juga tertutup per kunci.
const Map<BackgroundTaskKind, Map<String, Set<String>>>
    _allowedInputStrings = {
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

bool _inputDataValid(BackgroundTaskSpec spec) {
  final data = spec.inputData;
  if (data.length > BackgroundTaskLimits.maxInputEntries) return false;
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
    if (value.length > BackgroundTaskLimits.maxInputStringLength) {
      return false;
    }
    // Nilai tertutup persis: URL, judul, token, email, dan id
    // profil tidak pernah sama dengan enum scope yang sah.
    if (!allowedValues.contains(value)) return false;
  }
  return true;
}

/// Validasi bentuk spesifikasi, tanpa konteks gate. Mengembalikan
/// daftar alasan penolakan tertutup; kosong berarti sah.
List<String> validateBackgroundTaskSpec(BackgroundTaskSpec spec) {
  final reasons = <String>[];
  if (reservedNativeUniqueNames.contains(spec.uniqueName)) {
    reasons.add('reserved_native_name');
  }
  if (spec.periodic) {
    if (spec.interval < BackgroundTaskLimits.minPeriodicInterval) {
      reasons.add('interval_below_15m');
    }
    if (spec.interval > BackgroundTaskLimits.maxPeriodicInterval) {
      reasons.add('interval_above_7d');
    }
    if (spec.flex.isNegative || spec.flex > spec.interval) {
      reasons.add('flex_out_of_range');
    }
    if (spec.expedited) reasons.add('expedited_periodic');
    if (spec.existingPolicy == BackgroundExistingWorkPolicy.append) {
      reasons.add('append_periodic');
    }
    if (!spec.requiresBatteryNotLow) {
      reasons.add('periodic_battery_gate_required');
    }
  } else {
    if (spec.expedited && !spec.userInitiated) {
      reasons.add('expedited_not_user_initiated');
    }
  }
  if (spec.initialDelay.isNegative ||
      spec.initialDelay > BackgroundTaskLimits.maxInitialDelay) {
    reasons.add('initial_delay_out_of_range');
  }
  // Semua jenis registry ini mengambil data jaringan; tugas
  // tanpa jaringan tidak punya alasan hidup di latar.
  if (spec.network == BackgroundNetworkRequirement.notRequired) {
    reasons.add('network_required');
  }
  // Update ekstensi periodik mengunduh paket: jangan bakar kuota
  // metered diam-diam. One-time dari ketukan pengguna boleh
  // connected biasa karena pengguna yang meminta saat itu juga.
  if (spec.kind == BackgroundTaskKind.extensionUpdateCheck &&
      spec.periodic &&
      spec.network != BackgroundNetworkRequirement.unmetered) {
    reasons.add('extension_periodic_must_be_unmetered');
  }
  if (spec.requiresCharging &&
      spec.kind != BackgroundTaskKind.extensionUpdateCheck) {
    reasons.add('charging_only_extension_update');
  }
  if (spec.backoffDelay < BackgroundTaskLimits.minBackoffDelay ||
      spec.backoffDelay > BackgroundTaskLimits.maxBackoffDelay) {
    reasons.add('backoff_out_of_range');
  }
  if (spec.maxAttempts < 1 ||
      spec.maxAttempts > BackgroundTaskLimits.maxAttemptsCap) {
    reasons.add('max_attempts_out_of_range');
  }
  if (!_inputDataValid(spec)) reasons.add('input_data_not_allowlisted');
  return reasons;
}

/// Keputusan jadwal: bentuk tidak sah ditolak lebih dulu; gate
/// tertutup menahan tugas baru dan membatalkan jadwal lama
/// sejenis (mis. incognito menyala / opt-in dimatikan), supaya
/// jadwal basi tidak berjalan atas nama konteks berikutnya.
BackgroundTaskDecision planBackgroundTask(
  BackgroundTaskSpec spec,
  BackgroundTaskContext context, {
  required bool hasExistingSchedule,
}) {
  if (validateBackgroundTaskSpec(spec).isNotEmpty) {
    return BackgroundTaskDecision.rejectInvalid;
  }
  if (!context.gateOpen) {
    return hasExistingSchedule
        ? BackgroundTaskDecision.cancelExisting
        : BackgroundTaskDecision.holdGate;
  }
  return BackgroundTaskDecision.schedule;
}

/// Klasifikasi hasil satu run. Retry hanya kegagalan transien
/// (jaringan/429/5xx) dan hanya di bawah plafon attempt;
/// kegagalan permanen dan attempt habis adalah failure jujur,
/// bukan retry-storm yang menguras baterai/kuota.
BackgroundRunOutcome classifyBackgroundRun({
  required bool succeeded,
  required bool transientFailure,
  required int attempt,
  required int maxAttempts,
}) {
  if (succeeded) return BackgroundRunOutcome.success;
  if (transientFailure && attempt >= 1 && attempt < maxAttempts) {
    return BackgroundRunOutcome.retry;
  }
  return BackgroundRunOutcome.failure;
}

/// Gerbang adopsi plugin `workmanager`. Tertutup bawaan: semua
/// bukti harus ada sebelum dependency/native disentuh.
class WorkmanagerAdoptionGate {
  const WorkmanagerAdoptionGate({
    this.exactPin,
    this.resolveProvenOnBaseline = false,
    this.licenseVerified = false,
    this.nativeWorkerMigrationReviewed = false,
    this.headlessCallbackGateReviewed = false,
    this.universalAbiVerified = false,
  });

  /// Pin exact 0.10.x yang akan dipasang, mis. `0.10.2`.
  final String? exactPin;
  final bool resolveProvenOnBaseline;
  final bool licenseVerified;

  /// Bukti worker native existing (`hutatsu_sub_check`) tidak
  /// didobel/dibatalkan plugin dan kepemilikannya jelas.
  final bool nativeWorkerMigrationReviewed;

  /// Bukti callback headless membangun ulang gate
  /// identitas/incognito/opt-in sebelum menyentuh jaringan,
  /// bukan mengandalkan state proses UI yang sudah mati.
  final bool headlessCallbackGateReviewed;
  final bool universalAbiVerified;

  static final RegExp _pinPattern = RegExp(r'^0\.10\.\d+$');

  bool get isOpen =>
      exactPin != null &&
      _pinPattern.hasMatch(exactPin!) &&
      resolveProvenOnBaseline &&
      licenseVerified &&
      nativeWorkerMigrationReviewed &&
      headlessCallbackGateReviewed &&
      universalAbiVerified;
}
