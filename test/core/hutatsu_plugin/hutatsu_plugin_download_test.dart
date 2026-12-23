import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

const int mib = 1024 * 1024;

List<int> artifact() => utf8.encode('artefak-unduhan-1.0.0');

Map<String, dynamic> policyMap({
  Map<String, dynamic> overrides = const {},
}) {
  return {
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
    ...overrides,
  };
}

List<int> entry({
  String id = 'contoh.unduhan',
  String version = '1.0.0',
  String kind = 'download',
  String runtime = 'declarative',
  List<String> hooks = const ['downloadPolicyProvide'],
  Map<String, dynamic>? policy,
  Map<String, dynamic> extra = const {},
}) {
  return utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'id': id,
      'version': version,
      'kind': kind,
      'runtime': runtime,
      'hooks': hooks,
      'policy': policy ?? policyMap(),
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.download,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.downloadPolicyProvide,
  ],
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.unduhan',
    name: 'Contoh Unduhan',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/unduhan/entry.json',
    artifactUrl: 'https://cdn.example.com/unduhan.zip',
    sha256: hutatsuPluginSha256Hex(artifact()),
    entrySha256: hutatsuPluginSha256Hex(entry()),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.downloadPolicyProvide,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuDownloadPolicyPrepareResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? manifestOverride,
  HutatsuDownloadPolicyPhase phase =
      HutatsuDownloadPolicyPhase.install,
  List<int>? entryBytes,
  String? entrySha256,
  HutatsuPluginConsentBinding? binding,
  bool omitBinding = false,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool enabledForProfile = false,
  bool sideloadWarningAcknowledged = false,
  bool sideloadExplicitConsent = false,
  String? sideloadExpectedSha256,
}) {
  final m = manifestOverride ?? manifest();
  final e = entryBytes ?? entry();
  return hutatsuPluginPrepareDownloadPolicy(
    ctx ?? context(),
    m,
    phase: phase,
    artifactBytes: artifact(),
    entryBytes: e,
    entrySha256: entrySha256 ?? hutatsuPluginSha256Hex(e),
    consentBinding: omitBinding
        ? null
        : binding ?? HutatsuPluginConsentBinding.fromManifest(m),
    source: source,
    enabledForProfile: enabledForProfile,
    sideloadWarningAcknowledged: sideloadWarningAcknowledged,
    sideloadExplicitConsent: sideloadExplicitConsent,
    sideloadExpectedSha256: sideloadExpectedSha256,
  );
}

HutatsuDownloadPolicy policy({
  int maxConcurrentDownloads = 2,
  int maxConnectionsPerDownload = 4,
  int maxQueueItems = 3,
  int maxItemBytes = 100 * mib,
  int maxTotalQueuedBytes = 250 * mib,
  bool wifiOnly = true,
  bool requiresCharging = false,
  bool allowUnknownSize = false,
  int maxRetries = 2,
  int retryBackoffSeconds = 30,
  HutatsuDownloadPriorityOrder priorityOrder =
      HutatsuDownloadPriorityOrder.fifo,
}) {
  return HutatsuDownloadPolicy(
    maxConcurrentDownloads: maxConcurrentDownloads,
    maxConnectionsPerDownload: maxConnectionsPerDownload,
    maxQueueItems: maxQueueItems,
    maxItemBytes: maxItemBytes,
    maxTotalQueuedBytes: maxTotalQueuedBytes,
    wifiOnly: wifiOnly,
    requiresCharging: requiresCharging,
    allowUnknownSize: allowUnknownSize,
    maxRetries: maxRetries,
    retryBackoffSeconds: retryBackoffSeconds,
    priorityOrder: priorityOrder,
  );
}

HutatsuDownloadQueueItem item(
  String queueId,
  int? estimatedBytes, {
  String ownerScope = 'akun-a:profil-1',
}) {
  return HutatsuDownloadQueueItem(
    queueId: queueId,
    ownerScope: ownerScope,
    estimatedBytes: estimatedBytes,
  );
}

