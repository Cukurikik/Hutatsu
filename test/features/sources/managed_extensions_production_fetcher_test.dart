import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/di/managed_extensions_production_di.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/core/public_assets/public_asset_resolver.dart';
import 'package:hutatsu/features/sources/managed_extensions_boot_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_fetch_registration.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_production_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';

final _hash = hutatsuPluginSha256Hex(utf8.encode('fixture'));

Map<String, dynamic> _manifest({
  String id = 'resmi.satu',
  String kind = 'extension',
  bool nsfw = false,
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
    'sha256':
        hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    'entrySha256':
        hutatsuPluginSha256Hex(utf8.encode('entry-$id')),
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  };
}

Map<String, dynamic> _indexMap({
  DateTime? generatedAt,
  List<Map<String, dynamic>>? plugins,
}) {
  return {
    'schemaVersion': 1,
    'generatedAt': (generatedAt ?? DateTime.utc(2026, 12, 19, 5))
        .toIso8601String(),
    'plugins': plugins ?? [_manifest()],
  };
}

/// Index v1 polos: hanya sah sebagai asset bawaan
/// (pengecualian Ed25519 eksplisit tanda tangan
/// paket aplikasi) atau fixture tak bertanda tangan
/// yang wajib ditolak dari jaringan/cache.
String _indexRaw({
  DateTime? generatedAt,
  List<Map<String, dynamic>>? plugins,
}) {
  return jsonEncode(
    _indexMap(generatedAt: generatedAt, plugins: plugins),
  );
}

// Kunci UJI fixture saja (seed deterministik di
// test, bukan kunci produksi/owner): kandidat
// jaringan/cache wajib envelope bertanda tangan
// kunci ini dan fetcher test mem-pin kunci
// publiknya.
final _testPrivateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 7)),
);
final _testPin = ManagedExtensionsIndexPin(
  keyId: 'test-2026',
  publicKeyBase64: base64Encode(
    ed25519.public(_testPrivateKey).bytes,
  ),
);

String _signedIndexRaw({
  DateTime? generatedAt,
  List<Map<String, dynamic>>? plugins,
}) {
  final envelope = <String, dynamic>{
    'schemaVersion': 2,
    'keyId': _testPin.keyId,
    'publicKey': _testPin.publicKeyBase64,
    'index': _indexMap(
      generatedAt: generatedAt,
      plugins: plugins,
    ),
  };
  final canonical = managedExtensionsIndexCanonicalBytes(
    envelope,
  )!;
  envelope['signature'] = base64Encode(
    ed25519.sign(_testPrivateKey, canonical),
  );
  return jsonEncode(envelope);
}

const _openGate = ManagedExtensionsTvGate(identityLoaded: true);
const _kidsGate = ManagedExtensionsTvGate(
  identityLoaded: true,
  isKids: true,
);
const _incognitoGate = ManagedExtensionsTvGate(
  identityLoaded: true,
  incognito: true,
);
const _unloadedGate = ManagedExtensionsTvGate();

class _FakeTimer implements ManagedExtensionsBootTimer {
  _FakeTimer(this.delay, this.run);
  final Duration delay;
  final void Function() run;
  var cancelled = false;
  var fired = false;
  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled && !fired;
}

class _FakeScheduler {
  final timers = <_FakeTimer>[];
  ManagedExtensionsBootTimer call(Duration delay, void Function() run) {
    final timer = _FakeTimer(delay, run);
    timers.add(timer);
    return timer;
  }

