import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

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
      approvedCapabilities: const {},
    );

void main() {
  test('siklus83 seam EQ nol gate Kids, sisa fail-closed utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/player/hutatsu_plugin_eq.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuEqPlanBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final bytes = utf8.encode('artefak-plugin-eq-fixture');
    final hash = hutatsuPluginSha256Hex(bytes);
    final plugin = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.eq',
      name: 'Contoh EQ',
      version: '1.2.3',
      kind: HutatsuPluginKind.player,
      capabilities: const [
        HutatsuPluginCapability.playbackProvide,
      ],
      entryUrl: 'https://plugins.example.com/eq/entry.json',
      artifactUrl: 'https://cdn.example.com/eq.zip',
      sha256: hash,
      entrySha256: hash,
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    final registry = HutatsuEqPluginRegistry();
    final registered = registry.register(
      context: ctx(),
      gateRequest: HutatsuPluginGateRequest(
        manifest: plugin,
        action: HutatsuPluginGateAction.activate,
        artifactBytes: bytes,
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(plugin),
      ),
      presets: [
        HutatsuEqPluginPreset(
          pluginId: 'contoh.eq',
          pluginVersion: '1.2.3',
          presetId: 'dialog-jelas',
          name: 'Dialog Jelas',
          target: HutatsuEqPluginTarget.dialogue,
          bandGainsDb: const [
            -4, -3, -1, 0, 1.5, 3, 3.5, 2.5, 1, 0,
          ],
          preampDb: -2,
          requestsNormalize: false,
          adult: false,
        ),
      ],
    );
    expect(registered.isOk, isTrue, reason: '${registered.reject}');

    // Konteks umur lama tidak lagi memblokir seam ini.
    final listed = registry.listPresets(ctx(isKids: true));
    expect(listed.isBlocked, isFalse);
    expect(listed.presets, hasLength(1));
    final planned = registry.planEq(
      ctx(isKids: true),
      pluginId: 'contoh.eq',
      presetId: 'dialog-jelas',
      optIn: true,
      userEqEnabled: true,
      userMaxGainDb: 12,
      userNormalizeEnabled: false,
    );
    expect(planned.isPlanned, isTrue, reason: '${planned.block}');

    // Identity/incognito/opt-in tetap fail-closed.
    expect(
      registry.listPresets(ctx(isIncognito: true)).block,
      HutatsuEqPlanBlock.incognito,
    );
    expect(
      registry.listPresets(ctx(identityLoaded: false)).block,
      HutatsuEqPlanBlock.identityNotLoaded,
    );
    expect(
      registry
          .planEq(
            ctx(isKids: true),
            pluginId: 'contoh.eq',
            presetId: 'dialog-jelas',
            optIn: false,
            userEqEnabled: true,
            userMaxGainDb: 12,
            userNormalizeEnabled: false,
          )
          .block,
      HutatsuEqPlanBlock.notOptedIn,
    );
  });
}
