/// Pemilik sesi presentasi terpadu: fullscreen / PiP / mini / cast.
///
/// Sebelum ronde ini tiap permukaan memutuskan sendiri-sendiri:
/// auto-PiP tetap terpasang saat cast terhubung (jendela PiP menampilkan
/// player lokal yang di-pause), tombol PiP men-toggle player lokal
/// sementara receiver jalan (dobel playback, posisi bercabang), dan
/// handoff cast mengirim judul/poster tanpa gate profil. Kelas ini satu
/// pemilik kebenaran: tepat satu permukaan memiliki playback pada satu
/// waktu, transisi membawa posisi, dan permukaan eksternal (cast)
/// fail-closed terhadap gate Kids/incognito/identitas/NSFW.
///
/// Murni Dart, tanpa IO/channel — host (player screen) menjalankan
/// [PresentationAction] yang diputuskan di sini.
library;

/// Permukaan yang sedang memiliki playback.
enum PresentationSurface { fullscreen, pip, mini, cast }

/// Alasan transisi ditolak. Host tidak menampilkan teks mentah ini ke
/// pengguna; cukup tidak melakukan transisi (fail-closed diam).
enum PresentationDeny {
  identityNotLoaded,
  kidsProfile,
  incognito,
  adultNotAllowed,
  castOwnsPlayback,
  alreadyThere,
  staleGeneration,
}

/// Efek samping yang wajib dijalankan host untuk transisi yang diizinkan.
enum PresentationAction {
  pauseLocal,
  resumeLocal,
  exitPip,
  closeMini,
  disarmAutoPip,
  armAutoPip,
  loadCast,
  stopCast,
}

/// Tujuan transport (play/pause/seek) menurut pemilik sesi saat ini.
enum TransportTarget { local, cast, none }

