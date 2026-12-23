import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus107 RB6: seam capability gate plugin tidak
// lagi memblokir hook hanya karena konteks isKids
// (lanjutan seam player siklus106: hook player kini
// benar-benar bisa jalan). Identity/incognito/
// adultToggle18 fail-closed tetap utuh. Residual
// jujur: seam metadata/sync/install/executor/reader
// dan gate fondasi bersama masih residual stack.
void main() {
  final bytes = utf8.encode('artefak-capability-fixture');
  final hash = hutatsuPluginSha256Hex(bytes);
  final entryPin = hutatsuPluginSha256Hex(
    utf8.encode('entry-capability-fixture'),
  );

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
          HutatsuPluginCapability.networkFetch,
        },
      );

  HutatsuPluginCapabilityGateRequest req({bool nsfw = false}) {
    final manifest = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.ekstensi',
      name: 'Contoh Ekstensi',
      version: '1.2.3',
      kind: HutatsuPluginKind.extension,
      capabilities: const [
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.networkFetch,
      ],
      entryUrl: 'https://plugins.example.com/entry.json',
      artifactUrl: 'https://cdn.example.com/plugin.zip',
      sha256: hash,
      entrySha256: entryPin,
      nsfw: nsfw,
      minAppVersion: '2.3.0',
    );
    return HutatsuPluginCapabilityGateRequest(
      manifest: manifest,
      hook: HutatsuPluginCapability.searchProvide,
      declaredEntryHooks: manifest.capabilities.toSet(),
      enabledForProfile: true,
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(manifest),
      entrySha256Pin: entryPin,
      entrySha256Actual: entryPin,
      requireEntryPin: true,
      contentIsAdult: false,
      companionHooks: const {
        HutatsuPluginCapability.networkFetch,
      },
      approvalScope: HutatsuPluginApprovalScope.perHook,
    );
  }

  test('hook isKids tidak terblokir seam capability', () {
    final kids = hutatsuPluginCapabilityGate(
      ctx(isKids: true),
      req(),
    );
    expect(kids.isAllowed, isTrue);
    expect(
      kids.decision,
      HutatsuPluginCapabilityGateDecision.allowed,
    );
    expect(
      hutatsuPluginCapabilityGate(
        ctx(isKids: true, isIncognito: true),
        req(),
      ).decision,
      HutatsuPluginCapabilityGateDecision.incognito,
    );
    expect(
      hutatsuPluginCapabilityGate(
        ctx(isKids: true, identityLoaded: false),
        req(),
      ).decision,
      HutatsuPluginCapabilityGateDecision.identityNotLoaded,
    );
    // adultToggle18 fondasi utuh: NSFW tanpa toggle
    // tetap ditahan walau konteks isKids.
    expect(
      hutatsuPluginCapabilityGate(
        ctx(isKids: true),
        req(nsfw: true),
      ).decision,
      HutatsuPluginCapabilityGateDecision.nsfwNeedsAdultToggle,
    );
  });
}
