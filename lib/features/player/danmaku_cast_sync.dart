/// Sinkronisasi danmaku impor lokal dengan sesi Cast.
///
/// Masalah yang ditutup: overlay danmaku hanya mengikuti posisi
/// player lokal. Saat cast aktif player lokal di-pause, jadi komentar
/// beku di posisi handoff sementara TV terus jalan; sesudah
/// disconnect, posisi lokal melompat ke posisi TV dan komentar yang
/// jendela tampilnya sudah setengah lewat muncul serentak (burst).
///
/// Mesin ini murni (tanpa IO/jaringan/channel): pemanggil memberi
/// snapshot keadaan Cast + jam monotonik, mesin memberi posisi
/// overlay terinterpolasi di antara event Cast yang jarang (~1 dtk),
/// membekukan jam saat pause/buffering/loading/connecting, menolak
/// event basi/out-of-order, mengoreksi drift kecil dengan slew,
/// mendeteksi seek dan menekan burst, serta fail-closed saat gate
/// tertutup / episode / pemilik berganti / receiver error.
///
/// Registry provider danmaku produksi tetap kosong jujur: yang
/// disinkronkan hanya komentar impor lokal user yang sudah lolos
/// gate sesi impor; tidak ada sumber jaringan yang dikarang, tidak
/// ada teks komentar yang dikirim ke receiver atau di-log.
library;

/// Fase jam danmaku terhadap sesi Cast.
enum DanmakuCastPhase {
  /// Tidak cast: overlay mengikuti posisi lokal apa adanya.
  local,

  /// Cast menyambung: jam dibekukan di posisi handoff lokal.
  connecting,

  /// Cast memutar: posisi diinterpolasi dari anchor event terakhir.
  casting,

  /// Receiver buffering/loading: jam dibekukan, tidak mengejar.
  buffering,

  /// Receiver pause: jam dibekukan di posisi receiver.
  paused,

  /// Receiver selesai (idle/finished): jam berhenti di akhir.
  ended,

  /// Gate tertutup / identitas berganti / receiver error:
  /// nol komentar boleh tampil sampai snapshot segar yang sah.
  blocked,
}

/// Snapshot keadaan Cast untuk satu episode/pemilik.
///
/// [playerState]/[idleReason] mengikuti penomoran CAF MediaStatus
/// yang sama dengan CastController (1 idle, 2 playing, 3 paused,
/// 4 buffering, 5 loading; idleReason 1 finished, 2 canceled,
/// 3 interrupted, 4 error). [sequence] 0 berarti tak bernomor
/// (selalu diterima); bernomor harus naik monotonik.
class DanmakuCastSnapshot {
  const DanmakuCastSnapshot({
    required this.episodeKey,
    required this.ownerKey,
    required this.gateOpen,
    this.connected = false,
    this.connecting = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playing = false,
    this.playerState = 0,
    this.idleReason = 0,
    this.loadError,
    this.playbackRate = 1.0,
    this.sequence = 0,
  });

  final String episodeKey;
  final String ownerKey;

  /// Gate tampil utuh (identitas/Anak/incognito/opt-in/hak/18+).
  final bool gateOpen;
  final bool connected;
  final bool connecting;
  final Duration position;
  final Duration duration;
  final bool playing;
  final int playerState;
  final int idleReason;
  final String? loadError;
  final double playbackRate;
  final int sequence;

  bool _sameAs(DanmakuCastSnapshot other) =>
      episodeKey == other.episodeKey &&
      ownerKey == other.ownerKey &&
      gateOpen == other.gateOpen &&
      connected == other.connected &&
      connecting == other.connecting &&
      position == other.position &&
      duration == other.duration &&
      playing == other.playing &&
      playerState == other.playerState &&
      idleReason == other.idleReason &&
      loadError == other.loadError &&
      playbackRate == other.playbackRate;
}

/// Jam overlay danmaku yang sadar Cast. Satu instance per permukaan
/// player; semua waktu monotonik disuplai pemanggil (Stopwatch),
/// jadi mesin deterministik dan bisa diuji tanpa timer nyata.
class DanmakuCastClock {
  DanmakuCastClock({
    this.seekThreshold = const Duration(seconds: 2),
    this.driftTolerance = const Duration(milliseconds: 750),
    this.maxInterpolation = const Duration(seconds: 15),
    this.burstGrace = const Duration(milliseconds: 300),
  });

  /// Selisih prediksi vs snapshot di atas ini = seek (anti-burst).
  final Duration seekThreshold;

  /// Drift di bawah ini dikoreksi separuh (slew), bukan lompat.
  final Duration driftTolerance;

  /// Interpolasi berhenti sejauh ini sesudah event terakhir:
  /// receiver yang diam total tidak membuat jam lari sendiri.
  final Duration maxInterpolation;

  /// Item yang mulai sebelum (target seek − grace) ditekan.
  final Duration burstGrace;

