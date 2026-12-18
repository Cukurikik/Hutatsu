/// Wiring produksi rute hub interpreter deklaratif:
/// konteks profil nyata aplikasi + loader record
/// bawaan kosong jujur.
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
/// Loader record bawaan kosong: install manager/
/// index Ekstensi Terkelola belum merge ke branch
/// ini, jadi hub jujur kosong dan tidak mengarang
/// entri. Merge menyerahkan loader nyata lewat
/// [declarativeExtensionHubScreen] tanpa mengubah
/// layar/rute. Nol API key/kredensial di sini.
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

/// Layar hub siap dorong dari hub sumber.
Widget declarativeExtensionHubScreen({
  HutatsuDeclarativeHubRecordsLoader? recordsLoader,
}) {
  final profileStore =
      sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
  return DeclarativeExtensionHubScreen(
    route: HutatsuDeclarativeHubRoute(
      // Kosong jujur sampai install manager/index
      // merge menyerahkan record terverifikasi.
      recordsLoader: recordsLoader ?? () async => const [],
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
