/// Wiring produksi install manager Ekstensi
/// Terkelola: kandidat index/katalog dipasang/
/// diaktifkan hanya lewat [HutatsuInstallManager],
/// dan manifest berkemampuan sensitif wajib lewat
/// layar consent sensitif dulu.
///
/// Layar consent menerima konteks gate + kunci
/// profil segar yang sama persis dengan penulis
/// store dan hub ([managedExtensionGateContext] +
/// [managedExtensionProfileKey] dari lapisan DI),
/// sinyal flip gate yang sama dengan hub
/// (incognito/toggle 18+/profil), mode TV aplikasi,
/// session store grant memori DI, keadaan sudah
/// menyetujui, dan callback cabut scope tertangkap
/// dari manager. Tolak/batal di layar = nol pasang/
/// aktif; grant segar terikat scope+manifest persis
/// diserahkan manager ke penulis; grant sesi
/// incognito tidak pernah persist. Komunitas tetap
/// berlabel belum terverifikasi + karantina di
/// layar, resmi tidak melewati consent sensitif,
/// manifest tanpa sensitif tidak dipaksa consent,
/// dan kode arbitrer tidak dijalankan di sini.
///
/// Manager belum terdaftar di DI (test tanpa DI
/// penuh) = hasil terblokir jujur, tidak ada layar
/// consent karangan dan tidak ada record dikarang.
/// Parameter suntikan hanya untuk test/merge;
/// bawaan produksi selalu DI + layar nyata.
library;

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'sensitive_consent_screen.dart';

/// Pasang/aktifkan satu kandidat lewat install
/// manager produksi + layar consent bila sensitif.
Future<HutatsuInstallManagerResult>
    installManagedExtension(
  BuildContext context, {
  required HutatsuInstallCandidate candidate,
  HutatsuInstallManager? manager,
  HutatsuPluginGateContext Function()? contextProvider,
  String? Function()? profileKeyProvider,
  HutatsuSensitiveConsentSessionStore? sessionStore,
  bool? isTv,
  Listenable? gateListenable,
}) {
  final resolved = manager ??
      (sl.isRegistered<HutatsuInstallManager>()
          ? sl<HutatsuInstallManager>()
          : null);
  if (resolved == null) {
    return Future.value(
      HutatsuInstallManagerResult(
        HutatsuInstallManagerDecision.blockedGate,
        action: candidate.action,
      ),
    );
  }
  return resolved.install(
    candidate,
    consentRequester: _consentRequester(
      context,
      contextProvider: contextProvider,
      profileKeyProvider: profileKeyProvider,
      sessionStore: sessionStore,
      isTv: isTv,
      gateListenable: gateListenable,
    ),
  );
}

/// Aktifkan record terpasang lewat install manager
/// produksi + layar consent bila sensitif.
Future<HutatsuInstallManagerResult>
    activateManagedExtension(
  BuildContext context, {
  required String pluginId,
  HutatsuInstallManager? manager,
  HutatsuPluginGateContext Function()? contextProvider,
  String? Function()? profileKeyProvider,
  HutatsuSensitiveConsentSessionStore? sessionStore,
  bool? isTv,
  Listenable? gateListenable,
}) {
  final resolved = manager ??
      (sl.isRegistered<HutatsuInstallManager>()
          ? sl<HutatsuInstallManager>()
          : null);
  if (resolved == null) {
    return Future.value(
      HutatsuInstallManagerResult(
        HutatsuInstallManagerDecision.blockedGate,
        pluginId: pluginId,
        action: HutatsuInstallAction.activate,
      ),
    );
  }
  return resolved.activateInstalled(
    pluginId,
    consentRequester: _consentRequester(
      context,
      contextProvider: contextProvider,
      profileKeyProvider: profileKeyProvider,
      sessionStore: sessionStore,
      isTv: isTv,
      gateListenable: gateListenable,
    ),
  );
}

/// Requester consent produksi: dorong layar consent
/// sensitif nyata dan petakan hasilnya apa adanya.
/// Konteks/kunci/session/TV/flip bawaan dari DI dan
/// keadaan aplikasi yang sama dengan hub+penulis.
HutatsuInstallConsentRequester _consentRequester(
  BuildContext context, {
  HutatsuPluginGateContext Function()? contextProvider,
  String? Function()? profileKeyProvider,
  HutatsuSensitiveConsentSessionStore? sessionStore,
  bool? isTv,
  Listenable? gateListenable,
}) {
  return (request) async {
    final profileStore =
        sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null;
    final outcome = await showSensitiveConsent(
      context,
      manifest: request.manifest,
      provenance: request.provenance,
      quarantineUntilWallClockMs:
          request.quarantineUntilWallClockMs,
      contextProvider:
          contextProvider ?? managedExtensionGateContext,
      profileKeyProvider:
          profileKeyProvider ?? managedExtensionProfileKey,
      isTv: isTv ??
          (sl.isRegistered<AppMode>() &&
              sl<AppMode>().isTv),
      gateListenable: gateListenable ??
          Listenable.merge([
            IncognitoMode.notifier,
            PlaybackPrefs.nsfwSourcesChanges,
            if (profileStore != null) profileStore.active,
            if (profileStore != null)
              profileStore.revision,
          ]),
      sessionStore: sessionStore ??
          (sl.isRegistered<
                  HutatsuSensitiveConsentSessionStore>()
              ? sl<HutatsuSensitiveConsentSessionStore>()
              : null),
      initiallyConsented: request.initiallyConsented,
      onRevoke: request.onRevoke,
    );
    if (outcome.revoked) {
      return const HutatsuInstallConsentOutcome.revoked();
    }
    final grant = outcome.grant;
    if (grant == null) {
      return const HutatsuInstallConsentOutcome
          .rejected();
    }
    return HutatsuInstallConsentOutcome.granted(grant);
  };
}
