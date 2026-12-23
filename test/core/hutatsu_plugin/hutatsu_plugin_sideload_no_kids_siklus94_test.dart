import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-sideload-fixture');
final entryBytes = utf8.encode(
  jsonEncode({
    'id': 'contoh.player',
    'version': '1.2.3',
    'kind': 'player',
    'runtime': 'declarative',
    'hooks': ['playbackProvide'],
    'provides': {'subtitle': true},
  }),
);

Map<String, dynamic> fileEntry(String path, List<int> bytes) => {
      'path': path,
      'sha256': hutatsuPluginSha256Hex(bytes),
      'base64': base64Encode(bytes),
    };

List<int> bundleBytes({bool nsfw = false}) {
  final manifestRaw = utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'id': 'contoh.player',
      'name': 'Contoh Player',
      'version': '1.2.3',
      'kind': 'player',
      'capabilities': ['playbackProvide', 'networkFetch'],
      'entry': 'https://plugins.example.com/player/entry.json',
      'artifact': 'https://cdn.example.com/player.zip',
      'sha256': hutatsuPluginSha256Hex(artifactBytes),
      'entrySha256': hutatsuPluginSha256Hex(entryBytes),
      'nsfw': nsfw,
      'minAppVersion': '2.3.0',
    }),
  );
  return utf8.encode(
    jsonEncode({
      'bundleVersion': 1,
      'files': [
        fileEntry('manifest.json', manifestRaw),
        fileEntry('artifact.bin', artifactBytes),
        fileEntry('entry.json', entryBytes),
      ],
    }),
  );
}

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

HutatsuPluginSideloadConsent consent(
  HutatsuPluginSideloadPreview preview, {
  bool warning = true,
}) =>
    HutatsuPluginSideloadConsent(
      warningAcknowledged: warning,
      explicitConsent: true,
      expectedArtifactSha256: preview.manifest.sha256,
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(preview.manifest),
    );

void main() {
  test('siklus94 seam sideload nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/sideload/'
      'hutatsu_plugin_sideload.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginSideloadReject.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir inspect bundle sah.
    final inspected = hutatsuPluginSideloadInspect(
      context: ctx(isKids: true),
      fileName: 'contoh.hplugin.json',
      bundleBytes: bundleBytes(),
    );
    expect(inspected.isOk, isTrue, reason: '${inspected.reject}');
    final preview = inspected.preview!;
    expect(preview.manifest.id, 'contoh.player');

    // Incognito/identitas tetap fail-closed pada konteks itu.
    expect(
      hutatsuPluginSideloadInspect(
        context: ctx(isKids: true, isIncognito: true),
        fileName: 'contoh.hplugin.json',
        bundleBytes: bundleBytes(),
      ).reject,
      HutatsuPluginSideloadReject.incognito,
    );
    expect(
      hutatsuPluginSideloadInspect(
        context: ctx(isKids: true, identityLoaded: false),
        fileName: 'contoh.hplugin.json',
        bundleBytes: bundleBytes(),
      ).reject,
      HutatsuPluginSideloadReject.identityNotLoaded,
    );

    // Prepare konteks itu masih gateRejected via gate
    // fondasi bersama (residual stack, tidak disentuh).
    final prepared = hutatsuPluginSideloadPrepare(
      context: ctx(isKids: true),
      preview: preview,
      consent: consent(preview),
    );
    expect(
      prepared.reject,
      HutatsuPluginSideloadReject.gateRejected,
    );
    expect(
      prepared.gateResult!.decision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(
      hutatsuPluginSideloadPrepare(
        context: ctx(isKids: true, isIncognito: true),
        preview: preview,
        consent: consent(preview),
      ).reject,
      HutatsuPluginSideloadReject.incognito,
    );

    // Opt-in/consent + NSFW toggle 18+ tetap fail-closed.
    expect(
      hutatsuPluginSideloadPrepare(
        context: ctx(),
        preview: preview,
        consent: consent(preview, warning: false),
      ).reject,
      HutatsuPluginSideloadReject.gateRejected,
    );
    final nsfwPreview = hutatsuPluginSideloadInspect(
      context: ctx(),
      fileName: 'contoh.hplugin.json',
      bundleBytes: bundleBytes(nsfw: true),
    ).preview!;
    expect(
      hutatsuPluginSideloadPrepare(
        context: ctx(),
        preview: nsfwPreview,
        consent: consent(nsfwPreview),
      ).gateResult!.decision,
      HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
    );
  });
}
