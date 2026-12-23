import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus111 RB6: seam install wiring plugin tidak
// lagi memblokir rencana/presentasi hanya karena
// konteks isKids (lanjutan seam sync siklus110).
// Identity/incognito/adultToggle18 fail-closed
// tetap utuh. Residual jujur: manager install/
// enable + gate fondasi + seam install/reader
// masih residual stack.
void main() {
  final artifactBytes = utf8.encode('artefak-wiring111-fixture');
  final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
  final entryData = utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': 'contoh.wiring111',
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': const ['catalogProvide', 'networkFetch'],
    }),
  );
  final entryHash = hutatsuPluginSha256Hex(entryData);

  HutatsuPluginManifest manifest({bool nsfw = false}) =>
      HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'contoh.wiring111',
        name: 'Contoh Wiring111',
        version: '1.0.0',
        kind: HutatsuPluginKind.extension,
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        entryUrl: 'https://plugins.example.com/ext/entry.json',
        artifactUrl: 'https://cdn.example.com/ext.zip',
        sha256: artifactHash,
        entrySha256: entryHash,
        nsfw: nsfw,
        minAppVersion: '2.3.0',
      );

  HutatsuPluginGateContext ctx({
    bool identityLoaded = true,
    bool isKids = false,
    bool isIncognito = false,
    bool adultToggle18 = false,
  }) =>
      HutatsuPluginGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
        currentAppVersion: '2.3.7',
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
      );

  HutatsuPluginCatalogCandidate candidate({bool nsfw = false}) =>
      HutatsuPluginCatalogCandidate(
        manifest: manifest(nsfw: nsfw),
        source: HutatsuPluginSource.officialIndex,
        entrySha256Pin: entryHash,
      );

  test('install wiring isKids ready, fondasi utuh', () async {
    final wiring = HutatsuPluginInstallWiring(
      manager: HutatsuManagedInstallManager(),
      fetcher: (item) async => HutatsuPluginInstallBytes(
        artifactBytes: artifactBytes,
        entryBytes: entryData,
      ),
    );
    final item = candidate();
    final confirmation =
        HutatsuPluginInstallConfirmation.fromDisplayedCandidate(item);
    expect(
      wiring.plan(
        ctx(isKids: true),
        item,
        confirmation: confirmation,
      ),
      HutatsuPluginInstallPlanDecision.readyOfficialAutomatic,
    );
    expect(
      wiring.presentation(ctx(isKids: true), item).visible,
      isTrue,
    );
    expect(
      wiring.plan(
        ctx(isKids: true, isIncognito: true),
        item,
        confirmation: confirmation,
      ),
      HutatsuPluginInstallPlanDecision.incognito,
    );
    expect(
      wiring.plan(
        ctx(isKids: true, identityLoaded: false),
        item,
        confirmation: confirmation,
      ),
      HutatsuPluginInstallPlanDecision.identityNotLoaded,
    );
    final nsfwItem = candidate(nsfw: true);
    final nsfwConfirmation =
        HutatsuPluginInstallConfirmation.fromDisplayedCandidate(
      nsfwItem,
    );
    expect(
      wiring.plan(
        ctx(isKids: true),
        nsfwItem,
        confirmation: nsfwConfirmation,
      ),
      HutatsuPluginInstallPlanDecision.nsfwNeedsAdultToggle,
    );
    expect(
      wiring.plan(
        ctx(isKids: true, adultToggle18: true),
        nsfwItem,
        confirmation: nsfwConfirmation,
      ),
      HutatsuPluginInstallPlanDecision.readyOfficialAutomatic,
    );
    // Status record NSFW terpasang tidak lagi
    // disembunyikan hanya karena konteks isKids.
    final installed = await wiring.install(
      contextProvider: () => ctx(adultToggle18: true),
      candidate: nsfwItem,
      confirmation: nsfwConfirmation,
    );
    expect(installed.startsDisabled, isTrue);
    expect(
      wiring.statusFor(ctx(isKids: true), nsfwItem.manifest.id, null),
      HutatsuPluginInstallStatus.installedDisabled,
    );
    expect(
      wiring.statusFor(
        ctx(identityLoaded: false),
        nsfwItem.manifest.id,
        null,
      ),
      HutatsuPluginInstallStatus.notInstalled,
    );
  });
}
