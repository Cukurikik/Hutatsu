import 'dart:async' show unawaited;

import 'package:http/http.dart' as http;

import '../../core/background/index_retry_os_scheduler.dart';
import '../../core/cache/profile_cache_purge.dart';
import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_bytes_fetcher.dart';
import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_catalog_source.dart';
import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_wiring.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/install/hutatsu_plugin_install_wiring.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_bundled.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_retry.dart';
import '../../core/platform/platform_info.dart';

/// Inti integrasi hub UI ↔ cache index Ekstensi Terkelola.
///
/// Satu instance bersama untuk seluruh aplikasi: cache
/// device-local mensyaratkan serialisasi tulis/purge dalam
/// satu proses dan fetcher mensyaratkan satu fetch berjalan
/// per instance, jadi hub tidak boleh membuat fetcher/cache
/// baru per layar. Klien HTTP dimiliki instance ini dan
/// tidak ditutup per layar; umurnya umur aplikasi.
///
/// File ini sengaja ringan (tanpa graf injector) supaya
/// testable di mesin kecil; konteks profil nyata diserahkan
/// wiring produksi. Tanpa [contextProvider], konteks
/// fail-closed (identitas belum termuat + Kids).
///
/// Rantai produksi: origin publik R2 → cache terakhir
/// bagus → index bawaan aplikasi (asset
/// `assets/hutatsu_plugin_index.json`, pilihan terakhir
/// offline). Asset yang dikirim saat ini masih benih
/// kosong sampai snapshot resmi distempel saat rilis,
/// jadi ia ditolak parser dan tidak mengarang katalog.
/// Verifier tanda tangan Ed25519 belum ada di branch ini.
/// Komunitas tidak masuk index resmi ini dan tidak pernah
/// terpasang otomatis: jalur komunitas (Aniyomi/Mihon,
/// CloudStream, LNReader/Shosetsu, Hayase, Shiru, lain)
/// di-wire lewat [HutatsuCommunityWiring] instance hub
/// yang sama — sumber katalog per ekosistem didaftarkan
/// wilayah pemilik loader record-nya, fetcher byte
/// produksi didaftarkan saat boot lewat
/// [registerProductionCommunityBytesFetcher] (registrasi
/// nol jaringan; byte hanya diambil sesudah ketukan +
/// pengakuan eksplisit), label selalu belum
/// terverifikasi, dan pasang hanya dari ketukan
/// eksplisit user sesudah dialog pengakuan. Selama belum
/// ada sumber terdaftar, [communityLoader] null dan
/// layar jujur menyatakan katalog komunitas belum
/// terhubung; selama fetcher belum terdaftar,
/// [communityInstaller] null jujur belum terhubung.
///
/// Retry terjadwal: hasil fetch yang membawa `retryAt`
/// (429/`Retry-After` atau backoff kegagalan, cap di
/// fetcher) mempersenjatai satu timer latar
/// ([HutatsuPluginIndexRetryScheduler]). Timer menyala
/// hanya sesudah `retryAt`, memeriksa ulang gate purge +
/// konteks profil segar (Kids/incognito/identitas belum
/// termuat = nol fetch, fail-closed), dan hasilnya
/// disiarkan lewat [retryResults] supaya layar terbuka
/// memperbarui status jujur tanpa layar kosong. Muat
/// manual selama cooldown menyajikan hasil terakhir
/// tanpa menyentuh jaringan — membuka ulang layar tidak
/// menghantam origin yang baru menjawab 429, termasuk
/// sesudah flip gate atau purge profil (index profil
/// lama tetap tidak disajikan sesudah purge). B4:
/// attempt/cooldown persisten di cache perangkat dan
/// kerja OS unik (WorkManager Android; BGTask iOS
/// seam) dijadwalkan sebagai waktu paling awal, bukan
/// janji tepat waktu — aplikasi dibunuh tidak lagi
/// menghapus cooldown, dan restore saat hub dibuat
/// mempersenjatai ulang timer + kerja OS. Worker OS
/// hanya menstempel tanda due; fetch nyata selalu
/// lewat gate segar di sini.
class HutatsuPluginIndexHub {
  HutatsuPluginIndexHub({
    HutatsuPluginIndexFetcher? fetcher,
    HutatsuPluginIndexDeviceCache? cache,
    http.Client? client,

    /// Pembaca index bawaan; bawaan asset aplikasi.
    /// Diabaikan bila [fetcher] disuntikkan utuh.
    HutatsuPluginIndexBundledRead? bundledRead,
    HutatsuPluginGateContext Function()? contextProvider,

    /// Jam + pabrik timer retry suntikan untuk test;
    /// produksi jam perangkat + [Timer] biasa.
    DateTime Function()? now,
    HutatsuPluginIndexRetryTimerFactory? retryTimerFactory,

    /// Wiring komunitas suntikan untuk test; produksi
    /// dibuat hub dengan konteks + gate purge yang sama
    /// persis dengan rantai index resmi.
    HutatsuCommunityWiring? communityWiring,

    /// Lapis persisten/OS retry (B4) suntikan test;
    /// produksi bridge channel + store berkas cache +
    /// kemampuan dari OS proses.
    IndexRetryOsBridge? osBridge,
    IndexRetryDurableStore? durableStore,
    IndexRetryOsCapability? osCapability,
  }) : _cache = cache ?? HutatsuPluginIndexDeviceCache.production(),
       _client = client ?? (fetcher == null ? http.Client() : null),
       _contextProvider = contextProvider ?? _failClosedContext {
    _community =
        communityWiring ??
        HutatsuCommunityWiring(
          contextProvider: _contextProvider,
          purgeBlocked: () => _purgeGateBlocked,
          now: now,
        );
    _fetcher =
        fetcher ??
        hutatsuPluginIndexProductionFetcher(
          client: _client!,
          cache: _cache,
          bundledRead:
              bundledRead ?? hutatsuPluginIndexBundledRead(),
        );
    _retryScheduler = HutatsuPluginIndexRetryScheduler(
      retry: _retryFetch,
      now: now,
      timerFactory: retryTimerFactory,
      osBridge: osBridge ?? MethodChannelIndexRetryOsBridge(),
      durableStore:
          durableStore ??
          FileIndexRetryDurableStore.production(),
      osCapability:
          osCapability ??
          indexRetryOsCapabilityFor(PlatformInfo.system()),
      osGateProvider: () {
        final context = _contextProvider();
        return IndexRetryOsGate(
          identityLoaded: context.identityLoaded,
          isKids: context.isKids,
          isIncognito: context.isIncognito,
        );
      },
    );
    // Pulihkan cooldown/jadwal persisten sesudah
    // aplikasi dibunuh; muat manual pertama yang
    // sudah jalan menang atas record lama.
    unawaited(_retryScheduler.restore());
  }

