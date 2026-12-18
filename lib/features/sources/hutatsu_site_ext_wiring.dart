import '../../core/di/injector.dart';
import '../../core/hutatsu_site_ext/hutatsu_site_ext.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';

/// Konteks profil nyata untuk seam ekstensi per-situs, dibaca
/// hidup setiap evaluasi: identitas termuat, Kids, incognito,
/// toggle 18+ (nsfwSources), kunci akun+profil. Tanpa profil
/// termuat perlakuannya fail-closed (Kids, tanpa kunci).
HutatsuSiteExtContext hutatsuSiteExtRealContext() {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final loaded = profiles?.isLoadedForCurrentUser ?? false;
  return HutatsuSiteExtContext(
    identityLoaded: loaded,
    isKids: profiles?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    adultToggleEnabled:
        sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources,
    profileKey: loaded ? profiles!.torrentIdentity : null,
  );
}
