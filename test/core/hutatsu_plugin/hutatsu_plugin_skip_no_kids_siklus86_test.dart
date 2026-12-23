import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-skip-fixture');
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
      approvedCapabilities: const {},
    );

HutatsuSkipPluginRegistry registryWith() {
  final plugin = HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.skip',
    name: 'Contoh Skip',
    version: '1.2.3',
    kind: HutatsuPluginKind.player,
    capabilities: const [HutatsuPluginCapability.playbackProvide],
    entryUrl: 'https://plugins.example.com/skip/entry.json',
    artifactUrl: 'https://cdn.example.com/skip.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: false,
    minAppVersion: '2.3.0',
  );
  final registry = HutatsuSkipPluginRegistry();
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
      HutatsuSkipPluginPreset(
        pluginId: 'contoh.skip',
        pluginVersion: '1.2.3',
        presetId: 'intro-rapi',
        name: 'Intro Rapi',
        kinds: const [HutatsuSkipPluginKind.intro],
        sources: const [HutatsuSkipPluginSource.mediaChapters],
        buttonKinds: const [HutatsuSkipPluginKind.intro],
        autoKinds: const [HutatsuSkipPluginKind.intro],
      ),
    ],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuSkipPlanResult plan(
  HutatsuSkipPluginRegistry registry,
  HutatsuPluginGateContext context,
) =>
    registry.planSkip(
      context,
      pluginId: 'contoh.skip',
      presetId: 'intro-rapi',
      optIn: true,
      durationMs: 1400000,
      positionMs: 70000,
      candidates: const [
        HutatsuSkipPluginCandidate(
          kind: HutatsuSkipPluginKind.intro,
          startMs: 60000,
          endMs: 150000,
          source: HutatsuSkipPluginSource.mediaChapters,
        ),
      ],
      userButtonEnabled: true,
      userAutoKinds: const {},
    );

void main() {
  test('siklus86 seam skip nol gate Kids, sisa fail-closed utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/player/hutatsu_plugin_skip.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuSkipPlanBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final registry = registryWith();

    // Konteks umur tidak memblokir daftar maupun rencana.
    final listed = registry.listPresets(ctx(isKids: true));
    expect(listed.isBlocked, isFalse);
    expect(listed.presets, hasLength(1));
    expect(plan(registry, ctx(isKids: true)).isPlanned, isTrue);

    // Incognito + identitas tetap memblokir konteks itu.
    expect(
      plan(registry, ctx(isKids: true, isIncognito: true)).block,
      HutatsuSkipPlanBlock.incognito,
    );
    expect(
      registry
          .listPresets(ctx(isKids: true, isIncognito: true))
          .block,
      HutatsuSkipPlanBlock.incognito,
    );
    expect(
      plan(registry, ctx(isKids: true, identityLoaded: false))
          .block,
      HutatsuSkipPlanBlock.identityNotLoaded,
    );
  });
}