  Future<void> fire() async {
    final timer = timers.lastWhere((t) => t.isActive);
    timer.fired = true;
    timer.run();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  tearDown(() async => GetIt.I.reset());

  var now = DateTime.utc(2026, 12, 19, 7);
  setUp(() => now = DateTime.utc(2026, 12, 19, 7));

  ManagedExtensionsProductionFetcher fetcher({
    ManagedExtensionsIndexTransport? transport,
    String? cache,
    String? bundled,
    ManagedExtensionsTvGate gate = _openGate,
    PublicAssetResolver resolver = const PublicAssetResolver(
      baseUrl: 'https://hutatsu-assets.example.workers.dev',
    ),
    void Function(String raw)? onCacheWrite,
    void Function()? onCacheRead,
    void Function()? onBundledRead,
    List<ManagedExtensionsIndexPin>? pins,
  }) {
    return ManagedExtensionsProductionFetcher(
      resolver: resolver,
      transport:
          transport ??
          (_) async => ManagedExtensionsIndexHttpResponse(
            statusCode: 200,
            bodyBytes: utf8.encode(_signedIndexRaw()),
          ),
      cacheRead: () async {
        onCacheRead?.call();
        return cache;
      },
      cacheWrite: (raw) async => onCacheWrite?.call(raw),
      bundledRead: () async {
        onBundledRead?.call();
        return bundled;
      },
      gateReader: () => gate,
      now: () => now,
      pins: pins ?? [_testPin],
    );
  }

  test('origin R2 sah: livePrimary, sumber resmi, cache ditulis', () async {
    Uri? seen;
    String? written;
    final outcome = await fetcher(
      transport: (uri) async {
        seen = uri;
        return ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(
            _signedIndexRaw(
              plugins: [
                _manifest(),
                _manifest(id: 'contoh.player', kind: 'player'),
              ],
            ),
          ),
        );
      },
      onCacheWrite: (raw) => written = raw,
    )();
    expect(
      seen.toString(),
      'https://hutatsu-assets.example.workers.dev/'
      'ext-index/plugins/index.json',
    );
    expect(outcome.provenance, ManagedExtIndexProvenance.livePrimary);
    expect(outcome.failure, ManagedExtensionsFetchFailure.none);
    expect(outcome.sources, hasLength(1));
    expect(outcome.sources.single.isVerifiedOfficial, isTrue);
    expect(outcome.sources.single.autoManaged, isTrue);
    expect(outcome.sources.single.manualInstallOnly, isFalse);
    expect(
      outcome.permissionsBySourceId['resmi.satu'],
      contains(HutatsuPluginCapability.catalogProvide),
    );
    expect(written, isNotNull);
    // Cache menyimpan envelope bertanda tangan apa
    // adanya, diverifikasi ulang saat dibaca.
    expect(
      managedExtensionsVerifySignedIndex(
        written!,
        pins: [_testPin],
      ).isOk,
      isTrue,
    );
  });

