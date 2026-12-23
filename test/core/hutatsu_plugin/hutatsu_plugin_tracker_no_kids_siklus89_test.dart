import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-tracker-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: false,
      currentAppVersion: '2.3.7',
      approvedCapabilities: const {
        HutatsuPluginCapability.trackerSyncProvide,
      },
    );

HutatsuTrackerPluginRegistry registryWith() {
  final plugin = HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.tracker',
    name: 'Contoh Tracker',
    version: '1.2.3',
    kind: HutatsuPluginKind.sync,
    capabilities: const [HutatsuPluginCapability.trackerSyncProvide],
    entryUrl: 'https://plugins.example.com/tracker/entry.json',
    artifactUrl: 'https://cdn.example.com/tracker.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: false,
    minAppVersion: '2.3.0',
  );
  final registry = HutatsuTrackerPluginRegistry();
  final result = registry.register(
    context: ctx(),
    gateRequest: HutatsuPluginGateRequest(
      manifest: plugin,
      action: HutatsuPluginGateAction.activate,
      artifactBytes: fixtureBytes,
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(plugin),
    ),
    profiles: [
      HutatsuTrackerPluginProfile(
        pluginId: 'contoh.tracker',
        pluginVersion: '1.2.3',
        profileId: 'anilist-dua-arah',
        name: 'AniList Dua Arah',
        service: HutatsuTrackerPluginService.anilist,
        direction: HutatsuTrackerPluginDirection.bidirectional,
        fields: const [
          HutatsuTrackerPluginField.status,
          HutatsuTrackerPluginField.progress,
        ],
        mediaKinds: const [HutatsuPluginSyncMediaKind.anime],
      ),
    ],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuTrackerPlanResult plan(
  HutatsuTrackerPluginRegistry registry,
  HutatsuPluginGateContext context,
) =>
    registry.planSync(
      context,
      pluginId: 'contoh.tracker',
      profileId: 'anilist-dua-arah',
      optIn: true,
      accountConnected: true,
      local: HutatsuTrackerPluginItemSnapshot(
        externalId: '12345',
        mediaKind: HutatsuPluginSyncMediaKind.anime,
        status: HutatsuPluginSyncTrackerStatus.current,
        progress: 5,
      ),
    );

void main() {
  test('siklus89 seam tracker nol gate Kids, sisa fail-closed utuh',
      () {
    final src = File(
      'lib/core/hutatsu_plugin/tracker/hutatsu_plugin_tracker.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuTrackerPlanBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final registry = registryWith();

    // Konteks umur tidak memblokir daftar maupun rencana.
    final listed = registry.listProfiles(ctx(isKids: true));
    expect(listed.block, isNull);
    expect(listed.profiles, hasLength(1));
    final planned = plan(registry, ctx(isKids: true));
    expect(planned.isPlanned, isTrue);
    expect(planned.plan!.action, HutatsuTrackerPlanAction.push);

    // Incognito + identitas tetap memblokir konteks itu.
    expect(
      plan(registry, ctx(isKids: true, isIncognito: true)).block,
      HutatsuTrackerPlanBlock.incognito,
    );
    expect(
      registry
          .listProfiles(ctx(isKids: true, isIncognito: true))
          .block,
      HutatsuTrackerPlanBlock.incognito,
    );
    expect(
      plan(registry, ctx(isKids: true, identityLoaded: false))
          .block,
      HutatsuTrackerPlanBlock.identityNotLoaded,
    );
  });
}
