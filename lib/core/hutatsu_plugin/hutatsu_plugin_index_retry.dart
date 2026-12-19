/// Retry terjadwal latar untuk fetch index Ekstensi
/// Terkelola.
///
/// Fetcher (`hutatsu_plugin_index_fetch.dart`) sudah
/// menghitung `retryAt` yang jujur: `Retry-After` server
/// saat 429 (cap 7 hari) atau backoff berlipat 1 menit
/// cap 6 jam untuk kegagalan lain. Modul ini adalah
/// penjadwalnya: satu timer latar per hub yang
/// menghormati `retryAt` persis, menaikkan nomor attempt
/// tiap retry (jadi backoff fetcher ikut berlipat sampai
/// cap), dan berhenti jujur sesudah batas retry habis —
/// bukan menghantam origin tanpa batas dan bukan layar
/// kosong tanpa status.
///
/// Batas jujur (B4 scheduler persisten OS):
/// - Attempt + cooldown `retryAt` kini persisten
///   (record di cache perangkat) dan kerja OS unik
///   dijadwalkan lewat bridge WorkManager/BGTask bila
///   gate profil mengizinkan; aplikasi dibunuh tidak
///   lagi menghapus cooldown 429 atau jadwal retry.
///   `retryAt` tetap waktu paling awal, bukan janji
///   tepat waktu — OS boleh menunda (hemat baterai,
///   force-quit). Worker OS hanya menstempel tanda
///   due; fetch nyata selalu lewat callback hub yang
///   memeriksa gate segar. Kontrak penuh di
///   `core/background/index_retry_os_scheduler.dart`.
/// - Retry hanya mengambil ulang index resmi. Tidak ada
///   yang dipasang dari sini: entri resmi dikelola
///   lapisan install, komunitas tidak masuk index ini
///   dan tidak pernah dipasang otomatis.
/// - Gate Kids/incognito/identitas belum termuat
///   dievaluasi ulang oleh pemanggil (hub) dengan
///   konteks segar saat timer menyala; hasil
///   `gateBlocked` tidak menjadwalkan retry baru dan
///   tidak menyentuh jaringan. Cooldown 429 tetap
///   diingat melewati flip gate/purge profil supaya
///   ganti profil tidak menjadi jalan pintas menghantam
///   server yang baru menjawab 429, tetapi index profil
///   lama tidak pernah disajikan lagi sesudah purge.
library;

import 'dart:async';

import '../background/index_retry_os_scheduler.dart';
import 'hutatsu_plugin_index_fetch.dart';

/// Retry latar maksimum sesudah fetch awal gagal.
/// Attempt 1..12 terjadwal (backoff fetcher mencapai
/// cap 6 jam di attempt 9), kegagalan berikutnya
/// berstatus `exhausted` jujur sampai muat manual
/// berikutnya sesudah cooldown lewat.
const int hutatsuPluginIndexRetryMaxRetries = 12;

enum HutatsuPluginIndexRetryPhase {
  /// Tidak ada retry menunggu (sukses segar, belum
  /// pernah gagal, atau belum terkonfigurasi).
  idle,

  /// Timer latar menunggu [HutatsuPluginIndexRetryState.nextRetryAt].
  scheduled,

  /// Retry latar sedang mengambil index.
  running,

  /// Gate profil memblokir; nol fetch dilakukan dan
  /// tidak ada timer baru sampai muat berikutnya.
  gateBlocked,

  /// Batas retry habis; status gagal terakhir tetap
  /// disajikan jujur, muat manual sesudah cooldown
  /// memulai attempt dari awal.
  exhausted,
}

class HutatsuPluginIndexRetryState {
  const HutatsuPluginIndexRetryState({
    required this.phase,
    required this.nextAttempt,
    this.nextRetryAt,
    this.lastStatus,
    this.osScheduled = false,
  });

  final HutatsuPluginIndexRetryPhase phase;

  /// Nomor attempt retry berikutnya (0 bila tidak ada
  /// retry menunggu).
  final int nextAttempt;

  /// Kapan retry berikutnya boleh menyentuh jaringan.
  /// Terisi saat scheduled/exhausted dan selama
  /// cooldown 429 diingat melewati gate/purge.
  final DateTime? nextRetryAt;

