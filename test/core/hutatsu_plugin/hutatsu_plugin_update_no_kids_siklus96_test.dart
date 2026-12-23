import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifactFor(String version) =>
    utf8.encode('artefak-update-$version');

List<int> entryFor(String version) => utf8.encode(
      jsonEncode({
        'id': 'contoh.player',
        'version': version,
        'kind': 'player',
        'runtime': 'declarative',
        'hooks': ['playbackProvide'],
      }),
    );

HutatsuPluginManifest manifestFor(String version, {bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.player',
    name: 'Contoh Player',
    version: version,
    kind: HutatsuPluginKind.player,
    capabilities: const [
      HutatsuPluginCapability.playbackProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/player/entry.json',
    artifactUrl: 'https://cdn.example.com/player.zip',
    sha256: hutatsuPluginSha256Hex(artifactFor(version)),
    entrySha256: hutatsuPluginSha256Hex(entryFor(version)),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginUpdateState stateV1() {
  final entry = entryFor('1.0.0');
  return HutatsuPluginUpdateState(
    current: HutatsuPluginInstalledVersion(
      manifest: manifestFor('1.0.0'),
      artifactBytes: artifactFor('1.0.0'),
      entryBytes: entry,
      entrySha256: hutatsuPluginSha256Hex(entry),
    ),
  );
}

String changelogFor(String version) => jsonEncode({
      'schemaVersion': 1,
      'pluginId': 'contoh.player',
      'entries': [
        {'version': version, 'notes': 'Perbaikan pemutaran.'},
        {'version': '1.0.0', 'notes': 'Rilis awal.'},
      ],
    });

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

HutatsuPluginUpdateResult applyV2(
  HutatsuPluginUpdateState state, {
  HutatsuPluginGateContext? context,
  HutatsuPluginManifest? candidate,
  bool omitBinding = false,
}) {
  final manifest = candidate ?? manifestFor('2.0.0');
  final entry = entryFor(manifest.version);
  return hutatsuPluginApplyUpdate(
    context ?? ctx(),
    state,
    manifest,
    artifactBytes: artifactFor(manifest.version),
    entryBytes: entry,
    entrySha256: hutatsuPluginSha256Hex(entry),
    changelogRaw: changelogFor(manifest.version),
    consentBinding: omitBinding
        ? null
        : HutatsuPluginConsentBinding.fromManifest(manifest),
    source: HutatsuPluginSource.officialIndex,
  );
}

void main() {
  test('siklus96 seam update nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/update/'
      'hutatsu_plugin_update.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginUpdateReject.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir cek versi sah.
    final check = hutatsuPluginCheckUpdate(
      ctx(isKids: true),
      stateV1(),
      manifestFor('2.0.0'),
      changelogRaw: changelogFor('2.0.0'),
    );
    expect(check.isUpdateAvailable, isTrue);
    expect(check.candidateVersion, '2.0.0');

    // Incognito/identitas tetap fail-closed pada konteks itu.
    expect(
      hutatsuPluginCheckUpdate(
        ctx(isKids: true, isIncognito: true),
        stateV1(),
        manifestFor('2.0.0'),
      ).reject,
      HutatsuPluginUpdateReject.incognito,
    );
    expect(
      hutatsuPluginCheckUpdate(
        ctx(isKids: true, identityLoaded: false),
        stateV1(),
        manifestFor('2.0.0'),
      ).reject,
      HutatsuPluginUpdateReject.identityNotLoaded,
    );

    // Apply/rollback konteks itu masih gateRejected via
    // gate fondasi bersama (residual stack, tidak disentuh).
    final state = stateV1();
    final applied = applyV2(state, context: ctx(isKids: true));
    expect(applied.reject, HutatsuPluginUpdateReject.gateRejected);
    expect(
      applied.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(identical(applied.state, state), isTrue);
    final stateV2 = applyV2(stateV1()).state;
    final rolled = hutatsuPluginRollback(
      ctx(isKids: true),
      stateV2,
      consentBinding: HutatsuPluginConsentBinding.fromManifest(
        manifestFor('1.0.0'),
      ),
    );
    expect(rolled.reject, HutatsuPluginUpdateReject.gateRejected);
    expect(
      rolled.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(identical(rolled.state, stateV2), isTrue);

    // Opt-in consent + NSFW toggle 18+ tetap fail-closed.
    expect(
      applyV2(stateV1(), omitBinding: true).reject,
      HutatsuPluginUpdateReject.consentBindingMissing,
    );
    final nsfw = applyV2(
      stateV1(),
      candidate: manifestFor('2.0.0', nsfw: true),
    );
    expect(nsfw.reject, HutatsuPluginUpdateReject.gateRejected);
    expect(
      nsfw.gateDecision,
      HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
    );
    expect(
      applyV2(
        stateV1(),
        context: ctx(adultToggle18: true),
        candidate: manifestFor('2.0.0', nsfw: true),
      ).isOk,
      isTrue,
    );
  });
}
