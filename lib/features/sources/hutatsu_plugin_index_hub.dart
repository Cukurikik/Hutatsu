import 'package:http/http.dart' as http;

import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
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
/// Batas jujur: index bawaan (asset) dan verifier tanda
/// tangan Ed25519 belum ada di branch ini, jadi rantai
/// produksi adalah origin publik R2 → cache terakhir bagus.
/// Komunitas tidak masuk index resmi ini; tidak ada yang
/// dipasang dari sini — resmi dikelola otomatis oleh
/// lapisan install, komunitas tetap pilihan eksplisit user
/// di jalurnya sendiri.
class HutatsuPluginIndexHub {
  HutatsuPluginIndexHub({
    HutatsuPluginIndexFetcher? fetcher,
    HutatsuPluginIndexDeviceCache? cache,
    http.Client? client,
    HutatsuPluginGateContext Function()? contextProvider,
  }) : _cache = cache ?? HutatsuPluginIndexDeviceCache.production(),
       _contextProvider = contextProvider ?? _failClosedContext {
    _fetcher =
        fetcher ??
        hutatsuPluginIndexProductionFetcher(
          client: client ?? http.Client(),
          cache: _cache,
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

  /// Muat index lewat rantai origin → cache terakhir bagus.
  /// Konteks dibaca segar di sini dan gate di dalam fetcher
  /// menolak sebelum cache/jaringan disentuh bila profil
  /// belum termuat, Kids, atau incognito.
  Future<HutatsuPluginIndexFetchResult> load() {
    return _fetcher.fetch(context());
  }

  /// Hapus cache index (pindah profil Kids/incognito/reset).
  /// Serial dengan tulis yang sedang berjalan di cache.
  Future<void> purgeCache() => _cache.purge();
}
