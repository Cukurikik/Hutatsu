import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus110 RB6: seam sync plugin tidak lagi
// memblokir operasi hanya karena konteks isKids
// (lanjutan seam executor siklus109). Identity/
// incognito/adultToggle18 fail-closed tetap utuh.
// Residual jujur: gate fondasi register + seam
// install/reader masih residual stack.
void main() {
  final hash = hutatsuPluginSha256Hex(
    utf8.encode('artefak-plugin-sync-fixture'),
  );
  final manifest = HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.sync',
    name: 'Contoh Sync',
    version: '1.0.0',
    kind: HutatsuPluginKind.sync,
    capabilities: const [
      HutatsuPluginCapability.trackerSyncProvide,
      HutatsuPluginCapability.backupProvide,
    ],
    entryUrl: 'https://plugins.example.com/sync/entry.json',
    artifactUrl: 'https://cdn.example.com/sync.zip',
    sha256: hash,
    entrySha256: hash,
    nsfw: false,
    minAppVersion: '2.3.0',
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
          HutatsuPluginCapability.trackerSyncProvide,
          HutatsuPluginCapability.backupProvide,
        },
      );
  HutatsuPluginSyncGateResult gate(
    HutatsuPluginGateContext context, {
    HutatsuPluginManifest? plugin,
  }) {
    final m = plugin ?? manifest;
    return hutatsuPluginSyncGate(
      context: context,
      manifest: m,
      operation: HutatsuPluginSyncOperation.trackerPush,
      request: HutatsuPluginSyncRequest(
        schemaVersion: 1,
        operation: HutatsuPluginSyncOperation.trackerPush,
        dataApproved: true,
        items: const [
          HutatsuPluginSyncTrackerItem(
            externalId: 'mal-12345',
            mediaKind: HutatsuPluginSyncMediaKind.anime,
            status: HutatsuPluginSyncTrackerStatus.current,
            progress: 7,
          ),
        ],
      ),
      consentBinding: HutatsuPluginConsentBinding.fromManifest(m),
    );
  }

  test('sync isKids jalan, fondasi utuh', () {
    final kids = gate(ctx(isKids: true));
    expect(kids.isAllowed, isTrue, reason: kids.message);
    expect(
      gate(ctx(isKids: true, isIncognito: true)).decision,
      HutatsuPluginSyncGateDecision.incognito,
    );
    expect(
      gate(ctx(isKids: true, identityLoaded: false)).decision,
      HutatsuPluginSyncGateDecision.identityNotLoaded,
    );
    final nsfw = HutatsuPluginManifest(
      schemaVersion: 1,
      id: manifest.id,
      name: manifest.name,
      version: manifest.version,
      kind: manifest.kind,
      capabilities: manifest.capabilities,
      entryUrl: manifest.entryUrl,
      artifactUrl: manifest.artifactUrl,
      sha256: manifest.sha256,
      entrySha256: manifest.entrySha256,
      nsfw: true,
      minAppVersion: manifest.minAppVersion,
    );
    expect(
      gate(ctx(isKids: true), plugin: nsfw).decision,
      HutatsuPluginSyncGateDecision.nsfwNeedsAdultToggle,
    );
  });
}