  final HutatsuPluginIndexDeviceCache _cache;

  /// Klien HTTP umur aplikasi milik hub, dipakai bersama
  /// rantai index resmi dan fetcher byte komunitas
  /// produksi; null hanya bila fetcher index disuntikkan
  /// utuh untuk test tanpa klien. Tidak ditutup per layar.
  final http.Client? _client;
  final HutatsuPluginGateContext Function() _contextProvider;
  late final HutatsuPluginIndexFetcher _fetcher;
  late final HutatsuPluginIndexRetryScheduler _retryScheduler;
  late final HutatsuCommunityWiring _community;

  static HutatsuPluginGateContext _failClosedContext() {
    return HutatsuPluginGateContext(
      identityLoaded: false,
      isKids: true,
      isIncognito: false,
      adultToggle18: false,
      currentAppVersion: '0.0.0',
    );
  }

  /// Konteks profil segar, dibaca hidup setiap pemanggilan.
  HutatsuPluginGateContext context() => _contextProvider();

  /// Keadaan retry terjadwal saat ini (fase, attempt
  /// berikutnya, `retryAt`, status terakhir).
  HutatsuPluginIndexRetryState get retryState =>
      _retryScheduler.state;

  /// Perubahan keadaan retry untuk status jujur di UI.
  Stream<HutatsuPluginIndexRetryState> get retryStates =>
      _retryScheduler.states;

  /// Hasil retry latar; layar yang terbuka mendengarkan
  /// ini untuk memperbarui daftar/status tanpa muat
  /// manual. Hasil `gateBlocked` tidak disiarkan.
  Stream<HutatsuPluginIndexFetchResult> get retryResults =>
      _retryScheduler.results;

  bool get _purgeGateBlocked =>
      !ProfileCachePurge.shared.gate.readsAllowed;

  /// Wiring komunitas hub bersama; wilayah loader
  /// record/fetcher mendaftarkan sumbernya di sini.
  HutatsuCommunityWiring get community => _community;

