/// Kuota runtime executor deklaratif Ekstensi
/// Terkelola tahap 3.3, fail-closed.
///
/// Satu penjaga kuota per proses host untuk SEMUA
/// panggilan hook deklaratif ekstensi/plugin:
/// timeout per panggilan, cap byte respons
/// (termasuk streaming kumulatif), rate-limit per
/// ekstensi, cap konkurensi per ekstensi + global,
/// dan circuit breaker per ekstensi dengan probe
/// half-open tunggal serta backoff terbatas.
///
/// Aturan mengikat:
///
/// 1. Gate identitas/Kids/incognito/NSFW/aktif-per-
///    profil diperiksa PALING DULU, sebelum id/policy/
///    kuota disentuh, supaya profil terlarang tidak
///    mendapat oracle dan tidak mengonsumsi kuota.
/// 2. Batas host adalah plafon keras. Ekstensi hanya
///    boleh MEMPERKETAT lewat permintaan kuota;
///    permintaan lebih longgar dipotong ke plafon
///    host, tidak pernah memperluas. Policy host di
///    luar rentang keras ditolak, bukan ditebak.
/// 3. Resmi terkelola otomatis memakai plafon host
///    penuh. Komunitas (dipasang manual pengguna,
///    label belum terverifikasi) memakai plafon
///    lebih ketat di semua dimensi. Provenance
///    adalah klaim pemanggil dari index/install
///    manager; modul ini tidak membuktikannya.
/// 4. Jam monotonik milidetik disuntik pemanggil
///    (`nowMs`, mis. dari Stopwatch host). Jam mundur
///    ditolak fail-closed; tidak ada timer, network,
///    file, atau eksekusi kode pihak ketiga di sini
///    (tahap 4 gerbang owner belum dibuka). Host
///    wajib menegakkan deadline lease pada transport/
///    executor-nya dan melaporkan hasil tepat sekali.
/// 5. Penolakan rate-limit/konkurensi/circuit TIDAK
///    dihitung kegagalan breaker (itu kuota bekerja,
///    bukan ekstensi rusak). Timeout, respons
///    melebihi cap, dan kegagalan operasi dihitung.
///    Sukses sesudah deadline tetap dihitung timeout.
/// 6. Tabel keadaan terbatas; ekstensi baru saat
///    tabel penuh ditolak fail-closed sesudah
///    keadaan idle lama dibersihkan — keadaan aktif/
///    breaker terbuka tidak pernah dieviksi untuk
///    memberi tempat, supaya breaker tidak bisa
///    dihindari dengan membanjiri id baru.
library;

import '../hutatsu_plugin_manifest.dart';

/// Asal paket menurut install manager/index.
enum HutatsuExtensionProvenance {
  /// Resmi per-situs Hutatsu, terkelola otomatis.
  official,

  /// Komunitas, dipilih manual pengguna, label
  /// belum terverifikasi; plafon lebih ketat.
  communityUnverified,
}

enum HutatsuRuntimeQuotaDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  notEnabledForProfile,
  invalidExtensionId,
  invalidPolicy,
  clockRegression,
  rateLimited,
  circuitOpen,
  concurrencyLimit,
  globalConcurrencyLimit,
  tableFull,
}

enum HutatsuRuntimeQuotaOutcome {
  success,
  failure,
  timeout,
  responseTooLarge,
  cancelled,
}

enum HutatsuRuntimeQuotaChunk {
  ok,
  responseTooLarge,
  timedOut,
  invalidChunk,
  alreadyFinished,
}

enum HutatsuCircuitState { unknown, closed, open, halfOpen }

