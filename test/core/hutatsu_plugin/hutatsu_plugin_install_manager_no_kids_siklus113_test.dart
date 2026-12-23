import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus113 RB6: seam install_manager plugin tidak
// lagi memblokir install/uninstall/status/enable
// hanya karena konteks isKids (lanjutan seam
// install siklus112). Identity/incognito/
// adultToggle18 fail-closed tetap utuh, install/
// enable isKids tetap ditolak gate fondasi
// kidsProfile. Residual jujur: gate fondasi
// hutatsu_plugin_gate + grant/purge manager +
// enum kidsProfile/hiddenForKids + reader
// siklus95 masih residual stack.
void main() {
  final artifactBytes = utf8.encode('artefak-manager113-fixture');
  final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
  final entryBytes = utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': 'contoh.manager113',
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': const ['catalogProvide', 'networkFetch'],
    }),
  );

  HutatsuPluginManifest manifest({bool nsfw = true}) =>
      HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'contoh.manager113',
        name: 'Contoh Manager113',
        version: '1.0.0',
        kind: HutatsuPluginKind.extension,
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        entryUrl: 'https://plugins.example.com/ext/entry.json',
        artifactUrl: 'https://cdn.example.com/ext.zip',
        sha256: artifactHash,
        entrySha256: hutatsuPluginSha256Hex(entryBytes),
        nsfw: nsfw,
        minAppVersion: '2.3.0',
      );

  HutatsuPluginGateContext ctx({
    bool identityLoaded = true,
    bool isKids = false,
    bool isIncognito = false,
    bool adultToggle18 = false,
  }) => HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {
      HutatsuPluginCapability.networkFetch,
    },
  );

  HutatsuPluginInstallRequest request() {
    final plugin = manifest();
    final pin = hutatsuPluginSha256Hex(entryBytes);
    return HutatsuPluginInstallRequest(
      manifest: plugin,
      source: HutatsuPluginSource.officialIndex,
      artifactBytes: artifactBytes,
      entryBytes: entryBytes,
      entrySha256Pin: pin,
      consentBinding: HutatsuPluginConsentBinding.fromManifest(
        plugin,
      ),
      approvedEntrySha256: pin,
      consentProfileKey: 'akun:profil1',
      approvedSensitiveCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
    );
  }

  test('manager seam isKids status/uninstall, fondasi utuh', () {
    var seamCalls = 0;
    final manager = HutatsuManagedInstallManager(
      seam: (req) {
        seamCalls++;
        return hutatsuPluginDeclarativeInstallSeam(req);
      },
    );
    final kidsInstall = manager.install(ctx(isKids: true), request());
    expect(
      kidsInstall.decision,
      HutatsuManagedInstallDecision.gateRejected,
    );
    expect(
      kidsInstall.gateResult?.decision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(
      manager.install(ctx(isIncognito: true), request()).decision,
      HutatsuManagedInstallDecision.incognito,
    );
    expect(
      manager
          .install(ctx(identityLoaded: false), request())
          .decision,
      HutatsuManagedInstallDecision.identityNotLoaded,
    );
    expect(seamCalls, 0);
    expect(manager.records, isEmpty);

    expect(
      manager.install(ctx(adultToggle18: true), request()).decision,
      HutatsuManagedInstallDecision.installed,
    );
    expect(
      manager
          .enable(
            ctx(adultToggle18: true),
            'contoh.manager113',
            'akun:profil1',
          )
          .isEnabled,
      isTrue,
    );
    expect(
      manager.status(
        ctx(isKids: true, adultToggle18: true),
        'contoh.manager113',
        'akun:profil1',
      ),
      HutatsuPluginInstallStatus.enabled,
    );
    expect(
      manager.status(
        ctx(isKids: true),
        'contoh.manager113',
        'akun:profil1',
      ),
      HutatsuPluginInstallStatus.enabledButBlocked,
    );
    expect(
      manager.status(
        ctx(identityLoaded: false, adultToggle18: true),
        'contoh.manager113',
        'akun:profil1',
      ),
      HutatsuPluginInstallStatus.notInstalled,
    );
    expect(
      manager.status(
        ctx(isIncognito: true, adultToggle18: true),
        'contoh.manager113',
        'akun:profil1',
      ),
      HutatsuPluginInstallStatus.enabledButBlocked,
    );
    final kidsEnable = manager.enable(
      ctx(isKids: true),
      'contoh.manager113',
      'akun:profil1',
    );
    expect(
      kidsEnable.decision,
      HutatsuPluginEnableDecision.gateRejected,
    );
    expect(
      kidsEnable.gateResult?.decision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(
      manager
          .enable(
            ctx(isIncognito: true),
            'contoh.manager113',
            'akun:profil1',
          )
          .decision,
      HutatsuPluginEnableDecision.incognito,
    );
    expect(
      manager
          .enable(
            ctx(identityLoaded: false),
            'contoh.manager113',
            'akun:profil1',
          )
          .decision,
      HutatsuPluginEnableDecision.identityNotLoaded,
    );
    expect(
      manager.uninstall(ctx(isKids: true), 'contoh.manager113'),
      HutatsuPluginUninstallDecision.uninstalled,
    );
    expect(manager.records, isEmpty);
  });
}