  test('gerbang Kids/incognito/identitas: nol transport/cache/bawaan', () async {
    for (final gate in [_kidsGate, _incognitoGate, _unloadedGate]) {
      var transportCalls = 0;
      var cacheReads = 0;
      var bundledReads = 0;
      final outcome = await fetcher(
        gate: gate,
        transport: (_) async {
          transportCalls++;
          return const ManagedExtensionsIndexHttpResponse(
            statusCode: 200,
          );
        },
        cache: _indexRaw(),
        bundled: _indexRaw(),
        onCacheRead: () => cacheReads++,
        onBundledRead: () => bundledReads++,
      )();
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.gateBlocked,
      );
      expect(outcome.sources, isEmpty);
      expect(transportCalls, 0);
      expect(cacheReads, 0);
      expect(bundledReads, 0);
    }
  });

  test('429: retryAt dihormati, cache tampil offline', () async {
    final outcome = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(
            statusCode: 429,
            headers: {'retry-after': '3600'},
          ),
      cache: _signedIndexRaw(),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.cache);
    expect(outcome.failure, ManagedExtensionsFetchFailure.rateLimited);
    expect(outcome.retryAt, now.add(const Duration(hours: 1)));
    expect(outcome.sources, hasLength(1));
  });

  test('429 Retry-After masa lalu: lantai 1 menit, tanpa katalog', () async {
    final outcome = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(
            statusCode: 429,
            headers: {'Retry-After': '-5'},
          ),
    )();
    expect(outcome.failure, ManagedExtensionsFetchFailure.rateLimited);
    expect(outcome.retryAt, now.add(const Duration(minutes: 1)));
    expect(outcome.hasCatalog, isFalse);
  });

  test('jaringan gagal: bawaan tampil offline berlabel bundled', () async {
    final outcome = await fetcher(
      transport: (_) async => throw const SocketException('x'),
      bundled: _indexRaw(),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.bundled);
    expect(outcome.failure, ManagedExtensionsFetchFailure.network);
    expect(outcome.sources, hasLength(1));
  });

  test('semua gagal: jujur tanpa katalog karangan', () async {
    final outcome = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(statusCode: 503),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.none);
    expect(outcome.failure, ManagedExtensionsFetchFailure.network);
    expect(outcome.sources, isEmpty);
  });

  test('redirect 302 tidak diikuti: gagal jaringan + cache', () async {
    final outcome = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(
            statusCode: 302,
            headers: {'location': 'https://evil.example/index.json'},
          ),
      cache: _signedIndexRaw(),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.cache);
    expect(outcome.failure, ManagedExtensionsFetchFailure.network);
  });

  test('index rusak tidak menimpa cache bagus', () async {
    var writes = 0;
    final outcome = await fetcher(
      transport: (_) async => ManagedExtensionsIndexHttpResponse(
        statusCode: 200,
        bodyBytes: utf8.encode('{"rusak":true}'),
      ),
      cache: _signedIndexRaw(),
      onCacheWrite: (_) => writes++,
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.cache);
    // {"rusak":true} bukan envelope bertanda tangan:
    // ditolak verifier sebelum parser.
    expect(
      outcome.failure,
      ManagedExtensionsFetchFailure.signatureRejected,
    );
    expect(writes, 0);
  });

  test('rollback: kandidat lebih tua dari cache ditolak', () async {
    final outcome = await fetcher(
      transport: (_) async => ManagedExtensionsIndexHttpResponse(
        statusCode: 200,
        bodyBytes: utf8.encode(
          _signedIndexRaw(
            generatedAt: DateTime.utc(2026, 12, 18, 5),
          ),
        ),
      ),
      cache: _signedIndexRaw(),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.cache);
    expect(
      outcome.failure,
      ManagedExtensionsFetchFailure.rollbackRejected,
    );
    expect(outcome.indexGeneratedAt, DateTime.utc(2026, 12, 19, 5));
  });

  test('segenerasi beda isi ditolak, byte sama diterima live', () async {
    final cache = _signedIndexRaw();
    final different = await fetcher(
      transport: (_) async => ManagedExtensionsIndexHttpResponse(
        statusCode: 200,
        bodyBytes: utf8.encode(
          _signedIndexRaw(
            plugins: [_manifest(id: 'resmi.dua')],
          ),
        ),
      ),
      cache: cache,
    )();
    expect(
      different.failure,
      ManagedExtensionsFetchFailure.rollbackRejected,
    );
    final same = await fetcher(
      transport: (_) async => ManagedExtensionsIndexHttpResponse(
        statusCode: 200,
        bodyBytes: utf8.encode(cache),
      ),
      cache: cache,
    )();
    expect(same.provenance, ManagedExtIndexProvenance.livePrimary);
    expect(same.failure, ManagedExtensionsFetchFailure.none);
  });

  test('origin tidak terkonfigurasi: notConfigured jujur', () async {
    var transportCalls = 0;
    final outcome = await fetcher(
      resolver: const PublicAssetResolver(baseUrl: ''),
      transport: (_) async {
        transportCalls++;
        return const ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
        );
      },
    )();
    expect(
      outcome.failure,
      ManagedExtensionsFetchFailure.notConfigured,
    );
    expect(transportCalls, 0);
  });

  test('cache basi tidak disajikan; bawaan segar menang', () async {
    final outcome = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(statusCode: 500),
      cache: _signedIndexRaw(
        generatedAt: DateTime.utc(2026, 10, 1),
      ),
      bundled: _indexRaw(),
    )();
    expect(outcome.provenance, ManagedExtIndexProvenance.bundled);
  });

  test('konkuren berbagi satu transport', () async {
    var calls = 0;
    final f = fetcher(
      transport: (_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(_signedIndexRaw()),
        );
      },
    );
    final results = await Future.wait([f(), f(), f()]);
    expect(calls, 1);
    expect(
      results.every(
        (r) => r.provenance == ManagedExtIndexProvenance.livePrimary,
      ),
      isTrue,
    );
  });

  test(
    'registrasi produksi: satu panggilan hidup, kedua tidak '
    'menimpa, nol fetch sinkron, boot timer jalan',
    () async {
      final scheduler = _FakeScheduler();
      var transportCalls = 0;
      Future<ManagedExtensionsIndexHttpResponse> transport(Uri _) async {
        transportCalls++;
        return ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(_signedIndexRaw()),
        );
      }
      final first = registerManagedExtensionsProductionFetcher(
        transport: transport,
        cacheRead: () async => null,
        cacheWrite: (_) async {},
        bundledRead: () async => null,
        gateReader: () => _openGate,
        now: () => now,
        pins: [_testPin],
        schedule: scheduler.call,
      );
      expect(first.productionRegisteredNow, isTrue);
      expect(first.bootStarted, isTrue);
      expect(transportCalls, 0, reason: 'registrasi nol fetch sinkron');
      expect(scheduler.timers, hasLength(1));

      var secondTransportCalls = 0;
      final second = registerManagedExtensionsProductionFetcher(
        transport: (_) async {
          secondTransportCalls++;
          return const ManagedExtensionsIndexHttpResponse(
            statusCode: 500,
          );
        },
        cacheRead: () async => null,
        cacheWrite: (_) async {},
        bundledRead: () async => null,
        gateReader: () => _openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(second.productionRegisteredNow, isFalse);
      expect(second.bootStarted, isTrue);

      await scheduler.fire();
      expect(transportCalls, 1);
      expect(secondTransportCalls, 0);
      final source =
          GetIt.I<ManagedExtensionsTvCatalogSource>()
              as ManagedExtensionsFetchCatalogSource;
      expect(source.snapshot().sources, hasLength(1));
      expect(
        source.snapshot().offlineStatus.provenance,
        ManagedExtIndexProvenance.livePrimary,
      );
    },
  );

  test('initDependencies: tepat satu panggilan adapter produksi', () {
    final injector = File(
      'lib/core/di/injector.dart',
    ).readAsStringSync();
    expect(
      'registerManagedExtensionsProductionFetcher('.allMatches(injector),
      hasLength(1),
    );
    expect(
      injector.contains('initManagedExtensionsBootFetchAdapter()'),
      isFalse,
      reason: 'init lama diganti satu panggilan registrasi produksi',
    );
  });

  test('gerbang tertutup saat baca cache: transport nol', () async {
    var gate = _openGate;
    var transportCalls = 0;
    final f = ManagedExtensionsProductionFetcher(
      resolver: const PublicAssetResolver(
        baseUrl: 'https://hutatsu-assets.example.workers.dev',
      ),
      transport: (_) async {
        transportCalls++;
        return const ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
        );
      },
      cacheRead: () async {
        gate = _kidsGate;
        return _indexRaw();
      },
      cacheWrite: (_) async {},
      bundledRead: () async => _indexRaw(),
      gateReader: () => gate,
      now: () => now,
    );
    final outcome = await f();
    expect(outcome.failure, ManagedExtensionsFetchFailure.gateBlocked);
    expect(transportCalls, 0);
    expect(outcome.sources, isEmpty);
  });

  test(
    'index jaringan tak bertanda tangan ditolak jujur, '
    'bawaan polos tetap tampil (pengecualian eksplisit)',
    () async {
      var writes = 0;
      final outcome = await fetcher(
        transport: (_) async => ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(_indexRaw()),
        ),
        bundled: _indexRaw(),
        onCacheWrite: (_) => writes++,
      )();
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.signatureRejected,
      );
      expect(outcome.provenance, ManagedExtIndexProvenance.bundled);
      expect(outcome.sources, hasLength(1));
      expect(writes, 0);
    },
  );

  test(
    'pin produksi kosong: jaringan/cache fail-closed, '
    'hanya bawaan yang tampil',
    () async {
      final outcome = await fetcher(
        pins: const [],
        cache: _signedIndexRaw(),
        bundled: _indexRaw(),
      )();
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.signatureRejected,
      );
      expect(outcome.provenance, ManagedExtIndexProvenance.bundled);
    },
  );

  test(
    'cache tak bertanda tangan/diubah tidak dipercaya '
    'dan tidak jadi lantai rollback',
    () async {
      // Cache polos segenerasi lebih baru tidak boleh
      // memblokir kandidat jaringan bertanda tangan
      // yang lebih tua darinya.
      final outcome = await fetcher(
        transport: (_) async => ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(
            _signedIndexRaw(
              generatedAt: DateTime.utc(2026, 12, 18, 5),
            ),
          ),
        ),
        cache: _indexRaw(),
      )();
      expect(
        outcome.provenance,
        ManagedExtIndexProvenance.livePrimary,
      );
      expect(outcome.failure, ManagedExtensionsFetchFailure.none);
    },
  );

  test(
    'envelope sah tetapi payload rusak: invalidIndex, '
    'cache bagus tidak ditimpa',
    () async {
      var writes = 0;
      final envelope = <String, dynamic>{
        'schemaVersion': 2,
        'keyId': _testPin.keyId,
        'publicKey': _testPin.publicKeyBase64,
        'index': {
          'schemaVersion': 1,
          'generatedAt': '2026-12-19T05:00:00.000Z',
          'plugins': <dynamic>[],
        },
      };
      envelope['signature'] = base64Encode(
        ed25519.sign(
          _testPrivateKey,
          managedExtensionsIndexCanonicalBytes(envelope)!,
        ),
      );
      final outcome = await fetcher(
        transport: (_) async => ManagedExtensionsIndexHttpResponse(
          statusCode: 200,
          bodyBytes: utf8.encode(jsonEncode(envelope)),
        ),
        cache: _signedIndexRaw(),
        onCacheWrite: (_) => writes++,
      )();
      expect(outcome.provenance, ManagedExtIndexProvenance.cache);
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.invalidIndex,
      );
      expect(writes, 0);
    },
  );

  test('429 Retry-After HTTP-date sah dan mustahil', () async {
    final sah = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(
            statusCode: 429,
            headers: {
              'retry-after': 'Sat, 19 Dec 2026 09:00:00 GMT',
            },
          ),
    )();
    expect(sah.retryAt, DateTime.utc(2026, 12, 19, 9));
    final mustahil = await fetcher(
      transport: (_) async =>
          const ManagedExtensionsIndexHttpResponse(
            statusCode: 429,
            headers: {
              'retry-after': 'Mon, 30 Feb 2027 09:00:00 GMT',
            },
          ),
    )();
    expect(
      mustahil.retryAt,
      now.add(const Duration(minutes: 1)),
    );
  });
}
