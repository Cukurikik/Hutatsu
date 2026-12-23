import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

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
    approvedSensitiveCapabilities:
        pluginManifest.sensitiveCapabilities.toSet(),
    consentProfileKey: 'akun:profil1',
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
      final kidsInstall = manager.install(
        context(isKids: true),
        request(),
      );
      expect(
        kidsInstall.decision,
        HutatsuManagedInstallDecision.gateRejected,
      );
      expect(
        kidsInstall.gateResult?.decision,
        HutatsuPluginGateDecision.kidsProfile,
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
      // Toggle dimatikan lagi: status terblokir toggle.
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
        HutatsuPluginInstallStatus.enabledButBlocked,
      );
      expect(
        manager.uninstall(context(isKids: true), 'contoh.ekstensi'),
        HutatsuPluginUninstallDecision.uninstalled,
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
      final kidsEnable = manager.enable(
        context(isKids: true),
        'contoh.ekstensi',
        'a:b',
      );
      expect(
        kidsEnable.decision,
        HutatsuPluginEnableDecision.gateRejected,
      );
      expect(
        kidsEnable.gateResult?.decision,
        HutatsuPluginGateDecision.kidsProfile,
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
  _consentInstallManagerMain();
}

const _profileA = 'owner-a:default';
const _profileB = 'owner-b:default';

String _manifestJson({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String version = '1.0.0',
  List<String> capabilities = const [
    'catalogProvide',
    'networkFetch',
  ],
  String? entrySha256,
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'entrySha256': entrySha256 ??
        hutatsuPluginSha256Hex(utf8.encode(_entryJson())),
    'id': id,
    'name': 'Contoh $id',
    'version': version,
    'kind': 'extension',
    'capabilities': capabilities,
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256': hutatsuPluginSha256Hex(
      utf8.encode('artefak-$id-$version'),
    ),
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  });
}

String _entryJson({String runtime = 'declarative'}) {
  return jsonEncode({
    'schemaVersion': 1,
    'runtime': runtime,
    'hooks': {
      'catalogProvide': {
        'endpoint':
            'https://plugins.example.com/catalog'
                '?page={page}',
      },
    },
  });
}

HutatsuInstallCandidate _candidate({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String version = '1.0.0',
  List<String> capabilities = const [
    'catalogProvide',
    'networkFetch',
  ],
  String runtime = 'declarative',
  String? pin,
  List<int>? manifestBytes,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  HutatsuInstallAction action =
      HutatsuInstallAction.install,
  bool enabled = true,
  bool selected = false,
  int? quarantineUntil,
}) {
  final entryBytes = utf8.encode(
    _entryJson(runtime: runtime),
  );
  return HutatsuInstallCandidate(
    manifestBytes: manifestBytes ??
        utf8.encode(
          _manifestJson(
            id: id,
            nsfw: nsfw,
            version: version,
            capabilities: capabilities,
            entrySha256: hutatsuPluginSha256Hex(entryBytes),
          ),
        ),
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: provenance,
    action: action,
    enabledForProfile: enabled,
    communityExplicitlySelected: selected,
    quarantineUntilWallClockMs: quarantineUntil,
  );
}