  /// Status fetch terakhir yang diamati, untuk status
  /// gagal jujur di UI (bukan layar kosong).
  final HutatsuPluginIndexFetchStatus? lastStatus;

  /// Kerja OS unik benar-benar diterima penjadwal OS
  /// (WorkManager/BGTask). False = hanya timer dalam
  /// proses + record persisten (platform tanpa
  /// penjadwal, gate memblokir, atau OS menolak) —
  /// UI tidak boleh mengklaim terjadwal OS saat false.
  final bool osScheduled;
}

/// Pegangan timer suntikan supaya test tidak menunggu
/// waktu nyata. Produksi memakai [Timer] biasa.
class HutatsuPluginIndexRetryTimer {
  HutatsuPluginIndexRetryTimer(this._cancel);

  final void Function() _cancel;
  bool _cancelled = false;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _cancel();
  }
}

typedef HutatsuPluginIndexRetryTimerFactory =
    HutatsuPluginIndexRetryTimer Function(
      Duration delay,
      void Function() fire,
    );

HutatsuPluginIndexRetryTimer _realTimer(
  Duration delay,
  void Function() fire,
) {
  final timer = Timer(delay, fire);
  return HutatsuPluginIndexRetryTimer(timer.cancel);
}

/// Penjadwal retry satu hub. Pemanggil (hub) wajib
/// menyerahkan setiap hasil fetch lewat [observe] dan
/// menyediakan callback retry yang memeriksa gate
/// profil + purge dengan konteks segar sebelum fetch.
class HutatsuPluginIndexRetryScheduler {
  HutatsuPluginIndexRetryScheduler({
    required Future<HutatsuPluginIndexFetchResult> Function(
      int attempt,
    )
    retry,
    DateTime Function()? now,
    HutatsuPluginIndexRetryTimerFactory? timerFactory,
    this.maxRetries = hutatsuPluginIndexRetryMaxRetries,

    /// Lapis persisten/OS (B4). Semua opsional: tanpa
    /// store/bridge perilaku lama timer dalam proses
    /// utuh. Tanpa [osGateProvider] gate fail-closed
    /// (kerja OS tidak pernah dijadwalkan).
    IndexRetryOsBridge? osBridge,
    IndexRetryDurableStore? durableStore,
    IndexRetryOsCapability osCapability =
        IndexRetryOsCapability.inProcessOnly,
    IndexRetryOsGate Function()? osGateProvider,
  }) : _retry = retry,
       _now = now ?? DateTime.now,
       _timerFactory = timerFactory ?? _realTimer,
       _osBridge = osBridge,
       _durableStore = durableStore,
       _osCapability = osCapability,
       _osGateProvider = osGateProvider;

  final Future<HutatsuPluginIndexFetchResult> Function(
    int attempt,
  )
  _retry;
  final DateTime Function() _now;
  final HutatsuPluginIndexRetryTimerFactory _timerFactory;
  final int maxRetries;
  final IndexRetryOsBridge? _osBridge;
  final IndexRetryDurableStore? _durableStore;
  final IndexRetryOsCapability _osCapability;
  final IndexRetryOsGate Function()? _osGateProvider;
  bool _osScheduled = false;
  bool _observed = false;
  Future<void> _syncChain = Future.value();

  HutatsuPluginIndexRetryPhase _phase =
      HutatsuPluginIndexRetryPhase.idle;
  int _nextAttempt = 0;
  DateTime? _nextRetryAt;
  HutatsuPluginIndexFetchResult? _lastResult;
  HutatsuPluginIndexRetryTimer? _timer;
  int _generation = 0;
  bool _disposed = false;

  final _states =
      StreamController<HutatsuPluginIndexRetryState>.broadcast();
  final _results =
      StreamController<HutatsuPluginIndexFetchResult>.broadcast();

  HutatsuPluginIndexRetryState get state =>
      HutatsuPluginIndexRetryState(
        phase: _phase,
        nextAttempt: _nextAttempt,
        nextRetryAt: _nextRetryAt,
        lastStatus: _lastResult?.status,
        osScheduled: _osScheduled,
      );

  /// Perubahan fase retry untuk status jujur di UI.
  Stream<HutatsuPluginIndexRetryState> get states =>
      _states.stream;