  /// Loader katalog komunitas untuk layar hub phone/TV;
  /// null selama belum ada sumber ekosistem terdaftar
  /// (layar jujur belum terhubung, bukan katalog kosong
  /// karangan). Dinilai saat layar dibuka, jadi sumber
  /// yang terdaftar sesudah boot langsung terpakai.
  HutatsuCommunitySourceLoader? get communityLoader =>
      _community.loader;

  /// Pemasang komunitas untuk layar hub phone/TV; null
  /// selama fetcher byte belum terdaftar. Pemasang
  /// me-resolve ulang entri per id + mengevaluasi ulang
  /// gate/seam segar sebelum byte diambil; memuat
  /// katalog tidak pernah memasang.
  Future<HutatsuPluginInstallWiringResult> Function(
    HutatsuPluginCatalogCandidate candidate,
    HutatsuPluginInstallConfirmation confirmation,
  )?
  get communityInstaller => _community.installer;

  /// Daftarkan sumber katalog komunitas satu ekosistem
  /// (pendaftar pertama menang; lihat
  /// [HutatsuCommunityWiring.registerSource]).
  bool registerCommunitySource(
    HutatsuCommunityEcosystem ecosystem,
    HutatsuCommunitySourceLoader loader,
  ) {
    return _community.registerSource(ecosystem, loader);
  }

  /// Daftarkan fetcher byte paket komunitas (pertama
  /// menang; kontrak batas byte di
  /// [HutatsuPluginInstallBytesFetcher]).
  bool registerCommunityBytesFetcher(
    HutatsuPluginInstallBytesFetcher fetcher,
  ) {
    return _community.registerBytesFetcher(fetcher);
  }

  /// Daftarkan fetcher byte komunitas PRODUKSI ke wiring
  /// komunitas hub bersama; dipanggil sekali saat boot
  /// (lihat registrasi boot di hub wiring). Registrasi
  /// sinkron dan nol jaringan/disk: byte hanya diambil
  /// di dalam pemasangan sesudah ketukan eksplisit +
  /// pengakuan label belum terverifikasi + rencana seam
  /// siap, dengan gate profil segar fail-closed
  /// (Kids/incognito/identitas belum termuat/purge =
  /// nol fetch), cap byte selama membaca, redirect
  /// divalidasi, 429 dihormati, pin entry + hash
  /// artefak diverifikasi; kode yang diunduh tidak
  /// pernah dijalankan di sini dan komunitas tidak
  /// pernah terpasang otomatis. Pertama menang:
  /// pendaftaran kedua (termasuk boot ulang) ditolak
  /// false dan fetcher lama tidak tertukar diam-diam.
  /// [transport] suntikan untuk test; produksi memakai
  /// klien HTTP umur aplikasi milik hub ini.
  /// Daftarkan sumber katalog komunitas PRODUKSI semua
  /// ekosistem ke wiring komunitas hub bersama; dipanggil
  /// sekali saat boot. Registrasi sinkron nol
  /// jaringan/disk: katalog hanya diambil saat layar hub
  /// memuatnya, di belakang gate fail-closed
  /// Kids/incognito/identitas belum termuat/purge yang
  /// diperiksa sumber sebelum jaringan dan sesudah hasil
  /// kembali. Endpoint produksi origin publik aplikasi
  /// sendiri per ekosistem; ekosistem yang endpoint-nya
  /// belum terkonfigurasi tidak didaftarkan (jujur belum
  /// terhubung). Pertama menang per ekosistem: sumber
  /// yang sudah terdaftar wilayah lain tidak tertukar.
  /// Mengembalikan ekosistem yang baru terdaftar ronde
  /// ini. Memuat katalog tidak pernah memasang; entri
  /// selalu berlabel belum terverifikasi dan pasang hanya
  /// ketukan eksplisit + dialog pengakuan.
  List<HutatsuCommunityEcosystem>
  registerProductionCommunityCatalogSources({
    HutatsuPluginIndexTransport? transport,
    Map<HutatsuCommunityEcosystem, Uri>? endpoints,
    DateTime Function()? now,
  }) {
    final registered = <HutatsuCommunityEcosystem>[];
    for (final ecosystem in HutatsuCommunityEcosystem.values) {
      final endpoint =
          endpoints?[ecosystem] ??
          (endpoints == null
              ? hutatsuCommunityCatalogProductionEndpoint(
                  ecosystem,
                )
              : null);
      if (endpoint == null) continue;
      final source = transport == null
          ? HutatsuCommunityCatalogSource.production(
              ecosystem: ecosystem,
              endpoint: endpoint,
              contextProvider: _contextProvider,
              purgeBlocked: () => _purgeGateBlocked,
              client: _client,
              now: now,
            )
          : HutatsuCommunityCatalogSource(
              ecosystem: ecosystem,
              endpoint: endpoint,
              contextProvider: _contextProvider,
              purgeBlocked: () => _purgeGateBlocked,
              transport: transport,
              now: now,
            );
      if (registerCommunitySource(ecosystem, source.loader)) {
        registered.add(ecosystem);
      }
    }
    return registered;
  }

