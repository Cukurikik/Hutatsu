import '../../core/app_config.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_index_hub.dart';
import 'hutatsu_site_ext_wiring.dart';

export 'hutatsu_plugin_index_hub.dart';

HutatsuPluginGateContext _realContext() {
  // kAppVersion diisi PackageInfo saat boot; sebelum boot
  // nilainya fallback lama. Gate fetch/visibilitas tidak
  // membaca versi aplikasi (hanya identitas/Kids/
  // incognito/toggle 18+), jadi fallback tidak membuka
  // apa pun; pemeriksaan minAppVersion tetap milik
  // lapisan install dengan versi PackageInfo persis.
  return hutatsuPluginInstallRealContext(
    currentAppVersion: kAppVersion,
  );
}

HutatsuPluginIndexHub? _shared;

/// Instance hub bersama; dibuat malas pada pemakaian pertama
/// agar boot aplikasi tidak menyentuh disk/jaringan, dengan
/// konteks profil nyata dibaca hidup setiap pemanggilan.
HutatsuPluginIndexHub hutatsuPluginIndexHub() {
  return _shared ??= HutatsuPluginIndexHub(
    contextProvider: _realContext,
  );
}

/// Purge cache lewat instance bersama yang sama dengan
/// fetcher, bukan instance cache baru. Pemanggil pindah
/// profil/reset wajib memakai jalur ini.
Future<void> hutatsuPluginIndexHubPurgeCache() {
  return hutatsuPluginIndexHub().purgeCache();
}
