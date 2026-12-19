import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_package_envelope.dart';
import 'package:hutatsu/features/sources/managed_extensions_pipeline_loader.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';

// Kunci UJI fixture saja (seed deterministik di
// test, bukan kunci produksi/owner). Pin produksi
// aplikasi masih kosong; seam test mem-pin kunci
// publik uji ini secara eksplisit.
final _privateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 11)),
);
final _pin = ManagedExtensionsIndexPin(
  keyId: 'test-loader-2026',
  publicKeyBase64: base64Encode(
    ed25519.public(_privateKey).bytes,
  ),
);
final _foreignKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 99)),
);

final _packageBytes = utf8.encode('paket-loader-fixture-v1');
final _entryBytes = utf8.encode(
  jsonEncode({
    'schemaVersion': 1,
    'id': 'resmi.satu',
    'version': '1.0.0',
    'kind': 'extension',
    'runtime': 'declarative',
    'hooks': ['catalogProvide'],
    'provides': <String, bool>{},
  }),
);
final _now = DateTime.utc(2026, 12, 19, 6);
final _generatedAt = DateTime.utc(2026, 12, 19, 5);

Map<String, dynamic> _indexPayload() {
  return {
    'schemaVersion': 1,
    'generatedAt': _generatedAt.toIso8601String(),
    'plugins': [
      {
        'schemaVersion': 1,
        'id': 'resmi.satu',
        'name': 'Resmi resmi.satu',
        'version': '1.0.0',
        'kind': 'extension',
        'capabilities': ['catalogProvide'],
        'entry':
            'https://plugins.example.com/resmi.satu/entry.json',
        'artifact': 'https://cdn.example.com/resmi.satu.zip',
        'sha256': hutatsuPluginSha256Hex(_packageBytes),
        'entrySha256': hutatsuPluginSha256Hex(_entryBytes),
        'nsfw': false,
        'minAppVersion': '2.3.0',
      },
    ],
  };
}

String _signedIndex({
  ed25519.PrivateKey? signer,
  String? keyId,
  String? publicKey,
}) {
  final envelope = <String, dynamic>{
    'schemaVersion': 2,
    'keyId': keyId ?? _pin.keyId,
    'publicKey': publicKey ?? _pin.publicKeyBase64,
    'index': _indexPayload(),
  };
  envelope['signature'] = base64Encode(
    ed25519.sign(
      signer ?? _privateKey,
      managedExtensionsIndexCanonicalBytes(envelope)!,
    ),
  );
  return jsonEncode(envelope);
}

const _openGate = ManagedExtensionsTvGate(
  identityLoaded: true,
);

HutatsuPluginGateContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

class _Harness {
  _Harness({
    this.gate = _openGate,
    List<ManagedExtensionsIndexPin>? pipelinePins,
    List<ManagedExtensionsIndexPin>? seamPins,
    this.cacheEntry,
    List<int>? servedPackageBytes,
    List<int>? servedEntryBytes,
  }) {
    final pipeline = ManagedExtensionsPackagePipeline(
      transport: (uri) async {
        transportCalls++;
        return uri.path.endsWith('entry.json')
            ? (servedEntryBytes ?? _entryBytes)
            : (servedPackageBytes ?? _packageBytes);
      },
      cacheRead: (pluginId) async {
        cacheReads++;
        return cacheEntry;
      },
      gateReader: () => gate,
      now: () => _now,
      pins: pipelinePins ?? [_pin],
    );
    loader = ManagedExtensionsPipelineLoader(
      pipeline: pipeline,
      gateReader: () => gate,
      pins: seamPins ?? [_pin],
    );
  }

  ManagedExtensionsTvGate gate;
  final ManagedExtensionsPackageCacheEntry? cacheEntry;
  late final ManagedExtensionsPipelineLoader loader;
  var transportCalls = 0;
  var cacheReads = 0;

  Future<ManagedExtensionsLoaderOutcome> load({
    String? indexRaw,
    ManagedExtIndexProvenance provenance =
        ManagedExtIndexProvenance.livePrimary,
    ManagedExtensionsPackageTrust trust =
        ManagedExtensionsPackageTrust.officialManaged,
    HutatsuPluginGateContext? gateContext,
    bool manualConsent = false,
    bool quarantineReleased = false,
    DateTime? installedIndexFloor,
    ManagedExtensionsVerifiedPackage? lastGood,
  }) {
    return loader.load(
      indexRaw: indexRaw ?? _signedIndex(),
      provenance: provenance,
      pluginId: 'resmi.satu',
      trust: trust,
      gateContext: gateContext ?? _context(),
      manualConsent: manualConsent,
      quarantineReleased: quarantineReleased,
      installedIndexFloor: installedIndexFloor,
      lastGood: lastGood,
    );
  }
}

