/// Boot fetcher Ekstensi Terkelola: penjadwal refresh
/// index resmi/plugin terverifikasi saat boot, di atas
/// seam registrasi fetch yang sudah PASS
/// ([ManagedExtensionsFetchCatalogSource]).
///
/// Kontrak boot (keputusan owner, tidak diubah ronde
/// ini):
/// - boot TIDAK pernah terblokir menunggu fetch:
///   [ManagedExtensionsBootFetcher.start] sinkron,
///   hanya menjadwalkan timer, dan tidak ada jalur
///   yang meng-await fetch dari boot/splash. Ketukan
///   Retry/Lanjutkan splash tetap seperti sekarang;
///   tidak ada timeout auto-Continue baru.
/// - fetch tidak menunda UI pertama: percobaan pertama
///   dijadwalkan sesudah jeda awal (bawaan 2 detik,
///   pemanggil boot memanggil start sesudah profil
///   termuat), bukan di jalur frame pertama.
/// - gerbang Kids/incognito/identitas belum termuat
///   fail-closed: gerbang tertutup = nol fetch, hanya
///   cek gerbang lokal ber-backoff sampai terbuka
///   (profil selesai dimuat/login/pindah profil).
/// - rantai primary → mirror → cache terakhir bagus →
///   index bawaan, verifikasi tanda tangan/hash,
///   anti-rollback, cap ukuran/waktu, dan 429 adalah
///   kontrak seam fetch PASS; penjadwal ini tidak
///   menduplikasi dan tidak melemahkannya. Ia hanya
///   menghormati `retryAt` status hasil (termasuk
///   Retry-After) dan memberi backoff sendiri bila
///   status tidak membawa jadwal masa depan.
/// - status gagal jujur, bukan layar kosong: hasil
///   fetch tetap dibaca layar dari snapshot seam
///   (asal live/cermin/cache/bawaan, kegagalan,
///   jadwal retry); penjadwal mengekspos keadaannya
///   sendiri tanpa pesan mentah/URL.
/// - komunitas tidak pernah terpasang otomatis dari
///   boot fetch: penjadwal hanya memanggil refresh
///   index; tidak ada jalur pasang di file ini.
///   Resmi terkelola otomatis tetap milik install
///   manager host sesudah index terverifikasi.
library;

import 'dart:async';

import 'managed_extensions_fetch_registration.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Keadaan penjadwal boot fetch. Tertutup dan jujur:
/// tidak ada pesan mentah kegagalan di sini.
enum ManagedExtensionsBootFetchState {
  /// Belum start.
  idle,

  /// Menunggu gerbang profil terbuka (nol fetch).
  waitingGate,

  /// Fetch index sedang berjalan di latar.
  fetching,

  /// Menunggu jadwal retry/backoff berikutnya.
  waitingRetry,

  /// Index live terverifikasi tampil; cek ulang
  /// berkala terjadwal.
  live,

  /// Dihentikan; tidak ada timer/fetch baru.
  stopped,
}

/// Timer sekali jalan yang bisa dibatalkan. Suntikan
/// untuk test; bawaan membungkus [Timer].
abstract interface class ManagedExtensionsBootTimer {
  void cancel();
  bool get isActive;
}

class _RealBootTimer implements ManagedExtensionsBootTimer {
  _RealBootTimer(Duration delay, void Function() run)
      : _timer = Timer(delay, run);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();

  @override
  bool get isActive => _timer.isActive;
}

/// Pembuat timer penjadwal (suntikan test).
typedef ManagedExtensionsBootSchedule =
    ManagedExtensionsBootTimer Function(
      Duration delay,
      void Function() run,
    );

