/// Wiring komunitas Ekstensi Terkelola untuk hub
/// phone/TV.
///
/// File ini menghubungkan seam komunitas
/// (`hutatsu_plugin_community_hub_seam.dart`) ke jalur
/// produksi hub: sumber katalog per ekosistem
/// (Aniyomi/Mihon, CloudStream, LNReader/Shosetsu,
/// Hayase, Shiru, komunitas lain) didaftarkan wilayah
/// pemilik loader record/fetcher-nya, dan pemasang
/// hanya hidup sesudah fetcher byte terdaftar. Selama
/// belum ada sumber/fetcher terdaftar, [loader]/
/// [installer] bernilai null dan hub jujur menampilkan
/// katalog/pemasangan komunitas belum terhubung —
/// wiring ini tidak mengarang entri, tidak mengunduh
/// katalog sendiri, dan tidak menjalankan kode
/// arbitrer apa pun.
///
/// Aturan yang ditegakkan di sini, di atas seam:
/// - gate fail-closed sebelum sumber disentuh:
///   identitas belum termuat/Kids/incognito atau purge
///   profil yang sedang berjalan/gagal berarti nol
///   panggilan sumber dan nol pemasangan;
/// - memuat katalog tidak pernah memasang: [loadCatalog]
///   hanya menggabungkan entri sumber terdaftar
///   (urutan ekosistem deterministik, batas simpan
///   ditegakkan; evaluasi label belum terverifikasi/
///   tanda tangan/hash/pindai/karantina/NSFW tetap
///   milik seam di layar);
/// - pasang hanya dari konfirmasi eksplisit yang sudah
///   mengakui label belum terverifikasi, dan entri
///   di-resolve ulang per id dari sumber terkini tepat
///   sebelum pasang: entri yang hilang, berubah pin/
///   binding-nya, masuk karantina, atau gagal cek seam
///   dengan konteks segar ditolak tanpa fetch byte;
/// - byte hanya diambil fetcher terdaftar sesudah
///   rencana seam + rencana install wiring siap, dan
///   install wiring memeriksa ulang gate sesudah fetch
///   sebelum manager disentuh. Kemampuan sensitif
///   tetap butuh persetujuan eksplisit di konteks gate;
///   pengakuan dialog belum terverifikasi tidak
///   diterjemahkan menjadi persetujuan sensitif.
/// - purge profil membatalkan muat/pasang yang sedang
///   berjalan (generasi berubah = hasil dibuang/
///   pemasangan ditolak), supaya katalog profil lama
///   tidak disajikan atau dipasang sesudah transisi.
///
/// Status tanda tangan/pindai/karantina per entri
/// adalah klaim index/pipeline sumber terdaftar; seam
/// memeriksa konsistensinya dan label belum
/// terverifikasi tidak pernah dicabut oleh wiring ini.
library;

import 'package:http/http.dart' as http;

import '../hutatsu_plugin_gate.dart';
import '../install/hutatsu_plugin_install_manager.dart';
import '../install/hutatsu_plugin_install_wiring.dart';
import 'hutatsu_plugin_community_bytes_fetcher.dart';
import 'hutatsu_plugin_community_hub_seam.dart';

/// Sumber katalog satu ekosistem komunitas. Implementasi
/// nyata (loader record/fetcher index komunitas)
/// didaftarkan wilayahnya; wajib mengisi ekosistem +
/// status tanda tangan/pindai/karantina per entri —
/// entri tanpa cek lengkap ditahan seam fail-closed.
typedef HutatsuCommunitySourceLoader =
    Future<List<HutatsuCommunityHubEntry>> Function();

/// Batas entri gabungan yang diserahkan ke layar sekali
/// muat; kelebihan dipotong deterministik sesudah
/// urutan ekosistem, bukan dirender tanpa batas dari
/// sumber yang tidak tepercaya. Seam tetap membatasi
/// evaluasi tampilannya sendiri.
const int hutatsuCommunityWiringMaxEntries = 1000;

class HutatsuCommunityWiring {
  HutatsuCommunityWiring({
    required HutatsuPluginGateContext Function()
    contextProvider,
    bool Function()? purgeBlocked,
    DateTime Function()? now,
    HutatsuPluginInstallWiring? installWiring,
  }) : _contextProvider = contextProvider,
       _purgeBlocked = purgeBlocked ?? _neverPurgeBlocked,
       _now = now ?? DateTime.now,
       _installWiringOverride = installWiring;

  static bool _neverPurgeBlocked() => false;

  final HutatsuPluginGateContext Function()
  _contextProvider;
  final bool Function() _purgeBlocked;
  final DateTime Function() _now;
  final HutatsuPluginInstallWiring? _installWiringOverride;

