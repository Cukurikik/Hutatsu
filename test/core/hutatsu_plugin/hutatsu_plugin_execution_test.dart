import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-eksekusi-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
const otherHash =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

Map<String, dynamic> entryJson({
  String id = 'contoh.metadata',
  String version = '1.2.3',
  String kind = 'metadata',
  Object? runtime = 'declarative',
  List<Object?> hooks = const ['metadataProvide'],
  Map<String, dynamic>? provides = const {'poster': true, 'rating': false},
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'id': id,
    'version': version,
    'kind': kind,
    'runtime': runtime,
    'hooks': hooks,
    'provides': ?provides,
    ...extra,
  };
  for (final key in remove) {
    map.remove(key);
  }
  return map;
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

final entryBytes = entryBytesOf();
final entryHash = hutatsuPluginSha256Hex(entryBytes);

HutatsuPluginManifest manifest({
  String entrySha256Value = '',
  String sha256Value = '',
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.metadataProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.metadata',
    name: 'Contoh Metadata',
    version: '1.2.3',
    kind: HutatsuPluginKind.metadata,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/metadata/entry.json',
    artifactUrl: 'https://cdn.example.com/metadata.zip',
    sha256: sha256Value.isEmpty ? artifactHash : sha256Value,
    entrySha256: entrySha256Value.isEmpty ? entryHash : entrySha256Value,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {},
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

HutatsuPluginExecutionResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  HutatsuPluginExecutionPhase phase = HutatsuPluginExecutionPhase.install,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  List<int>? artifact,
  bool useArtifact = true,
  List<int>? entry,
  bool useEntry = true,
  bool enabled = false,
  bool useBinding = true,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
}) {
  final effective = plugin ?? manifest();
  return hutatsuPluginPrepareExecution(
    ctx ?? context(),
    HutatsuPluginExecutionRequest(
      manifest: effective,
      source: source,
      artifactBytes: useArtifact ? (artifact ?? artifactBytes) : null,
      entryBytes: useEntry ? (entry ?? entryBytes) : null,
      consentBinding: useBinding
          ? HutatsuPluginConsentBinding.fromManifest(effective)
          : null,
      sideloadWarningAcknowledged: warning,
      sideloadExplicitConsent: consent,
      sideloadExpectedSha256: sideloadHash,
      enabledForProfile: enabled,
    ),
    phase: phase,
  );
}

void main() {
  group('manifest entrySha256 wajib (TOFU ditutup)', () {
    Map<String, dynamic> manifestMap() => {
          'schemaVersion': 1,
          'id': 'contoh.metadata',
          'name': 'Contoh Metadata',
          'version': '1.2.3',
          'kind': 'metadata',
          'capabilities': ['metadataProvide'],
          'entry': 'https://plugins.example.com/metadata/entry.json',
          'artifact': 'https://cdn.example.com/metadata.zip',
          'sha256': artifactHash,
          'entrySha256': entryHash,
          'nsfw': false,
          'minAppVersion': '2.3.0',
        };

    test('manifest lengkap dengan entrySha256 lolos parser', () {
      final result = hutatsuPluginParseManifest(jsonEncode(manifestMap()));
      expect(result.isOk, isTrue);
      expect(result.manifest!.entrySha256, entryHash);
    });

    test('tanpa entrySha256 ditolak missingField', () {
      final map = manifestMap()..remove('entrySha256');
      expect(
        hutatsuPluginParseManifest(jsonEncode(map)).reject,
        HutatsuPluginManifestReject.missingField,
      );
    });

    test('entrySha256 rusak ditolak badEntrySha256', () {
      for (final bad in ['', 'xyz', otherHash.toUpperCase(), 42]) {
        final map = manifestMap()..['entrySha256'] = bad;
        expect(
          hutatsuPluginParseManifest(jsonEncode(map)).reject,
          HutatsuPluginManifestReject.badEntrySha256,
          reason: '$bad',
        );
      }
    });

    test('gate menolak entrySha256 rusak walau artefak cocok', () {
      final result = prepare(plugin: manifest(entrySha256Value: 'rusak'));
      expect(
        result.decision,
        HutatsuPluginExecutionDecision.gateRejected,
      );
      expect(
        result.gateResult!.decision,
        HutatsuPluginGateDecision.entryHashMalformed,
      );
    });

    test('binding consent beda entrySha256 tidak cocok', () {
      final plugin = manifest();
      final binding = HutatsuPluginConsentBinding(
        pluginId: plugin.id,
        name: plugin.name,
        author: null,
        version: plugin.version,
        minAppVersion: plugin.minAppVersion,
        sha256: plugin.sha256,
        entrySha256: otherHash,
        kind: plugin.kind,
        capabilities: plugin.capabilities,
        entryUrl: plugin.entryUrl,
        artifactUrl: plugin.artifactUrl,
        homepageUrl: null,
        nsfw: false,
      );
      final result = hutatsuPluginPrepareExecution(
        context(),
        HutatsuPluginExecutionRequest(
          manifest: plugin,
          artifactBytes: artifactBytes,
          entryBytes: entryBytes,
          consentBinding: binding,
        ),
        phase: HutatsuPluginExecutionPhase.install,
      );
      expect(
        result.gateResult!.decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
    });
  });

  group('seam eksekusi install + load', () {
    test('install sah menghasilkan rencana deklaratif', () {
      final result = prepare();
      expect(result.isAllowed, isTrue, reason: result.message);
      final plan = result.plan!;
      expect(plan.pluginId, 'contoh.metadata');
      expect(plan.allowsHook(HutatsuPluginCapability.metadataProvide),
          isTrue);
      expect(plan.allowsHook(HutatsuPluginCapability.networkFetch),
          isFalse);
      expect(plan.provides, {'poster': true, 'rating': false});
    });

    test('load sah bila enabled; tidak enabled fail-closed', () {
      expect(
        prepare(phase: HutatsuPluginExecutionPhase.load, enabled: true)
            .isAllowed,
        isTrue,
      );
      final denied = prepare(phase: HutatsuPluginExecutionPhase.load);
      expect(
        denied.decision,
        HutatsuPluginExecutionDecision.notEnabledForProfile,
      );
      expect(denied.plan, isNull);
    });

    test('hash entry tidak cocok ditolak di install DAN load', () {
      final tampered = entryBytesOf(entryJson(provides: {'poster': false}));
      for (final phase in HutatsuPluginExecutionPhase.values) {
        final result = prepare(entry: tampered, phase: phase, enabled: true);
        expect(
          result.decision,
          HutatsuPluginExecutionDecision.entryHashMismatch,
          reason: '$phase',
        );
        expect(result.plan, isNull);
      }
    });

    test('byte entry berubah sesudah install tidak lolos load', () {
      expect(prepare().isAllowed, isTrue);
      final mutated = [...entryBytes];
      mutated[mutated.length - 2] ^= 1;
      final result = prepare(
        entry: mutated,
        phase: HutatsuPluginExecutionPhase.load,
        enabled: true,
      );
      expect(result.isAllowed, isFalse);
    });

    test('hash artefak tidak cocok tetap ditolak gate', () {
      final result = prepare(artifact: utf8.encode('artefak-lain'));
      expect(result.decision, HutatsuPluginExecutionDecision.gateRejected);
      expect(
        result.gateResult!.decision,
        HutatsuPluginGateDecision.hashMismatch,
      );
    });

    test('entry hilang/kosong/raksasa/byte rusak ditolak', () {
      expect(prepare(useEntry: false).decision,
          HutatsuPluginExecutionDecision.entryMissing);
      expect(prepare(entry: const []).decision,
          HutatsuPluginExecutionDecision.entryEmpty);
      expect(
        prepare(entry: List.filled(hutatsuPluginEntryMaxBytes + 1, 65))
            .decision,
        HutatsuPluginExecutionDecision.entryTooLarge,
      );
      expect(prepare(entry: const [256]).decision,
          HutatsuPluginExecutionDecision.entryInvalidBytes);
    });

    test('Kids/incognito/identitas belum termuat fail-closed', () {
      for (final ctx in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final result = prepare(
          ctx: ctx,
          phase: HutatsuPluginExecutionPhase.load,
          enabled: true,
        );
        expect(result.decision, HutatsuPluginExecutionDecision.gateRejected);
        expect(result.plan, isNull);
      }
    });

    test('NSFW tanpa toggle 18+ ditolak, dengan toggle lolos', () {
      final plugin = manifest(nsfw: true);
      expect(prepare(plugin: plugin).isAllowed, isFalse);
      expect(
        prepare(plugin: plugin, ctx: context(adultToggle18: true))
            .isAllowed,
        isTrue,
      );
    });

    test('sideload load mengulang consent+hash eksplisit', () {
      final ok = prepare(
        phase: HutatsuPluginExecutionPhase.load,
        enabled: true,
        source: HutatsuPluginSource.manualSideload,
        warning: true,
        consent: true,
        sideloadHash: artifactHash,
      );
      expect(ok.isAllowed, isTrue, reason: ok.message);
      final denied = prepare(
        phase: HutatsuPluginExecutionPhase.load,
        enabled: true,
        source: HutatsuPluginSource.manualSideload,
      );
      expect(denied.isAllowed, isFalse);
      expect(
        denied.gateResult!.decision,
        HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
      );
    });

    test('mutasi list asal tidak mengubah byte terverifikasi', () {
      final entry = [...entryBytes];
      final request = HutatsuPluginExecutionRequest(
        manifest: manifest(),
        artifactBytes: artifactBytes,
        entryBytes: entry,
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(manifest()),
      );
      entry[0] = 0;
      final result = hutatsuPluginPrepareExecution(
        context(),
        request,
        phase: HutatsuPluginExecutionPhase.install,
      );
      expect(result.isAllowed, isTrue);
    });
  });

  group('entry deklaratif ketat', () {
    HutatsuPluginExecutionResult prepareEntry(Map<String, dynamic> map) {
      final bytes = entryBytesOf(map);
      return prepare(
        plugin: manifest(entrySha256Value: hutatsuPluginSha256Hex(bytes)),
        entry: bytes,
      );
    }

    test('runtime non-deklaratif ditolak walau hash cocok', () {
      for (final runtime in ['dart', 'js', 'native', '', 1, null]) {
        final result = prepareEntry(entryJson(runtime: runtime));
        expect(result.decision, HutatsuPluginExecutionDecision.entryInvalid,
            reason: '$runtime');
        expect(result.entryReject,
            HutatsuPluginEntryReject.runtimeNotDeclarative);
      }
    });

    test('identitas entry beda manifest ditolak', () {
      for (final map in [
        entryJson(id: 'lain.metadata'),
        entryJson(version: '9.9.9'),
        entryJson(kind: 'reader'),
      ]) {
        final result = prepareEntry(map);
        expect(result.entryReject,
            HutatsuPluginEntryReject.identityMismatch);
      }
    });

    test('hook di luar kemampuan manifest ditolak', () {
      final result =
          prepareEntry(entryJson(hooks: ['metadataProvide', 'ownStorage']));
      expect(
          result.entryReject, HutatsuPluginEntryReject.hookNotInManifest);
    });

    test('hook sensitif tanpa persetujuan ditolak', () {
      final bytes = entryBytesOf(
        entryJson(hooks: ['metadataProvide', 'networkFetch']),
      );
      final plugin = manifest(
        entrySha256Value: hutatsuPluginSha256Hex(bytes),
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final result = prepare(plugin: plugin, entry: bytes);
      expect(result.isAllowed, isFalse);
      final approved = prepare(
        plugin: plugin,
        entry: bytes,
        ctx: context(
          approved: const {HutatsuPluginCapability.networkFetch},
        ),
      );
      expect(approved.isAllowed, isTrue, reason: approved.message);
      expect(
        approved.plan!.allowsHook(HutatsuPluginCapability.networkFetch),
        isTrue,
      );
    });

    test('field kredensial/asing/duplikat di entry ditolak', () {
      expect(
        prepareEntry(entryJson(extra: {'apiKey': 'x'})).entryReject,
        HutatsuPluginEntryReject.credentialField,
      );
      expect(
        prepareEntry(entryJson(extra: {'code': 'print(1)'})).entryReject,
        HutatsuPluginEntryReject.unknownField,
      );
      final dup = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1,"id":"contoh.metadata",'
        '"version":"1.2.3","kind":"metadata","runtime":"declarative",'
        '"hooks":["metadataProvide"]}',
      );
      final result = prepare(
        plugin: manifest(entrySha256Value: hutatsuPluginSha256Hex(dup)),
        entry: dup,
      );
      expect(result.entryReject, HutatsuPluginEntryReject.duplicateKey);
    });

    test('hooks kosong/duplikat/asing/kredensial ditolak', () {
      expect(prepareEntry(entryJson(hooks: const [])).entryReject,
          HutatsuPluginEntryReject.emptyHooks);
      expect(
        prepareEntry(
          entryJson(hooks: ['metadataProvide', 'metadataProvide']),
        ).entryReject,
        HutatsuPluginEntryReject.duplicateHook,
      );
      expect(prepareEntry(entryJson(hooks: ['terbang'])).entryReject,
          HutatsuPluginEntryReject.unknownHook);
      expect(prepareEntry(entryJson(hooks: ['tokenAccess'])).entryReject,
          HutatsuPluginEntryReject.credentialHook);
    });

    test('provides rusak ditolak, provides absen sah', () {
      expect(
        prepareEntry(entryJson(provides: {'poster': 'ya'})).entryReject,
        HutatsuPluginEntryReject.badProvides,
      );
      expect(
        prepareEntry(entryJson(provides: {'apiKey': true})).entryReject,
        HutatsuPluginEntryReject.credentialField,
      );
      final ok = prepareEntry(entryJson(provides: null));
      expect(ok.isAllowed, isTrue, reason: ok.message);
      expect(ok.plan!.provides, isEmpty);
    });

    test('entry bukan UTF-8/JSON objek ditolak sesudah hash cocok', () {
      for (final bytes in [
        const [0xff, 0xfe, 0xfd],
        utf8.encode('[1,2,3]'),
        utf8.encode('{rusak'),
      ]) {
        final result = prepare(
          plugin: manifest(entrySha256Value: hutatsuPluginSha256Hex(bytes)),
          entry: bytes,
        );
        expect(result.decision, HutatsuPluginExecutionDecision.entryInvalid);
      }
    });


    test('probe: kunci duplikat bersarang di provides ditolak', () {
      final dup = utf8.encode(
        '{"schemaVersion":1,"id":"contoh.metadata","version":"1.2.3",'
        '"kind":"metadata","runtime":"declarative",'
        '"hooks":["metadataProvide"],'
        '"provides":{"poster":true,"poster":false}}',
      );
      final result = prepare(
        plugin: manifest(entrySha256Value: hutatsuPluginSha256Hex(dup)),
        entry: dup,
      );
      expect(result.entryReject, HutatsuPluginEntryReject.duplicateKey);
    });

    test('probe: namespace resmi dan schemaVersion non-int ditolak', () {
      expect(
        prepareEntry(entryJson(id: 'hutatsu.metadata')).entryReject,
        HutatsuPluginEntryReject.badId,
      );
      final bytes = utf8.encode(
        '{"schemaVersion":1.0,"id":"contoh.metadata","version":"1.2.3",'
        '"kind":"metadata","runtime":"declarative",'
        '"hooks":["metadataProvide"]}',
      );
      final result = prepare(
        plugin: manifest(entrySha256Value: hutatsuPluginSha256Hex(bytes)),
        entry: bytes,
      );
      expect(
        result.entryReject,
        HutatsuPluginEntryReject.badSchemaVersion,
      );
    });

    test('rencana tidak bisa diubah pemanggil', () {
      final plan = prepare().plan!;
      expect(
        () => plan.hooks.add(HutatsuPluginCapability.networkFetch),
        throwsUnsupportedError,
      );
      expect(() => plan.provides['poster'] = false, throwsUnsupportedError);
    });
  });
}
