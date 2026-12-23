import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus106 RB6: seam player plugin tidak lagi
// memblokir dispatch hanya karena konteks isKids.
// Siklus107: seam capability gate dicabut, hook
// player isKids kini benar-benar jalan (calls 1);
// identity/incognito tetap memblokir.
void main() {
  final bytes = utf8.encode('artefak-plugin-player-fixture');
  final hash = hutatsuPluginSha256Hex(bytes);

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

  test('dispatch isKids tidak terblokir seam player', () async {
    final manifest = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.player',
      name: 'Contoh Player',
      version: '1.2.3',
      kind: HutatsuPluginKind.player,
      capabilities: const [
        HutatsuPluginCapability.playbackProvide,
        HutatsuPluginCapability.subtitleProvide,
      ],
      entryUrl: 'https://plugins.example.com/player/entry.json',
      artifactUrl: 'https://cdn.example.com/player.zip',
      sha256: hash,
      entrySha256: hash,
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    var calls = 0;
    final registry = HutatsuPlayerPluginRegistry();
    final registered = registry.register(
      context: ctx(),
      gateRequest: HutatsuPluginGateRequest(
        manifest: manifest,
        action: HutatsuPluginGateAction.activate,
        source: HutatsuPluginSource.officialIndex,
        artifactBytes: bytes,
      ),
      hooks: HutatsuPlayerPluginHooks(
        skipSegments: (_) {
          calls++;
          return HutatsuPlayerSkipResult(const [
            HutatsuPlayerSkipSegment(
              kind: HutatsuPlayerSkipKind.intro,
              startMs: 10000,
              endMs: 70000,
            ),
          ]);
        },
      ),
    );
    expect(registered.isOk, isTrue);
    const request = HutatsuPlayerSkipRequest(
      positionMs: 0,
      durationMs: 1400000,
    );
    final kids = await registry.dispatchSkipSegments(
      ctx(isKids: true),
      request,
    );
    expect(kids.block, isNull);
    expect(kids.isBlocked, isFalse);
    // Siklus107 capability dicabut: hook dipanggil.
    expect(calls, 1);
    expect(kids.contributingPluginIds, ['contoh.player']);
    final incognito = await registry.dispatchSkipSegments(
      ctx(isKids: true, isIncognito: true),
      request,
    );
    expect(incognito.block, HutatsuPlayerDispatchBlock.incognito);
    final noIdentity = await registry.dispatchSkipSegments(
      ctx(isKids: true, identityLoaded: false),
      request,
    );
    expect(
      noIdentity.block,
      HutatsuPlayerDispatchBlock.identityNotLoaded,
    );
    expect(calls, 1);
  });
}
