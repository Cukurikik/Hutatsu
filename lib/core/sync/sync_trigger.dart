import 'dart:async';

import 'package:hutatsu/core/network/connectivity_gate.dart';

import 'sync_engine.dart';
import 'sync_types.dart';

/// Pemicu flush antrean sync di luar enqueue/baca/manual (audit R12).
///
/// Sebelum ronde ini nol `onConnectivityChanged`/`Timer.periodic` di
/// core/sync: mutasi yang antre saat offline hanya terkirim pada
/// enqueue berikutnya, pembacaan store, atau tombol manual — radio
/// yang kembali tidak pernah memicu apa pun, dan resume hanya
/// me-retry store perpustakaan, bukan antrean engine utuh.
///
/// Pemicu yang ditambah, keduanya ter-debounce jadi satu flush:
/// * connectivity kembali: transisi `noTransport` -> transport ada
///   (atau `unknown`, fail-open seperti gerbang probe-nya);
/// * resume aplikasi: [onResume], dipanggil dari jalur resume yang
///   sudah ter-debounce 1500 ms, lalu ter-coalesce di sini dengan
///   pemicu connectivity yang berdekatan.
///
/// Gate dihormati di saat flush benar-benar jalan (bukan saat
/// pemicu dijadwalkan), jadi incognito/guest yang menyala di tengah
/// debounce tetap memblokir: [gateBlock] dibaca segar dan flush
/// dilewati tanpa memanggil engine sama sekali. Engine sendiri
/// membaca ulang gate yang sama sebelum push/pull, jadi ini lapisan
/// pertama, bukan satu-satunya.
///
/// Lease tidak pernah diterobos dan tidak di-retry-loop: hasil
/// `lease_held` berhenti di situ, mutasi eksklusif tetap antre
/// sampai pemicu eksternal berikutnya (connectivity/resume/
/// enqueue/manual), persis seperti perilaku engine.
class SyncTriggerController {
  SyncTriggerController({
    required Stream<ConnectivityVerdict> connectivityChanges,
    required Future<SyncRunResult> Function() syncNow,
    required SyncGateBlock? Function() gateBlock,
    this.debounce = const Duration(seconds: 2),
  }) : _connectivityChanges = connectivityChanges,
       _syncNow = syncNow,
       _gateBlock = gateBlock;

  final Stream<ConnectivityVerdict> _connectivityChanges;
  final Future<SyncRunResult> Function() _syncNow;
  final SyncGateBlock? Function() _gateBlock;

  /// Jendela coalesce: radio yang berkedip dan resume yang
  /// berdekatan menghasilkan satu flush, bukan rentetan.
  final Duration debounce;

  /// Pemicu aktif terakhir: boot-retry yang membangun ulang DI
  /// (sl.reset) tidak bisa menjangkau instance lama untuk
  /// dispose, jadi start() instance baru mematikan yang lama —
  /// langganan connectivity tidak pernah dobel seumur proses.
  static SyncTriggerController? _active;

  /// Resume lewat pemicu aktif tanpa lookup GetIt di jalur boot:
  /// instance yang di-start injector adalah satu-satunya pemicu
  /// hidup (start baru mematikan yang lama), jadi seam statis ini
  /// menunjuk tepat instance itu. Belum ada pemicu = no-op.
  static void resumeActive() => _active?.onResume();

  StreamSubscription<ConnectivityVerdict>? _subscription;
  Timer? _pending;
  ConnectivityVerdict? _lastVerdict;
  bool _running = false;
  bool _againAfterRun = false;
  bool _disposed = false;

  /// Mulai mendengar connectivity. Idempoten: panggilan kedua
  /// (mis. DI di-retry saat boot) tidak menggandakan langganan.
  void start() {
    if (_disposed || _subscription != null) return;
    final previous = _active;
    if (previous != null && !identical(previous, this)) {
      previous.dispose();
    }
    _active = this;
    _subscription = _connectivityChanges.listen(
      _onVerdict,
      // Stream platform yang error tidak boleh jadi uncaught zone
      // error dan tidak boleh mematikan pemicu resume.
      onError: (_) {},
    );
  }

  void _onVerdict(ConnectivityVerdict verdict) {
    final previous = _lastVerdict;
    _lastVerdict = verdict;
    // Hanya "kembali" yang memicu: verdict pertama (belum ada
    // transisi terbukti), transport yang tetap ada, dan transport
    // yang hilang tidak menjadwalkan flush. Boot/resume/enqueue
    // sudah menutup jalur awal sesi.
    if (previous == ConnectivityVerdict.noTransport &&
        verdict != ConnectivityVerdict.noTransport) {
      _schedule();
    }
  }

  /// Pemicu resume aplikasi. Ter-debounce bersama pemicu
  /// connectivity lewat [_schedule] yang sama.
  void onResume() => _schedule();

  void _schedule() {
    if (_disposed) return;
    if (_running) {
      // Flush yang sedang jalan mungkin mulai sebelum radio
      // kembali; satu flush susulan sesudahnya, bukan rentetan.
      _againAfterRun = true;
      return;
    }
    _pending?.cancel();
    _pending = Timer(debounce, () {
      _pending = null;
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    if (_disposed || _running) return;
    // Gate dibaca segar di titik flush: incognito/guest (dan
    // sign-in/identitas) yang aktif sekarang memblokir, apa pun
    // keadaan saat pemicu dijadwalkan. Tidak dijadwalkan ulang:
    // pemicu eksternal berikutnya yang mencoba lagi.
    if (_gateBlock() != null) return;
    _running = true;
    try {
      // Hasil lease_held/gate_blocked/online_required semuanya
      // berhenti di sini: antrean persisten milik engine dan
      // pemicu berikutnya, bukan retry-loop pemicu ini.
      await _syncNow();
    } catch (_) {
      // syncNow engine tidak melempar untuk kegagalan gate/jaringan;
      // ini pertahanan agar pemicu fire-and-forget tidak pernah
      // jadi uncaught zone error.
    } finally {
      _running = false;
      if (_againAfterRun && !_disposed) {
        _againAfterRun = false;
        _schedule();
      }
    }
  }

  void dispose() {
    _disposed = true;
    if (identical(_active, this)) _active = null;
    _pending?.cancel();
    _pending = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
