import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_package_envelope.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';

// Kunci UJI fixture saja (seed deterministik di
// test, bukan kunci produksi/owner). Pin produksi
// aplikasi masih kosong; pipeline test mem-pin
// kunci publik uji ini secara eksplisit.
final _privateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 7)),
);
final _pin = ManagedExtensionsIndexPin(
  keyId: 'test-2026',
  publicKeyBase64: base64Encode(
    ed25519.public(_privateKey).bytes,
  ),
);

final _packageBytes = utf8.encode('paket-fixture-v1');
final _entryBytes = utf8.encode('{"entry":"fixture"}');
final _now = DateTime.utc(2026, 12, 19, 6);

Map<String, dynamic> _manifest({
  String id = 'resmi.satu',
  String kind = 'extension',
  bool nsfw = false,
  List<int>? packageBytes,
  List<int>? entryBytes,
}) {
  return {
    'schemaVersion': 1,
    'id': id,
    'name': 'Resmi $id',
    'version': '1.0.0',
    'kind': kind,
    'capabilities': kind == 'extension'
        ? ['catalogProvide', 'networkFetch']
        : ['playbackProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/$id/entry.json',
    'artifact': 'https://cdn.example.com/$id.zip',
    'sha256': hutatsuPluginSha256Hex(
      packageBytes ?? _packageBytes,
    ),
    'entrySha256': hutatsuPluginSha256Hex(
      entryBytes ?? _entryBytes,
    ),
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  };
}

String _signedIndex({
  DateTime? generatedAt,
  List<Map<String, dynamic>>? plugins,
}) {
  final envelope = <String, dynamic>{
    'schemaVersion': 2,
    'keyId': _pin.keyId,
    'publicKey': _pin.publicKeyBase64,
    'index': {
      'schemaVersion': 1,
      'generatedAt':
          (generatedAt ?? DateTime.utc(2026, 12, 19, 5))
              .toIso8601String(),
      'plugins': plugins ?? [_manifest()],
    },
  };
  envelope['signature'] = base64Encode(
    ed25519.sign(
      _privateKey,
      managedExtensionsIndexCanonicalBytes(envelope)!,
    ),
  );
  return jsonEncode(envelope);
}

const _openGate = ManagedExtensionsTvGate(
  identityLoaded: true,
);

class _Harness {
  _Harness({
    this.gate = _openGate,
    List<int>? packageBytes,
    List<int>? entryBytes,
    this.cacheEntry,
    this.transportThrows = false,
    List<ManagedExtensionsIndexPin>? pins,
  }) {
    pipeline = ManagedExtensionsPackagePipeline(
      transport: (uri) async {
        transportCalls++;
        fetchedUris.add(uri);
        if (transportThrows) {
          throw StateError('jaringan fixture gagal');
        }
        return uri.path.endsWith('entry.json')
            ? (entryBytes ?? _entryBytes)
            : (packageBytes ?? _packageBytes);
      },
      cacheRead: (pluginId) async {
        cacheReads++;
        return cacheEntry;
      },
      cacheWrite: (pluginId, entry) async {
        cacheWrites++;
        written = entry;
      },
      gateReader: () => gate,
      now: () => _now,
      pins: pins ?? [_pin],
    );
  }

  ManagedExtensionsTvGate gate;
  final ManagedExtensionsPackageCacheEntry? cacheEntry;
  final bool transportThrows;
  late final ManagedExtensionsPackagePipeline pipeline;
  var transportCalls = 0;
  var cacheReads = 0;
  var cacheWrites = 0;
  final fetchedUris = <Uri>[];
  ManagedExtensionsPackageCacheEntry? written;

  Future<ManagedExtensionsPackageOutcome> resolve({
    String? indexRaw,
    ManagedExtIndexProvenance provenance =
        ManagedExtIndexProvenance.livePrimary,
    String pluginId = 'resmi.satu',
    ManagedExtensionsPackageTrust trust =
        ManagedExtensionsPackageTrust.officialManaged,
    bool manualConsent = false,
    ManagedExtensionsVerifiedPackage? lastGood,
  }) {
    return pipeline.resolve(
      indexRaw: indexRaw ?? _signedIndex(),
      provenance: provenance,
      pluginId: pluginId,
      trust: trust,
      manualConsent: manualConsent,
      lastGood: lastGood,
    );
  }
}

void main() {
  test(
    'paket resmi sah: tanda tangan index + hash '
    'paket/entry lolos, cache ditulis, tanpa eksekusi',
    () async {
      final harness = _Harness();
      final outcome = await harness.resolve();
      expect(outcome.isFreshSuccess, isTrue);
      expect(outcome.served!.manifest.id, 'resmi.satu');
      expect(outcome.served!.packageBytes, _packageBytes);
      expect(outcome.served!.entryBytes, _entryBytes);
      expect(outcome.served!.fromCache, isFalse);
      expect(outcome.served!.keyId, 'test-2026');
      expect(harness.transportCalls, 2);
      expect(harness.cacheWrites, 1);
      expect(harness.written!.packageBytes, _packageBytes);
    },
  );

  test(
    'pin produksi kosong fail-closed: envelope sah '
    'pun ditolak, nol transport/cache',
    () async {
      final harness = _Harness(pins: const []);
      final outcome = await harness.resolve();
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure
            .indexSignatureRejected,
      );
      expect(
        outcome.indexSignatureReject,
        ManagedExtensionsIndexSignatureReject
            .pinNotConfigured,
      );
      expect(outcome.hasPackage, isFalse);
      expect(harness.transportCalls, 0);
      expect(harness.cacheReads, 0);
    },
  );

  test(
    'index polos tak bertanda tangan dari jaringan '
    'ditolak sebelum paket diambil',
    () async {
      final harness = _Harness();
      final plain = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T05:00:00.000Z',
        'plugins': [_manifest()],
      });
      final outcome = await harness.resolve(indexRaw: plain);
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure
            .indexSignatureRejected,
      );
      expect(harness.transportCalls, 0);
    },
  );

  test(
    'index bawaan dikecualikan eksplisit: polos '
    'lolos parser + hash paket tetap wajib',
    () async {
      final harness = _Harness(pins: const []);
      final plain = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T05:00:00.000Z',
        'plugins': [_manifest()],
      });
      final outcome = await harness.resolve(
        indexRaw: plain,
        provenance: ManagedExtIndexProvenance.bundled,
      );
      expect(outcome.isFreshSuccess, isTrue);
      expect(outcome.served!.keyId, isNull);
    },
  );

  test('index basi ditolak staleness, nol transport', () async {
    final harness = _Harness();
    final outcome = await harness.resolve(
      indexRaw: _signedIndex(
        generatedAt: DateTime.utc(2026, 11, 1),
      ),
    );
    expect(
      outcome.failure,
      ManagedExtensionsPackageFailure.indexStale,
    );
    expect(harness.transportCalls, 0);
  });

  test('index masa depan jauh ditolak', () async {
    final harness = _Harness();
    final outcome = await harness.resolve(
      indexRaw: _signedIndex(
        generatedAt: DateTime.utc(2026, 12, 25),
      ),
    );
    expect(
      outcome.failure,
      ManagedExtensionsPackageFailure.indexFromFuture,
    );
    expect(harness.transportCalls, 0);
  });

  test(
    'hash paket tak cocok ditolak, cache tidak '
    'ditulis, status jujur bukan paket kosong',
    () async {
      final harness = _Harness(
        packageBytes: utf8.encode('paket-diubah'),
      );
      final outcome = await harness.resolve();
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.packageHashMismatch,
      );
      expect(outcome.hasPackage, isFalse);
      expect(harness.cacheWrites, 0);
    },
  );

  test('hash entry tak cocok ditolak', () async {
    final harness = _Harness(
      entryBytes: utf8.encode('{"entry":"diubah"}'),
    );
    final outcome = await harness.resolve();
    expect(
      outcome.failure,
      ManagedExtensionsPackageFailure.entryHashMismatch,
    );
    expect(harness.cacheWrites, 0);
  });

  test('paket kosong dan entry kosong ditolak', () async {
    final emptyPackage = await _Harness(
      packageBytes: const [],
    ).resolve();
    expect(
      emptyPackage.failure,
      ManagedExtensionsPackageFailure.packageEmpty,
    );
    final emptyEntry = await _Harness(
      entryBytes: const [],
    ).resolve();
    expect(
      emptyEntry.failure,
      ManagedExtensionsPackageFailure.entryEmpty,
    );
  });

  test(
    'entry lewat cap 1 MiB ditolak sebelum hash',
    () async {
      final harness = _Harness(
        entryBytes: List.filled(
          hutatsuPluginEntryMaxBytes + 1,
          65,
        ),
      );
      final outcome = await harness.resolve();
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.entryTooLarge,
      );
    },
  );

  test(
    'gerbang Kids/incognito/identitas: nol '
    'transport/cache, lastGood tidak disajikan',
    () async {
      final good = (await _Harness().resolve()).served;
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
        final outcome = await harness.resolve(
          lastGood: good,
        );
        expect(
          outcome.failure,
          ManagedExtensionsPackageFailure.gateBlocked,
        );
        expect(outcome.hasPackage, isFalse);
        expect(harness.transportCalls, 0);
        expect(harness.cacheReads, 0);
      }
    },
  );

  test(
    'gerbang tertutup sesudah transport kembali: '
    'hasil dibuang, cache tidak ditulis',
    () async {
      late _Harness harness;
      harness = _Harness();
      final pipeline = ManagedExtensionsPackagePipeline(
        transport: (uri) async {
          harness.gate = const ManagedExtensionsTvGate(
            identityLoaded: true,
            incognito: true,
          );
          return uri.path.endsWith('entry.json')
              ? _entryBytes
              : _packageBytes;
        },
        cacheWrite: (pluginId, entry) async {
          harness.cacheWrites++;
        },
        gateReader: () => harness.gate,
        now: () => _now,
        pins: [_pin],
      );
      final outcome = await pipeline.resolve(
        indexRaw: _signedIndex(),
        provenance: ManagedExtIndexProvenance.livePrimary,
        pluginId: 'resmi.satu',
        trust:
            ManagedExtensionsPackageTrust.officialManaged,
      );
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.gateBlocked,
      );
      expect(outcome.hasPackage, isFalse);
      expect(harness.cacheWrites, 0);
    },
  );

  test(
    'komunitas tanpa persetujuan manual tidak '
    'pernah otomatis: nol transport/cache',
    () async {
      final harness = _Harness();
      final outcome = await harness.resolve(
        trust:
            ManagedExtensionsPackageTrust
                .communityUnverified,
      );
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure
            .communityRequiresManualConsent,
      );
      expect(harness.transportCalls, 0);
      expect(harness.cacheReads, 0);
    },
  );

  test(
    'komunitas dengan persetujuan manual tetap '
    'wajib tanda tangan + hash yang sama',
    () async {
      final harness = _Harness(
        packageBytes: utf8.encode('komunitas-diubah'),
      );
      final outcome = await harness.resolve(
        trust:
            ManagedExtensionsPackageTrust
                .communityUnverified,
        manualConsent: true,
      );
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.packageHashMismatch,
      );
    },
  );

  test(
    'cache terakhir bagus terverifikasi ulang '
    'disajikan tanpa transport',
    () async {
      final harness = _Harness(
        cacheEntry: ManagedExtensionsPackageCacheEntry(
          packageBytes: _packageBytes,
          entryBytes: _entryBytes,
        ),
        transportThrows: true,
      );
      final outcome = await harness.resolve();
      expect(outcome.isFreshSuccess, isTrue);
      expect(outcome.served!.fromCache, isTrue);
      expect(harness.transportCalls, 0);
    },
  );

  test(
    'cache diubah lokal tidak dipercaya: jatuh ke '
    'jaringan sah dan cache ditimpa hanya sesudah '
    'lolos penuh',
    () async {
      final harness = _Harness(
        cacheEntry: ManagedExtensionsPackageCacheEntry(
          packageBytes: utf8.encode('cache-diubah'),
          entryBytes: _entryBytes,
        ),
      );
      final outcome = await harness.resolve();
      expect(outcome.isFreshSuccess, isTrue);
      expect(outcome.served!.fromCache, isFalse);
      expect(harness.transportCalls, 2);
      expect(harness.cacheWrites, 1);
    },
  );

  test(
    'transport gagal dengan lastGood sah: paket '
    'terakhir bagus tampil bersama status gagal',
    () async {
      final good = (await _Harness().resolve()).served;
      final harness = _Harness(transportThrows: true);
      final outcome = await harness.resolve(lastGood: good);
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.transportFailed,
      );
      expect(outcome.served, same(good));
      expect(outcome.servedFromLastGood, isTrue);
      expect(outcome.isFreshSuccess, isFalse);
    },
  );

  test(
    'index rollback lebih tua dari lastGood '
    'ditolak, lastGood tetap tampil',
    () async {
      final good = (await _Harness().resolve()).served;
      final harness = _Harness();
      final outcome = await harness.resolve(
        indexRaw: _signedIndex(
          generatedAt: DateTime.utc(2026, 12, 19, 4),
        ),
        lastGood: good,
      );
      expect(
        outcome.failure,
        ManagedExtensionsPackageFailure.rollbackRejected,
      );
      expect(outcome.served, same(good));
      expect(harness.transportCalls, 0);
    },
  );

  test('plugin tak ada di index ditolak jujur', () async {
    final harness = _Harness();
    final outcome = await harness.resolve(
      pluginId: 'resmi.tidakada',
    );
    expect(
      outcome.failure,
      ManagedExtensionsPackageFailure.manifestNotInIndex,
    );
    expect(harness.transportCalls, 0);
  });

  test('manifest bukan extension ditolak', () async {
    final harness = _Harness();
    final outcome = await harness.resolve(
      indexRaw: _signedIndex(
        plugins: [_manifest(kind: 'player')],
      ),
    );
    expect(
      outcome.failure,
      ManagedExtensionsPackageFailure.unsupportedKind,
    );
    expect(harness.transportCalls, 0);
  });

  test(
    'NSFW tanpa toggle 18+ ditolak sebelum '
    'transport; dengan toggle lolos',
    () async {
      final index = _signedIndex(
        plugins: [_manifest(nsfw: true)],
      );
      final blocked = _Harness();
      final blockedOutcome = await blocked.resolve(
        indexRaw: index,
      );
      expect(
        blockedOutcome.failure,
        ManagedExtensionsPackageFailure
            .nsfwNeedsAdultToggle,
      );
      expect(blocked.transportCalls, 0);

      final allowed = _Harness(
        gate: const ManagedExtensionsTvGate(
          identityLoaded: true,
          adultToggle: true,
        ),
      );
      final allowedOutcome = await allowed.resolve(
        indexRaw: index,
      );
      expect(allowedOutcome.isFreshSuccess, isTrue);
    },
  );

  test(
    'byte terverifikasi salinan defensif: mutasi '
    'asal tidak mengubah paket yang disajikan',
    () async {
      final mutable = List<int>.of(_packageBytes);
      final harness = _Harness(packageBytes: mutable);
      final outcome = await harness.resolve();
      mutable[0] = 0;
      expect(outcome.served!.packageBytes, _packageBytes);
    },
  );
}
