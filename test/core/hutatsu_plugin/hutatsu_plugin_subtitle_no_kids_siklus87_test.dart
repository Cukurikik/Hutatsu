import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-subtitle-fixture');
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

HutatsuSubtitlePluginRegistry registryWith() {
  final plugin = HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.subtitle',
    name: 'Contoh Subtitle',
    version: '1.2.3',
    kind: HutatsuPluginKind.player,
    capabilities: const [HutatsuPluginCapability.subtitleProvide],
    entryUrl: 'https://plugins.example.com/subtitle/entry.json',
    artifactUrl: 'https://cdn.example.com/subtitle.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: false,
    minAppVersion: '2.3.0',
  );
  final registry = HutatsuSubtitlePluginRegistry();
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
      HutatsuSubtitlePluginPreset(
        pluginId: 'contoh.subtitle',
        pluginVersion: '1.2.3',
        presetId: 'kuning-besar',
        name: 'Kuning Besar',
        languages: const ['id', 'en'],
        sources: const [
          HutatsuSubtitlePluginSource.embeddedTrack,
          HutatsuSubtitlePluginSource.externalFile,
        ],
        formats: const [
          HutatsuSubtitlePluginFormat.srt,
          HutatsuSubtitlePluginFormat.webVtt,
          HutatsuSubtitlePluginFormat.ass,
        ],
        offsetMs: 250,
      ),
    ],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuSubtitlePlanResult plan(
  HutatsuSubtitlePluginRegistry registry,
  HutatsuPluginGateContext context,
) =>
    registry.planSubtitle(
      context,
      pluginId: 'contoh.subtitle',
      presetId: 'kuning-besar',
      optIn: true,
      requestedLanguage: 'id-ID',
    );

void main() {
  test('siklus87 seam subtitle nol gate Kids, sisa fail-closed utuh',
      () {
    final src = File(
      'lib/core/hutatsu_plugin/player/hutatsu_plugin_subtitle.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuSubtitlePlanBlock.values.map((e) => e.name),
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
      HutatsuSubtitlePlanBlock.incognito,
    );
    expect(
      registry
          .listPresets(ctx(isKids: true, isIncognito: true))
          .block,
      HutatsuSubtitlePlanBlock.incognito,
    );
    expect(
      plan(registry, ctx(isKids: true, identityLoaded: false))
          .block,
      HutatsuSubtitlePlanBlock.identityNotLoaded,
    );
  });
}