  /// Hasil retry latar saja (bukan muat manual), supaya
  /// layar yang terbuka bisa memperbarui daftar/status
  /// tanpa menunggu muat ulang pengguna.
  Stream<HutatsuPluginIndexFetchResult> get results =>
      _results.stream;

  void _emit() {
    if (!_disposed && !_states.isClosed) {
      _states.add(state);
    }
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  IndexRetryDurableRecord? get _currentRecord {
    final retryAt = _nextRetryAt;
    if (retryAt == null) return null;
    if (_phase == HutatsuPluginIndexRetryPhase.exhausted ||
        _nextAttempt <= 0) {
      return IndexRetryDurableRecord(
        nextAttempt: 0,
        retryAt: retryAt,
        exhausted: true,
      );
    }
    return IndexRetryDurableRecord(
      nextAttempt: _nextAttempt,
      retryAt: retryAt,
      exhausted: false,
    );
  }

  /// Sinkronkan record persisten + kerja OS dengan
  /// keadaan terbaru. Serial lewat rantai supaya tulis
  /// lama tidak menimpa yang baru; kegagalan store/
  /// bridge jatuh ke timer dalam proses, bukan error.
  void _syncOs({bool clearIfNoRecord = true, bool forceHold = false}) {
    final store = _durableStore;
    final bridge = _osBridge;
    if (store == null && bridge == null) return;
    final record = _currentRecord;
    if (record == null && !clearIfNoRecord) return;
    final gate = forceHold
        ? const IndexRetryOsGate.blocked()
        : _osGateProvider?.call() ??
              const IndexRetryOsGate.blocked();
    final plan = planIndexRetryOs(
      record: record,
      capability: _osCapability,
      gate: gate,
      now: _now(),
    );
    _syncChain = _syncChain.then((_) async {
      try {
        if (record == null) {
          await store?.clear();
        } else {
          await store?.write(record);
        }
        var scheduled = false;
        if (bridge != null) {
          scheduled =
              plan.decision ==
                      IndexRetryOsDecision.scheduleOs
                  ? await bridge.schedule(plan)
                  : await bridge.cancel().then((_) => false);
        }
        if (!_disposed && scheduled != _osScheduled) {
          _osScheduled = scheduled;
          _emit();
        }
      } catch (_) {
        // Store/bridge produksi tidak melempar; seam
        // test yang melempar tidak boleh mematikan
        // timer dalam proses.
      }
    });
  }

  /// Pulihkan attempt/cooldown persisten sesudah
  /// aplikasi dibunuh. Hanya sebelum hasil fetch
  /// pertama diamati — muat manual yang sudah jalan
  /// selalu menang atas record lama. Record exhausted
  /// menegakkan cooldown tanpa timer; record terjadwal
  /// mempersenjatai timer (delay minimum anti-stampede
  /// bila `retryAt` sudah lewat) dan kerja OS. Tanda
  /// due worker OS dikonsumsi supaya tidak basi.
  Future<void> restore() async {
    final store = _durableStore;
    if (store == null || _disposed || _observed) return;
    final record = await store.read(now: _now());
    if (_disposed || _observed || record == null) return;
    await _osBridge?.takeDue();
    if (_disposed || _observed) return;
    _lastResult = HutatsuPluginIndexFetchResult(
      status: HutatsuPluginIndexFetchStatus.networkFailed,
      retryAt: record.retryAt,
    );
    if (record.exhausted ||
        record.nextAttempt > maxRetries) {
      _phase = HutatsuPluginIndexRetryPhase.exhausted;
      _nextAttempt = 0;
      _nextRetryAt = _clampRetryAt(record.retryAt);
      _emit();
      _syncOs();
      return;
    }
    _schedule(record.nextAttempt, record.retryAt);
  }

  /// Token generasi fetch manual: serahkan ke [observe]
  /// supaya hasil fetch yang menyeberangi purge/cancel
  /// tidak menjadwalkan retry untuk profil lama.
  int beginFetch() => _generation;

  /// Hasil yang wajib disajikan tanpa menyentuh
  /// jaringan karena cooldown `retryAt` belum lewat
  /// (termasuk sesudah flip gate/purge), atau null bila
  /// fetch boleh jalan. Inilah penegakan 429 di jalur
  /// muat manual: membuka ulang layar tidak menghantam
  /// origin sebelum waktunya.
  HutatsuPluginIndexFetchResult? cooldownResult() {
    final retryAt = _nextRetryAt;
    final last = _lastResult;
    if (retryAt == null || last == null) return null;
    if (!_now().isBefore(retryAt)) return null;
    return last;
  }

  /// Attempt untuk fetch manual berikutnya, atau null
  /// bila cooldown masih berlaku (sajikan
  /// [cooldownResult]). Retry terjadwal yang waktunya
  /// sudah lewat tetapi timer belum menyala dilanjutkan
  /// nomor attempt-nya; fase exhausted/idle mulai dari
  /// attempt 0.
  int? attemptForManualLoad() {
    if (cooldownResult() != null) return null;
    return switch (_phase) {
      HutatsuPluginIndexRetryPhase.scheduled ||
      HutatsuPluginIndexRetryPhase.running ||
      HutatsuPluginIndexRetryPhase.gateBlocked => _nextAttempt,
      HutatsuPluginIndexRetryPhase.idle ||
      HutatsuPluginIndexRetryPhase.exhausted => 0,
    };
  }

  /// Persenjatai ulang timer bila cooldown masih
  /// berlaku tetapi timer sempat dibatalkan gate/purge
  /// dan konteks kini boleh fetch lagi. Dipanggil hub
  /// saat menyajikan hasil cooldown.
  void armIfNeeded() {
    if (_disposed) return;
    if (_phase != HutatsuPluginIndexRetryPhase.gateBlocked) {
      return;
    }
    final retryAt = _nextRetryAt;
    if (retryAt == null || _nextAttempt <= 0) return;
    if (_nextAttempt > maxRetries) {
      _phase = HutatsuPluginIndexRetryPhase.exhausted;
      _nextAttempt = 0;
      _emit();
      _syncOs();
      return;
    }
    _schedule(_nextAttempt, retryAt);
  }

  /// Amati hasil fetch (manual attempt [attempt] atau
  /// retry latar) dan jadwalkan retry berikutnya bila
  /// hasil membawa `retryAt`.
  void observe(
    HutatsuPluginIndexFetchResult result, {
    required int attempt,
    int? generation,
  }) {
    if (_disposed) return;
    if (generation != null && generation != _generation) {
      // Fetch menyeberangi purge/cancel: hasil profil
      // lama tidak menjadwalkan apa pun.
      return;
    }
    _observed = true;
    _cancelTimer();
    if (result.status ==
        HutatsuPluginIndexFetchStatus.gateBlocked) {
      // Nol fetch dilakukan pemanggil; jangan jadwalkan
      // timer baru. Cooldown/attempt sebelumnya tetap
      // diingat supaya flip gate tidak menghapus
      // perlindungan 429.
      _phase = HutatsuPluginIndexRetryPhase.gateBlocked;
      _emit();
      // Kerja OS dibatalkan (gate), record cooldown
      // tetap persisten. Tanpa cooldown yang diketahui
      // jangan hapus record persisten yang belum
      // sempat di-restore.
      _syncOs(clearIfNoRecord: false);
      return;
    }
    _lastResult = result;
    final retryAt = result.retryAt;
    if (retryAt == null) {
      // Sukses segar (atau belum terkonfigurasi tanpa
      // retry): attempt direset, tidak ada timer.
      _phase = HutatsuPluginIndexRetryPhase.idle;
      _nextAttempt = 0;
      _nextRetryAt = null;
      _emit();
      _syncOs();
      return;
    }
    final nextAttempt = attempt + 1;
    if (nextAttempt > maxRetries) {
      _phase = HutatsuPluginIndexRetryPhase.exhausted;
      _nextAttempt = 0;
      _nextRetryAt = _clampRetryAt(retryAt);
      _emit();
      _syncOs();
      return;
    }
    _schedule(nextAttempt, retryAt);
  }

  /// Jepit `retryAt` dua arah: masa lalu/jam perangkat
  /// mundur tidak berarti retry seketika menghantam
  /// server (minimum backoff dasar 1 menit), dan nilai
  /// raksasa dijepit cap Retry-After 7 hari yang sama
  /// dengan fetcher.
  DateTime _clampRetryAt(DateTime retryAt) {
    final now = _now();
    var delay = retryAt.difference(now);
    if (delay < hutatsuPluginIndexFetchBackoffBase) {
      delay = hutatsuPluginIndexFetchBackoffBase;
    }
    if (delay > hutatsuPluginIndexFetchRetryAfterCap) {
      delay = hutatsuPluginIndexFetchRetryAfterCap;
    }
    return now.add(delay);
  }

  void _schedule(int nextAttempt, DateTime retryAt) {
    _cancelTimer();
    final clamped = _clampRetryAt(retryAt);
    _phase = HutatsuPluginIndexRetryPhase.scheduled;
    _nextAttempt = nextAttempt;
    _nextRetryAt = clamped;
    final generation = _generation;
    _timer = _timerFactory(clamped.difference(_now()), () {
      _fire(generation);
    });
    _emit();
    _syncOs();
  }

  Future<void> _fire(int generation) async {
    if (_disposed || generation != _generation) return;
    if (_phase != HutatsuPluginIndexRetryPhase.scheduled) {
      return;
    }
    _timer = null;
    _phase = HutatsuPluginIndexRetryPhase.running;
    _emit();
    final attempt = _nextAttempt;
    HutatsuPluginIndexFetchResult result;
    try {
      result = await _retry(attempt);
    } catch (_) {
      // Callback retry produksi tidak melempar (fetcher
      // menangkap kegagalan transport/cache); bila seam
      // lain melempar, status jujur gagal jaringan dan
      // backoff berlanjut, bukan timer mati diam-diam.
      result = HutatsuPluginIndexFetchResult(
        status: HutatsuPluginIndexFetchStatus.networkFailed,
        retryAt: _now().add(
          hutatsuPluginIndexFetchBackoff(attempt),
        ),
      );
    }
    if (_disposed || generation != _generation) {
      // Purge/cancel menyeberangi retry berjalan: hasil
      // profil lama tidak disajikan dan tidak
      // menjadwalkan retry baru.
      return;
    }
    if (result.status !=
            HutatsuPluginIndexFetchStatus.gateBlocked &&
        !_results.isClosed) {
      _results.add(result);
    }
    observe(result, attempt: attempt, generation: generation);
  }

  /// Transisi profil/purge: batalkan timer dan buang
  /// index profil lama dari hasil terakhir, tetapi
  /// ingat cooldown + attempt supaya profil baru tidak
  /// menghantam origin sebelum `retryAt`. Hasil
  /// cooldown sesudah purge adalah status gagal jujur
  /// tanpa index/nama entri apa pun.
  void purge() {
    if (_disposed) return;
    _generation++;
    _cancelTimer();
    final last = _lastResult;
    if (last != null && _nextRetryAt != null) {
      _lastResult = HutatsuPluginIndexFetchResult(
        status: last.status ==
                HutatsuPluginIndexFetchStatus.ok
            ? HutatsuPluginIndexFetchStatus.networkFailed
            : last.status,
        retryAt: _nextRetryAt,
      );
      _phase = HutatsuPluginIndexRetryPhase.gateBlocked;
    } else {
      _lastResult = null;
      _nextAttempt = 0;
      _nextRetryAt = null;
      _phase = HutatsuPluginIndexRetryPhase.idle;
    }
    _emit();
    // Kerja OS dibatalkan saat transisi profil; record
    // cooldown (bila ada) tetap persisten. forceHold:
    // transisi profil tidak menjadwalkan kerja OS atas
    // nama profil berikutnya; muat berikutnya yang
    // mempersenjatai ulang lewat armIfNeeded.
    _syncOs(clearIfNoRecord: false, forceHold: true);
  }

  /// Batalkan retry menunggu tanpa mengingat cooldown
  /// (mis. hub dibuang). Hasil terakhir tetap terbaca
  /// lewat [state] sampai [dispose].
  void cancel() {
    if (_disposed) return;
    _generation++;
    _cancelTimer();
    if (_phase == HutatsuPluginIndexRetryPhase.scheduled ||
        _phase == HutatsuPluginIndexRetryPhase.running) {
      _phase = HutatsuPluginIndexRetryPhase.idle;
      _nextAttempt = 0;
      _nextRetryAt = null;
    }
    _emit();
    _syncOs();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _cancelTimer();
    _states.close();
    _results.close();
  }
}