  DanmakuCastPhase _phase = DanmakuCastPhase.local;
  String? _episodeKey;
  String? _ownerKey;
  Duration _anchorPosition = Duration.zero;
  Duration _anchorMonotonic = Duration.zero;
  Duration _duration = Duration.zero;
  double _rate = 1.0;
  Duration? _burstFloor;
  Duration? _resumePosition;
  int _lastSequence = 0;
  int _epoch = 0;
  DanmakuCastSnapshot? _lastSnapshot;
  bool _wasCasting = false;

  DanmakuCastPhase get phase => _phase;

  /// True bila posisi overlay harus datang dari jam ini, bukan lokal.
  bool get drivesOverlay =>
      _phase == DanmakuCastPhase.connecting ||
      _phase == DanmakuCastPhase.casting ||
      _phase == DanmakuCastPhase.buffering ||
      _phase == DanmakuCastPhase.paused ||
      _phase == DanmakuCastPhase.ended;

  bool get blocked => _phase == DanmakuCastPhase.blocked;
  bool get ended => _phase == DanmakuCastPhase.ended;

  /// Naik tiap seek/reset identitas: pemanggil boleh membuang cache
  /// placement lama bila epoch berubah.
  int get epoch => _epoch;

  /// Posisi resume lokal sesudah disconnect (null bila belum pernah).
  Duration? get resumePosition => _resumePosition;

  /// Lantai anti-burst: item ber-offset sebelum ini tidak tampil.
  Duration? get burstFloor => _burstFloor;

  /// Buang semua keadaan (gate menutup, dispose, ganti permukaan).
  /// Kembali ke fase lokal: pemblokiran hanya datang dari snapshot
  /// gate tertutup/error, bukan dari purge itu sendiri — tanpa
  /// snapshot Cast berikutnya overlay lokal harus tetap jalan.
  void purge() {
    _phase = DanmakuCastPhase.local;
    _episodeKey = null;
    _ownerKey = null;
    _anchorPosition = Duration.zero;
    _duration = Duration.zero;
    _burstFloor = null;
    _resumePosition = null;
    _lastSnapshot = null;
    _wasCasting = false;
    _epoch++;
  }

  Duration _clampPosition(Duration position) {
    if (position.isNegative) return Duration.zero;
    if (_duration > Duration.zero && position > _duration) {
      return _duration;
    }
    return position;
  }

  /// Posisi overlay pada jam monotonik [monotonicNow].
  Duration positionAt(Duration monotonicNow) {
    if (_phase != DanmakuCastPhase.casting) {
      return _clampPosition(_anchorPosition);
    }
    var elapsed = monotonicNow - _anchorMonotonic;
    if (elapsed.isNegative) elapsed = Duration.zero;
    if (elapsed > maxInterpolation) elapsed = maxInterpolation;
    final advanced = Duration(
      microseconds: (elapsed.inMicroseconds * _rate).round(),
    );
    return _clampPosition(_anchorPosition + advanced);
  }

  /// Item ber-offset [offset] boleh tampil sekarang? Fail-closed
  /// saat blocked/ended; anti-burst menekan item yang mulai sebelum
  /// lantai seek. Di fase lokal tanpa lantai, semua boleh (perilaku
  /// overlay lama utuh).
  bool allowsOffset(Duration offset) {
    if (_phase == DanmakuCastPhase.blocked ||
        _phase == DanmakuCastPhase.ended) {
      return false;
    }
    final floor = _burstFloor;
    if (floor != null && offset < floor) return false;
    return true;
  }

  /// Posisi lokal segar saat jam kembali lokal: seek mundur lokal
  /// jauh sebelum lantai anti-burst membatalkan lantai itu, supaya
  /// memutar ulang span lama tidak menekan komentarnya selamanya.
  void noteLocalPosition(Duration localPosition) {
    if (_phase != DanmakuCastPhase.local) return;
    final floor = _burstFloor;
    if (floor != null && localPosition < floor - seekThreshold) {
      _burstFloor = null;
      _epoch++;
    }
  }

  void _freeze(
    DanmakuCastPhase phase,
    Duration position,
    Duration monotonicNow,
  ) {
    _phase = phase;
    _anchorPosition = _clampPosition(position);
    _anchorMonotonic = monotonicNow;
  }

  void _applySeekFloor(Duration target) {
    final floor = target - burstGrace;
    _burstFloor = floor.isNegative ? Duration.zero : floor;
    _epoch++;
  }