void main() {
  test('envelope sah diteruskan ke loader jadi rencana', () async {
    final harness = _Harness();
    final outcome = await harness.load();
    expect(outcome.isAllowed, isTrue);
    expect(outcome.plan!.pluginId, 'resmi.satu');
    expect(outcome.plan!.allowsHook(
      HutatsuPluginCapability.catalogProvide,
    ), isTrue);
    expect(outcome.unverifiedCommunity, isFalse);
    expect(outcome.bundledExempt, isFalse);
    expect(outcome.package!.keyId, _pin.keyId);
  });

  test('pin produksi kosong fail-closed, loader nol', () async {
    final harness = _Harness(
      pipelinePins: const [],
      seamPins: const [],
    );
    final outcome = await harness.load();
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.pipelineRejected,
    );
    expect(
      outcome.pipelineFailure,
      ManagedExtensionsPackageFailure.indexSignatureRejected,
    );
    expect(
      outcome.indexSignatureReject,
      ManagedExtensionsIndexSignatureReject.pinNotConfigured,
    );
    expect(outcome.plan, isNull);
    expect(harness.transportCalls, 0);
  });

  test('index polos tak bertanda ditolak jujur', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      indexRaw: jsonEncode(_indexPayload()),
    );
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.pipelineFailure,
      ManagedExtensionsPackageFailure.indexSignatureRejected,
    );
    expect(harness.transportCalls, 0);
  });

  test('kunci tak dikenal ditolak walau tanda sah', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      indexRaw: _signedIndex(
        signer: _foreignKey,
        keyId: 'asing-2026',
        publicKey: base64Encode(
          ed25519.public(_foreignKey).bytes,
        ),
      ),
    );
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.indexSignatureReject,
      ManagedExtensionsIndexSignatureReject.unknownKey,
    );
    expect(harness.transportCalls, 0);
  });

  test('tanda tangan kunci lain ditolak', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      indexRaw: _signedIndex(signer: _foreignKey),
    );
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.indexSignatureReject,
      ManagedExtensionsIndexSignatureReject.badSignature,
    );
    expect(harness.transportCalls, 0);
  });

  test('pin seam beda dari pipeline ditolak di seam', () async {
    final harness = _Harness(seamPins: const []);
    final outcome = await harness.load();
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.provenanceNotTrusted,
    );
    expect(outcome.plan, isNull);
  });

  test('bawaan dikecualikan eksplisit tanpa keyId', () async {
    final harness = _Harness(
      pipelinePins: const [],
      seamPins: const [],
    );
    final outcome = await harness.load(
      indexRaw: jsonEncode(_indexPayload()),
      provenance: ManagedExtIndexProvenance.bundled,
    );
    expect(outcome.isAllowed, isTrue);
    expect(outcome.bundledExempt, isTrue);
    expect(outcome.package!.keyId, isNull);
  });

  test('provenance none tidak pernah diteruskan', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      provenance: ManagedExtIndexProvenance.none,
    );
    expect(outcome.isAllowed, isFalse);
    expect(outcome.plan, isNull);
  });

  test('gerbang Kids/incognito/identitas nol sentuhan', () async {
    for (final gate in [
      const ManagedExtensionsTvGate(
        identityLoaded: true,
        isKids: true,
      ),
      const ManagedExtensionsTvGate(
        identityLoaded: true,
        incognito: true,
      ),
      const ManagedExtensionsTvGate(),
    ]) {
      final harness = _Harness(gate: gate);
      final outcome = await harness.load(
        gateContext: _context(
          identityLoaded: gate.identityLoaded,
          isKids: gate.isKids,
          isIncognito: gate.incognito,
        ),
      );
      expect(
        outcome.failure,
        ManagedExtensionsLoaderFailure.gateBlocked,
      );
      expect(harness.transportCalls, 0);
      expect(harness.cacheReads, 0);
    }
  });

  test('konteks loader tak konsisten gerbang ditolak', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      gateContext: _context(isKids: true),
    );
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.gateBlocked,
    );
    expect(harness.transportCalls, 0);
  });

  test('komunitas tanpa persetujuan tidak otomatis', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      trust:
          ManagedExtensionsPackageTrust.communityUnverified,
    );
    expect(outcome.isAllowed, isFalse);
    expect(outcome.unverifiedCommunity, isTrue);
    expect(harness.transportCalls, 0);
  });

  test('komunitas karantina: loader tidak dipanggil', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      trust:
          ManagedExtensionsPackageTrust.communityUnverified,
      manualConsent: true,
    );
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.communityQuarantined,
    );
    expect(outcome.quarantined, isTrue);
    expect(outcome.unverifiedCommunity, isTrue);
    expect(outcome.plan, isNull);
    expect(outcome.package, isNotNull);
  });

  test('komunitas dilepas tetap berlabel belum terverifikasi',
      () async {
    final harness = _Harness();
    final outcome = await harness.load(
      trust:
          ManagedExtensionsPackageTrust.communityUnverified,
      manualConsent: true,
      quarantineReleased: true,
    );
    expect(outcome.isAllowed, isTrue);
    expect(outcome.unverifiedCommunity, isTrue);
    expect(outcome.quarantined, isFalse);
  });

  test('cache sah diverifikasi ulang lalu ke loader', () async {
    final harness = _Harness(
      cacheEntry: ManagedExtensionsPackageCacheEntry(
        packageBytes: _packageBytes,
        entryBytes: _entryBytes,
      ),
    );
    final outcome = await harness.load(
      provenance: ManagedExtIndexProvenance.cache,
    );
    expect(outcome.isAllowed, isTrue);
    expect(outcome.package!.fromCache, isTrue);
    expect(harness.transportCalls, 0);
  });

  test('cache diubah tidak dipercaya, jatuh ke jaringan',
      () async {
    final harness = _Harness(
      cacheEntry: ManagedExtensionsPackageCacheEntry(
        packageBytes: utf8.encode('cache-diubah-lokal'),
        entryBytes: _entryBytes,
      ),
    );
    final outcome = await harness.load(
      provenance: ManagedExtIndexProvenance.cache,
    );
    expect(outcome.isAllowed, isTrue);
    expect(outcome.package!.fromCache, isFalse);
    expect(harness.transportCalls, 2);
  });

  test('hash paket jaringan salah berhenti di pipeline',
      () async {
    final harness = _Harness(
      servedPackageBytes: utf8.encode('paket-salah-hash'),
    );
    final outcome = await harness.load();
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.pipelineFailure,
      ManagedExtensionsPackageFailure.packageHashMismatch,
    );
    expect(outcome.plan, isNull);
  });

  test('anti-rollback lantai terpasang di seam', () async {
    final harness = _Harness();
    final outcome = await harness.load(
      installedIndexFloor: _generatedAt.add(
        const Duration(hours: 1),
      ),
    );
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.rollbackRejected,
    );
    expect(outcome.plan, isNull);
  });

  test('paket terakhir bagus disajikan jujur saat kandidat gagal',
      () async {
    final good = await _Harness().load();
    final harness = _Harness();
    final outcome = await harness.load(
      indexRaw: jsonEncode(_indexPayload()),
      lastGood: good.package,
    );
    expect(outcome.isAllowed, isTrue);
    expect(outcome.servedFromLastGood, isTrue);
    expect(
      outcome.pipelineFailure,
      ManagedExtensionsPackageFailure.indexSignatureRejected,
    );
  });

  test('entry bukan deklaratif ditolak loader', () async {
    final badEntry = utf8.encode('{"entry":"fixture"}');
    // Manifest fixture mengikat hash entry sah, jadi
    // byte entry salah hash berhenti lebih dulu di
    // pipeline; loader tidak menerima byte arbitrer.
    final harness = _Harness(servedEntryBytes: badEntry);
    final outcome = await harness.load();
    expect(outcome.isAllowed, isFalse);
    expect(
      outcome.pipelineFailure,
      ManagedExtensionsPackageFailure.entryHashMismatch,
    );
    expect(outcome.plan, isNull);
  });

  test('lastGood byte diubah gagal verifikasi ulang seam',
      () async {
    final good = await _Harness().load();
    final tampered = ManagedExtensionsVerifiedPackage(
      manifest: good.package!.manifest,
      packageBytes: utf8.encode('byte-diubah-sesudah-verifikasi'),
      entryBytes: good.package!.entryBytes,
      indexGeneratedAt: good.package!.indexGeneratedAt,
      provenance: good.package!.provenance,
      fromCache: true,
      keyId: good.package!.keyId,
    );
    final harness = _Harness();
    final outcome = await harness.load(
      indexRaw: jsonEncode(_indexPayload()),
      lastGood: tampered,
    );
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.reverifyFailed,
    );
    expect(outcome.plan, isNull);
  });

  test('fase load belum enabled ditolak loader', () async {
    final harness = _Harness();
    final outcome = await harness.loader.load(
      indexRaw: _signedIndex(),
      provenance: ManagedExtIndexProvenance.livePrimary,
      pluginId: 'resmi.satu',
      trust: ManagedExtensionsPackageTrust.officialManaged,
      gateContext: _context(),
      phase: HutatsuPluginExecutionPhase.load,
    );
    expect(
      outcome.failure,
      ManagedExtensionsLoaderFailure.loaderRejected,
    );
    expect(
      outcome.loaderResult!.decision,
      HutatsuPluginExecutionDecision.notEnabledForProfile,
    );
    expect(outcome.plan, isNull);
  });
}
