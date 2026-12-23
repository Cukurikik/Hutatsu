import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.castProvide,
  },
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: adultToggle18,
      currentAppVersion: '2.3.7',
      approvedCapabilities: approved,
    );

void main() {
  test('siklus84 seam cast nol gate Kids, sisa fail-closed utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/cast/hutatsu_plugin_cast_session.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginCastDecision.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final artifactBytes = utf8.encode('artefak-plugin-cast-fixture');
    final entryBytes = utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'id': 'contoh.cast',
      'version': '1.0.0',
      'kind': 'cast',
      'runtime': 'declarative',
      'hooks': ['castProvide'],
      'cast': {
        'targets': [
          {
            'id': 'tv-ruang-tamu',
            'label': 'TV Ruang Tamu',
            'protocol': 'googleCast',
            'maxWidth': 3840,
            'maxHeight': 2160,
            'maxFps': 60,
            'maxBitrateKbps': 50000,
            'containers': ['hls', 'mp4'],
            'subtitleFormats': ['vtt', 'srt'],
            'hdr': true,
          },
        ],
        'defaultTargetId': 'tv-ruang-tamu',
      },
    }));
    final plugin = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.cast',
      name: 'Contoh Cast',
      version: '1.0.0',
      kind: HutatsuPluginKind.cast,
      capabilities: const [HutatsuPluginCapability.castProvide],
      entryUrl: 'https://plugins.example.com/cast/entry.json',
      artifactUrl: 'https://cdn.example.com/cast.zip',
      sha256: hutatsuPluginSha256Hex(artifactBytes),
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    final loaded = hutatsuPluginPrepareExecution(
      ctx(),
      HutatsuPluginExecutionRequest(
        manifest: plugin,
        artifactBytes: artifactBytes,
        entryBytes: entryBytes,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
        enabledForProfile: true,
      ),
      phase: HutatsuPluginExecutionPhase.load,
    );
    expect(loaded.isAllowed, isTrue, reason: loaded.message);
    final plan = loaded.plan!;

    HutatsuPluginCastResult planSession({
      HutatsuPluginGateContext? context,
      bool mediaNsfw = false,
    }) =>
        hutatsuPluginPlanCastSession(
          context: context ?? ctx(),
          plan: plan,
          media: HutatsuPluginCastMedia(
            url: 'https://cdn.example.com/film/master.m3u8',
            container: HutatsuPluginCastContainer.hls,
            title: 'Film Contoh',
            nsfw: mediaNsfw,
            startMs: 60000,
            durationMs: 3600000,
            width: 1920,
            height: 1080,
            fps: 24,
            bitrateKbps: 8000,
          ),
          discovery: const HutatsuPluginCastDiscovery(
            state: HutatsuPluginCastDiscoveryState.connected,
            protocol: HutatsuPluginCastProtocol.googleCast,
            deviceLabel: 'TV Ruang Tamu',
          ),
        );

    // Konteks umur lama tidak lagi memblokir seam ini.
    final allowed = planSession(context: ctx(isKids: true));
    expect(allowed.isAllowed, isTrue, reason: allowed.message);
    expect(allowed.session!.targetId, 'tv-ruang-tamu');

    // Identity/incognito/capability/NSFW tetap fail-closed,
    // termasuk pada konteks umur lama.
    expect(
      planSession(context: ctx(isKids: true, isIncognito: true)).decision,
      HutatsuPluginCastDecision.incognito,
    );
    expect(
      planSession(context: ctx(isKids: true, identityLoaded: false))
          .decision,
      HutatsuPluginCastDecision.identityNotLoaded,
    );
    expect(
      planSession(context: ctx(isKids: true, approved: const {})).decision,
      HutatsuPluginCastDecision.capabilityNotApproved,
    );
    expect(
      planSession(context: ctx(isKids: true), mediaNsfw: true).decision,
      HutatsuPluginCastDecision.mediaNsfwBlocked,
    );
  });
}
