import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

const int mib = 1024 * 1024;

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
        HutatsuPluginCapability.downloadPolicyProvide,
      },
    );

final policy = HutatsuDownloadPolicy(
  maxConcurrentDownloads: 2,
  maxConnectionsPerDownload: 4,
  maxQueueItems: 3,
  maxItemBytes: 100 * mib,
  maxTotalQueuedBytes: 250 * mib,
  wifiOnly: true,
  requiresCharging: false,
  allowUnknownSize: false,
  maxRetries: 2,
  retryBackoffSeconds: 30,
  priorityOrder: HutatsuDownloadPriorityOrder.fifo,
);

HutatsuDownloadQueuePlan plan(HutatsuPluginGateContext context) =>
    hutatsuPluginPlanDownloadQueue(
      context,
      policy,
      currentScope: 'akun-a:profil-1',
      items: const [
        HutatsuDownloadQueueItem(
          queueId: 'a',
          ownerScope: 'akun-a:profil-1',
          estimatedBytes: mib,
        ),
      ],
      userLimits: const HutatsuDownloadUserLimits(
        maxConcurrentDownloads: 3,
        maxConnectionsPerDownload: 4,
        wifiOnly: false,
        capBytes: 0,
      ),
      environment: const HutatsuDownloadEnvironment(
        network: HutatsuDownloadNetwork.wifi,
        charging: true,
        availableBytes: 1024 * mib,
      ),
    );

void main() {
  test('siklus91 seam download nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/download/'
      'hutatsu_plugin_download.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuDownloadPlanBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );
    expect(
      HutatsuDownloadPolicyPrepareReject.values
          .map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir planner.
    final planned = plan(ctx(isKids: true));
    expect(planned.isBlocked, isFalse);
    expect(planned.startNow, ['a']);

    // Incognito/identitas tetap fail-closed pada
    // konteks itu, hasil terblokir nol bocoran item.
    final incognito = plan(ctx(isKids: true, isIncognito: true));
    expect(incognito.block, HutatsuDownloadPlanBlock.incognito);
    expect(incognito.startNow, isEmpty);
    expect(incognito.reservedBytes, 0);
    expect(
      plan(ctx(isKids: true, identityLoaded: false)).block,
      HutatsuDownloadPlanBlock.identityNotLoaded,
    );

    // Prepare konteks itu masih gateRejected via gate
    // fondasi bersama (residual stack, tidak disentuh).
    final artifact = utf8.encode('artefak-unduhan-1.0.0');
    final entryBytes = utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'id': 'contoh.unduhan',
      'version': '1.0.0',
      'kind': 'download',
      'runtime': 'declarative',
      'hooks': ['downloadPolicyProvide'],
      'policy': {
        'maxConcurrentDownloads': 2,
        'maxConnectionsPerDownload': 4,
        'maxQueueItems': 3,
        'maxItemBytes': 100 * mib,
        'maxTotalQueuedBytes': 250 * mib,
        'wifiOnly': true,
        'requiresCharging': false,
        'allowUnknownSize': false,
        'maxRetries': 2,
        'retryBackoffSeconds': 30,
        'priorityOrder': 'fifo',
      },
    }));
    final manifest = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.unduhan',
      name: 'Contoh Unduhan',
      version: '1.0.0',
      kind: HutatsuPluginKind.download,
      capabilities: const [
        HutatsuPluginCapability.downloadPolicyProvide,
      ],
      entryUrl: 'https://plugins.example.com/unduhan/entry.json',
      artifactUrl: 'https://cdn.example.com/unduhan.zip',
      sha256: hutatsuPluginSha256Hex(artifact),
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    final prepared = hutatsuPluginPrepareDownloadPolicy(
      ctx(isKids: true),
      manifest,
      phase: HutatsuDownloadPolicyPhase.install,
      artifactBytes: artifact,
      entryBytes: entryBytes,
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(manifest),
    );
    expect(
      prepared.reject,
      HutatsuDownloadPolicyPrepareReject.gateRejected,
    );
    expect(
      prepared.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );
  });
}
