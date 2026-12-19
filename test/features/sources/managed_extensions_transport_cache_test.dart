import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_package_envelope.dart';
import 'package:hutatsu/features/sources/managed_extensions_pipeline_loader.dart';
import 'package:hutatsu/features/sources/managed_extensions_transport_cache.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';

// Kunci UJI fixture saja (seed deterministik di
// test, bukan kunci produksi/owner). Pin produksi
// aplikasi tetap kosong fail-closed; seam test
// mem-pin kunci publik uji ini secara eksplisit.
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
const _openGate = ManagedExtensionsTvGate(
  identityLoaded: true,
);

String _signedIndex({bool nsfw = false}) {
  final envelope = <String, dynamic>{
    'schemaVersion': 2,
    'keyId': _pin.keyId,
    'publicKey': _pin.publicKeyBase64,
    'index': {
      'schemaVersion': 1,
      'generatedAt': DateTime.utc(
        2026,
        12,
        19,
        5,
      ).toIso8601String(),
      'plugins': [
        {
          'schemaVersion': 1,
          'id': 'resmi.satu',
          'name': 'Resmi resmi.satu',
          'version': '1.0.0',
          'kind': 'extension',
          'capabilities': ['catalogProvide', 'networkFetch'],
          'entry':
              'https://plugins.example.com/resmi.satu/entry.json',
          'artifact': 'https://cdn.example.com/resmi.satu.zip',
          'sha256': hutatsuPluginSha256Hex(_packageBytes),
          'entrySha256': hutatsuPluginSha256Hex(_entryBytes),
          'nsfw': nsfw,
          'minAppVersion': '2.3.0',
        },
      ],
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

class _FakeClient extends http.BaseClient {
  _FakeClient(this._handler);

  final Future<http.StreamedResponse> Function(
    http.BaseRequest request,
  )
  _handler;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(
    http.BaseRequest request,
  ) {
    requests.add(request);
    return _handler(request);
  }
}

http.StreamedResponse _response(
  List<int> bytes, {
  int statusCode = 200,
  int? contentLength,
}) {
  return http.StreamedResponse(
    Stream.value(bytes),
    statusCode,
    contentLength: contentLength ?? bytes.length,
  );
}

class _Harness {
  _Harness({
    Future<http.StreamedResponse> Function(
      http.BaseRequest request,
    )?
    handler,
    bool withPin = true,
  }) {
    client = _FakeClient(
      handler ??
          (request) async => _response(
            request.url.path.endsWith('.zip')
                ? _packageBytes
                : _entryBytes,
          ),
    );
    seam = ManagedExtensionsTransportCacheSeam(
      clientFactory: () {
        clientCreations++;
        return client;
      },
      gateReader: () => gate,
      profileScopeReader: () => scope,
      cacheRootProvider: () async => root,
      purgeIndexCache: () async => indexPurges++,
      pins: withPin ? [_pin] : const [],
    );
  }

  late final _FakeClient client;
  late final ManagedExtensionsTransportCacheSeam seam;
  late final Directory root;
  ManagedExtensionsTvGate gate = _openGate;
  String? scope = 'owner-a:profil-1';
  int clientCreations = 0;
  int indexPurges = 0;

  Future<void> setUp() async {
    root = await Directory.systemTemp.createTemp(
      'hutatsu-transport-cache-test-',
    );
  }

  Future<void> tearDown() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  }
}

void main() {
  late _Harness h;

  setUp(() async {
    h = _Harness();
    await h.setUp();
  });

  tearDown(() => h.tearDown());

  group('transport paket', () {
    test(
      'HTTPS 200: byte utuh, redirect mati, nol kredensial',
      () async {
        final bytes = await h.seam.artifactTransport(
          Uri.parse('https://cdn.example.com/a.zip'),
        );
        expect(bytes, _packageBytes);
        final request = h.client.requests.single;
        expect(request.method, 'GET');
        expect(request.followRedirects, isFalse);
        expect(request.maxRedirects, 0);
        final headers = request.headers.keys
            .map((k) => k.toLowerCase())
            .toSet();
        expect(headers, isNot(contains('authorization')));
        expect(headers, isNot(contains('cookie')));
      },
    );

    test('skema bukan HTTPS ditolak sebelum client', () async {
      await expectLater(
        h.seam.artifactTransport(
          Uri.parse('http://cdn.example.com/a.zip'),
        ),
        throwsFormatException,
      );
      expect(h.clientCreations, 0);
    });

    test(
      'userinfo dan query kredensial ditolak sebelum client',
      () async {
        await expectLater(
          h.seam.artifactTransport(
            Uri.parse('https://user:pass@cdn.example.com/a.zip'),
          ),
          throwsFormatException,
        );
        await expectLater(
          h.seam.entryTransport(
            Uri.parse(
              'https://plugins.example.com/e.json?token=abc',
            ),
          ),
          throwsFormatException,
        );
        expect(h.clientCreations, 0);
      },
    );

    test('redirect 302 tidak diikuti, gagal tertutup', () async {
      final local = _Harness(
        handler: (_) async => _response(
          const [],
          statusCode: 302,
          contentLength: 0,
        ),
      );
      await local.setUp();
      addTearDown(local.tearDown);
      await expectLater(
        local.seam.artifactTransport(
          Uri.parse('https://cdn.example.com/a.zip'),
        ),
        throwsFormatException,
      );
      expect(local.client.requests, hasLength(1));
    });

    test('status 500 ditolak tertutup', () async {
      final local = _Harness(
        handler: (_) async =>
            _response(const [], statusCode: 500),
      );
      await local.setUp();
      addTearDown(local.tearDown);
      await expectLater(
        local.seam.entryTransport(
          Uri.parse('https://plugins.example.com/e.json'),
        ),
        throwsFormatException,
      );
    });

    test(
      'cap entry 1 MiB: aliran dan content-length ditolak',
      () async {
        final big = List<int>.filled(
          hutatsuPluginEntryMaxBytes + 1,
          1,
        );
        final local = _Harness(
          handler: (_) async => _response(big),
        );
        await local.setUp();
        addTearDown(local.tearDown);
        await expectLater(
          local.seam.entryTransport(
            Uri.parse('https://plugins.example.com/e.json'),
          ),
          throwsFormatException,
        );
        final declared = _Harness(
          handler: (_) async => _response(
            const [1],
            contentLength: hutatsuPluginEntryMaxBytes + 1,
          ),
        );
        await declared.setUp();
        addTearDown(declared.tearDown);
        await expectLater(
          declared.seam.entryTransport(
            Uri.parse('https://plugins.example.com/e.json'),
          ),
          throwsFormatException,
        );
      },
    );

    test(
      'gerbang Kids/incognito/identitas/scope nol fetch',
      () async {
        for (final gate in const [
          ManagedExtensionsTvGate(
            identityLoaded: true,
            isKids: true,
          ),
          ManagedExtensionsTvGate(
            identityLoaded: true,
            incognito: true,
          ),
          ManagedExtensionsTvGate(),
        ]) {
          h.gate = gate;
          await expectLater(
            h.seam.artifactTransport(
              Uri.parse('https://cdn.example.com/a.zip'),
            ),
            throwsFormatException,
          );
        }
        h.gate = _openGate;
        h.scope = null;
        await expectLater(
          h.seam.artifactTransport(
            Uri.parse('https://cdn.example.com/a.zip'),
          ),
          throwsFormatException,
        );
        expect(h.clientCreations, 0);
      },
    );

    test(
      'gerbang tertutup di tengah aliran membuang hasil',
      () async {
        late _Harness local;
        local = _Harness(
          handler: (_) async {
            Stream<List<int>> chunks() async* {
              yield [1, 2, 3];
              local.gate = const ManagedExtensionsTvGate(
                identityLoaded: true,
                isKids: true,
              );
              yield [4, 5, 6];
            }

            return http.StreamedResponse(chunks(), 200);
          },
        );
        await local.setUp();
        addTearDown(local.tearDown);
        await expectLater(
          local.seam.artifactTransport(
            Uri.parse('https://cdn.example.com/a.zip'),
          ),
          throwsFormatException,
        );
      },
    );

    test(
      'scope profil berganti di tengah aliran membuang hasil',
      () async {
        late _Harness local;
        local = _Harness(
          handler: (_) async {
            Stream<List<int>> chunks() async* {
              yield [1, 2, 3];
              local.scope = 'owner-a:profil-2';
              yield [4, 5, 6];
            }

            return http.StreamedResponse(chunks(), 200);
          },
        );
        await local.setUp();
        addTearDown(local.tearDown);
        await expectLater(
          local.seam.artifactTransport(
            Uri.parse('https://cdn.example.com/a.zip'),
          ),
          throwsFormatException,
        );
      },
    );
  });

  group('cache paket per scope profil', () {
    final entry = ManagedExtensionsPackageCacheEntry(
      packageBytes: _packageBytes,
      entryBytes: _entryBytes,
    );

    test(
      'tulis+baca scope sama; nama file hash, nol id mentah',
      () async {
        await h.seam.cacheWrite('resmi.satu', entry);
        final read = await h.seam.cacheRead('resmi.satu');
        expect(read?.packageBytes, _packageBytes);
        expect(read?.entryBytes, _entryBytes);
        final paths = await h.root
            .list(recursive: true)
            .map((e) => e.path)
            .toList();
        expect(paths, isNotEmpty);
        for (final path in paths) {
          expect(path, isNot(contains('resmi.satu')));
          expect(path, isNot(contains('profil-1')));
          expect(path, isNot(contains('owner-a')));
        }
      },
    );

    test('cache profil lain tidak terbaca lintas profil', () async {
      await h.seam.cacheWrite('resmi.satu', entry);
      h.scope = 'owner-a:profil-2';
      expect(await h.seam.cacheRead('resmi.satu'), isNull);
      h.scope = 'owner-b:profil-1';
      expect(await h.seam.cacheRead('resmi.satu'), isNull);
      h.scope = 'owner-a:profil-1';
      expect(
        (await h.seam.cacheRead('resmi.satu'))?.packageBytes,
        _packageBytes,
      );
    });

    test('gerbang tertutup nol baca dan nol tulis cache', () async {
      h.gate = const ManagedExtensionsTvGate(
        identityLoaded: true,
        isKids: true,
      );
      await h.seam.cacheWrite('resmi.satu', entry);
      expect(await h.root.list().toList(), isEmpty);
      h.gate = _openGate;
      await h.seam.cacheWrite('resmi.satu', entry);
      h.gate = const ManagedExtensionsTvGate(
        identityLoaded: true,
        incognito: true,
      );
      expect(await h.seam.cacheRead('resmi.satu'), isNull);
      h.scope = null;
      h.gate = _openGate;
      expect(await h.seam.cacheRead('resmi.satu'), isNull);
    });

    test(
      'purge scope membuang cache itu saja + cache index',
      () async {
        await h.seam.cacheWrite('resmi.satu', entry);
        h.scope = 'owner-a:profil-2';
        await h.seam.cacheWrite('resmi.satu', entry);
        // Purge jalan walau gerbang Kids (pindah profil).
        h.gate = const ManagedExtensionsTvGate(
          identityLoaded: true,
          isKids: true,
        );
        await h.seam.purgeProfileScope('owner-a:profil-1');
        expect(h.indexPurges, 1);
        h.gate = _openGate;
        h.scope = 'owner-a:profil-1';
        expect(await h.seam.cacheRead('resmi.satu'), isNull);
        h.scope = 'owner-a:profil-2';
        expect(
          (await h.seam.cacheRead('resmi.satu'))?.packageBytes,
          _packageBytes,
        );
      },
    );

    test(
      'purge membatalkan tulis yang masih berjalan',
      () async {
        final writing = h.seam.cacheWrite('resmi.satu', entry);
        final purging = h.seam.purgeProfileScope(
          'owner-a:profil-1',
        );
        await Future.wait([writing, purging]);
        expect(await h.seam.cacheRead('resmi.satu'), isNull);
        expect(h.indexPurges, 1);
      },
    );

    test(
      'purge semua membuang seluruh scope + cache index',
      () async {
        await h.seam.cacheWrite('resmi.satu', entry);
        h.scope = 'owner-a:profil-2';
        await h.seam.cacheWrite('resmi.satu', entry);
        await h.seam.purgeAllProfiles();
        expect(await h.seam.cacheRead('resmi.satu'), isNull);
        h.scope = 'owner-a:profil-1';
        expect(await h.seam.cacheRead('resmi.satu'), isNull);
        expect(h.indexPurges, 1);
      },
    );

    test(
      'cache di disk melebihi cap dibuang, tidak disajikan',
      () async {
        await h.seam.cacheWrite('resmi.satu', entry);
        final scopeHash = sha256
            .convert(utf8.encode('owner-a:profil-1'))
            .toString();
        final pluginHash = sha256
            .convert(utf8.encode('resmi.satu'))
            .toString();
        final entryFile = File(
          '${h.root.path}/$scopeHash/$pluginHash.entry',
        );
        await entryFile.writeAsBytes(
          List<int>.filled(hutatsuPluginEntryMaxBytes + 1, 2),
        );
        expect(await h.seam.cacheRead('resmi.satu'), isNull);
        expect(await entryFile.exists(), isFalse);
      },
    );

    test(
      'pluginId traversal tetap di dalam direktori scope',
      () async {
        await h.seam.cacheWrite('../../evil', entry);
        final read = await h.seam.cacheRead('../../evil');
        expect(read?.packageBytes, _packageBytes);
        final outside = File(
          '${h.root.parent.path}/evil.pkg',
        );
        expect(await outside.exists(), isFalse);
      },
    );

    test('tulis byte di luar cap tidak menulis apa pun', () async {
      await h.seam.cacheWrite(
        'resmi.satu',
        ManagedExtensionsPackageCacheEntry(
          packageBytes: _packageBytes,
          entryBytes: List<int>.filled(
            hutatsuPluginEntryMaxBytes + 1,
            3,
          ),
        ),
      );
      expect(await h.seam.cacheRead('resmi.satu'), isNull);
      expect(await h.root.list().toList(), isEmpty);
    });
  });

  group('seam terakit pipeline + loader', () {
    test(
      'index bertanda tangan: fetch, cache, lalu cache hit',
      () async {
        final pipeline = h.seam.createPipeline(now: () => _now);
        final first = await pipeline.resolve(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(first.isFreshSuccess, isTrue);
        expect(first.served?.fromCache, isFalse);
        expect(h.client.requests, hasLength(2));

        // Transport mati sesudahnya: cache scope sama
        // yang terverifikasi ulang hash yang disajikan.
        h.gate = _openGate;
        final second = await pipeline.resolve(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.cache,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(second.served?.fromCache, isTrue);
        expect(h.client.requests, hasLength(2));
      },
    );

    test(
      'pin kosong fail-closed: nol transport, nol cache',
      () async {
        final local = _Harness(withPin: false);
        await local.setUp();
        addTearDown(local.tearDown);
        final pipeline = local.seam.createPipeline(
          now: () => _now,
        );
        final outcome = await pipeline.resolve(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(outcome.hasPackage, isFalse);
        expect(
          outcome.failure,
          ManagedExtensionsPackageFailure
              .indexSignatureRejected,
        );
        expect(local.clientCreations, 0);
        expect(await local.root.list().toList(), isEmpty);
      },
    );

    test(
      'komunitas tanpa persetujuan: loader nol, transport nol',
      () async {
        final loader = h.seam.createLoader(now: () => _now);
        final outcome = await loader.load(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust:
              ManagedExtensionsPackageTrust.communityUnverified,
          gateContext: HutatsuPluginGateContext(
            identityLoaded: true,
            isKids: false,
            isIncognito: false,
            adultToggle18: false,
            currentAppVersion: '2.3.7',
          ),
        );
        expect(outcome.isAllowed, isFalse);
        expect(
          outcome.failure,
          ManagedExtensionsLoaderFailure.pipelineRejected,
        );
        expect(
          outcome.pipelineFailure,
          ManagedExtensionsPackageFailure
              .communityRequiresManualConsent,
        );
        expect(outcome.unverifiedCommunity, isTrue);
        expect(h.clientCreations, 0);
      },
    );

    test(
      'gerbang Kids: pipeline terakit nol transport/cache',
      () async {
        h.gate = const ManagedExtensionsTvGate(
          identityLoaded: true,
          isKids: true,
        );
        final pipeline = h.seam.createPipeline(now: () => _now);
        final outcome = await pipeline.resolve(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(
          outcome.failure,
          ManagedExtensionsPackageFailure.gateBlocked,
        );
        expect(h.clientCreations, 0);
        expect(await h.root.list().toList(), isEmpty);
      },
    );

    test(
      'scope berganti sesudah artefak: gateBlocked, entry nol',
      () async {
        late _Harness local;
        local = _Harness(
          handler: (request) async {
            if (request.url.path.endsWith('.zip')) {
              local.scope = 'owner-a:profil-2';
              return _response(_packageBytes);
            }
            return _response(_entryBytes);
          },
        );
        await local.setUp();
        addTearDown(local.tearDown);
        final pipeline = local.seam.createPipeline(
          now: () => _now,
        );
        final outcome = await pipeline.resolve(
          indexRaw: _signedIndex(),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(
          outcome.failure,
          ManagedExtensionsPackageFailure.gateBlocked,
        );
        expect(outcome.hasPackage, isFalse);
        expect(local.client.requests, hasLength(1));
        expect(await local.root.list().toList(), isEmpty);
      },
    );

    test(
      'toggle 18+ mati di tengah fetch NSFW ditolak, nol cache',
      () async {
        late _Harness local;
        local = _Harness(
          handler: (request) async {
            if (request.url.path.endsWith('.zip')) {
              local.gate = _openGate;
              return _response(_packageBytes);
            }
            return _response(_entryBytes);
          },
        );
        await local.setUp();
        addTearDown(local.tearDown);
        local.gate = const ManagedExtensionsTvGate(
          identityLoaded: true,
          adultToggle: true,
        );
        final pipeline = local.seam.createPipeline(
          now: () => _now,
        );
        final outcome = await pipeline.resolve(
          indexRaw: _signedIndex(nsfw: true),
          provenance: ManagedExtIndexProvenance.livePrimary,
          pluginId: 'resmi.satu',
          trust: ManagedExtensionsPackageTrust.officialManaged,
        );
        expect(
          outcome.failure,
          ManagedExtensionsPackageFailure.nsfwNeedsAdultToggle,
        );
        expect(outcome.hasPackage, isFalse);
        expect(await local.root.list().toList(), isEmpty);
      },
    );
  });
}