/// Snapshot gate segar dari host. Nilai bawaan semuanya tertutup:
/// host yang lupa mengisi tidak pernah membuka gate.
class PresentationGate {
  const PresentationGate({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.adultToggleEnabled = false,
    this.mediaIsAdult = false,
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool adultToggleEnabled;
  final bool mediaIsAdult;

  /// Gate permukaan eksternal (cast): judul/posisi meninggalkan perangkat,
  /// jadi semua syarat wajib lolos, urutan sama gate plugin/cast lain.
  PresentationDeny? get castDeny {
    if (!identityLoaded) return PresentationDeny.identityNotLoaded;
    if (isKidsProfile) return PresentationDeny.kidsProfile;
    if (incognito) return PresentationDeny.incognito;
    if (mediaIsAdult && !adultToggleEnabled) {
      return PresentationDeny.adultNotAllowed;
    }
    return null;
  }

  /// Gate permukaan lokal (PiP/mini): tidak ada data keluar perangkat,
  /// tetapi identitas belum termuat dan media dewasa tanpa toggle (atau
  /// di profil Anak) tetap tertutup.
  PresentationDeny? get localDeny {
    if (!identityLoaded) return PresentationDeny.identityNotLoaded;
    if (mediaIsAdult && (isKidsProfile || !adultToggleEnabled)) {
      return PresentationDeny.adultNotAllowed;
    }
    return null;
  }

  /// Metadata (judul/poster) boleh ikut ke receiver hanya bila gate cast
  /// terbuka DAN media bukan dewasa — judul dewasa tidak pernah dikirim
  /// walau toggle 18+ menyala (pola Plugin Cast).
  bool get castMetadataAllowed => castDeny == null && !mediaIsAdult;
}

/// Hasil keputusan transisi.
class PresentationDecision {
  const PresentationDecision({
    required this.allowed,
    required this.from,
    required this.to,
    required this.carryPosition,
    required this.generation,
    this.deny,
    this.actions = const <PresentationAction>{},
  });

  final bool allowed;
  final PresentationDeny? deny;
  final PresentationSurface from;
  final PresentationSurface to;

  /// Posisi yang wajib dipakai permukaan tujuan (ter-clamp durasi).
  final Duration carryPosition;

  /// Generasi sesi sesudah keputusan; callback async basi (generasi
  /// lama) wajib diabaikan host lewat [PresentationSessionOwner.isCurrent].
  final int generation;
  final Set<PresentationAction> actions;
}

/// Satu pemilik sesi presentasi untuk satu layar player.
class PresentationSessionOwner {
  PresentationSessionOwner({
    PresentationSurface initial = PresentationSurface.fullscreen,
  }) : _surface = initial;

  PresentationSurface _surface;
  int _generation = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  String _episodeKey = '';
  String _ownerKey = '';

  PresentationSurface get surface => _surface;
  int get generation => _generation;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get playing => _playing;
  bool get castOwns => _surface == PresentationSurface.cast;

  bool isCurrent(int generation) => generation == _generation;

  static Duration clampPosition(Duration position, Duration duration) {
    if (position < Duration.zero) return Duration.zero;
    if (duration > Duration.zero && position > duration) return duration;
    return position;
  }

  /// Catat fakta playback dari pemilik saat ini (tick posisi receiver
  /// atau player lokal). Tick dari permukaan yang bukan pemilik
  /// diabaikan agar posisi beku lokal tidak menimpa posisi receiver.
  bool recordPosition({
    required PresentationSurface from,
    required Duration position,
    Duration? duration,
    bool? playing,
  }) {
    if (from != _surface) return false;
    if (duration != null && duration >= Duration.zero) _duration = duration;
    _position = clampPosition(position, _duration);
    if (playing != null) _playing = playing;
    return true;
  }

  /// Episode/pemilik berganti: sesi presentasi reset ke fullscreen dan
  /// generasi naik, sehingga callback cast/PiP episode lama basi.
  /// Mengembalikan true bila benar-benar berubah.
  bool bindIdentity({required String episodeKey, required String ownerKey}) {
    if (episodeKey == _episodeKey && ownerKey == _ownerKey) return false;
    _episodeKey = episodeKey;
    _ownerKey = ownerKey;
    _surface = PresentationSurface.fullscreen;
    _position = Duration.zero;
    _duration = Duration.zero;
    _playing = false;
    _generation++;
    return true;
  }

  /// Minta pindah permukaan. [position] adalah posisi pemilik saat ini
  /// menurut host (receiver bila cast, lokal bila bukan); keputusan
  /// membawa posisi ter-clamp yang sama ke tujuan — tidak ada lompatan.
  PresentationDecision requestTransition({
    required PresentationSurface to,
    required PresentationGate gate,
    required Duration position,
    Duration duration = Duration.zero,
    bool playing = false,
    int? expectedGeneration,
  }) {
    final from = _surface;
    PresentationDecision denied(PresentationDeny deny) =>
        PresentationDecision(
          allowed: false,
          deny: deny,
          from: from,
          to: to,
          carryPosition: _position,
          generation: _generation,
        );

    if (expectedGeneration != null && expectedGeneration != _generation) {
      return denied(PresentationDeny.staleGeneration);
    }
    if (to == from) return denied(PresentationDeny.alreadyThere);

    // Cast memiliki playback: PiP/mini tidak boleh mengambil alih tanpa
    // disconnect eksplisit ke fullscreen dulu (satu pemilik).
    if (from == PresentationSurface.cast &&
        (to == PresentationSurface.pip || to == PresentationSurface.mini)) {
      return denied(PresentationDeny.castOwnsPlayback);
    }

    final deny = to == PresentationSurface.cast
        ? gate.castDeny
        : gate.localDeny;
    if (deny != null) return denied(deny);

    final effectiveDuration = duration > Duration.zero ? duration : _duration;
    final carry = clampPosition(position, effectiveDuration);
    final actions = <PresentationAction>{};
    switch ((from, to)) {
      case (_, PresentationSurface.cast):
        // Dari fullscreen/PiP/mini ke receiver: lokal berhenti, PiP/mini
        // ditutup, auto-PiP dilepas selama cast memiliki playback.
        actions.addAll(const {
          PresentationAction.pauseLocal,
          PresentationAction.disarmAutoPip,
          PresentationAction.loadCast,
        });
        if (from == PresentationSurface.pip) {
          actions.add(PresentationAction.exitPip);
        }
        if (from == PresentationSurface.mini) {
          actions.add(PresentationAction.closeMini);
        }
      case (PresentationSurface.cast, PresentationSurface.fullscreen):
        actions.addAll(const {
          PresentationAction.stopCast,
          PresentationAction.resumeLocal,
          PresentationAction.armAutoPip,
        });
      case (_, PresentationSurface.pip):
        actions.add(PresentationAction.disarmAutoPip);
        if (from == PresentationSurface.mini) {
          actions.add(PresentationAction.closeMini);
        }
      case (PresentationSurface.pip, PresentationSurface.fullscreen):
        actions.add(PresentationAction.armAutoPip);
      case (PresentationSurface.pip, PresentationSurface.mini):
        actions.add(PresentationAction.exitPip);
      case (_, PresentationSurface.mini):
        break;
      case (PresentationSurface.mini, PresentationSurface.fullscreen):
        actions.add(PresentationAction.closeMini);
      default:
        break;
    }

    _surface = to;
    _position = carry;
    if (effectiveDuration > Duration.zero) _duration = effectiveDuration;
    _playing = playing;
    _generation++;
    return PresentationDecision(
      allowed: true,
      from: from,
      to: to,
      carryPosition: carry,
      generation: _generation,
      actions: Set.unmodifiable(actions),
    );
  }

  /// Sinkronkan fakta dari OS (jendela PiP benar-benar masuk/keluar,
  /// receiver benar-benar terputus) tanpa gate — ini kejadian yang
  /// sudah terjadi, bukan permintaan. Tetap menolak sinkronisasi yang
  /// melanggar satu-pemilik: PiP tidak bisa merebut dari cast.
  bool syncObservedSurface(
    PresentationSurface observed, {
    required Duration position,
    Duration duration = Duration.zero,
    bool playing = false,
  }) {
    if (observed == _surface) {
      recordPosition(
        from: observed,
        position: position,
        duration: duration,
        playing: playing,
      );
      return true;
    }
    if (_surface == PresentationSurface.cast &&
        (observed == PresentationSurface.pip ||
            observed == PresentationSurface.mini)) {
      return false;
    }
    final effectiveDuration = duration > Duration.zero ? duration : _duration;
    _surface = observed;
    _position = clampPosition(position, effectiveDuration);
    if (effectiveDuration > Duration.zero) _duration = effectiveDuration;
    _playing = playing;
    _generation++;
    return true;
  }

  /// Transport selalu ke pemilik sesi. Tombol PiP saat cast terhubung
  /// mengendalikan receiver, bukan player lokal yang di-pause.
  /// Gate cast yang menutup di tengah sesi menghentikan transport
  /// eksternal (none) — host wajib memutus sesi.
  TransportTarget transportTarget(PresentationGate gate) {
    if (_surface == PresentationSurface.cast) {
      return gate.castDeny == null
          ? TransportTarget.cast
          : TransportTarget.none;
    }
    return gate.localDeny == null
        ? TransportTarget.local
        : TransportTarget.none;
  }

  /// Posisi seek relatif ter-clamp untuk pemilik saat ini.
  Duration seekTarget(Duration delta) =>
      clampPosition(_position + delta, _duration);

  /// Ringkasan log aman: permukaan + generasi saja, tanpa judul/posisi
  /// persis yang bisa membocorkan tontonan saat gate tertutup.
  String get logSummary => 'surface=${_surface.name} gen=$_generation';
}