  bool registerProductionCommunityBytesFetcher({
    HutatsuCommunityBytesTransport? transport,
    DateTime Function()? now,
  }) {
    return _community.registerProductionBytesFetcher(
      transport: transport,
      client: _client,
      now: now,
    );
  }

  static bool _contextBlocked(
    HutatsuPluginGateContext context,
  ) {
    return !context.identityLoaded ||
        context.isKids ||
        context.isIncognito;
  }

  static const _gateBlockedResult =
      HutatsuPluginIndexFetchResult(
        status: HutatsuPluginIndexFetchStatus.gateBlocked,
      );

  /// Fetch satu attempt dengan gate segar. Dipakai muat
  /// manual dan retry latar supaya keduanya fail-closed
  /// persis sama: purge pending/gagal atau profil
  /// Kids/incognito/identitas belum termuat = nol
  /// cache/jaringan disentuh.
  Future<HutatsuPluginIndexFetchResult> _fetchAttempt(
    int attempt,
  ) {
    // A profile-transition purge is pending or failed: the
    // cached index may still be the previous profile's, so
    // fail closed without touching cache or network.
    if (_purgeGateBlocked) {
      return Future.value(_gateBlockedResult);
    }
    final context = this.context();
    if (_contextBlocked(context)) {
      return Future.value(_gateBlockedResult);
    }
    return _fetcher.fetch(context, attempt: attempt);
  }

  Future<HutatsuPluginIndexFetchResult> _retryFetch(
    int attempt,
  ) {
    return _fetchAttempt(attempt);
  }

  /// Muat index lewat rantai origin → cache terakhir
  /// bagus → index bawaan aplikasi.
  /// Konteks dibaca segar di sini dan gate di dalam fetcher
  /// menolak sebelum cache/jaringan disentuh bila profil
  /// belum termuat, Kids, atau incognito. Selama cooldown
  /// `retryAt` (429/backoff) hasil terakhir disajikan
  /// tanpa fetch baru dan timer latar tetap dipersenjatai.
  Future<HutatsuPluginIndexFetchResult> load() async {
    if (_purgeGateBlocked || _contextBlocked(context())) {
      _retryScheduler.observe(
        _gateBlockedResult,
        attempt: 0,
      );
      return _gateBlockedResult;
    }
    final cooldown = _retryScheduler.cooldownResult();
    if (cooldown != null) {
      _retryScheduler.armIfNeeded();
      return cooldown;
    }
    final attempt =
        _retryScheduler.attemptForManualLoad() ?? 0;
    final generation = _retryScheduler.beginFetch();
    final result = await _fetchAttempt(attempt);
    _retryScheduler.observe(
      result,
      attempt: attempt,
      generation: generation,
    );
    return result;
  }

  /// Hapus cache index (pindah profil Kids/incognito/reset).
  /// Serial dengan tulis yang sedang berjalan di cache.
  /// Timer retry dibatalkan dan index profil lama dibuang
  /// dari hasil cooldown, tetapi cooldown `retryAt` tetap
  /// diingat supaya profil baru tidak menghantam origin
  /// yang baru menjawab 429.
  Future<void> purgeCache() {
    _retryScheduler.purge();
    // Muat/pasang komunitas yang sedang berjalan ikut
    // dibatalkan: katalog profil lama tidak disajikan
    // atau dipasang sesudah transisi profil.
    _community.purge();
    return _cache.purge();
  }

  /// Batalkan timer retry + tutup stream. Instance hub
  /// produksi berumur aplikasi dan tidak dibuang; ini
  /// untuk test dan reset penuh.
  void dispose() {
    _retryScheduler.dispose();
  }
}
