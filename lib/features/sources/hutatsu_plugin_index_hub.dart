import 'package:http/http.dart' as http;

import '../../core/cache/profile_cache_purge.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_bundled.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';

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
class HutatsuPluginIndexHub {
  HutatsuPluginIndexHub({
    HutatsuPluginIndexFetcher? fetcher,
    HutatsuPluginIndexDeviceCache? cache,
    http.Client? client,

    /// Pembaca index bawaan; bawaan asset aplikasi.
    /// Diabaikan bila [fetcher] disuntikkan utuh.
    HutatsuPluginIndexBundledRead? bundledRead,
    HutatsuPluginGateContext Function()? contextProvider,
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
  }

  final HutatsuPluginIndexDeviceCache _cache;
  final HutatsuPluginGateContext Function() _contextProvider;
  late final HutatsuPluginIndexFetcher _fetcher;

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

  /// Muat index lewat rantai origin → cache terakhir
  /// bagus → index bawaan aplikasi.
  /// Konteks dibaca segar di sini dan gate di dalam fetcher
  /// menolak sebelum cache/jaringan disentuh bila profil
  /// belum termuat, Kids, atau incognito.
  Future<HutatsuPluginIndexFetchResult> load() {
    // A profile-transition purge is pending or failed: the
    // cached index may still be the previous profile's, so
    // fail closed without touching cache or network.
    if (!ProfileCachePurge.shared.gate.readsAllowed) {
      return Future.value(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.gateBlocked,
        ),
      );
    }
    return _fetcher.fetch(context());
  }

  /// Hapus cache index (pindah profil Kids/incognito/reset).
  /// Serial dengan tulis yang sedang berjalan di cache.
  Future<void> purgeCache() => _cache.purge();
}
