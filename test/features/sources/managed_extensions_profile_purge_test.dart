import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/core/public_assets/public_asset_resolver.dart';
import 'package:hutatsu/features/sources/managed_extensions_boot_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_fetch_registration.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';
import 'package:hutatsu/features/sources/managed_extensions_production_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_profile_purge.dart';
import 'package:hutatsu/features/sources/managed_extensions_transport_cache.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';

// Kunci UJI fixture saja, bukan kunci produksi.
final _key = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 7)),
);
final _pin = ManagedExtensionsIndexPin(
  keyId: 'test-2026',
  publicKeyBase64: base64Encode(
    ed25519.public(_key).bytes,
  ),
);
final _hash = hutatsuPluginSha256Hex(utf8.encode('fixture'));
final _now = DateTime.utc(2026, 12, 19, 6);
const _open = ManagedExtensionsTvGate(identityLoaded: true);

String _signedIndex() {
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
          'name': 'Resmi satu',
          'version': '1.0.0',
          'kind': 'extension',
          'capabilities': ['catalogProvide', 'networkFetch'],
          'entry': 'https://plugins.example.com/e.json',
          'artifact': 'https://cdn.example.com/a.zip',
          'sha256': _hash,
          'entrySha256': _hash,
          'nsfw': false,
          'minAppVersion': '2.3.0',
        },
      ],
    },
  };
  envelope['signature'] = base64Encode(
    ed25519.sign(
      _key,
      managedExtensionsIndexCanonicalBytes(envelope)!,
    ),
  );
  return jsonEncode(envelope);
}

ManagedExtensionsProfileIdentity _id({
  String owner = 'owner-a',
  String profile = 'p1',
  bool kids = false,
  bool incognito = false,
  bool loaded = true,
  Set<String> profiles = const {'p1', 'p2'},
}) {
  return ManagedExtensionsProfileIdentity(
    loaded: loaded,
    scope: loaded ? '$owner:$profile' : null,
    owner: loaded ? owner : null,
    isKids: kids,
    incognito: incognito,
    profileIds: loaded ? profiles : const {},
  );
}

class _Harness {
  _Harness({this.failStep = false}) {
    coordinator = ManagedExtensionsProfilePurgeCoordinator(
      identityReader: () => identity,
      syncClears: [() => clears++],
      steps: [
        ManagedExtensionsPurgeStep(
          name: 'satu',
          run: (old, next) async {
            purgedScopes.add(old);
            if (failStep) throw StateError('gagal');
          },
        ),
        ManagedExtensionsPurgeStep(
          name: 'dua',
          run: (old, next) async => secondRuns++,
        ),
      ],
    );
  }

  bool failStep;
  var identity = _id();
  var clears = 0;
  var secondRuns = 0;
  final purgedScopes = <String?>[];
  late final ManagedExtensionsProfilePurgeCoordinator
  coordinator;

  Future<void> baseline() async {
    expect(coordinator.handleIdentityMaybeChanged(), isNull);
  }
}