/// Konteks profil terkini; semua default pemanggil
/// wajib fail-closed (identitas belum termuat,
/// belum aktif per profil).
class HutatsuRuntimeQuotaContext {
  const HutatsuRuntimeQuotaContext({
    this.identityLoaded = false,
    this.isKidsProfile = false,
    this.isIncognito = false,
    this.adultToggleEnabled = false,
    this.manifestNsfw = false,
    this.adultContent = false,
    this.enabledForProfile = false,
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool isIncognito;
  final bool adultToggleEnabled;
  final bool manifestNsfw;
  final bool adultContent;
  final bool enabledForProfile;
}

/// Policy kuota. Nilai bawaan = plafon host resmi;
/// komunitas dipotong lebih ketat oleh penjaga.
class HutatsuRuntimeQuotaPolicy {
  const HutatsuRuntimeQuotaPolicy({
    this.timeoutMs = 30000,
    this.maxResponseBytes = 8 * 1024 * 1024,
    this.maxCallsPerWindow = 60,
    this.windowMs = 60000,
    this.maxConcurrent = 4,
    this.breakerFailureThreshold = 5,
    this.breakerOpenMs = 30000,
  });

  final int timeoutMs;
  final int maxResponseBytes;
  final int maxCallsPerWindow;
  final int windowMs;
  final int maxConcurrent;
  final int breakerFailureThreshold;
  final int breakerOpenMs;

  /// Rentang keras host; di luar ini policy ditolak.
  bool get isWithinHardBounds =>
      timeoutMs >= 100 &&
      timeoutMs <= 30000 &&
      maxResponseBytes >= 1024 &&
      maxResponseBytes <= 8 * 1024 * 1024 &&
      maxCallsPerWindow >= 1 &&
      maxCallsPerWindow <= 60 &&
      windowMs >= 1000 &&
      windowMs <= 600000 &&
      maxConcurrent >= 1 &&
      maxConcurrent <= 4 &&
      breakerFailureThreshold >= 2 &&
      breakerFailureThreshold <= 20 &&
      breakerOpenMs >= 1000 &&
      breakerOpenMs <= 300000;
}

/// Permintaan memperketat dari entry deklaratif.
/// Null = ikut plafon. Nilai <= 0 tidak sah;
/// nilai di atas plafon dipotong, bukan ditolak,
/// supaya entry rakus tidak mendapat lebih dan
/// tidak bisa mematikan dirinya sebagai oracle.
class HutatsuRuntimeQuotaRequest {
  const HutatsuRuntimeQuotaRequest({
    this.timeoutMs,
    this.maxResponseBytes,
    this.maxCallsPerWindow,
    this.maxConcurrent,
  });

  final int? timeoutMs;
  final int? maxResponseBytes;
  final int? maxCallsPerWindow;
  final int? maxConcurrent;

  bool get isValid =>
      (timeoutMs == null || timeoutMs! > 0) &&
      (maxResponseBytes == null || maxResponseBytes! > 0) &&
      (maxCallsPerWindow == null || maxCallsPerWindow! > 0) &&
      (maxConcurrent == null || maxConcurrent! > 0);
}

class HutatsuRuntimeQuotaResult {
  const HutatsuRuntimeQuotaResult._(
    this.decision, {
    this.lease,
    this.retryAfterMs,
    this.effectivePolicy,
  });

  final HutatsuRuntimeQuotaDecision decision;
  final HutatsuRuntimeQuotaLease? lease;

  /// Sisa tunggu untuk rate-limit/circuit; null
  /// bila tidak bermakna. Tidak pernah negatif.
  final int? retryAfterMs;
  final HutatsuRuntimeQuotaPolicy? effectivePolicy;

  bool get allowed => decision == HutatsuRuntimeQuotaDecision.allowed;

  String get messageId => switch (decision) {
        HutatsuRuntimeQuotaDecision.allowed => 'Kuota runtime tersedia.',
        HutatsuRuntimeQuotaDecision.identityNotLoaded =>
          'Identitas profil belum termuat.',
        HutatsuRuntimeQuotaDecision.kidsProfile =>
          'Ekstensi tidak tersedia untuk profil Kids.',
        HutatsuRuntimeQuotaDecision.incognito =>
          'Ekstensi tidak tersedia dalam mode incognito.',
        HutatsuRuntimeQuotaDecision.nsfwNeedsAdultToggle =>
          'Konten dewasa membutuhkan toggle 18+.',
        HutatsuRuntimeQuotaDecision.notEnabledForProfile =>
          'Ekstensi belum diaktifkan untuk profil ini.',
        HutatsuRuntimeQuotaDecision.invalidExtensionId =>
          'Identitas ekstensi tidak sah.',
        HutatsuRuntimeQuotaDecision.invalidPolicy =>
          'Policy kuota runtime tidak sah.',
        HutatsuRuntimeQuotaDecision.clockRegression =>
          'Jam runtime tidak konsisten.',
        HutatsuRuntimeQuotaDecision.rateLimited =>
          'Batas panggilan ekstensi tercapai, coba lagi nanti.',
        HutatsuRuntimeQuotaDecision.circuitOpen =>
          'Ekstensi dihentikan sementara karena kegagalan berulang.',
        HutatsuRuntimeQuotaDecision.concurrencyLimit =>
          'Terlalu banyak panggilan ekstensi bersamaan.',
        HutatsuRuntimeQuotaDecision.globalConcurrencyLimit =>
          'Terlalu banyak panggilan ekstensi bersamaan.',
        HutatsuRuntimeQuotaDecision.tableFull =>
          'Kuota runtime tidak tersedia saat ini.',
      };
}

/// Status jujur untuk UI, tanpa isi/judul apa pun.
class HutatsuRuntimeQuotaStatus {
  const HutatsuRuntimeQuotaStatus({
    required this.circuit,
    required this.consecutiveFailures,
    required this.inFlight,
    required this.callsInWindow,
    this.retryAfterMs,
  });

  final HutatsuCircuitState circuit;
  final int consecutiveFailures;
  final int inFlight;
  final int callsInWindow;
  final int? retryAfterMs;
}

class _ExtensionState {
  final List<int> callTimesMs = <int>[];
  int inFlight = 0;
  int consecutiveFailures = 0;
  int openUntilMs = -1;
  int openCount = 0;
  bool probeInFlight = false;
  int lastActivityMs = 0;
}

/// Lease satu panggilan yang lolos kuota. Host
/// menegakkan [deadlineMs] dan [maxResponseBytes],
/// melaporkan chunk streaming lewat [addChunk],
/// lalu [complete] tepat sekali.
class HutatsuRuntimeQuotaLease {
  HutatsuRuntimeQuotaLease._(
    this._guard,
    this._state, {
    required this.extensionId,
    required this.hook,
    required this.startedMs,
    required this.deadlineMs,
    required this.maxResponseBytes,
    required this.isProbe,
    required this.breakerFailureThreshold,
    required this.breakerOpenMs,
  });

  final HutatsuRuntimeQuotaGuard _guard;
  final _ExtensionState _state;
  final String extensionId;
  final HutatsuPluginCapability hook;
  final int startedMs;
  final int deadlineMs;
  final int maxResponseBytes;
  final bool isProbe;
  final int breakerFailureThreshold;
  final int breakerOpenMs;

  int _bytesSeen = 0;
  bool _finished = false;

  int get bytesSeen => _bytesSeen;
  bool get isFinished => _finished;

  int remainingMs(int nowMs) =>
      deadlineMs - nowMs < 0 ? 0 : deadlineMs - nowMs;

  bool isExpired(int nowMs) => nowMs > deadlineMs;

  /// Cap respons deklaratif sebelum unduh: panjang
  /// yang dinyatakan sumber di atas cap ditolak
  /// tanpa membaca isi. Panjang tak diketahui
  /// (null/negatif dari transport) tidak dipercaya
  /// sebagai nol; chunk tetap dihitung kumulatif.
  bool acceptsDeclaredLength(int? declaredBytes) =>
      declaredBytes == null ||
      declaredBytes < 0 ||
      declaredBytes <= maxResponseBytes;

  /// Hitung chunk streaming. Melebihi cap atau
  /// melewati deadline menyelesaikan lease sebagai
  /// kegagalan breaker dan membebaskan slot.
  HutatsuRuntimeQuotaChunk addChunk(int byteCount, int nowMs) {
    if (_finished) return HutatsuRuntimeQuotaChunk.alreadyFinished;
    if (byteCount < 0) return HutatsuRuntimeQuotaChunk.invalidChunk;
    if (_guard._clockRegressed(nowMs)) {
      return HutatsuRuntimeQuotaChunk.invalidChunk;
    }
    if (isExpired(nowMs)) {
      complete(HutatsuRuntimeQuotaOutcome.timeout, nowMs);
      return HutatsuRuntimeQuotaChunk.timedOut;
    }
    // Hindari overflow: bandingkan sisa, bukan jumlah.
    if (byteCount > maxResponseBytes - _bytesSeen) {
      complete(HutatsuRuntimeQuotaOutcome.responseTooLarge, nowMs);
      return HutatsuRuntimeQuotaChunk.responseTooLarge;
    }
    _bytesSeen += byteCount;
    return HutatsuRuntimeQuotaChunk.ok;
  }

  /// Selesaikan tepat sekali; panggilan berikutnya
  /// false dan tidak mengubah keadaan. Sukses
  /// sesudah deadline dicatat sebagai timeout.
  bool complete(HutatsuRuntimeQuotaOutcome outcome, int nowMs) {
    if (_finished) return false;
    // Jam mundur tidak boleh membocorkan slot:
    // penyelesaian selalu diterima tepat sekali.
    _finished = true;
    var recorded = outcome;
    if (outcome == HutatsuRuntimeQuotaOutcome.success &&
        isExpired(nowMs)) {
      recorded = HutatsuRuntimeQuotaOutcome.timeout;
    }
    _guard._finish(this, _state, recorded, nowMs);
    return true;
  }
}

/// Penjaga kuota stateful satu proses host.
class HutatsuRuntimeQuotaGuard {
  HutatsuRuntimeQuotaGuard({
    this.maxTrackedExtensions = 256,
    this.maxGlobalConcurrent = 16,
  })  : assert(maxTrackedExtensions >= 1),
        assert(maxGlobalConcurrent >= 1);

  final int maxTrackedExtensions;
  final int maxGlobalConcurrent;

  final Map<String, _ExtensionState> _states =
      <String, _ExtensionState>{};
  int _globalInFlight = 0;
  int _lastNowMs = -1;

  static final RegExp _idPattern =
      RegExp(r'^[a-z0-9][a-z0-9._-]{2,127}$');

  int get trackedExtensions => _states.length;
  int get globalInFlight => _globalInFlight;

  bool _clockRegressed(int nowMs) {
    if (nowMs < 0 || nowMs < _lastNowMs) return true;
    _lastNowMs = nowMs;
    return false;
  }

  HutatsuRuntimeQuotaPolicy _effective(
    HutatsuRuntimeQuotaPolicy host,
    HutatsuExtensionProvenance provenance,
    HutatsuRuntimeQuotaRequest request,
  ) {
    var timeout = host.timeoutMs;
    var bytes = host.maxResponseBytes;
    var calls = host.maxCallsPerWindow;
    var concurrent = host.maxConcurrent;
    if (provenance == HutatsuExtensionProvenance.communityUnverified) {
      if (timeout > 15000) timeout = 15000;
      if (bytes > 2 * 1024 * 1024) bytes = 2 * 1024 * 1024;
      if (calls > 20) calls = 20;
      if (concurrent > 2) concurrent = 2;
    }
    int tighten(int cap, int? asked) =>
        asked == null || asked > cap ? cap : asked;
    return HutatsuRuntimeQuotaPolicy(
      timeoutMs: tighten(timeout, request.timeoutMs),
      maxResponseBytes: tighten(bytes, request.maxResponseBytes),
      maxCallsPerWindow: tighten(calls, request.maxCallsPerWindow),
      windowMs: host.windowMs,
      maxConcurrent: tighten(concurrent, request.maxConcurrent),
      breakerFailureThreshold: host.breakerFailureThreshold,
      breakerOpenMs: host.breakerOpenMs,
    );
  }

  HutatsuRuntimeQuotaResult acquire({
    required String extensionId,
    required HutatsuPluginCapability hook,
    required HutatsuExtensionProvenance provenance,
    required HutatsuRuntimeQuotaContext context,
    required int nowMs,
    HutatsuRuntimeQuotaPolicy policy =
        const HutatsuRuntimeQuotaPolicy(),
    HutatsuRuntimeQuotaRequest request =
        const HutatsuRuntimeQuotaRequest(),
  }) {
    HutatsuRuntimeQuotaResult reject(
      HutatsuRuntimeQuotaDecision decision, [
      int? retryAfterMs,
    ]) =>
        HutatsuRuntimeQuotaResult._(
          decision,
          retryAfterMs:
              retryAfterMs == null || retryAfterMs < 0 ? null : retryAfterMs,
        );

    // 1. Gate profil dulu, tanpa oracle/kuota.
    if (!context.identityLoaded) {
      return reject(HutatsuRuntimeQuotaDecision.identityNotLoaded);
    }
    if (context.isKidsProfile) {
      return reject(HutatsuRuntimeQuotaDecision.kidsProfile);
    }
    if (context.isIncognito) {
      return reject(HutatsuRuntimeQuotaDecision.incognito);
    }
    if ((context.manifestNsfw || context.adultContent) &&
        !context.adultToggleEnabled) {
      return reject(HutatsuRuntimeQuotaDecision.nsfwNeedsAdultToggle);
    }
    if (!context.enabledForProfile) {
      return reject(HutatsuRuntimeQuotaDecision.notEnabledForProfile);
    }
    // 2. Identitas + policy + jam.
    if (!_idPattern.hasMatch(extensionId) ||
        extensionId.contains('..')) {
      return reject(HutatsuRuntimeQuotaDecision.invalidExtensionId);
    }
    if (!policy.isWithinHardBounds || !request.isValid) {
      return reject(HutatsuRuntimeQuotaDecision.invalidPolicy);
    }
    if (_clockRegressed(nowMs)) {
      return reject(HutatsuRuntimeQuotaDecision.clockRegression);
    }

    final effective = _effective(policy, provenance, request);

    var state = _states[extensionId];
    if (state == null) {
      if (_states.length >= maxTrackedExtensions) {
        _pruneIdle(nowMs, policy);
      }
      if (_states.length >= maxTrackedExtensions) {
        return reject(HutatsuRuntimeQuotaDecision.tableFull);
      }
      state = _ExtensionState();
      _states[extensionId] = state;
    }
    state.lastActivityMs = nowMs;
    _pruneWindow(state, nowMs, effective.windowMs);

    // 3. Circuit breaker: terbuka menolak; sesudah
    //    masa buka hanya SATU probe half-open.
    var isProbe = false;
    if (state.openUntilMs >= 0) {
      if (nowMs < state.openUntilMs) {
        return reject(
          HutatsuRuntimeQuotaDecision.circuitOpen,
          state.openUntilMs - nowMs,
        );
      }
      if (state.probeInFlight) {
        return reject(HutatsuRuntimeQuotaDecision.circuitOpen, 0);
      }
      isProbe = true;
    }

    // 4. Rate-limit jendela geser per ekstensi.
    if (state.callTimesMs.length >= effective.maxCallsPerWindow) {
      final retry =
          state.callTimesMs.first + effective.windowMs - nowMs;
      return reject(
        HutatsuRuntimeQuotaDecision.rateLimited,
        retry < 0 ? 0 : retry,
      );
    }
    // 5. Konkurensi per ekstensi lalu global.
    if (state.inFlight >= effective.maxConcurrent) {
      return reject(HutatsuRuntimeQuotaDecision.concurrencyLimit);
    }
    if (_globalInFlight >= maxGlobalConcurrent) {
      return reject(
        HutatsuRuntimeQuotaDecision.globalConcurrencyLimit,
      );
    }

    state.callTimesMs.add(nowMs);
    state.inFlight++;
    _globalInFlight++;
    if (isProbe) state.probeInFlight = true;
    final lease = HutatsuRuntimeQuotaLease._(
      this,
      state,
      extensionId: extensionId,
      hook: hook,
      startedMs: nowMs,
      deadlineMs: nowMs + effective.timeoutMs,
      maxResponseBytes: effective.maxResponseBytes,
      isProbe: isProbe,
      breakerFailureThreshold: effective.breakerFailureThreshold,
      breakerOpenMs: effective.breakerOpenMs,
    );
    return HutatsuRuntimeQuotaResult._(
      HutatsuRuntimeQuotaDecision.allowed,
      lease: lease,
      effectivePolicy: effective,
    );
  }

  void _pruneWindow(_ExtensionState state, int nowMs, int windowMs) {
    final cutoff = nowMs - windowMs;
    state.callTimesMs.removeWhere((t) => t <= cutoff);
  }

  void _pruneIdle(int nowMs, HutatsuRuntimeQuotaPolicy policy) {
    _states.removeWhere((_, s) {
      if (s.inFlight > 0 || s.probeInFlight) return false;
      if (s.openUntilMs >= nowMs) return false;
      _pruneWindow(s, nowMs, policy.windowMs);
      return s.callTimesMs.isEmpty &&
          nowMs - s.lastActivityMs > policy.windowMs;
    });
  }

  void _finish(
    HutatsuRuntimeQuotaLease lease,
    _ExtensionState state,
    HutatsuRuntimeQuotaOutcome outcome,
    int nowMs,
  ) {
    if (state.inFlight > 0) state.inFlight--;
    if (_globalInFlight > 0) _globalInFlight--;
    state.lastActivityMs = nowMs;
    if (lease.isProbe) state.probeInFlight = false;

    switch (outcome) {
      case HutatsuRuntimeQuotaOutcome.success:
        // Sukses basi dari panggilan lama tidak
        // menutup breaker yang sudah terbuka; hanya
        // probe half-open (atau sukses saat tertutup)
        // yang mereset.
        if (lease.isProbe || state.openUntilMs < 0) {
          state.consecutiveFailures = 0;
          state.openUntilMs = -1;
          state.openCount = 0;
        }
      case HutatsuRuntimeQuotaOutcome.cancelled:
        // Batal oleh pengguna/host: bukan kegagalan
        // ekstensi. Probe batal tidak menutup breaker;
        // probe berikutnya boleh dicoba.
        break;
      case HutatsuRuntimeQuotaOutcome.failure:
      case HutatsuRuntimeQuotaOutcome.timeout:
      case HutatsuRuntimeQuotaOutcome.responseTooLarge:
        state.consecutiveFailures++;
        // Kegagalan panggilan lama saat breaker sudah
        // terbuka tidak memperpanjang masa buka;
        // hanya probe gagal yang membuka ulang.
        final alreadyOpen =
            state.openUntilMs >= 0 && nowMs < state.openUntilMs;
        if (lease.isProbe) {
          _openBreaker(state, nowMs, lease);
        } else if (!alreadyOpen &&
            state.consecutiveFailures >=
                _thresholdFor(lease)) {
          _openBreaker(state, nowMs, lease);
        }
    }
  }

  int _thresholdFor(HutatsuRuntimeQuotaLease lease) =>
      lease.breakerFailureThreshold;

  void _openBreaker(
    _ExtensionState state,
    int nowMs,
    HutatsuRuntimeQuotaLease lease,
  ) {
    final base = lease.breakerOpenMs;
    state.openCount++;
    var duration = base;
    for (var i = 1; i < state.openCount && duration < 300000; i++) {
      duration *= 2;
    }
    if (duration > 300000) duration = 300000;
    state.openUntilMs = nowMs + duration;
  }

  HutatsuRuntimeQuotaStatus status(
    String extensionId,
    int nowMs, {
    HutatsuRuntimeQuotaPolicy policy =
        const HutatsuRuntimeQuotaPolicy(),
  }) {
    final state = _states[extensionId];
    if (state == null) {
      return const HutatsuRuntimeQuotaStatus(
        circuit: HutatsuCircuitState.unknown,
        consecutiveFailures: 0,
        inFlight: 0,
        callsInWindow: 0,
      );
    }
    _pruneWindow(state, nowMs, policy.windowMs);
    final circuit = state.openUntilMs < 0
        ? HutatsuCircuitState.closed
        : nowMs < state.openUntilMs
            ? HutatsuCircuitState.open
            : HutatsuCircuitState.halfOpen;
    return HutatsuRuntimeQuotaStatus(
      circuit: circuit,
      consecutiveFailures: state.consecutiveFailures,
      inFlight: state.inFlight,
      callsInWindow: state.callTimesMs.length,
      retryAfterMs: circuit == HutatsuCircuitState.open
          ? state.openUntilMs - nowMs
          : null,
    );
  }

  /// Lupakan keadaan ekstensi (uninstall). Ditolak
  /// selagi ada panggilan berjalan, supaya reset
  /// tidak menghindarkan breaker/kuota aktif.
  bool reset(String extensionId) {
    final state = _states[extensionId];
    if (state == null) return true;
    if (state.inFlight > 0 || state.probeInFlight) return false;
    _states.remove(extensionId);
    return true;
  }
}
