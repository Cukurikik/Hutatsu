import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-pencarian-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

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
        HutatsuPluginCapability.searchProvide,
      },
    );

HutatsuSearchPluginRegistry registryWith() {
  final plugin = HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.pencarian',
    name: 'Contoh Pencarian',
    version: '1.2.3',
    kind: HutatsuPluginKind.extension,
    capabilities: const [HutatsuPluginCapability.searchProvide],
    entryUrl: 'https://plugins.example.com/search/entry.json',
    artifactUrl: 'https://cdn.example.com/search.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: false,
    minAppVersion: '2.3.0',
  );
  final registry = HutatsuSearchPluginRegistry();
  final result = registry.register(
    context: ctx(),
    gateRequest: HutatsuPluginGateRequest(
      manifest: plugin,
      action: HutatsuPluginGateAction.activate,
      artifactBytes: fixtureBytes,
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(plugin),
    ),
    presets: [
      HutatsuSearchPluginPreset(
        pluginId: 'contoh.pencarian',
        pluginVersion: '1.2.3',
        presetId: 'aksi-terbaru',
        name: 'Aksi Terbaru',
        genres: const ['Action'],
        sort: HutatsuSearchPluginSort.newest,
        transform: HutatsuSearchPluginQueryTransform(
          ops: const [
            HutatsuSearchPluginQueryOp.collapseWhitespace,
            HutatsuSearchPluginQueryOp.lowercase,
          ],
          synonyms: const {'sf': 'science fiction'},
        ),
      ),
    ],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuSearchApplyResult apply(
  HutatsuSearchPluginRegistry registry,
  HutatsuPluginGateContext context,
) =>
    registry.applyPreset(
      context,
      pluginId: 'contoh.pencarian',
      presetId: 'aksi-terbaru',
      userQuery: '  SF   Movie  ',
    );

void main() {
  test('siklus88 seam search nol gate Kids, sisa fail-closed utuh',
      () {
    final src = File(
      'lib/core/hutatsu_plugin/search/hutatsu_plugin_search.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuSearchApplyBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final registry = registryWith();

    // Konteks umur tidak memblokir daftar maupun penerapan.
    final listed = registry.listPresets(ctx(isKids: true));
    expect(listed.isBlocked, isFalse);
    expect(listed.presets, hasLength(1));
    final applied = apply(registry, ctx(isKids: true));
    expect(applied.isApplied, isTrue);
    expect(applied.query, 'science fiction movie');

    // Incognito + identitas tetap memblokir konteks itu.
    expect(
      apply(registry, ctx(isKids: true, isIncognito: true)).block,
      HutatsuSearchApplyBlock.incognito,
    );
    expect(
      registry
          .listPresets(ctx(isKids: true, isIncognito: true))
          .block,
      HutatsuSearchApplyBlock.incognito,
    );
    expect(
      apply(registry, ctx(isKids: true, identityLoaded: false))
          .block,
      HutatsuSearchApplyBlock.identityNotLoaded,
    );
  });
}