/// Penjadwal boot fetch index Ekstensi Terkelola.
///
/// Satu instance per aplikasi (registrasi DI di
/// `lib/core/di/managed_extensions_boot_di.dart`).
/// Semua metode publik tidak pernah melempar ke
/// pemanggil boot/UI: kegagalan menjadi keadaan
/// [ManagedExtensionsBootFetchState.waitingRetry]
/// dengan jadwal berikutnya.
class ManagedExtensionsBootFetcher {
  ManagedExtensionsBootFetcher({
    required ManagedExtensionsFetchCatalogSource source,
    ManagedExtensionsTvGate Function()? gateReader,
    DateTime Function()? now,
    ManagedExtensionsBootSchedule? schedule,
    Duration initialDelay = const Duration(seconds: 2),
    Duration liveRecheck = const Duration(hours: 6),
  })  : _source = source,
        _gateReader = gateReader ?? managedExtensionsTvGate,
        _now = now ?? DateTime.now,
        _schedule = schedule ?? _RealBootTimer.new,
        _initialDelay = _clampDelay(initialDelay),
        _liveRecheck = _clampRecheck(liveRecheck);

  /// Lantai jeda awal: fetch tidak pernah dijadwalkan
  /// di frame yang sama dengan start.
  static const Duration minInitialDelay =
      Duration(milliseconds: 250);

  /// Cap jeda awal: seam rusak tidak menunda boot
  /// fetch tanpa batas.
  static const Duration maxInitialDelay =
      Duration(minutes: 5);

  /// Backoff cek gerbang: mulai 5 detik, berlipat,
  /// cap 5 menit. Hanya baca gerbang lokal, nol
  /// jaringan selama gerbang tertutup.
  static const Duration gateCheckFloor =
      Duration(seconds: 5);
  static const Duration gateCheckCap =
      Duration(minutes: 5);

  /// Backoff retry sendiri bila status hasil tidak
  /// membawa `retryAt` masa depan: 1 menit berlipat,
  /// cap 6 jam (sejalan rantai fetch PASS).
  static const Duration retryFloor = Duration(minutes: 1);
  static const Duration retryCap = Duration(hours: 6);

  /// Cap jadwal retry dari status (Retry-After):
  /// 7 hari, sama dengan cap seam registrasi.
  static const Duration retryAtCap = Duration(days: 7);

  final ManagedExtensionsFetchCatalogSource _source;
  final ManagedExtensionsTvGate Function() _gateReader;
  final DateTime Function() _now;
  ManagedExtensionsBootSchedule _schedule;
  final Duration _initialDelay;
  final Duration _liveRecheck;

  ManagedExtensionsBootFetchState _state =
      ManagedExtensionsBootFetchState.idle;
  ManagedExtensionsBootTimer? _timer;
  DateTime? _nextAttemptAt;
  DateTime? _lastAttemptAt;
  var _gateWait = gateCheckFloor;
  var _retryBackoff = retryFloor;
  var _generation = 0;
  var _attemptRunning = false;

  ManagedExtensionsBootFetchState get state => _state;

  /// Jadwal percobaan berikutnya, atau null bila
  /// tidak ada timer menunggu.
  DateTime? get nextAttemptAt => _nextAttemptAt;

  /// Percobaan fetch terakhir yang benar-benar
  /// dimulai (gerbang terbuka), atau null.
  DateTime? get lastAttemptAt => _lastAttemptAt;

  static Duration _clampDelay(Duration delay) {
    if (delay < minInitialDelay) return minInitialDelay;
    if (delay > maxInitialDelay) return maxInitialDelay;
    return delay;
  }

  static Duration _clampRecheck(Duration recheck) {
    if (recheck < retryFloor) return retryFloor;
    if (recheck > retryAtCap) return retryAtCap;
    return recheck;
  }

  bool get _gateOpen {
    try {
      return _gateReader().isOpen;
    } catch (_) {
      // Pembaca gerbang rusak = tertutup, fail-closed.
      return false;
    }
  }