void _consentInstallManagerMain() {
  late Directory tempDir;
  late Box<String> box;
  String? profileKey = _profileA;
  var isKids = false;
  var isIncognito = false;
  var identityLoaded = true;
  var adultToggle = false;
  var nowMs = 0;
  var consentCalls = 0;
  HutatsuInstallConsentRequest? lastRequest;

  HutatsuPluginGateContext context() {
    return HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: adultToggle,
      currentAppVersion: '2.3.7',
    );
  }

  HutatsuInstalledRecordStore store() {
    return HutatsuInstalledRecordStore(
      box,
      profileKeyProvider: () => profileKey,
    );
  }

  HutatsuInstallManager manager({
    HutatsuInstalledRecordStore? s,
    HutatsuSensitiveConsentSessionStore? sessionStore,
    HutatsuInstallStoreWriter? writer,
  }) {
    final resolvedStore = s ?? store();
    return HutatsuInstallManager(
      writer: writer ??
          HutatsuInstallStoreWriter(
            store: resolvedStore,
            contextProvider: context,
            profileKeyProvider: () => profileKey,
            wallClockMs: () => nowMs,
          ),
      store: resolvedStore,
      sessionStore: sessionStore ??
          HutatsuSensitiveConsentSessionStore(),
      contextProvider: context,
      profileKeyProvider: () => profileKey,
      wallClockMs: () => nowMs,
    );
  }

  // Grant lewat sesi consent nyata: persetujuan per
  // izin sensitif, nol tercentang bawaan.
  HutatsuSensitiveConsentGrant grantFor(
    HutatsuPluginManifest manifest, {
    HutatsuExtensionProvenance provenance =
        HutatsuExtensionProvenance.official,
    int? quarantineUntil,
  }) {
    final session = HutatsuSensitiveConsentSession(
      presentation:
          HutatsuSensitiveConsentPresentation.evaluate(
        manifest: manifest,
        provenance: provenance,
        quarantineUntilWallClockMs: quarantineUntil,
        context: context(),
        profileKey: profileKey,
        nowWallClockMs: nowMs,
      ),
      contextProvider: context,
      profileKeyProvider: () => profileKey,
      wallClockMs: () => nowMs,
    );
    for (final capability
        in manifest.sensitiveCapabilities) {
      expect(
        session.setApproved(capability, true),
        isTrue,
      );
    }
    final grant = session.confirm();
    expect(grant, isNotNull);
    return grant!;
  }

  HutatsuInstallConsentRequester granting({
    void Function()? afterGrant,
  }) {
    return (request) async {
      consentCalls++;
      lastRequest = request;
      final grant = grantFor(
        request.manifest,
        provenance: request.provenance,
        quarantineUntil:
            request.quarantineUntilWallClockMs,
      );
      afterGrant?.call();
      return HutatsuInstallConsentOutcome.granted(grant);
    };
  }

  HutatsuInstallConsentRequester rejecting() {
    return (request) async {
      consentCalls++;
      lastRequest = request;
      return const HutatsuInstallConsentOutcome
          .rejected();
    };
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'hutatsu_install_manager_',
    );
    Hive.init(tempDir.path);
    box = await Hive.openBox<String>(
      'test_install_manager',
    );
    profileKey = _profileA;
    isKids = false;
    isIncognito = false;
    identityLoaded = true;
    adultToggle = false;
    nowMs = DateTime.now().millisecondsSinceEpoch;
    consentCalls = 0;
    lastRequest = null;
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('wiring install manager consent', () {
    test(
        'sensitif resmi wajib consent segar lalu grant '
        'terikat scope+manifest diserahkan penulis',
        () async {
      final s = store();
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final result = await manager(
        s: s,
        sessionStore: sessionStore,
      ).install(
        _candidate(),
        consentRequester: granting(),
      );
      expect(result.isInstalled, isTrue);
      expect(result.consentRequested, isTrue);
      expect(consentCalls, 1);
      expect(lastRequest!.manifest.id, 'contoh.resmi');
      expect(
        lastRequest!.provenance,
        HutatsuExtensionProvenance.official,
      );
      expect(lastRequest!.initiallyConsented, isFalse);
      final entry = s.readEntry('contoh.resmi');
      expect(entry, isNotNull);
      expect(
        entry!.enabledProfileKeys,
        contains(_profileA),
      );
      expect(
        entry.consentBindingsByProfile[_profileA]
            ?.matches(lastRequest!.manifest),
        isTrue,
      );
      expect(sessionStore.length, 1);
      final load = await HutatsuDeclarativeRecordLoader(
        source: s.source,
        contextProvider: context,
      ).load();
      expect(load.records, hasLength(1));
    });

    test(
        'tolak consent = nol install/aktif/grant, '
        'record lama utuh', () async {
      final s = store();
      final m = manager(s: s);
      await m.install(
        _candidate(),
        consentRequester: granting(),
      );
      final before = box.get('contoh.resmi');
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final result = await manager(
        s: s,
        sessionStore: sessionStore,
      ).install(
        _candidate(version: '2.0.0'),
        consentRequester: rejecting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentRejected,
      );
      expect(result.isInstalled, isFalse);
      expect(box.get('contoh.resmi'), before);
      expect(sessionStore.length, 0);
    });

    test(
        'grant memori lama tidak melewati consent '
        'segar', () async {
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final manifest = hutatsuPluginParseManifest(
        _manifestJson(),
      ).manifest!;
      sessionStore.remember(grantFor(manifest));
      final result = await manager(
        sessionStore: sessionStore,
      ).install(
        _candidate(),
        consentRequester: rejecting(),
      );
      expect(consentCalls, 1);
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentRejected,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'requester consent melempar = batal '
        'fail-closed', () async {
      final result = await manager().install(
        _candidate(),
        consentRequester: (request) async {
          consentCalls++;
          throw StateError('layar tertutup');
        },
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'tanpa sensitif tidak dipaksa consent',
        () async {
      final s = store();
      final result = await manager(s: s).install(
        _candidate(
          capabilities: const ['catalogProvide'],
        ),
        consentRequester: rejecting(),
      );
      expect(result.isInstalled, isTrue);
      expect(result.consentRequested, isFalse);
      expect(consentCalls, 0);
      final entry = s.readEntry('contoh.resmi');
      expect(entry!.consentBindingsByProfile, isEmpty);
      expect(
        entry.enabledProfileKeys,
        contains(_profileA),
      );
    });

    test(
        'pin rusak ditolak sebelum parse: consent '
        'tidak diminta', () async {
      final result = await manager().install(
        _candidate(
          pin: hutatsuPluginSha256Hex(
            utf8.encode('lain'),
          ),
        ),
        consentRequester: granting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.rejectedPin,
      );
      expect(consentCalls, 0);
      expect(box.isEmpty, isTrue);
    });

    test(
        'manifest rusak ditolak tanpa consent',
        () async {
      final result = await manager().install(
        _candidate(
          manifestBytes: utf8.encode('{"rusak":true}'),
        ),
        consentRequester: granting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.rejectedManifest,
      );
      expect(consentCalls, 0);
      expect(box.isEmpty, isTrue);
    });

    test(
        'komunitas eksplisit+karantina: consent '
        'menerima provenance+karantina apa adanya, '
        'record tetap belum terverifikasi', () async {
      final s = store();
      final quarantine = nowMs + 3600000;
      final result = await manager(s: s).install(
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: true,
          quarantineUntil: quarantine,
        ),
        consentRequester: granting(),
      );
      expect(result.isInstalled, isTrue);
      expect(
        lastRequest!.provenance,
        HutatsuExtensionProvenance.communityUnverified,
      );
      expect(
        lastRequest!.quarantineUntilWallClockMs,
        quarantine,
      );
      final entry = s.readEntry('contoh.komunitas');
      expect(
        entry!.provenance,
        HutatsuExtensionProvenance.communityUnverified,
      );
      expect(
        entry.communitySelectedProfileKeys,
        contains(_profileA),
      );
      expect(entry.quarantineUntilWallClockMs, quarantine);
    });

    test(
        'komunitas tanpa eksplisit/karantina masa '
        'depan ditolak sebelum consent', () async {
      for (final candidate in [
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          quarantineUntil: nowMs + 3600000,
        ),
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: true,
        ),
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: true,
          quarantineUntil: nowMs - 1,
        ),
        // Resmi membawa pilihan komunitas.
        _candidate(selected: true),
      ]) {
        final result = await manager().install(
          candidate,
          consentRequester: granting(),
        );
        expect(
          result.decision,
          HutatsuInstallManagerDecision
              .rejectedCommunity,
        );
      }
      expect(consentCalls, 0);
      expect(box.isEmpty, isTrue);
    });

    test(
        'karantina kedaluwarsa di tengah consent = '
        'batal, penulis tidak dipanggil', () async {
      final quarantine = nowMs + 3600000;
      final result = await manager().install(
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: true,
          quarantineUntil: quarantine,
        ),
        consentRequester: granting(
          afterGrant: () => nowMs = quarantine + 1,
        ),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'flip profil di tengah consent = batal, '
        'grant scope lama dibersihkan', () async {
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final result = await manager(
        sessionStore: sessionStore,
      ).install(
        _candidate(),
        consentRequester: granting(
          afterGrant: () => profileKey = _profileB,
        ),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
      expect(sessionStore.length, 0);
    });

    test(
        'flip Kids di tengah consent = batal',
        () async {
      final result = await manager().install(
        _candidate(),
        consentRequester: granting(
          afterGrant: () => isKids = true,
        ),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'Kids sejak awal: grant karangan requester '
        'tetap batal', () async {
      isKids = true;
      final manifest = hutatsuPluginParseManifest(
        _manifestJson(),
      ).manifest!;
      final result = await manager().install(
        _candidate(),
        consentRequester: (request) async {
          consentCalls++;
          return HutatsuInstallConsentOutcome.granted(
            HutatsuSensitiveConsentGrant(
              binding:
                  HutatsuPluginConsentBinding.fromManifest(
                manifest,
              ),
              approvedCapabilities:
                  manifest.sensitiveCapabilities,
              profileKey: _profileA,
              sessionOnly: false,
            ),
          );
        },
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'NSFW sensitif: toggle mati membatalkan, '
        'toggle menyala lolos consent', () async {
      final blocked = await manager().install(
        _candidate(nsfw: true),
        consentRequester: (request) async {
          consentCalls++;
          final manifest = request.manifest;
          return HutatsuInstallConsentOutcome.granted(
            HutatsuSensitiveConsentGrant(
              binding:
                  HutatsuPluginConsentBinding.fromManifest(
                manifest,
              ),
              approvedCapabilities:
                  manifest.sensitiveCapabilities,
              profileKey: _profileA,
              sessionOnly: false,
            ),
          );
        },
      );
      expect(
        blocked.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);

      adultToggle = true;
      final flipped = await manager().install(
        _candidate(nsfw: true),
        consentRequester: granting(
          afterGrant: () => adultToggle = false,
        ),
      );
      expect(
        flipped.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);

      adultToggle = true;
      final allowed = await manager().install(
        _candidate(nsfw: true),
        consentRequester: granting(),
      );
      expect(allowed.isInstalled, isTrue);
    });

    test(
        'grant manifest lain / persetujuan parsial '
        'batal', () async {
      final other = hutatsuPluginParseManifest(
        _manifestJson(version: '2.0.0'),
      ).manifest!;
      final wrongManifest = await manager().install(
        _candidate(),
        consentRequester: (request) async {
          consentCalls++;
          return HutatsuInstallConsentOutcome.granted(
            HutatsuSensitiveConsentGrant(
              binding:
                  HutatsuPluginConsentBinding.fromManifest(
                other,
              ),
              approvedCapabilities:
                  other.sensitiveCapabilities,
              profileKey: _profileA,
              sessionOnly: false,
            ),
          );
        },
      );
      expect(
        wrongManifest.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );

      final partial = await manager().install(
        _candidate(),
        consentRequester: (request) async {
          consentCalls++;
          return HutatsuInstallConsentOutcome.granted(
            HutatsuSensitiveConsentGrant(
              binding:
                  HutatsuPluginConsentBinding.fromManifest(
                request.manifest,
              ),
              approvedCapabilities: const {},
              profileKey: _profileA,
              sessionOnly: false,
            ),
          );
        },
      );
      expect(
        partial.decision,
        HutatsuInstallManagerDecision.consentCancelled,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'incognito: grant sesi-saja tidak persist, '
        'nol install', () async {
      isIncognito = true;
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final result = await manager(
        sessionStore: sessionStore,
      ).install(
        _candidate(),
        consentRequester: granting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.blockedGate,
      );
      expect(box.isEmpty, isTrue);
      expect(sessionStore.length, 1);
    });

    test(
        'cabut dari consent: scope tertangkap '
        'nonaktif, nol pasang baru, profil lain utuh',
        () async {
      final s = store();
      final m = manager(s: s);
      await m.install(
        _candidate(),
        consentRequester: granting(),
      );
      profileKey = _profileB;
      await m.install(
        _candidate(),
        consentRequester: granting(),
      );
      profileKey = _profileA;
      final result = await m.install(
        _candidate(),
        consentRequester: (request) async {
          consentCalls++;
          lastRequest = request;
          expect(request.initiallyConsented, isTrue);
          // Flip profil sesudah layar dibuka: cabut
          // tetap scope A yang ditangkap, bukan B.
          profileKey = _profileB;
          expect(await request.onRevoke(), isTrue);
          return const HutatsuInstallConsentOutcome
              .revoked();
        },
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.consentRevoked,
      );
      final entry = s.readEntry('contoh.resmi');
      expect(
        entry!.enabledProfileKeys,
        isNot(contains(_profileA)),
      );
      expect(
        entry.enabledProfileKeys,
        contains(_profileB),
      );
      expect(
        entry.consentBindingsByProfile,
        isNot(contains(_profileA)),
      );
      expect(
        entry.consentBindingsByProfile,
        contains(_profileB),
      );
    });

    test(
        'aktifkan record terpasang sensitif wajib '
        'consent segar; belum terpasang jujur',
        () async {
      final s = store();
      final m = manager(s: s);
      final missing = await m.activateInstalled(
        'contoh.resmi',
        consentRequester: granting(),
      );
      expect(
        missing.decision,
        HutatsuInstallManagerDecision.notInstalled,
      );
      expect(consentCalls, 0);

      await m.install(
        _candidate(enabled: false),
        consentRequester: granting(),
      );
      expect(
        s.readEntry('contoh.resmi')!.enabledProfileKeys,
        isNot(contains(_profileA)),
      );
      final rejected = await m.activateInstalled(
        'contoh.resmi',
        consentRequester: rejecting(),
      );
      expect(
        rejected.decision,
        HutatsuInstallManagerDecision.consentRejected,
      );
      expect(
        s.readEntry('contoh.resmi')!.enabledProfileKeys,
        isNot(contains(_profileA)),
      );
      final activated = await m.activateInstalled(
        'contoh.resmi',
        consentRequester: granting(),
      );
      expect(activated.isInstalled, isTrue);
      expect(
        activated.action,
        HutatsuInstallAction.activate,
      );
      expect(
        s.readEntry('contoh.resmi')!.enabledProfileKeys,
        contains(_profileA),
      );
    });

    test(
        'aktifkan komunitas profil yang belum '
        'memilih eksplisit tidak dipilihkan otomatis',
        () async {
      final m = manager();
      await m.install(
        _candidate(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: true,
          quarantineUntil: nowMs + 3600000,
        ),
        consentRequester: granting(),
      );
      profileKey = _profileB;
      consentCalls = 0;
      final result = await m.activateInstalled(
        'contoh.komunitas',
        consentRequester: granting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.rejectedCommunity,
      );
      expect(consentCalls, 0);
    });

    test(
        'runtime arbitrer sensitif ditolak penulis '
        'sesudah consent, tidak tersimpan', () async {
      for (final runtime in [
        'javascript',
        'dart',
        'native',
        'dex',
      ]) {
        final result = await manager().install(
          _candidate(runtime: runtime),
          consentRequester: granting(),
        );
        expect(
          result.decision,
          HutatsuInstallManagerDecision.rejectedEntry,
          reason: runtime,
        );
      }
      expect(box.isEmpty, isTrue);
    });

    test(
        'flip profil tepat sesudah penulis mengaku '
        'terpasang: purge scope tertangkap, hasil '
        'bukan terpasang', () async {
      final s = store();
      final flippingWriter = _FlipAfterInstallWriter(
        store: s,
        contextProvider: context,
        profileKeyProvider: () => profileKey,
        wallClockMs: () => nowMs,
        onInstalled: () => profileKey = _profileB,
      );
      final result = await manager(
        s: s,
        writer: flippingWriter,
      ).install(
        _candidate(),
        consentRequester: granting(),
      );
      expect(
        result.decision,
        HutatsuInstallManagerDecision.blockedGate,
      );
      expect(result.isInstalled, isFalse);
      final entry = s.readEntry('contoh.resmi');
      expect(
        entry!.enabledProfileKeys,
        isNot(contains(_profileA)),
      );
      expect(
        entry.consentBindingsByProfile,
        isNot(contains(_profileA)),
      );
    });
  });
}

class _FlipAfterInstallWriter
    extends HutatsuInstallStoreWriter {
  _FlipAfterInstallWriter({
    required super.store,
    required super.contextProvider,
    required super.profileKeyProvider,
    required super.wallClockMs,
    required this.onInstalled,
  });

  final void Function() onInstalled;

  @override
  Future<HutatsuInstallWriteResult> install(
    HutatsuInstallWriteRequest request,
  ) async {
    final result = await super.install(request);
    if (result.isInstalled) onInstalled();
    return result;
  }
}