  final Map<
    HutatsuCommunityEcosystem,
    HutatsuCommunitySourceLoader
  >
  _sources = {};
  HutatsuPluginInstallBytesFetcher? _bytesFetcher;
  HutatsuPluginInstallWiring? _installWiring;
  int _generation = 0;
  int _explicitInstallDepth = 0;

  /// True hanya selama [install] menjalankan install
  /// wiring sesudah rencana seam siap dari ketukan +
  /// pengakuan eksplisit. Fetcher byte produksi memakai
  /// ini sebagai gerbang ketukan: di luar jendela ini
  /// (muat/refresh/retry/boot) byte tidak diambil.
  bool get explicitInstallInProgress =>
      _explicitInstallDepth > 0;

  /// True bila minimal satu sumber ekosistem terdaftar.
  bool get hasSource => _sources.isNotEmpty;

  /// Ekosistem yang sumbernya terdaftar, urutan enum.
  List<HutatsuCommunityEcosystem> get registeredEcosystems =>
      [
        for (final ecosystem
            in HutatsuCommunityEcosystem.values)
          if (_sources.containsKey(ecosystem)) ecosystem,
      ];

  /// True bila fetcher byte terdaftar (atau install
  /// wiring suntikan diserahkan utuh untuk test/host).
  bool get hasInstaller =>
      _bytesFetcher != null ||
      _installWiringOverride != null;

  /// Daftarkan sumber katalog [ecosystem]. Pendaftar
  /// pertama menang: pendaftaran kedua untuk ekosistem
  /// yang sama ditolak (false) supaya sumber tidak
  /// tertukar diam-diam oleh wilayah lain. Mengganti
  /// sumber wajib lewat [unregisterSource] eksplisit.
  bool registerSource(
    HutatsuCommunityEcosystem ecosystem,
    HutatsuCommunitySourceLoader loader,
  ) {
    if (_sources.containsKey(ecosystem)) return false;
    _sources[ecosystem] = loader;
    return true;
  }

  /// Cabut sumber [ecosystem]; muat/pasang yang sedang
  /// berjalan dibatalkan generasinya. False bila memang
  /// tidak terdaftar.
  bool unregisterSource(
    HutatsuCommunityEcosystem ecosystem,
  ) {
    if (_sources.remove(ecosystem) == null) return false;
    _generation++;
    return true;
  }

  /// Daftarkan fetcher byte paket komunitas. Pertama
  /// menang seperti sumber; fetcher wajib membatasi
  /// byte selama membaca dan hanya mengambil URL
  /// kandidat yang sudah lolos rencana (kontrak
  /// [HutatsuPluginInstallBytesFetcher]). Byte tetap
  /// diverifikasi hash/pin oleh install wiring/manager
  /// dan tidak pernah dijalankan sebagai kode di sini.
  bool registerBytesFetcher(
    HutatsuPluginInstallBytesFetcher fetcher,
  ) {
    if (_bytesFetcher != null ||
        _installWiringOverride != null) {
      return false;
    }
    _bytesFetcher = fetcher;
    // Install wiring yang sempat terbentuk untuk rencana
    // sebelum fetcher ada memakai fetcher unavailable;
    // buang supaya fetcher terdaftar yang dipakai.
    _installWiring = null;
    return true;
  }

  /// Daftarkan fetcher byte komunitas PRODUKSI
  /// ([HutatsuCommunityBytesFetcher]): gate profil +
  /// gerbang ketukan eksplisit wiring ini, cap byte
  /// selama membaca, redirect divalidasi, 429
  /// dihormati, pin entry + hash artefak diverifikasi
  /// sebelum byte diserahkan ke install wiring.
  /// Pertama menang seperti [registerBytesFetcher].
  /// [transport] suntikan untuk test; produksi tanpa
  /// transport memakai package:http dengan [client]
  /// milik pemanggil (umur aplikasi, tidak ditutup
  /// wiring) atau client baru umur wiring ini.
  /// Registrasi sendiri nol jaringan: byte hanya
  /// diambil di dalam [install] sesudah ketukan +
  /// pengakuan + rencana seam siap.
  bool registerProductionBytesFetcher({
    HutatsuCommunityBytesTransport? transport,
    http.Client? client,
    DateTime Function()? now,
  }) {
    if (_bytesFetcher != null ||
        _installWiringOverride != null) {
      return false;
    }
    final fetcher = transport != null
        ? HutatsuCommunityBytesFetcher(
            contextProvider: _contextProvider,
            explicitTapGate: () =>
                explicitInstallInProgress,
            transport: transport,
            purgeBlocked: _purgeBlocked,
            now: now ?? _now,
          )
        : HutatsuCommunityBytesFetcher.production(
            contextProvider: _contextProvider,
            explicitTapGate: () =>
                explicitInstallInProgress,
            purgeBlocked: _purgeBlocked,
            client: client,
            now: now ?? _now,
          );
    return registerBytesFetcher(fetcher.call);
  }

