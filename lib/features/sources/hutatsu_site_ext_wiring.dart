import 'package:flutter/widgets.dart';

import '../auth/auth_cubit.dart';
import '../../core/di/injector.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/app_dialog.dart';
import '../settings/settings_adult_gate.dart';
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

/// Mengubah toggle 18+ sumber dari layar ekstensi per-situs,
/// dengan gate + konfirmasi yang sama persis seperti tile
/// Privacy (SettingsAdultGate): menyalakan wajib identitas
/// termuat, sesi sehat, profil bukan Anak, incognito mati,
/// lalu konfirmasi eksplisit; gate dicek ulang sesudah dialog.
/// Mematikan selalu boleh. Tanpa prefs terdaftar: tidak
/// mengubah apa pun (fail-closed).
Future<void> hutatsuSiteExtSetAdultToggle(
  BuildContext context,
  bool value,
) async {
  if (!sl.isRegistered<PlaybackPrefs>()) return;
  final prefs = sl<PlaybackPrefs>();
  if (!value) {
    await prefs.setNsfwSources(false);
    return;
  }
  bool canEnable() => SettingsAdultGate(
    identityLoaded:
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    signedInHealthy:
        sl.isRegistered<AuthCubit>() &&
        sl<AuthCubit>().state.isLoggedIn &&
        !sl<AuthCubit>().state.needsReconnect,
    isKids:
        !sl.isRegistered<ViewerProfileStore>() ||
        sl<ViewerProfileStore>().activeProfile.isKids,
    incognito: IncognitoMode.on,
  ).canEnable;
  if (!canEnable()) return;
  final ok = await AppDialog.confirm(
    context,
    title: context.l10n.enableNSFWSources,
    message: context.l10n.enableNsfwSourcesBody,
    confirmLabel: context.l10n.enable,
  );
  if (ok != true || !canEnable()) return;
  await prefs.setNsfwSources(true);
}
