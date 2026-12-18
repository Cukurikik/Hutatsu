import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-install-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

List<int> entryBytes({
  String id = 'contoh.ekstensi',
  String version = '1.0.0',
  String kind = 'extension',
  String runtime = 'declarative',
  List<String> hooks = const ['catalogProvide', 'networkFetch'],
  Map<String, Object?> extra = const {},
}) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'version': version,
      'kind': kind,
      'runtime': runtime,
      'hooks': hooks,
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  String version = '1.0.0',
  bool nsfw = false,
  String entryUrl = 'https://plugins.example.com/ext/entry.json',
  String? sha256,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: version,
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: entryUrl,
    artifactUrl: 'https://cdn.example.com/ext.zip',
    sha256: sha256 ?? artifactHash,
    entrySha256: sha256 ?? artifactHash,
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
    HutatsuPluginCapability.networkFetch,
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

HutatsuPluginInstallRequest request({
  HutatsuPluginManifest? plugin,
  List<int>? entry,
  String? pin,
  String? approvedPin,
  bool useApprovedPin = true,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
}) {
  final pluginManifest = plugin ?? manifest();
  final entryData = entry ?? entryBytes(version: pluginManifest.version);
  final pinValue = pin ?? hutatsuPluginSha256Hex(entryData);
  return HutatsuPluginInstallRequest(
    manifest: pluginManifest,
    source: source,
    artifactBytes: artifactBytes,
    entryBytes: entryData,
    entrySha256Pin: pinValue,
    consentBinding: useBinding
        ? (binding ??
              HutatsuPluginConsentBinding.fromManifest(pluginManifest))
        : null,
    approvedEntrySha256: useApprovedPin
        ? (approvedPin ?? pinValue)
        : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

void main() {
  group('install manager 2.1', () {
    test('install sah mulai nonaktif, enable per profil, load seam', () {
      final phases = <HutatsuPluginExecutionPhase>[];
      final manager = HutatsuManagedInstallManager(
        seam: (req) {
          phases.add(req.phase);
          return hutatsuPluginDeclarativeInstallSeam(req);
        },
      );
      final result = manager.install(context(), request());
      expect(result.decision, HutatsuManagedInstallDecision.installed);
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.installedDisabled,
      );
      expect(
        manager
            .prepareLoad(context(), 'contoh.ekstensi', 'akun:profil1')
            .decision,
        HutatsuPluginEnableDecision.notInstalled,
      );
      expect(
        manager.enable(context(), 'contoh.ekstensi', 'akun:profil1').isEnabled,
        isTrue,
      );
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.enabled,
      );
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil2'),
        HutatsuPluginInstallStatus.installedDisabled,
      );
      expect(
        manager
            .prepareLoad(context(), 'contoh.ekstensi', 'akun:profil1')
            .isEnabled,
        isTrue,
      );
      expect(phases, [
        HutatsuPluginExecutionPhase.install,
        HutatsuPluginExecutionPhase.load,
        HutatsuPluginExecutionPhase.load,
      ]);
    });

    test('Kids/incognito/identitas menolak sebelum seam', () {
      var seamCalls = 0;
      final manager = HutatsuManagedInstallManager(
        seam: (req) {
          seamCalls++;
          return hutatsuPluginDeclarativeInstallSeam(req);
        },
      );
      expect(
        manager.install(context(identityLoaded: false), request()).decision,
        HutatsuManagedInstallDecision.identityNotLoaded,
      );
      expect(
        manager.install(context(isKids: true), request()).decision,
        HutatsuManagedInstallDecision.kidsProfile,
      );
      expect(
        manager.install(context(isIncognito: true), request()).decision,
        HutatsuManagedInstallDecision.incognito,
      );
      expect(seamCalls, 0);
      expect(manager.records, isEmpty);
    });

    test('NSFW tanpa toggle 18+ ditolak gate, dengan toggle lolos', () {
      final manager = HutatsuManagedInstallManager();
      final nsfw = manifest(nsfw: true);
      final rejected = manager.install(
        context(),
        request(plugin: nsfw),
      );
      expect(rejected.decision, HutatsuManagedInstallDecision.gateRejected);
      expect(
        rejected.gateResult?.decision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(
        manager
            .install(context(adultToggle18: true), request(plugin: nsfw))
            .isInstalled,
        isTrue,
      );
      // Toggle dimatikan lagi: status terblokir, Kids sembunyi.
      manager.enable(
        context(adultToggle18: true),
        'contoh.ekstensi',
        'akun:profil1',
      );
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.enabledButBlocked,
      );
      expect(
        manager.status(
          context(isKids: true),
          'contoh.ekstensi',
          'akun:profil1',
        ),
        HutatsuPluginInstallStatus.notInstalled,
      );
      expect(
        manager.uninstall(context(isKids: true), 'contoh.ekstensi'),
        HutatsuPluginUninstallDecision.hiddenForKids,
      );
    });

    test('binding/pin persetujuan wajib cocok persis', () {
      final manager = HutatsuManagedInstallManager();
      expect(
        manager.install(context(), request(useBinding: false)).decision,
        HutatsuManagedInstallDecision.consentBindingMissing,
      );
      final other = manifest(version: '1.0.1');
      expect(
        manager
            .install(
              context(),
              request(
                binding: HutatsuPluginConsentBinding.fromManifest(other),
              ),
            )
            .decision,
        HutatsuManagedInstallDecision.consentBindingMismatch,
      );
      expect(
        manager
            .install(context(), request(pin: 'bukan-hash'))
            .decision,
        HutatsuManagedInstallDecision.entryPinMalformed,
      );
      expect(
        manager
            .install(context(), request(useApprovedPin: false))
            .decision,
        HutatsuManagedInstallDecision.entryPinNotApproved,
      );
      expect(
        manager
            .install(
              context(),
              request(approvedPin: 'a' * 64),
            )
            .decision,
        HutatsuManagedInstallDecision.entryPinNotApproved,
      );
      expect(manager.records, isEmpty);
    });

    test('hash entry tidak cocok pin ditolak sebelum seam parse', () {
      var seamCalls = 0;
      final manager = HutatsuManagedInstallManager(
        seam: (req) {
          seamCalls++;
          return hutatsuPluginDeclarativeInstallSeam(req);
        },
      );
      final wrongPin = 'b' * 64;
      final result = manager.install(
        context(),
        request(pin: wrongPin, approvedPin: wrongPin),
      );
      expect(
        result.decision,
        HutatsuManagedInstallDecision.entryHashMismatch,
      );
      expect(seamCalls, 0);
    });

    test('entry non-deklaratif/identitas beda/hooks di luar ditolak seam',
        () {
      final manager = HutatsuManagedInstallManager();
      final js = manager.install(
        context(),
        request(entry: entryBytes(runtime: 'js')),
      );
      expect(js.decision, HutatsuManagedInstallDecision.seamRejected);
      expect(
        js.seamResult?.decision,
        HutatsuPluginSeamDecision.runtimeNotDeclarative,
      );
      final mismatch = manager.install(
        context(),
        request(entry: entryBytes(id: 'lain.ekstensi')),
      );
      expect(
        mismatch.seamResult?.decision,
        HutatsuPluginSeamDecision.identityMismatch,
      );
      final hooks = manager.install(
        context(),
        request(entry: entryBytes(hooks: const ['playbackProvide'])),
      );
      expect(
        hooks.seamResult?.decision,
        HutatsuPluginSeamDecision.hooksNotSubset,
      );
      final credential = manager.install(
        context(),
        request(
          entry: entryBytes(extra: const {'apiKey': 'x'}),
        ),
      );
      expect(
        credential.seamResult?.decision,
        HutatsuPluginSeamDecision.credentialField,
      );
      expect(manager.records, isEmpty);
    });

    test('seam melempar = seamFailed fail-closed, tidak tercatat', () {
      final manager = HutatsuManagedInstallManager(
        seam: (req) => throw StateError('boom'),
      );
      expect(
        manager.install(context(), request()).decision,
        HutatsuManagedInstallDecision.seamFailed,
      );
      expect(manager.records, isEmpty);
    });

    test('install ulang identik idempoten, versi beda/republish ditolak',
        () {
      final manager = HutatsuManagedInstallManager();
      expect(manager.install(context(), request()).isInstalled, isTrue);
      final again = manager.install(context(), request());
      expect(
        again.decision,
        HutatsuManagedInstallDecision.alreadyInstalled,
      );
      expect(manager.records, hasLength(1));
      final newer = manifest(version: '2.0.0');
      expect(
        manager.install(context(), request(plugin: newer)).decision,
        HutatsuManagedInstallDecision.alreadyInstalledDifferentVersion,
      );
      final republish = manifest(
        entryUrl: 'https://plugins.example.com/ext/entry2.json',
      );
      expect(
        manager.install(context(), request(plugin: republish)).decision,
        HutatsuManagedInstallDecision.republishRejected,
      );
      expect(manager.records.single.manifest.version, '1.0.0');
    });

    test('kemampuan sensitif tanpa persetujuan ditolak gate', () {
      final manager = HutatsuManagedInstallManager();
      final result = manager.install(
        context(approved: const {}),
        request(),
      );
      expect(result.decision, HutatsuManagedInstallDecision.gateRejected);
      expect(
        result.gateResult?.decision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
    });

    test('sideload wajib peringatan+consent+hash, enable mengulang gate',
        () {
      final manager = HutatsuManagedInstallManager();
      final bare = manager.install(
        context(),
        request(source: HutatsuPluginSource.manualSideload),
      );
      expect(bare.decision, HutatsuManagedInstallDecision.gateRejected);
      final ok = manager.install(
        context(),
        request(
          source: HutatsuPluginSource.manualSideload,
          warning: true,
          consent: true,
          sideloadHash: artifactHash,
        ),
      );
      expect(ok.isInstalled, isTrue);
      expect(
        manager
            .enable(context(), 'contoh.ekstensi', 'akun:profil1')
            .isEnabled,
        isTrue,
      );
    });

    test('enable menolak konteks terblokir dan kunci profil rusak', () {
      final manager = HutatsuManagedInstallManager();
      manager.install(context(), request());
      expect(
        manager.enable(context(isKids: true), 'contoh.ekstensi', 'a:b').decision,
        HutatsuPluginEnableDecision.kidsProfile,
      );
      expect(
        manager
            .enable(context(isIncognito: true), 'contoh.ekstensi', 'a:b')
            .decision,
        HutatsuPluginEnableDecision.incognito,
      );
      expect(
        manager
            .enable(context(identityLoaded: false), 'contoh.ekstensi', 'a:b')
            .decision,
        HutatsuPluginEnableDecision.identityNotLoaded,
      );
      expect(
        manager.enable(context(), 'contoh.ekstensi', 'kunci rusak!').decision,
        HutatsuPluginEnableDecision.invalidProfileKey,
      );
      expect(
        manager.enable(context(), 'tidak.ada', 'a:b').decision,
        HutatsuPluginEnableDecision.notInstalled,
      );
    });

    test('disable arah aman selalu boleh, uninstall butuh identitas', () {
      final manager = HutatsuManagedInstallManager();
      manager.install(context(), request());
      manager.enable(context(), 'contoh.ekstensi', 'akun:profil1');
      expect(manager.disable('contoh.ekstensi', 'akun:profil1'), isTrue);
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.installedDisabled,
      );
      manager.enable(context(), 'contoh.ekstensi', 'akun:profil1');
      expect(manager.disable('contoh.ekstensi', 'rusak!'), isTrue);
      expect(
        manager.recordFor('contoh.ekstensi')?.enabledProfileKeys,
        isEmpty,
      );
      expect(
        manager.uninstall(
          context(identityLoaded: false),
          'contoh.ekstensi',
        ),
        HutatsuPluginUninstallDecision.identityNotLoaded,
      );
      expect(
        manager.uninstall(context(), 'contoh.ekstensi'),
        HutatsuPluginUninstallDecision.uninstalled,
      );
      expect(manager.records, isEmpty);
    });

    test('state round-trip ketat; rusak/duplikat/kredensial = null', () {
      final manager = HutatsuManagedInstallManager();
      manager.install(context(), request());
      manager.enable(context(), 'contoh.ekstensi', 'akun:profil1');
      final raw = manager.encodeState();
      expect(raw, isNotNull);
      final restored = HutatsuManagedInstallManager.decodeState(raw!);
      expect(restored, isNotNull);
      expect(
        restored!.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.enabled,
      );
      expect(
        restored
            .prepareLoad(context(), 'contoh.ekstensi', 'akun:profil1')
            .isEnabled,
        isTrue,
      );
      final doc = jsonDecode(raw) as Map<String, dynamic>;
      final tampered = jsonDecode(raw) as Map<String, dynamic>;
      ((tampered['records'] as List).single
          as Map<String, dynamic>)['entrySha256'] = 'c' * 64;
      expect(
        HutatsuManagedInstallManager.decodeState(jsonEncode(tampered)),
        isNull,
      );
      final duplicate = jsonDecode(raw) as Map<String, dynamic>;
      (duplicate['records'] as List).add(
        (doc['records'] as List).single,
      );
      expect(
        HutatsuManagedInstallManager.decodeState(jsonEncode(duplicate)),
        isNull,
      );
      final credential = jsonDecode(raw) as Map<String, dynamic>;
      ((credential['records'] as List).single
          as Map<String, dynamic>)['token'] = 'x';
      expect(
        HutatsuManagedInstallManager.decodeState(jsonEncode(credential)),
        isNull,
      );
      expect(
        HutatsuManagedInstallManager.decodeState(
          '{"schemaVersion":1,"schemaVersion":1,"records":[]}',
        ),
        isNull,
      );
      expect(HutatsuManagedInstallManager.decodeState('bukan json'), isNull);
    });

    test('record utak-atik manual tidak lolos enable/status', () {
      final entry = entryBytes();
      final record = HutatsuPluginInstallRecord(
        manifest: manifest(),
        source: HutatsuPluginSource.officialIndex,
        entrySha256: 'd' * 64,
        artifactBytes: artifactBytes,
        entryBytes: entry,
        enabledProfileKeys: const {'akun:profil1'},
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
      );
      final manager = HutatsuManagedInstallManager(records: [record]);
      expect(
        manager.enable(context(), 'contoh.ekstensi', 'akun:profil1').decision,
        HutatsuPluginEnableDecision.recordCorrupt,
      );
      expect(
        manager.status(context(), 'contoh.ekstensi', 'akun:profil1'),
        HutatsuPluginInstallStatus.enabledButBlocked,
      );
    });

    test('entry kosong/raksasa/byte invalid ditolak sebelum gate seam', () {
      final manager = HutatsuManagedInstallManager();
      expect(
        manager.install(context(), request(entry: const [])).decision,
        HutatsuManagedInstallDecision.entryEmpty,
      );
      final huge = List<int>.filled(
        hutatsuManagedInstallEntryMaxBytes + 1,
        0x61,
      );
      expect(
        manager.install(context(), request(entry: huge)).decision,
        HutatsuManagedInstallDecision.entryTooLarge,
      );
      expect(
        manager
            .install(context(), request(entry: const [0, 256], pin: 'e' * 64))
            .decision,
        HutatsuManagedInstallDecision.entryInvalidBytes,
      );
    });

    test('blacklist animeindo.cloud ditolak gate', () {
      final manager = HutatsuManagedInstallManager();
      final blocked = manifest(
        entryUrl: 'https://animeindo.cloud/entry.json',
      );
      final result = manager.install(
        context(),
        request(plugin: blocked),
      );
      expect(result.decision, HutatsuManagedInstallDecision.gateRejected);
      expect(
        result.gateResult?.decision,
        HutatsuPluginGateDecision.blacklistedHost,
      );
    });
  });
}