  /// Loader untuk layar hub; null selama belum ada
  /// sumber terdaftar supaya layar jujur menyatakan
  /// katalog komunitas belum terhubung.
  HutatsuCommunitySourceLoader? get loader =>
      hasSource ? loadCatalog : null;

  /// Pemasang untuk layar hub; null selama fetcher byte
  /// belum terdaftar supaya aksi pasang ditahan jujur,
  /// bukan dialog yang pasti gagal ambil paket.
  Future<HutatsuPluginInstallWiringResult> Function(
    HutatsuPluginCatalogCandidate candidate,
    HutatsuPluginInstallConfirmation confirmation,
  )?
  get installer => hasInstaller ? install : null;

  bool get _gateBlocked {
    if (_purgeBlocked()) return true;
    final context = _contextProvider();
    return !context.identityLoaded ||
        context.isKids ||
        context.isIncognito;
  }

  /// Muat katalog gabungan sumber terdaftar. Gate
  /// tertutup = nol sumber dipanggil dan daftar kosong
  /// (layar juga tidak memanggil loader saat gate
  /// tertutup; ini pertahanan lapis kedua). Satu sumber
  /// yang gagal melempar membuat seluruh muat gagal
  /// jujur — katalog parsial tidak disajikan seolah
  /// utuh — dan pesan mentah sumber tidak diteruskan
  /// oleh layar. Muat tidak pernah memasang apa pun.
  Future<List<HutatsuCommunityHubEntry>>
  loadCatalog() async {
    if (_gateBlocked) return const [];
    final generation = _generation;
    final entries = <HutatsuCommunityHubEntry>[];
    for (final ecosystem
        in HutatsuCommunityEcosystem.values) {
      final source = _sources[ecosystem];
      if (source == null) continue;
      final loaded = await source();
      // Purge/cabut sumber di tengah muat: hasil profil
      // atau sumber lama dibuang, bukan disajikan.
      if (generation != _generation || _gateBlocked) {
        return const [];
      }
      // Entri yang mengaku ekosistem lain dari sumbernya
      // ditahan: label jalur di dialog harus jalur yang
      // benar-benar memasok entri itu.
      entries.addAll(
        loaded
            .take(hutatsuCommunityWiringMaxEntries)
            .where(
              (entry) => entry.ecosystem == ecosystem,
            ),
      );
      if (entries.length >=
          hutatsuCommunityWiringMaxEntries) {
        break;
      }
    }
    return List.unmodifiable(
      entries.take(hutatsuCommunityWiringMaxEntries),
    );
  }

  HutatsuPluginInstallWiring get _wiring {
    final override = _installWiringOverride;
    if (override != null) return override;
    return _installWiring ??= HutatsuPluginInstallWiring(
      manager: HutatsuManagedInstallManager(),
      fetcher:
          _bytesFetcher ??
          hutatsuPluginInstallBytesUnavailable,
    );
  }

  HutatsuPluginInstallWiringResult _blocked(
    HutatsuPluginInstallPlanDecision planDecision,
  ) {
    return HutatsuPluginInstallWiringResult(
      HutatsuPluginInstallWiringDecision.blocked,
      planDecision: planDecision,
    );
  }

