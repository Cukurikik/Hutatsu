import 'package:http/http.dart' as http;

import '../../core/cache/profile_cache_purge.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_bundled.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_retry.dart';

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
/// Komunitas tidak masuk index resmi ini; tidak ada yang
/// dipasang dari sini — resmi dikelola otomatis oleh
/// lapisan install, komunitas tetap pilihan eksplisit user
/// di jalurnya sendiri.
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
/// lama tetap tidak disajikan sesudah purge). Timer
/// dalam proses saja; belum ada penjadwal OS, jadi
/// aplikasi yang dibunuh mempersenjatai ulang dari
/// fetch berikutnya saat dibuka lagi.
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
  }) : _cache = cache ?? HutatsuPluginIndexDeviceCache.production(),
       _contextProvider = contextProvider ?? _failClosedContext {
    _fetcher =
        fetcher ??
        hutatsuPluginIndexProductionFetcher(
          client: client ?? http.Client(),
          cache: _cache,
          bundledRead:
              bundledRead ?? hutatsuPluginIndexBundledRead(),
        );
    _retryScheduler = HutatsuPluginIndexRetryScheduler(
      retry: _retryFetch,
      now: now,
      timerFactory: retryTimerFactory,
    );
  }

  final HutatsuPluginIndexDeviceCache _cache;
  final HutatsuPluginGateContext Function() _contextProvider;
  late final HutatsuPluginIndexFetcher _fetcher;
  late final HutatsuPluginIndexRetryScheduler _retryScheduler;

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
    return _cache.purge();
  }

  /// Batalkan timer retry + tutup stream. Instance hub
  /// produksi berumur aplikasi dan tidak dibuang; ini
  /// untuk test dan reset penuh.
  void dispose() {
    _retryScheduler.dispose();
  }
}