void main() {
  group('koordinator purge jalur profil', () {
    test('ganti profil dewasa: gerbang tutup sinkron, '
        'purge scope lama, bersih membuka lagi', () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(profile: 'p2');
      final result = h.coordinator
          .handleIdentityMaybeChanged()!;
      expect(h.coordinator.readsAllowed, isFalse);
      expect(h.clears, 1);
      expect(
        h.coordinator.gateWithPurge(_open).isOpen,
        isFalse,
      );
      expect((await result).clean, isTrue);
      expect(h.purgedScopes, ['owner-a:p1']);
      expect(h.coordinator.readsAllowed, isTrue);
    });

    test('logout/ganti akun purge scope pemilik lama',
        () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(owner: 'owner-b');
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.purgedScopes, ['owner-a:p1']);
    });

    test('flip Kids purge dan gerbang dasar tetap tutup',
        () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(kids: true);
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.purgedScopes, ['owner-a:p1']);
      expect(
        const ManagedExtensionsTvGate(
          identityLoaded: true,
          isKids: true,
        ).isOpen,
        isFalse,
      );
    });

    test('masuk dan keluar incognito dua-duanya purge',
        () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(incognito: true);
      await h.coordinator.handleIdentityMaybeChanged();
      h.identity = _id();
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.purgedScopes, ['owner-a:p1', 'owner-a:p1']);
      expect(h.clears, 2);
    });

    test('cold-start Kids: observasi pertama gated purge '
        'scope tak diketahui (purge semua)', () async {
      final h = _Harness()..identity = _id(kids: true);
      final result = await h.coordinator
          .handleIdentityMaybeChanged()!;
      expect(result.clean, isTrue);
      expect(h.purgedScopes, [null]);
    });

    test('cold-start incognito sesudah belum termuat purge',
        () async {
      final h = _Harness()
        ..identity = _id(loaded: false, incognito: true);
      await h.baselineGated();
      h.identity = _id(incognito: true);
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.purgedScopes, [null, null]);
    });

    test('identitas sama dimuat ulang: nol purge', () async {
      final h = _Harness();
      await h.baseline();
      expect(h.coordinator.handleIdentityMaybeChanged(),
          isNull);
      expect(h.purgedScopes, isEmpty);
      expect(h.clears, 0);
    });

    test('purge gagal: tidak klaim bersih, baca tetap '
        'tertutup, langkah lain tetap jalan', () async {
      final h = _Harness(failStep: true);
      await h.baseline();
      h.identity = _id(profile: 'p2');
      final result = await h.coordinator
          .handleIdentityMaybeChanged()!;
      expect(result.clean, isFalse);
      expect(result.failedSteps, ['satu']);
      expect(h.secondRuns, 1);
      expect(h.coordinator.readsAllowed, isFalse);
      expect(h.coordinator.lastFailedSteps, ['satu']);
      // Transisi berikutnya yang bersih membuka lagi.
      h.failStep = false;
      h.identity = _id(profile: 'p1');
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.coordinator.readsAllowed, isTrue);
    });

    test('purge lama selesai belakangan tidak membuka '
        'gerbang transisi terbaru', () async {
      final gate = Completer<void>();
      var identity = _id();
      var runs = 0;
      final coordinator =
          ManagedExtensionsProfilePurgeCoordinator(
            identityReader: () => identity,
            steps: [
              ManagedExtensionsPurgeStep(
                name: 'lambat',
                run: (old, next) async {
                  runs++;
                  if (runs == 1) await gate.future;
                },
              ),
            ],
          );
      coordinator.handleIdentityMaybeChanged();
      identity = _id(profile: 'p2');
      final first = coordinator
          .handleIdentityMaybeChanged()!;
      identity = _id(kids: true);
      final second = coordinator
          .handleIdentityMaybeChanged()!;
      gate.complete();
      expect((await first).clean, isTrue);
      expect((await second).clean, isTrue);
      expect(coordinator.readsAllowed, isTrue);
      expect(runs, 2);
    });

    test('hapus profil non-aktif purge scope terhapus '
        'tanpa menutup baca aktif', () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(profiles: const {'p1'});
      final result = await h.coordinator
          .handleIdentityMaybeChanged()!;
      expect(result.clean, isTrue);
      expect(h.purgedScopes, ['owner-a:p2']);
      expect(h.coordinator.readsAllowed, isTrue);
      expect(h.clears, 0);
    });

    test('hapus profil aktif: transisi purge sekali, '
        'tidak dobel', () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(
        profile: 'p2',
        profiles: const {'p2'},
      );
      await h.coordinator.handleIdentityMaybeChanged();
      await h.coordinator.settled;
      expect(h.purgedScopes, ['owner-a:p1']);
    });

    test('purge gagal dicoba lagi saat identitas sama '
        'mendarat lagi', () async {
      final h = _Harness(failStep: true);
      await h.baseline();
      h.identity = _id(profile: 'p2');
      await h.coordinator.handleIdentityMaybeChanged();
      expect(h.coordinator.readsAllowed, isFalse);
      h.failStep = false;
      final retry = h.coordinator
          .handleIdentityMaybeChanged();
      expect(retry, isNotNull);
      expect((await retry!).clean, isTrue);
      expect(h.purgedScopes, ['owner-a:p1', 'owner-a:p1']);
      expect(h.coordinator.readsAllowed, isTrue);
    });

    test('hapus profil di tengah transisi tidak '
        'mengunci gerbang', () async {
      final h = _Harness();
      await h.baseline();
      h.identity = _id(profile: 'p2');
      final transition = h.coordinator
          .handleIdentityMaybeChanged()!;
      h.identity = _id(
        profile: 'p2',
        profiles: const {'p2'},
      );
      final deleted = h.coordinator
          .handleIdentityMaybeChanged()!;
      expect((await transition).clean, isTrue);
      expect((await deleted).clean, isTrue);
      expect(h.coordinator.readsAllowed, isTrue);
    });
  });

  group('fetcher menyeberangi purge', () {
    ManagedExtensionsProductionFetcher fetcher({
      required Future<ManagedExtensionsIndexHttpResponse>
      Function(Uri) transport,
      String? cache,
      void Function(String)? onWrite,
      Future<void> Function()? onPurge,
      ManagedExtensionsTvGate Function()? gateReader,
    }) {
      return ManagedExtensionsProductionFetcher(
        resolver: const PublicAssetResolver(
          baseUrl: 'https://hutatsu-assets.example.workers.dev',
        ),
        transport: transport,
        cacheRead: () async => cache,
        cacheWrite: (raw) async => onWrite?.call(raw),
        cachePurge: onPurge ?? () async {},
        bundledRead: () async => null,
        gateReader: gateReader ?? () => _open,
        now: () => _now,
        pins: [_pin],
      );
    }

    test('fetch berjalan menyeberangi purge dibuang, '
        'cache tidak ditulis', () async {
      final gate = Completer<void>();
      var writes = 0;
      var purges = 0;
      final f = fetcher(
        transport: (_) async {
          await gate.future;
          return ManagedExtensionsIndexHttpResponse(
            statusCode: 200,
            bodyBytes: utf8.encode(_signedIndex()),
          );
        },
        onWrite: (_) => writes++,
        onPurge: () async => purges++,
      );
      final running = f();
      await Future<void>.delayed(Duration.zero);
      await f.purge();
      gate.complete();
      final outcome = await running;
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.gateBlocked,
      );
      expect(writes, 0);
      expect(purges, 1);
    });

    test('pemanggil sesudah purge tidak bergabung flight '
        'profil lama', () async {
      final gate = Completer<void>();
      var calls = 0;
      final f = fetcher(
        transport: (_) async {
          calls++;
          if (calls == 1) await gate.future;
          return ManagedExtensionsIndexHttpResponse(
            statusCode: 200,
            bodyBytes: utf8.encode(_signedIndex()),
          );
        },
      );
      final old = f();
      await Future<void>.delayed(Duration.zero);
      await f.purge();
      final fresh = await f();
      expect(calls, 2);
      expect(fresh.hasCatalog, isTrue);
      gate.complete();
      expect(
        (await old).failure,
        ManagedExtensionsFetchFailure.gateBlocked,
      );
    });

    test('error transport sesudah gerbang tutup tidak '
        'menyajikan cache profil lama', () async {
      var gate = _open;
      final f = fetcher(
        transport: (_) async {
          gate = const ManagedExtensionsTvGate(
            identityLoaded: true,
            isKids: true,
          );
          throw StateError('jaringan');
        },
        cache: _signedIndex(),
        gateReader: () => gate,
      );
      final outcome = await f();
      expect(
        outcome.failure,
        ManagedExtensionsFetchFailure.gateBlocked,
      );
      expect(outcome.hasCatalog, isFalse);
      expect(outcome.sources, isEmpty);
    });

    test('purge fetcher gagal hapus melempar jujur',
        () async {
      final f = fetcher(
        transport: (_) async =>
            const ManagedExtensionsIndexHttpResponse(
              statusCode: 500,
            ),
        onPurge: () async => throw StateError('gagal'),
      );
      await expectLater(f.purge(), throwsStateError);
    });
  });

  group('seam + boot purge', () {
    test('purge seam gagal index melempar, bukan bersih',
        () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final seam = ManagedExtensionsTransportCacheSeam(
        gateReader: () => _open,
        profileScopeReader: () => 'owner-a:p1',
        cacheRootProvider: () async => dir,
        purgeIndexCache: () async =>
            throw StateError('gagal'),
        pins: [_pin],
      );
      await expectLater(
        seam.purgeProfileScope('owner-a:p1'),
        throwsStateError,
      );
      await expectLater(
        seam.purgeAllProfiles(),
        throwsStateError,
      );
    });

    test('purgeAllExcept menjaga scope aktif, '
        'membersihkan scope lain', () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      String hash(String v) =>
          hutatsuPluginSha256Hex(utf8.encode(v));
      for (final scope in ['owner-a:p1', 'owner-a:p2']) {
        final d = Directory('${dir.path}/${hash(scope)}');
        await d.create();
        await File('${d.path}/x.pkg').writeAsString('x');
      }
      var indexPurges = 0;
      final seam = ManagedExtensionsTransportCacheSeam(
        gateReader: () => _open,
        profileScopeReader: () => 'owner-a:p1',
        cacheRootProvider: () async => dir,
        purgeIndexCache: () async => indexPurges++,
        pins: [_pin],
      );
      await seam.purgeAllExcept('owner-a:p1');
      expect(
        await Directory(
          '${dir.path}/${hash('owner-a:p1')}',
        ).exists(),
        isTrue,
      );
      expect(
        await Directory(
          '${dir.path}/${hash('owner-a:p2')}',
        ).exists(),
        isFalse,
      );
      expect(indexPurges, 1);
    });

    test('timer retry boot dibatalkan purge dan '
        'dijadwal ulang cek gerbang', () async {
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async => const ManagedExtensionsFetchOutcome(
          failure: ManagedExtensionsFetchFailure.network,
        ),
        gateReader: () => _open,
        now: () => _now,
      );
      final timers = <_FakeTimer>[];
      final boot = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => _open,
        now: () => _now,
        schedule: (delay, run) {
          final timer = _FakeTimer(delay, run);
          timers.add(timer);
          return timer;
        },
      );
      boot.start();
      expect(timers, hasLength(1));
      boot.onProfilePurge();
      expect(timers.first.cancelled, isTrue);
      expect(timers, hasLength(2));
      expect(
        boot.state,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      boot.stop();
      boot.onProfilePurge();
      expect(timers, hasLength(2));
    });
  });
}

extension on _Harness {
  Future<void> baselineGated() async {
    await coordinator.handleIdentityMaybeChanged();
  }
}

class _FakeTimer implements ManagedExtensionsBootTimer {
  _FakeTimer(this.delay, this.run);
  final Duration delay;
  final void Function() run;
  var cancelled = false;
  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled;
}
