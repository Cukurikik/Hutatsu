import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import '../../core/hutatsu_site_ext/hutatsu_site_ext.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';

ViewerProfileStore? _profiles() {
  return sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
}

bool _adultToggleEnabled() {
  return sl.isRegistered<PlaybackPrefs>() &&
      sl<PlaybackPrefs>().nsfwSources;
}

/// Konteks profil nyata untuk seam ekstensi per-situs, dibaca
/// hidup setiap evaluasi: identitas termuat, Kids, incognito,
/// toggle 18+ (nsfwSources), kunci akun+profil. Tanpa profil
/// termuat perlakuannya fail-closed (Kids, tanpa kunci).
HutatsuSiteExtContext hutatsuSiteExtRealContext() {
  final profiles = _profiles();
  final loaded = profiles?.isLoadedForCurrentUser ?? false;
  return HutatsuSiteExtContext(
    identityLoaded: loaded,
    isKids: profiles?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    adultToggleEnabled: _adultToggleEnabled(),
    profileKey: loaded ? profiles!.torrentIdentity : null,
  );
}

/// Konteks gate nyata untuk wiring install manager
/// Ekstensi Terkelola, dibaca hidup setiap pemanggilan
/// (wiring membacanya sebelum rencana dan sesudah fetch).
/// Tanpa profil termuat: identitas belum termuat + Kids,
/// fail-closed. [currentAppVersion] diserahkan pemanggil
/// dari PackageInfo; versi tidak ditebak di sini.
/// [approvedCapabilities] adalah persetujuan sensitif
/// eksplisit pengguna untuk kandidat yang ditampilkan;
/// bawaan kosong berarti kemampuan sensitif ditolak gate.
HutatsuPluginGateContext hutatsuPluginInstallRealContext({
  required String currentAppVersion,
  Set<HutatsuPluginCapability> approvedCapabilities = const {},
}) {
  final profiles = _profiles();
  final loaded = profiles?.isLoadedForCurrentUser ?? false;
  return HutatsuPluginGateContext(
    identityLoaded: loaded,
    isKids: profiles?.activeProfile.isKids ?? true,
    isIncognito: IncognitoMode.on,
    adultToggle18: _adultToggleEnabled(),
    currentAppVersion: currentAppVersion,
    approvedCapabilities: approvedCapabilities,
  );
}

/// Kunci akun+profil nyata untuk enable/status per profil
/// wiring install manager; null bila identitas belum
/// termuat (aktivasi ditolak, status tidak diklaim aktif).
String? hutatsuPluginInstallRealProfileKey() {
  final profiles = _profiles();
  if (!(profiles?.isLoadedForCurrentUser ?? false)) return null;
  return profiles!.torrentIdentity;
}
