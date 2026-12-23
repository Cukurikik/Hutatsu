import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-lifecycle-s99');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

HutatsuPluginManifest manifest(String id, {bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Ekstensi $id',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/$id/entry.json',
    artifactUrl: 'https://cdn.example.com/$id.zip',
    sha256: artifactHash,
    entrySha256: artifactHash,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {
      HutatsuPluginCapability.networkFetch,
    },
  );
}

void installAndEnable(
  HutatsuManagedInstallManager manager,
  String id, {
  bool nsfw = false,
  bool adult = false,
}) {
  final plugin = manifest(id, nsfw: nsfw);
  final entry = utf8.encode(jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'id': id,
    'version': '1.0.0',
    'kind': 'extension',
    'runtime': 'declarative',
    'hooks': ['catalogProvide', 'networkFetch'],
  }));
  final pin = hutatsuPluginSha256Hex(entry);
  final result = manager.install(
    context(adultToggle18: adult),
    HutatsuPluginInstallRequest(
      manifest: plugin,
      source: HutatsuPluginSource.officialIndex,
      artifactBytes: artifactBytes,
      entryBytes: entry,
      entrySha256Pin: pin,
      consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
      approvedEntrySha256: pin,
      sideloadWarningAcknowledged: false,
      sideloadExplicitConsent: false,
      sideloadExpectedSha256: null,
      consentProfileKey: 'profil-a',
      approvedSensitiveCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
    ),
  );
  expect(result.isInstalled, isTrue, reason: '${result.decision}');
  final enabled = manager.enable(
    context(adultToggle18: adult),
    id,
    'profil-a',
  );
  expect(enabled.isEnabled, isTrue, reason: '${enabled.decision}');
}

void main() {
  test('pin99 lifecycle tanpa gate Kids, fail-closed lain utuh', () {
    final source = File(
      'lib/core/hutatsu_plugin/install/'
      'hutatsu_plugin_lifecycle.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);

    final manager = HutatsuManagedInstallManager();
    final store = HutatsuPluginDataStore();
    installAndEnable(manager, 'satu.ekstensi');
    installAndEnable(manager, 'dewasa.ekstensi', nsfw: true, adult: true);
    store.write(
      manager,
      context(adultToggle18: true),
      'dewasa.ekstensi',
      'profil-a',
      'k',
      'v',
    );

    // Konteks umur muat sah: ekspor/impor/deleteKey NSFW.
    final exported = hutatsuPluginExportList(
      manager,
      context(isKids: true, adultToggle18: true),
    );
    expect(exported.isExported, isTrue);
    expect(exported.entryCount, 2);
    final imported = hutatsuPluginImportList(
      HutatsuManagedInstallManager(),
      context(isKids: true, adultToggle18: true),
      exported.document!,
    );
    expect(imported.isPlanned, isTrue);
    expect(
      store.deleteKey(
        manager,
        context(isKids: true),
        'dewasa.ekstensi',
        'profil-a',
        'k',
      ),
      HutatsuPluginDataDecision.ok,
    );

    // adultToggle18 mati: NSFW tetap tersisih/terblokir.
    final noAdult = hutatsuPluginExportList(
      manager,
      context(isKids: true),
    );
    expect(noAdult.entryCount, 1);
    expect(noAdult.excludedNsfwCount, 1);

    // Identity/incognito tetap fail-closed.
    for (final ctx in [
      context(identityLoaded: false),
      context(isIncognito: true),
    ]) {
      expect(hutatsuPluginExportList(manager, ctx).isExported, isFalse);
      expect(
        hutatsuPluginImportList(manager, ctx, exported.document!)
            .isPlanned,
        isFalse,
      );
      expect(store.purgeOrphans(manager, ctx), isNull);
    }

    // Purge yatim konteks umur muat sah.
    store.write(manager, context(), 'satu.ekstensi', 'profil-a', 'k', 'v');
    manager.uninstall(context(), 'satu.ekstensi');
    expect(store.purgeOrphans(manager, context(isKids: true)), 1);
    expect(store.hasDataFor('satu.ekstensi'), isFalse);
  });
}
