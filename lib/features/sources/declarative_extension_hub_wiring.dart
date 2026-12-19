/// Wiring produksi rute hub interpreter deklaratif:
/// konteks profil nyata aplikasi + loader record
/// produksi Ekstensi Terkelola.
///
/// Konteks segar dibaca tiap panggilan: identitas
/// termuat + Kids dari [ViewerProfileStore]
/// (belum terdaftar/termut = fail-closed),
/// incognito dari [IncognitoMode], toggle 18+ dari
/// [PlaybackPrefs.nsfwSources] (bawaan mati), versi
/// aplikasi [kAppVersion] (diperbarui PackageInfo
/// saat boot; literal basi rendah = fail-closed
/// minAppVersion). Persetujuan kemampuan sensitif
/// tidak diberikan di sini; rute hub menyetujui
/// `networkFetch` per entri hanya atas consent
/// binding yang cocok.
///
/// Record hub HANYA datang lewat loader record
/// produksi ([HutatsuDeclarativeRecordLoader]):
/// tidak ada jalur record mentah/terverifikasi
/// suntikan yang melewati pin `entrySha256`, gate
/// profil sebelum sumber dipanggil, penolakan
/// runtime arbitrer, dan aturan komunitas
/// eksplisit + karantina + label belum
/// terverifikasi. Sumber record terpasang diambil
/// dari store device-local install manager/index
/// yang didaftarkan sebagai
/// [HutatsuInstalledRecordsSource] di lapisan DI
/// (satu-satunya situs registrasi); belum ada
/// record terpasang = kosong jujur, hub
/// menampilkan penjelasan kosong dan tidak
/// mengarang entri.
/// Sumber terdaftar yang melempar = gagal jujur di
/// hub, bukan kosong karangan. Nol API
/// key/kredensial di sini; kode pihak ketiga
/// arbitrer tidak dijalankan.
library;

import 'package:flutter/material.dart';

import '../../core/app_config.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'declarative_extension_hub_screen.dart';

/// Konteks gate segar dari keadaan aplikasi nyata.
HutatsuPluginGateContext
    declarativeHubGateContext() {
  final profileStore =
      sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
  var adultToggle = false;
  try {
    adultToggle = sl.isRegistered<PlaybackPrefs>() &&
        sl<PlaybackPrefs>().nsfwSources;
  } catch (_) {
    // Prefs belum siap: toggle dianggap mati.
    adultToggle = false;
  }
  return HutatsuPluginGateContext(
    identityLoaded:
        profileStore?.isLoadedForCurrentUser ?? false,
    isKids: profileStore?.activeProfile.isKids ?? true,
    isIncognito: IncognitoMode.on,
    adultToggle18: adultToggle,
    currentAppVersion: kAppVersion,
  );
}

/// Sumber record terpasang install manager/index
/// dari DI, diselesaikan segar tiap muatan supaya
/// registrasi merge yang datang sesudah layar
/// dibangun tetap terbaca pada muatan berikut.
///
/// Belum ada sumber terdaftar (test tanpa DI
/// penuh) = daftar kosong jujur; produksi
/// mendaftarkan store record terpasang di DI.
/// Sumber terdaftar yang gagal dibuat/dipanggil
/// melempar apa adanya ke loader, yang mengubahnya
/// menjadi gagal utuh generik — tidak ditelan
/// menjadi kosong.
HutatsuInstalledRecordsSource
    declarativeHubInstalledSource() {
  return () async {
    if (!sl.isRegistered<
        HutatsuInstalledRecordsSource>()) {
      return const [];
    }
    return sl<HutatsuInstalledRecordsSource>()();
  };
}

/// Loader record hub produksi: record terpasang
/// mentah dari [installedSource] (bawaan: sumber
/// DI install manager/index, kosong jujur bila
/// belum terdaftar) wajib lewat verifikasi loader
/// record produksi dengan konteks gate segar yang
/// sama dengan rute hub. Gate diperiksa loader
/// sebelum sumber dipanggil dan sesudahnya; rute
/// hub memeriksa gate lagi sebelum/sesudah loader
/// ini dan saat caller dibuat.
HutatsuDeclarativeHubRecordsLoader
    declarativeHubRecordsLoader({
  HutatsuInstalledRecordsSource? installedSource,
  HutatsuPluginGateContext Function()?
      contextProvider,
}) {
  return HutatsuDeclarativeRecordLoader(
    source:
        installedSource ?? declarativeHubInstalledSource(),
    contextProvider:
        contextProvider ?? declarativeHubGateContext,
  ).hubLoader;
}

/// Layar hub siap dorong dari hub sumber (phone
/// dan TV memakai baris yang sama ini, tidak
/// dobel). [installedSource] hanya untuk
/// test/merge menyerahkan sumber install manager
/// eksplisit; bawaan produksi sumber DI di atas.
Widget declarativeExtensionHubScreen({
  HutatsuInstalledRecordsSource? installedSource,
}) {
  final profileStore =
      sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
  return DeclarativeExtensionHubScreen(
    route: HutatsuDeclarativeHubRoute(
      recordsLoader: declarativeHubRecordsLoader(
        installedSource: installedSource,
      ),
      contextProvider: declarativeHubGateContext,
    ),
    isTv: sl.isRegistered<AppMode>() &&
        sl<AppMode>().isTv,
    gateListenable: Listenable.merge([
      IncognitoMode.notifier,
      PlaybackPrefs.nsfwSourcesChanges,
      if (profileStore != null) profileStore.active,
      if (profileStore != null) profileStore.revision,
    ]),
  );
}