  /// Mulai penjadwal boot. Sinkron dan tidak pernah
  /// menunggu fetch: hanya menjadwalkan percobaan
  /// pertama sesudah jeda awal. Idempoten selama
  /// berjalan; sesudah [stop], start memulai lagi
  /// (boot ulang aplikasi). [schedule] pengganti
  /// hanya diadopsi saat penjadwal idle/stopped —
  /// mis. adapter menghidupkan lagi penjadwal yang
  /// berhenti karena pembuat timer sebelumnya rusak
  /// — dan tidak pernah mengganti timer yang sedang
  /// berjalan.
  void start({ManagedExtensionsBootSchedule? schedule}) {
    if (_state != ManagedExtensionsBootFetchState.idle &&
        _state != ManagedExtensionsBootFetchState.stopped) {
      return;
    }
    if (schedule != null) _schedule = schedule;
    _generation++;
    _gateWait = gateCheckFloor;
    _retryBackoff = retryFloor;
    _scheduleNext(
      _initialDelay,
      ManagedExtensionsBootFetchState.waitingRetry,
    );
  }

  /// Hentikan penjadwal: timer dibatalkan dan hasil
  /// fetch yang masih berjalan tidak menjadwalkan
  /// apa pun lagi (penanda generasi). Fetch yang
  /// sudah berjalan tidak dibatalkan paksa — seam
  /// tetap memeriksa gerbang saat hasil kembali.
  void stop() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _nextAttemptAt = null;
    _state = ManagedExtensionsBootFetchState.stopped;
  }

  /// Profil mungkin baru termuat/berpindah: bila
  /// sedang menunggu gerbang, cek segera (tetap
  /// lewat timer lantai, bukan fetch sinkron di
  /// jalur UI). Keadaan lain tidak diganggu —
  /// backoff retry yang berjalan tetap dihormati.
  void notifyProfileMaybeLoaded() {
    if (_state !=
        ManagedExtensionsBootFetchState.waitingGate) {
      return;
    }
    _gateWait = gateCheckFloor;
    _scheduleNext(
      minInitialDelay,
      ManagedExtensionsBootFetchState.waitingGate,
    );
  }

  /// Transisi profil/purge: timer retry/backoff
  /// profil lama dibatalkan, hasil fetch berjalan
  /// tidak menjadwalkan apa pun (generasi), dan
  /// penjadwal dihidupkan ulang di belakang
  /// gerbang identitas baru (cek gerbang lokal
  /// dulu, nol fetch selama purge/Kids/incognito).
  /// Penjadwal idle/stopped tidak dihidupkan paksa.
  void onProfilePurge() {
    if (_state == ManagedExtensionsBootFetchState.idle ||
        _state ==
            ManagedExtensionsBootFetchState.stopped) {
      return;
    }
    _generation++;
    _gateWait = gateCheckFloor;
    _retryBackoff = retryFloor;
    _scheduleNext(
      minInitialDelay,
      ManagedExtensionsBootFetchState.waitingGate,
    );
  }

  /// Minta percobaan segera (mis. aplikasi kembali
  /// ke foreground). Tetap tunduk gerbang dan
  /// backoff seam: refresh seam sendiri menolak
  /// fetch sebelum `retryAt`-nya. Tidak pernah
  /// melempar dan tidak menunggu fetch selesai.
  void refreshNow() {
    if (_state == ManagedExtensionsBootFetchState.idle ||
        _state == ManagedExtensionsBootFetchState.stopped ||
        _attemptRunning) {
      return;
    }
    _scheduleNext(
      minInitialDelay,
      ManagedExtensionsBootFetchState.waitingRetry,
    );
  }

  void _scheduleNext(
    Duration delay,
    ManagedExtensionsBootFetchState waitingState,
  ) {
    _timer?.cancel();
    _timer = null;
    final generation = _generation;
    _state = waitingState;
    try {
      _nextAttemptAt = _now().add(delay);
      _timer = _schedule(delay, () {
        if (generation != _generation) return;
        unawaited(_attempt(generation));
      });
    } catch (_) {
      // Pembuat timer/jam rusak tidak boleh mengunci
      // penjadwal di keadaan menunggu tanpa timer
      // (start berikutnya ditolak keadaan itu):
      // berhenti jujur supaya start/adapter berikutnya
      // bisa mencoba lagi, dan tidak melempar ke
      // boot/UI/listener profil.
      _timer = null;
      _nextAttemptAt = null;
      _state = ManagedExtensionsBootFetchState.stopped;
      return;
    }
  }

  Future<void> _attempt(int generation) async {
    if (generation != _generation) return;
    if (_attemptRunning) {
      // Stop→start saat fetch lama masih berjalan:
      // percobaan baru tidak boleh hilang tanpa timer
      // (penjadwal macet). Cek lagi sesudah lantai
      // jeda; fetch lama tetap satu-satunya yang
      // berjalan.
      _scheduleNext(minInitialDelay, _state);
      return;
    }
    _timer = null;
    _nextAttemptAt = null;
    if (!_gateOpen) {
      // Identitas belum termuat/Kids/incognito: nol
      // fetch. Cek gerbang lokal ber-backoff sampai
      // terbuka; snapshot seam tetap kosong jujur
      // selama gerbang tertutup.
      final wait = _gateWait;
      _gateWait = _doubleCapped(_gateWait, gateCheckCap);
      _scheduleNext(
        wait,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      return;
    }
    _gateWait = gateCheckFloor;
    _attemptRunning = true;
    _state = ManagedExtensionsBootFetchState.fetching;
    _lastAttemptAt = _now();
    try {
      // Seam tidak pernah melempar menurut kontraknya
      // (kegagalan menjadi status offline jujur);
      // guard ini pertahanan berlapis supaya boot
      // fetch tidak pernah menjatuhkan aplikasi.
      await _source.refresh();
    } catch (_) {
      // Diperlakukan sebagai kegagalan tanpa jadwal:
      // backoff sendiri di bawah.
    } finally {
      _attemptRunning = false;
    }
    if (generation != _generation) return;
    try {
      _scheduleAfterAttempt();
    } catch (_) {
      // Snapshot seam rusak tidak boleh mengunci
      // penjadwal di keadaan fetching: backoff
      // sendiri seperti kegagalan tanpa jadwal.
      final delay = _retryBackoff;
      _retryBackoff = _doubleCapped(_retryBackoff, retryCap);
      _scheduleNext(
        delay,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
    }
  }

  /// Jadwal sesudah satu percobaan, dari status
  /// snapshot seam yang jujur:
  /// - live tanpa kegagalan: cek ulang berkala;
  /// - ada `retryAt` masa depan (termasuk 429/
  ///   Retry-After dan lantai seam): hormati persis,
  ///   dipotong cap 7 hari;
  /// - gagal/cache/bawaan/belum terbit tanpa jadwal:
  ///   backoff sendiri 1 menit berlipat cap 6 jam,
  ///   bukan loop hantam jaringan.
  void _scheduleAfterAttempt() {
    if (!_gateOpen) {
      // Gerbang tertutup saat fetch berjalan (hasil
      // dibuang seam): kembali menunggu gerbang,
      // bukan backoff jaringan — notify profil
      // berikutnya harus bisa mempercepat cek.
      final wait = _gateWait;
      _gateWait = _doubleCapped(_gateWait, gateCheckCap);
      _scheduleNext(
        wait,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      return;
    }
    final status = _source.snapshot().offlineStatus;
    final now = _now();
    final live = status.isLive &&
        status.failure == ManagedExtIndexFailure.none;
    if (live) {
      _retryBackoff = retryFloor;
      _scheduleNext(
        _liveRecheck,
        ManagedExtensionsBootFetchState.live,
      );
      return;
    }
    final retryAt = status.retryAt;
    if (retryAt != null && retryAt.isAfter(now)) {
      var delay = retryAt.difference(now);
      if (delay > retryAtCap) delay = retryAtCap;
      // Jadwal dari seam adalah otoritas backoff;
      // backoff sendiri tidak ikut berlipat di
      // belakangnya.
      _scheduleNext(
        delay,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      return;
    }
    final delay = _retryBackoff;
    _retryBackoff = _doubleCapped(_retryBackoff, retryCap);
    _scheduleNext(
      delay,
      ManagedExtensionsBootFetchState.waitingRetry,
    );
  }

  static Duration _doubleCapped(Duration value, Duration cap) {
    final doubled = value * 2;
    return doubled > cap ? cap : doubled;
  }
}
