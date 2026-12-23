import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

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

HutatsuPluginManifest manifest({bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.ownStorage,
    ],
    entryUrl: 'https://plugins.example.com/ext/entry.json',
    artifactUrl: 'https://cdn.example.com/ext.zip',
    sha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
    entrySha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

List<int> entryBytes() => utf8.encode(
      jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'id': 'contoh.ekstensi',
        'version': '1.0.0',
        'kind': 'extension',
        'runtime': 'declarative',
        'hooks': ['catalogProvide', 'networkFetch', 'ownStorage'],
        'provides': {'catalog': true, 'search': false},
      }),
    );

HutatsuPluginSandboxOpenResult open({
  HutatsuPluginGateContext? context,
  bool nsfw = false,
}) {
  final entry = entryBytes();
  return HutatsuPluginSandbox.open(
    context: context ?? ctx(),
    manifest: manifest(nsfw: nsfw),
    entryBytes: entry,
    entrySha256: hutatsuPluginSha256Hex(entry),
    enabledForProfile: true,
  );
}

void main() {
  test('siklus85 seam sandbox nol gate Kids, sisa fail-closed utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/sandbox/hutatsu_plugin_sandbox.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginSandboxOpenDecision.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );
    expect(
      HutatsuPluginSandboxInvokeDecision.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir open maupun invoke.
    final opened = open(context: ctx(isKids: true));
    expect(opened.isOpened, isTrue);
    final session = opened.session!;
    expect(
      session
          .invoke(
            context: ctx(isKids: true),
            hook: HutatsuPluginCapability.catalogProvide,
          )
          .isAllowed,
      isTrue,
    );

    // Incognito tetap memblokir, termasuk konteks umur itu.
    expect(
      open(context: ctx(isKids: true, isIncognito: true)).decision,
      HutatsuPluginSandboxOpenDecision.incognito,
    );
    expect(
      session
          .invoke(
            context: ctx(isKids: true, isIncognito: true),
            hook: HutatsuPluginCapability.catalogProvide,
          )
          .decision,
      HutatsuPluginSandboxInvokeDecision.incognito,
    );

    // Identitas + NSFW adultToggle18 tetap fail-closed.
    expect(
      open(context: ctx(isKids: true, identityLoaded: false)).decision,
      HutatsuPluginSandboxOpenDecision.identityNotLoaded,
    );
    expect(
      open(context: ctx(isKids: true), nsfw: true).decision,
      HutatsuPluginSandboxOpenDecision.nsfwNeedsAdultToggle,
    );
    expect(
      open(
        context: ctx(isKids: true, adultToggle18: true),
        nsfw: true,
      ).isOpened,
      isTrue,
    );
    expect(
      session
          .invoke(
            context: ctx(isKids: true, identityLoaded: false),
            hook: HutatsuPluginCapability.catalogProvide,
          )
          .decision,
      HutatsuPluginSandboxInvokeDecision.identityNotLoaded,
    );
  });
}