  /// Pasang kandidat komunitas sesudah ketukan +
  /// pengakuan belum terverifikasi di dialog hub.
  ///
  /// Kandidat yang diserahkan layar adalah kandidat
  /// yang ditampilkan; wiring tidak mempercayainya
  /// begitu saja: entri di-resolve ulang per id dari
  /// sumber terkini, pin entry + binding persetujuan
  /// wajib persis sama dengan yang diakui pengguna,
  /// rencana seam dievaluasi ulang dengan konteks/jam
  /// segar (gate Kids/incognito/identitas, NSFW,
  /// tanda tangan/hash/pindai/karantina), dan hanya
  /// kandidat segar + konfirmasi rencana seam yang
  /// diteruskan ke install wiring. Tanpa pengakuan
  /// belum terverifikasi, tanpa fetcher, atau entri
  /// yang berubah/hilang: ditolak tanpa fetch byte.
  Future<HutatsuPluginInstallWiringResult> install(
    HutatsuPluginCatalogCandidate candidate,
    HutatsuPluginInstallConfirmation confirmation,
  ) async {
    if (!confirmation.unverifiedAcknowledged) {
      return _blocked(
        HutatsuPluginInstallPlanDecision
            .unverifiedNotAcknowledged,
      );
    }
    if (!candidate.unverified) {
      // Kandidat resmi tidak dipasang lewat jalur
      // komunitas manual; resmi dikelola otomatis.
      return _blocked(
        HutatsuPluginInstallPlanDecision
            .republishRejected,
      );
    }
    if (!hasInstaller || !hasSource) {
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision
            .fetchUnavailable,
        planDecision: _wiring.plan(
          _contextProvider(),
          candidate,
          confirmation: confirmation,
        ),
        fetchError:
            'Pemasangan komunitas belum terhubung; '
            'belum terpasang.',
      );
    }
    if (_gateBlocked) {
      return _blocked(
        _wiring.plan(
          _contextProvider(),
          candidate,
          confirmation: confirmation,
        ),
      );
    }
    final generation = _generation;
    final List<HutatsuCommunityHubEntry> entries;
    try {
      entries = await loadCatalog();
    } catch (_) {
      // Sumber terkini tidak bisa dibaca: cek entri
      // tidak bisa dibuktikan masih berlaku, jadi
      // pemasangan ditahan fail-closed.
      return HutatsuPluginInstallWiringResult(
        HutatsuPluginInstallWiringDecision
            .fetchUnavailable,
        planDecision: _wiring.plan(
          _contextProvider(),
          candidate,
          confirmation: confirmation,
        ),
        fetchError:
            'Katalog komunitas tidak dapat dicek ulang; '
            'belum terpasang.',
      );
    }
    if (generation != _generation || _gateBlocked) {
      return _blocked(
        _wiring.plan(
          _contextProvider(),
          candidate,
          confirmation: confirmation,
        ),
      );
    }
    HutatsuCommunityHubEntry? resolved;
    for (final entry in entries) {
      if (entry.id == candidate.manifest.id) {
        resolved = entry;
        break;
      }
    }
    if (resolved == null ||
        resolved.candidate.entrySha256Pin !=
            candidate.entrySha256Pin ||
        confirmation.approvedEntrySha256 !=
            resolved.candidate.entrySha256Pin ||
        !confirmation.consentBinding.matches(
          resolved.manifest,
        )) {
      // Entri hilang/berubah sejak ditampilkan: yang
      // diakui pengguna bukan lagi yang akan dipasang.
      return _blocked(
        HutatsuPluginInstallPlanDecision
            .republishRejected,
      );
    }
    final plan = HutatsuCommunityHubSeam.planExplicitInstall(
      resolved,
      context: _contextProvider(),
      now: _now(),
      explicitTap: true,
      unverifiedAcknowledged: true,
    );
    if (!plan.isReady) {
      return _blocked(switch (plan.decision) {
        HutatsuCommunityInstallDecision
            .identityNotLoaded =>
          HutatsuPluginInstallPlanDecision
              .identityNotLoaded,
        HutatsuCommunityInstallDecision.kidsProfile =>
          HutatsuPluginInstallPlanDecision.kidsProfile,
        HutatsuCommunityInstallDecision.incognito =>
          HutatsuPluginInstallPlanDecision.incognito,
        HutatsuCommunityInstallDecision
            .nsfwNeedsAdultToggle =>
          HutatsuPluginInstallPlanDecision
              .nsfwNeedsAdultToggle,
        _ =>
          HutatsuPluginInstallPlanDecision
              .republishRejected,
      });
    }
    _explicitInstallDepth++;
    try {
      return await _wiring.install(
      // Purge/cabut sumber di tengah fetch byte:
      // konteks fail-closed membuat rencana sesudah
      // fetch ditolak sebelum manager disentuh.
        contextProvider: () =>
            generation != _generation || _purgeBlocked()
            ? HutatsuPluginGateContext(
                identityLoaded: false,
                isKids: true,
                isIncognito: false,
                adultToggle18: false,
                currentAppVersion:
                    _contextProvider().currentAppVersion,
              )
            : _contextProvider(),
        candidate: resolved.candidate,
        // Grant consent sensitif per profil dari layar
        // consent dibawa apa adanya; rencana seam hanya
        // membuktikan ketukan+pengakuan, bukan consent.
        confirmation: confirmation.consentProfileKey ==
                null
            ? plan.confirmation
            : plan.confirmation!.withSensitiveConsent(
                approved: confirmation
                    .approvedSensitiveCapabilities,
                profileKey: confirmation.consentProfileKey!,
              ),
      );
    } finally {
      _explicitInstallDepth--;
    }
  }

  /// Purge transisi profil: muat/pasang yang sedang
  /// berjalan dibatalkan generasinya. Sumber/fetcher
  /// terdaftar tetap (registrasi wilayah, bukan data
  /// profil); katalog dimuat segar sesudah gate profil
  /// baru terbuka.
  void purge() {
    _generation++;
  }
}