  /// Terima snapshot Cast segar. Mengembalikan false bila snapshot
  /// ditolak sebagai basi/duplikat persis (anchor lama dipertahankan
  /// supaya interpolasi tidak beku oleh rebuild UI).
  ///
  /// [localPosition] adalah posisi player lokal saat ini, dipakai
  /// sebagai lantai handoff selama connecting/loading receiver.
  bool ingest(
    DanmakuCastSnapshot snapshot, {
    required Duration monotonicNow,
    Duration? localPosition,
  }) {
    // Event bernomor basi/out-of-order tidak pernah menggerakkan jam.
    if (snapshot.sequence > 0) {
      if (snapshot.sequence <= _lastSequence) return false;
      _lastSequence = snapshot.sequence;
    }
    final last = _lastSnapshot;
    if (last != null && snapshot._sameAs(last)) return false;
    _lastSnapshot = snapshot;

    // Gate tertutup / identitas kosong: fail-closed, buang anchor.
    if (!snapshot.gateOpen ||
        snapshot.episodeKey.isEmpty ||
        snapshot.ownerKey.isEmpty) {
      purge();
      _phase = DanmakuCastPhase.blocked;
      return true;
    }
    // Episode/pemilik berganti di tengah cast: reset total, lantai
    // anti-burst di posisi baru; impor lama dibuang lapisan sesi.
    if (_episodeKey != null &&
        (_episodeKey != snapshot.episodeKey ||
            _ownerKey != snapshot.ownerKey)) {
      _burstFloor = null;
      _resumePosition = null;
      _wasCasting = false;
      _epoch++;
      _applySeekFloor(snapshot.position);
    }
    _episodeKey = snapshot.episodeKey;
    _ownerKey = snapshot.ownerKey;
    if (snapshot.duration > Duration.zero) {
      _duration = snapshot.duration;
    }
    _rate = snapshot.playbackRate.isFinite
        ? snapshot.playbackRate.clamp(0.25, 4.0).toDouble()
        : 1.0;

    final predicted = positionAt(monotonicNow);
    final reported = _clampPosition(snapshot.position);

    // Disconnect sesudah cast: bekukan posisi resume, tekan burst
    // saat lokal jalan lagi dari posisi TV, serahkan jam ke lokal.
    if (!snapshot.connected && !snapshot.connecting) {
      if (_wasCasting || drivesOverlay) {
        _resumePosition = predicted > reported ? predicted : reported;
        _applySeekFloor(_resumePosition!);
      }
      _wasCasting = false;
      _freeze(DanmakuCastPhase.local, _resumePosition ?? reported,
          monotonicNow);
      return true;
    }

    // Connecting: bekukan di posisi handoff lokal (atau terakhir).
    if (snapshot.connecting && !snapshot.connected) {
      final hold = localPosition ?? predicted;
      _freeze(DanmakuCastPhase.connecting, hold, monotonicNow);
      return true;
    }

    _wasCasting = true;

    // Receiver error: fail-closed, jangan tampilkan komentar di atas
    // sesi yang gagal; snapshot sehat berikutnya menghidupkan lagi.
    if (snapshot.loadError != null || snapshot.idleReason == 4) {
      _freeze(DanmakuCastPhase.blocked, reported, monotonicNow);
      return true;
    }
    // Selesai: berhenti di akhir, nol komentar sesudahnya.
    if (snapshot.playerState == 1 && snapshot.idleReason == 1) {
      _freeze(
        DanmakuCastPhase.ended,
        _duration > Duration.zero ? _duration : reported,
        monotonicNow,
      );
      return true;
    }
    // Buffering/loading: bekukan. Selama loading awal, posisi
    // receiver yang masih jauh di belakang handoff lokal tidak
    // menarik jam mundur; lantai handoff dipertahankan.
    if (snapshot.playerState == 4 || snapshot.playerState == 5) {
      var hold = reported;
      final local = localPosition;
      if (local != null &&
          reported < local - seekThreshold &&
          predicted >= local - seekThreshold) {
        hold = predicted > local ? predicted : local;
      }
      _freeze(DanmakuCastPhase.buffering, hold, monotonicNow);
      return true;
    }
    // Pause/idle non-finished: bekukan di posisi receiver; lompatan
    // besar saat pause adalah seek di TV, tetap anti-burst.
    if (!snapshot.playing || snapshot.playerState == 3) {
      if ((reported - predicted).abs() > seekThreshold &&
          _phase != DanmakuCastPhase.local) {
        _applySeekFloor(reported);
      }
      _freeze(DanmakuCastPhase.paused, reported, monotonicNow);
      return true;
    }

    // Memutar: bedakan drift kecil (slew), koreksi sedang (anchor
    // receiver), dan seek (anchor + lantai anti-burst).
    final diff = reported - predicted;
    if (diff.abs() > seekThreshold &&
        _phase != DanmakuCastPhase.local &&
        _phase != DanmakuCastPhase.connecting) {
      _applySeekFloor(reported);
      _freeze(DanmakuCastPhase.casting, reported, monotonicNow);
    } else if (diff.abs() <= driftTolerance &&
        _phase == DanmakuCastPhase.casting) {
      final slewed = predicted +
          Duration(microseconds: diff.inMicroseconds ~/ 2);
      _freeze(DanmakuCastPhase.casting, slewed, monotonicNow);
    } else {
      // Handoff pertama / koreksi sedang: percaya receiver, tapi
      // lantai anti-burst hanya bila ini bukan awal cast dari lokal
      // yang posisinya memang diteruskan ke TV.
      if (_phase == DanmakuCastPhase.buffering ||
          _phase == DanmakuCastPhase.paused) {
        if (diff.abs() > seekThreshold) _applySeekFloor(reported);
      }
      _freeze(DanmakuCastPhase.casting, reported, monotonicNow);
    }
    return true;
  }
}