HutatsuDownloadQueuePlan plan(
  List<HutatsuDownloadQueueItem> items, {
  HutatsuPluginGateContext? ctx,
  HutatsuDownloadPolicy? policyOverride,
  String currentScope = 'akun-a:profil-1',
  HutatsuDownloadUserLimits userLimits =
      const HutatsuDownloadUserLimits(
    maxConcurrentDownloads: 3,
    maxConnectionsPerDownload: 4,
    wifiOnly: false,
    capBytes: 0,
  ),
  HutatsuDownloadEnvironment environment =
      const HutatsuDownloadEnvironment(
    network: HutatsuDownloadNetwork.wifi,
    charging: true,
    availableBytes: 1024 * mib,
  ),
}) {
  return hutatsuPluginPlanDownloadQueue(
    ctx ?? context(),
    policyOverride ?? policy(),
    currentScope: currentScope,
    items: items,
    userLimits: userLimits,
    environment: environment,
  );
}

void main() {
  group('manifest kind/capability unduhan', () {
    test('downloadPolicyProvide sensitif, hanya kind download',
        () {
      const cap = HutatsuPluginCapability.downloadPolicyProvide;
      expect(cap.isSensitive, isTrue);
      expect(cap.allowedKinds, {HutatsuPluginKind.download});
      expect(
        HutatsuPluginCapability.downloadWrite.allowedKinds,
        isNot(contains(HutatsuPluginKind.download)),
      );
      expect(hutatsuPluginKindFromWire('download'),
          HutatsuPluginKind.download);
      expect(hutatsuPluginCapabilityFromWire('downloadPolicyProvide'),
          cap);
    });

    test('manifest download lolos parser ketat', () {
      final raw = jsonEncode({
        'schemaVersion': 1,
        'id': 'contoh.unduhan',
        'name': 'Contoh Unduhan',
        'version': '1.0.0',
        'kind': 'download',
        'capabilities': ['downloadPolicyProvide'],
        'entry': 'https://plugins.example.com/unduhan/entry.json',
        'artifact': 'https://cdn.example.com/unduhan.zip',
        'sha256': hutatsuPluginSha256Hex(artifact()),
        'entrySha256': hutatsuPluginSha256Hex(entry()),
        'nsfw': false,
        'minAppVersion': '2.3.0',
      });
      final result = hutatsuPluginParseManifest(raw);
      expect(result.isOk, isTrue, reason: '${result.reject}');
      expect(result.manifest!.kind, HutatsuPluginKind.download);
    });

    test('capability kebijakan di kind lain ditolak struktur', () {
      final wrong = manifest(
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.downloadPolicyProvide,
        ],
      );
      expect(
        hutatsuPluginValidateManifestStructure(wrong),
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
    });
  });

  group('prepare kebijakan', () {
    test('install sah menghasilkan rencana terverifikasi', () {
      final result = prepare();
      expect(result.isOk, isTrue, reason: '${result.reject}');
      expect(result.plan!.pluginId, 'contoh.unduhan');
      expect(result.plan!.policy.maxConcurrentDownloads, 2);
      expect(result.plan!.policy.wifiOnly, isTrue);
    });

    test('load wajib enabledForProfile', () {
      final denied = prepare(phase: HutatsuDownloadPolicyPhase.load);
      expect(
        denied.reject,
        HutatsuDownloadPolicyPrepareReject.notEnabledForProfile,
      );
      final allowed = prepare(
        phase: HutatsuDownloadPolicyPhase.load,
        enabledForProfile: true,
      );
      expect(allowed.isOk, isTrue, reason: '${allowed.reject}');
    });

    test('incognito/belum termuat sebelum parse, '
        'konteks umur ke gate fondasi', () {
      for (final ctx in [
        context(identityLoaded: false),
        context(isIncognito: true),
      ]) {
        // Entry rusak pun tidak ditafsirkan: alasan
        // konteks menang atas entryInvalid.
        final result = prepare(
          ctx: ctx,
          entryBytes: utf8.encode('bukan json'),
        );
        expect(result.isOk, isFalse);
        expect(
          result.reject,
          isNot(HutatsuDownloadPolicyPrepareReject.entryInvalid),
        );
      }
    });

    test('konteks umur prepare ditolak gate fondasi saja', () {
      final result = prepare(ctx: context(isKids: true));
      expect(result.isOk, isFalse);
      expect(
        result.reject,
        HutatsuDownloadPolicyPrepareReject.gateRejected,
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.kidsProfile,
      );
    });

    test('pin entry salah/rusak ditolak sebelum parse', () {
      final wrongPin = prepare(entrySha256: 'a' * 64);
      expect(
        wrongPin.reject,
        HutatsuDownloadPolicyPrepareReject.entryPinMismatch,
      );
      final badPin = prepare(entrySha256: 'xyz');
      expect(
        badPin.reject,
        HutatsuDownloadPolicyPrepareReject.entryPinMalformed,
      );
    });

    test('binding wajib dan cocok manifest persis', () {
      expect(
        prepare(omitBinding: true).reject,
        HutatsuDownloadPolicyPrepareReject.consentBindingMissing,
      );
      final other = HutatsuPluginConsentBinding.fromManifest(
        manifest(nsfw: true),
      );
      expect(
        prepare(binding: other).reject,
        HutatsuDownloadPolicyPrepareReject.consentBindingMismatch,
      );
    });

    test('kemampuan sensitif belum disetujui ditolak gate', () {
      final result = prepare(ctx: context(approved: const {}));
      expect(
        result.reject,
        HutatsuDownloadPolicyPrepareReject.gateRejected,
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
    });

    test('kind/capability salah ditolak', () {
      expect(
        prepare(
          manifestOverride: manifest(
            kind: HutatsuPluginKind.player,
            capabilities: const [
              HutatsuPluginCapability.playbackProvide,
            ],
          ),
        ).reject,
        HutatsuDownloadPolicyPrepareReject.notDownloadKind,
      );
      expect(
        prepare(
          manifestOverride: manifest(
            capabilities: const [
              HutatsuPluginCapability.ownStorage,
            ],
          ),
        ).reject,
        HutatsuDownloadPolicyPrepareReject.capabilityMissing,
      );
    });

    test('sideload mengulang gate penuh di load', () {
      final denied = prepare(
        phase: HutatsuDownloadPolicyPhase.load,
        enabledForProfile: true,
        source: HutatsuPluginSource.manualSideload,
      );
      expect(
        denied.reject,
        HutatsuDownloadPolicyPrepareReject.gateRejected,
      );
      final allowed = prepare(
        phase: HutatsuDownloadPolicyPhase.load,
        enabledForProfile: true,
        source: HutatsuPluginSource.manualSideload,
        sideloadWarningAcknowledged: true,
        sideloadExplicitConsent: true,
        sideloadExpectedSha256:
            hutatsuPluginSha256Hex(artifact()),
      );
      expect(allowed.isOk, isTrue, reason: '${allowed.reject}');
    });

    test('NSFW tanpa toggle 18+ ditolak gate', () {
      final result = prepare(manifestOverride: manifest(nsfw: true));
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
    });
  });

  group('parse entry ketat', () {
    HutatsuDownloadPolicyReject? rejectOf(List<int> bytes) =>
        hutatsuPluginParseDownloadPolicyEntry(bytes, manifest())
            .reject;

    test('runtime non-deklaratif ditolak', () {
      expect(rejectOf(entry(runtime: 'dart')),
          HutatsuDownloadPolicyReject.badRuntime);
      expect(rejectOf(entry(runtime: 'js')),
          HutatsuDownloadPolicyReject.badRuntime);
    });

    test('identitas entry beda manifest ditolak', () {
      expect(rejectOf(entry(id: 'contoh.lain')),
          HutatsuDownloadPolicyReject.identityMismatch);
      expect(rejectOf(entry(version: '2.0.0')),
          HutatsuDownloadPolicyReject.identityMismatch);
      expect(rejectOf(entry(kind: 'player')),
          HutatsuDownloadPolicyReject.identityMismatch);
    });

    test('hooks tanpa kebijakan / di luar manifest ditolak', () {
      expect(rejectOf(entry(hooks: const [])),
          HutatsuDownloadPolicyReject.badHooks);
      expect(rejectOf(entry(hooks: const ['networkFetch'])),
          HutatsuDownloadPolicyReject.badHooks);
      expect(
        rejectOf(entry(hooks: const [
          'downloadPolicyProvide',
          'downloadPolicyProvide',
        ])),
        HutatsuDownloadPolicyReject.badHooks,
      );
    });

    test('field asing/kredensial/kunci ganda ditolak', () {
      expect(rejectOf(entry(extra: {'url': 'https://x.example'})),
          HutatsuDownloadPolicyReject.unknownField);
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {'apiToken': 'rahasia'}),
        )),
        HutatsuDownloadPolicyReject.credentialField,
      );
      final dup = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(rejectOf(dup), HutatsuDownloadPolicyReject.duplicateKey);
    });

    test('field kebijakan kurang / tipe longgar ditolak', () {
      final missing = policyMap()..remove('wifiOnly');
      expect(rejectOf(entry(policy: missing)),
          HutatsuDownloadPolicyReject.missingField);
      expect(
        rejectOf(entry(
          policy: policyMap(
            overrides: {'maxConcurrentDownloads': 2.0},
          ),
        )),
        HutatsuDownloadPolicyReject.badPolicy,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {'wifiOnly': 'ya'}),
        )),
        HutatsuDownloadPolicyReject.badPolicy,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {'priorityOrder': 'acak'}),
        )),
        HutatsuDownloadPolicyReject.badPolicy,
      );
    });

    test('di luar rentang dan tidak koheren ditolak', () {
      expect(
        rejectOf(entry(
          policy: policyMap(
            overrides: {'maxConcurrentDownloads': 11},
          ),
        )),
        HutatsuDownloadPolicyReject.outOfRange,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(
            overrides: {'maxConnectionsPerDownload': 0},
          ),
        )),
        HutatsuDownloadPolicyReject.outOfRange,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {'maxRetries': 6}),
        )),
        HutatsuDownloadPolicyReject.outOfRange,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {
            'maxRetries': 0,
            'retryBackoffSeconds': 30,
          }),
        )),
        HutatsuDownloadPolicyReject.incoherent,
      );
      expect(
        rejectOf(entry(
          policy: policyMap(overrides: {
            'maxTotalQueuedBytes': 50 * mib,
          }),
        )),
        HutatsuDownloadPolicyReject.incoherent,
      );
    });

    test('entry terlalu besar / byte invalid ditolak', () {
      expect(
        rejectOf(List.filled(
          hutatsuDownloadPolicyEntryMaxBytes + 1,
          0x20,
        )),
        HutatsuDownloadPolicyReject.tooLarge,
      );
      expect(rejectOf([0xff, 0xfe]),
          HutatsuDownloadPolicyReject.invalidBytes);
      expect(rejectOf([256]),
          HutatsuDownloadPolicyReject.invalidBytes);
    });
  });

  group('planner antrean/budget', () {
    test('konkurensi + antrean + budget dasar', () {
      final result = plan([
        item('a', 100 * mib),
        item('b', 100 * mib),
        item('c', 100 * mib),
      ]);
      expect(result.isBlocked, isFalse);
      expect(result.startNow, ['a', 'b']);
      expect(result.queued, isEmpty);
      expect(result.reservedBytes, 200 * mib);
      expect(result.deferred.single.queueId, 'c');
      expect(
        result.deferred.single.reason,
        HutatsuDownloadDeferReason.overTotalBudget,
      );
    });

    test('plugin hanya memperketat batas pengguna', () {
      final result = plan(
        [item('a', 10 * mib), item('b', 10 * mib)],
        policyOverride: policy(
          maxConcurrentDownloads: 10,
          maxConnectionsPerDownload: 8,
          wifiOnly: false,
        ),
        userLimits: const HutatsuDownloadUserLimits(
          maxConcurrentDownloads: 1,
          maxConnectionsPerDownload: 2,
          wifiOnly: true,
          capBytes: 15 * mib,
        ),
        environment: const HutatsuDownloadEnvironment(
          network: HutatsuDownloadNetwork.metered,
          charging: true,
          availableBytes: 1024 * mib,
        ),
      );
      expect(result.effectiveConcurrent, 1);
      expect(result.effectiveConnections, 2);
      expect(result.effectiveWifiOnly, isTrue);
      expect(result.effectiveBudgetBytes, 15 * mib);
      expect(result.startNow, isEmpty);
      expect(
        result.deferred.map((d) => d.reason),
        everyElement(HutatsuDownloadDeferReason.wifiOnly),
      );
    });

    test('ruang host membatasi budget efektif', () {
      final result = plan(
        [item('a', 100 * mib)],
        environment: const HutatsuDownloadEnvironment(
          network: HutatsuDownloadNetwork.wifi,
          charging: true,
          availableBytes: 50 * mib,
        ),
      );
      expect(result.effectiveBudgetBytes, 50 * mib);
      expect(result.startNow, isEmpty);
      expect(
        result.deferred.single.reason,
        HutatsuDownloadDeferReason.overTotalBudget,
      );
    });

    test('item melebihi budget per item ditunda permanen', () {
      final result = plan([
        item('besar', 101 * mib),
        item('kecil', 10 * mib),
      ]);
      expect(result.startNow, ['kecil']);
      expect(
        result.deferred.single.reason,
        HutatsuDownloadDeferReason.overItemBudget,
      );
    });

    test('ukuran tak dikenal: ditolak / cadangan terburuk', () {
      final denied = plan([item('a', null)]);
      expect(
        denied.deferred.single.reason,
        HutatsuDownloadDeferReason.unknownSizeNotAllowed,
      );
      final allowed = plan(
        [item('a', null), item('b', null), item('c', null)],
        policyOverride: policy(allowUnknownSize: true),
      );
      // Tiap item tak dikenal mencadangkan 100 MiB:
      // dua muat di budget 250 MiB, ketiga tidak.
      expect(allowed.startNow, ['a', 'b']);
      expect(allowed.reservedBytes, 200 * mib);
      expect(
        allowed.deferred.single.reason,
        HutatsuDownloadDeferReason.overTotalBudget,
      );
    });

    test('antrean penuh dan urutan prioritas', () {
      final full = plan(
        [
          item('a', 10 * mib),
          item('b', 10 * mib),
          item('c', 10 * mib),
        ],
        policyOverride: policy(maxQueueItems: 2),
      );
      expect(full.startNow, ['a', 'b']);
      expect(
        full.deferred.single.reason,
        HutatsuDownloadDeferReason.queueFull,
      );

      final smallest = plan(
        [
          item('besar', 90 * mib),
          item('kecil', 10 * mib),
          item('sedang', 50 * mib),
        ],
        policyOverride: policy(
          priorityOrder: HutatsuDownloadPriorityOrder.smallestFirst,
          maxConcurrentDownloads: 1,
        ),
      );
      expect(smallest.startNow, ['kecil']);
      expect(smallest.queued, ['sedang', 'besar']);
    });

    test('lingkungan: offline / wifi / charging', () {
      HutatsuDownloadDeferReason reasonFor(
        HutatsuDownloadEnvironment env, {
        HutatsuDownloadPolicy? p,
      }) {
        return plan([item('a', 10 * mib)],
                policyOverride: p, environment: env)
            .deferred
            .single
            .reason;
      }

      expect(
        reasonFor(const HutatsuDownloadEnvironment(
          network: HutatsuDownloadNetwork.offline,
          charging: true,
          availableBytes: 1024 * mib,
        )),
        HutatsuDownloadDeferReason.offline,
      );
      expect(
        reasonFor(const HutatsuDownloadEnvironment(
          network: HutatsuDownloadNetwork.metered,
          charging: true,
          availableBytes: 1024 * mib,
        )),
        HutatsuDownloadDeferReason.wifiOnly,
      );
      expect(
        reasonFor(
          const HutatsuDownloadEnvironment(
            network: HutatsuDownloadNetwork.wifi,
            charging: false,
            availableBytes: 1024 * mib,
          ),
          p: policy(requiresCharging: true),
        ),
        HutatsuDownloadDeferReason.chargingRequired,
      );
    });

    test('scope lain tidak terlihat sama sekali', () {
      final result = plan([
        item('milik-sendiri', 10 * mib),
        item('milik-lain', 10 * mib, ownerScope: 'akun-b:profil-9'),
        item('juga-lain', null, ownerScope: 'akun-a:profil-2'),
      ]);
      expect(result.startNow, ['milik-sendiri']);
      expect(result.queued, isEmpty);
      expect(result.deferred, isEmpty);
      expect(result.reservedBytes, 10 * mib);
    });

    test('duplikat dan item tidak sah ditunda, bukan crash', () {
      final result = plan([
        item('a', 10 * mib),
        item('a', 10 * mib),
        item('b', 0),
        item('c', -5),
        item('id jelek!', 10 * mib),
      ]);
      expect(result.startNow, ['a']);
      expect(result.reservedBytes, 10 * mib);
      expect(
        result.deferred.map((d) => d.reason),
        [
          HutatsuDownloadDeferReason.duplicateQueueId,
          HutatsuDownloadDeferReason.invalidItem,
          HutatsuDownloadDeferReason.invalidItem,
          HutatsuDownloadDeferReason.invalidItem,
        ],
      );
    });

    test('konteks dan masukan rusak fail-closed', () {
      final open =
          plan([item('a', mib)], ctx: context(isKids: true));
      expect(open.isBlocked, isFalse);
      expect(open.startNow, ['a']);
      expect(
          plan([item('a', mib)],
                  ctx: context(isKids: true, isIncognito: true))
              .block,
          HutatsuDownloadPlanBlock.incognito);
      expect(
          plan([item('a', mib)], ctx: context(isIncognito: true))
              .block,
          HutatsuDownloadPlanBlock.incognito);
      expect(
          plan([item('a', mib)],
                  ctx: context(identityLoaded: false))
              .block,
          HutatsuDownloadPlanBlock.identityNotLoaded);
      expect(plan([item('a', mib)], currentScope: '').block,
          HutatsuDownloadPlanBlock.invalidScope);
      expect(
        plan([item('a', mib)],
                policyOverride:
                    policy(maxConcurrentDownloads: 99))
            .block,
        HutatsuDownloadPlanBlock.invalidPolicy,
      );
      expect(
        plan([item('a', mib)],
                userLimits: const HutatsuDownloadUserLimits(
                  maxConcurrentDownloads: 0,
                  maxConnectionsPerDownload: 4,
                  wifiOnly: false,
                  capBytes: 0,
                ))
            .block,
        HutatsuDownloadPlanBlock.invalidUserLimits,
      );
      expect(
        plan([item('a', mib)],
                environment: const HutatsuDownloadEnvironment(
                  network: HutatsuDownloadNetwork.wifi,
                  charging: true,
                  availableBytes: -1,
                ))
            .block,
        HutatsuDownloadPlanBlock.invalidEnvironment,
      );
      // Hasil terblokir tidak membocorkan item apa pun.
      final blocked = plan([item('a', mib)],
          ctx: context(isKids: true, isIncognito: true));
      expect(blocked.startNow, isEmpty);
      expect(blocked.deferred, isEmpty);
      expect(blocked.reservedBytes, 0);
    });
  });

  group('probe adversarial', () {
    test('skema/tipe menyamar ditolak', () {
      final boolSchema = utf8.encode(jsonEncode({
        'schemaVersion': true,
        'id': 'contoh.unduhan',
        'version': '1.0.0',
        'kind': 'download',
        'runtime': 'declarative',
        'hooks': ['downloadPolicyProvide'],
        'policy': policyMap(),
      }));
      expect(
        hutatsuPluginParseDownloadPolicyEntry(boolSchema, manifest())
            .reject,
        HutatsuDownloadPolicyReject.badSchemaVersion,
      );
      expect(
        hutatsuPluginParseDownloadPolicyEntry(
          entry(policy: policyMap(overrides: {'wifiOnly': 1})),
          manifest(),
        ).reject,
        HutatsuDownloadPolicyReject.badPolicy,
      );
      expect(
        hutatsuPluginParseDownloadPolicyEntry(
          entry(policy: policyMap(overrides: {
            'maxItemBytes': hutatsuDownloadPolicyMaxItemBytesCap + 1,
            'maxTotalQueuedBytes':
                hutatsuDownloadPolicyMaxTotalBytesCap,
          })),
          manifest(),
        ).reject,
        HutatsuDownloadPolicyReject.outOfRange,
      );
      expect(
        hutatsuPluginParseDownloadPolicyEntry(
          entry(policy: policyMap(overrides: {
            'retryBackoffSeconds': 4,
          })),
          manifest(),
        ).reject,
        HutatsuDownloadPolicyReject.outOfRange,
      );
    });

    test('prepare: artefak beda hash dan entry kosong', () {
      final m = manifest();
      final e = entry();
      final badArtifact = hutatsuPluginPrepareDownloadPolicy(
        context(),
        m,
        phase: HutatsuDownloadPolicyPhase.install,
        artifactBytes: utf8.encode('artefak-lain'),
        entryBytes: e,
        entrySha256: hutatsuPluginSha256Hex(e),
        consentBinding: HutatsuPluginConsentBinding.fromManifest(m),
      );
      expect(badArtifact.gateDecision,
          HutatsuPluginGateDecision.hashMismatch);
      expect(prepare(entryBytes: const []).reject,
          HutatsuDownloadPolicyPrepareReject.entryEmpty);
      // Byte entry berubah sesudah install: pin lama
      // tidak cocok di load.
      final changed = entry(
        policy: policyMap(overrides: {'maxConcurrentDownloads': 10}),
      );
      final loadChanged = prepare(
        phase: HutatsuDownloadPolicyPhase.load,
        enabledForProfile: true,
        entryBytes: changed,
        entrySha256: hutatsuPluginSha256Hex(entry()),
      );
      expect(loadChanged.reject,
          HutatsuDownloadPolicyPrepareReject.entryPinMismatch);
    });

    test('planner: greedy kecil muat sesudah besar tertunda', () {
      final result = plan([
        item('a', 100 * mib),
        item('b', 100 * mib),
        item('c', 60 * mib),
        item('d', 40 * mib),
      ]);
      // a+b=200, c tidak muat (260>250), d muat (240).
      expect(result.startNow, ['a', 'b']);
      expect(result.queued, ['d']);
      expect(result.reservedBytes, 240 * mib);
      expect(result.deferred.single.queueId, 'c');
    });

    test('planner: id sama scope lain tidak memblokir', () {
      final result = plan([
        item('a', 10 * mib, ownerScope: 'akun-b:profil-9'),
        item('a', 10 * mib),
        item('id jelek!', 10 * mib, ownerScope: 'akun-b:profil-9'),
      ]);
      expect(result.startNow, ['a']);
      expect(result.deferred, isEmpty);
    });

    test('planner: largestFirst dan ruang nol', () {
      final largest = plan(
        [item('kecil', 10 * mib), item('besar', 90 * mib)],
        policyOverride: policy(
          priorityOrder: HutatsuDownloadPriorityOrder.largestFirst,
          maxConcurrentDownloads: 1,
        ),
      );
      expect(largest.startNow, ['besar']);
      expect(largest.queued, ['kecil']);
      final noRoom = plan(
        [item('a', mib)],
        environment: const HutatsuDownloadEnvironment(
          network: HutatsuDownloadNetwork.wifi,
          charging: true,
          availableBytes: 0,
        ),
      );
      expect(noRoom.effectiveBudgetBytes, 0);
      expect(noRoom.startNow, isEmpty);
      expect(noRoom.deferred.single.reason,
          HutatsuDownloadDeferReason.overTotalBudget);
    });
  });
}
