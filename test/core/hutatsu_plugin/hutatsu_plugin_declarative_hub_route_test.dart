import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

HutatsuPluginManifest _manifest({
  String id = 'contoh.resmi',
  String name = 'Contoh Resmi',
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: name,
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256:
        hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    entrySha256:
        hutatsuPluginSha256Hex(utf8.encode('entry-$id')),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuDeclarativeUiRecord _record({
  String id = 'contoh.resmi',
  String name = 'Contoh Resmi',
  bool nsfw = false,
  bool enabled = true,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool communityExplicit = false,
  int? quarantineUntil,
  bool withBinding = true,
}) {
  final manifest = _manifest(id: id, name: name, nsfw: nsfw);
  final pin =
      hutatsuPluginSha256Hex(utf8.encode('entry-$id'));
  return HutatsuDeclarativeUiRecord(
    manifest: manifest,
    declaredEntryHooks: manifest.capabilities.toSet(),
    entrySha256Pin: pin,
    entrySha256Actual: pin,
    enabledForProfile: enabled,
    provenance: provenance,
    endpointTemplates: const {
      HutatsuPluginCapability.catalogProvide:
          'https://plugins.example.com/catalog?page={page}',
      HutatsuPluginCapability.searchProvide:
          'https://plugins.example.com/search'
              '?q={query}&page={page}',
    },
    consentBinding: withBinding
        ? HutatsuPluginConsentBinding.fromManifest(
            manifest,
          )
        : null,
    communityExplicitlySelected: communityExplicit,
    quarantineUntilWallClockMs: quarantineUntil,
  );
}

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

void main() {
  group('rute hub interpreter deklaratif', () {
    test('gate tertutup: loader nol dipanggil', () async {
      var calls = 0;
      for (final context in [
        _context(identityLoaded: false),
        _context(isIncognito: true),
      ]) {
        final route = HutatsuDeclarativeHubRoute(
          recordsLoader: () async {
            calls++;
            return [_record()];
          },
          contextProvider: () => context,
        );
        final result = await route.loadEntries();
        expect(
          result.phase,
          HutatsuDeclarativeHubPhase.blocked,
        );
        expect(result.entries, isEmpty);
      }
      expect(calls, 0);
    });

    test(
      'flip incognito di tengah loader membuang hasil',
      () async {
        var incognito = false;
        final route = HutatsuDeclarativeHubRoute(
          recordsLoader: () async {
            incognito = true;
            return [_record()];
          },
          contextProvider: () =>
              _context(isIncognito: incognito),
        );
        final result = await route.loadEntries();
        expect(
          result.phase,
          HutatsuDeclarativeHubPhase.blocked,
        );
        expect(result.entries, isEmpty);
        expect(result.hiddenCount, 1);
      },
    );

    test('loader melempar: gagal jujur tanpa entri',
        () async {
      final route = HutatsuDeclarativeHubRoute(
        recordsLoader: () async =>
            throw StateError('rahasia internal'),
        contextProvider: _context,
      );
      final result = await route.loadEntries();
      expect(
        result.phase,
        HutatsuDeclarativeHubPhase.failed,
      );
      expect(result.entries, isEmpty);
    });

    test(
      'komunitas non-eksplisit dan NSFW tanpa toggle '
      'disembunyikan; resmi tampil berlabel',
      () {
        final result =
            hutatsuDeclarativeHubVisibleEntries(
          [
            _record(),
            _record(
              id: 'contoh.komunitas',
              name: 'Komunitas',
              provenance: HutatsuExtensionProvenance
                  .communityUnverified,
            ),
            _record(
              id: 'contoh.dewasa',
              name: 'Dewasa',
              nsfw: true,
            ),
          ],
          _context(),
          nowWallClockMs: 1000,
        );
        expect(result.entries, hasLength(1));
        expect(result.entries.single.name, 'Contoh Resmi');
        expect(
          result.entries.single.provenanceLabel,
          'Resmi · dikelola otomatis',
        );
        expect(result.hiddenCount, 2);
      },
    );

    test(
      'komunitas eksplisit tampil belum terverifikasi '
      '+ karantina; NSFW tampil dengan toggle',
      () {
        final result =
            hutatsuDeclarativeHubVisibleEntries(
          [
            _record(
              id: 'contoh.komunitas',
              name: 'Komunitas',
              provenance: HutatsuExtensionProvenance
                  .communityUnverified,
              communityExplicit: true,
              quarantineUntil: 5000,
            ),
            _record(
              id: 'contoh.dewasa',
              name: 'Dewasa',
              nsfw: true,
            ),
          ],
          _context(adultToggle18: true),
          nowWallClockMs: 1000,
        );
        expect(result.entries, hasLength(2));
        final community = result.entries.firstWhere(
          (e) => e.isCommunityUnverified,
        );
        expect(
          community.provenanceLabel,
          'Belum terverifikasi',
        );
        expect(community.quarantineActive, isTrue);
        expect(
          community.disabledReason,
          'Dalam masa karantina',
        );
        // Karantina tetap bisa diketuk: host menahan
        // dengan pesan jujur, bukan hub mengarang.
        expect(community.tappable, isTrue);
      },
    );

    test('duplikat id dibuang dan dihitung', () {
      final result = hutatsuDeclarativeHubVisibleEntries(
        [_record(), _record(name: 'Tiru')],
        _context(),
        nowWallClockMs: 1000,
      );
      expect(result.entries, hasLength(1));
      expect(result.duplicateCount, 1);
    });

    test('nonaktif tampil tetapi tidak bisa diketuk',
        () {
      final result = hutatsuDeclarativeHubVisibleEntries(
        [_record(enabled: false)],
        _context(),
        nowWallClockMs: 1000,
      );
      expect(result.entries.single.tappable, isFalse);
      expect(
        result.entries.single.disabledReason,
        'Nonaktif untuk profil ini',
      );
    });

    test(
      'createCaller: flip incognito sesudah daftar '
      'dimuat mengembalikan null',
      () async {
        var incognito = false;
        final route = HutatsuDeclarativeHubRoute(
          recordsLoader: () async => [_record()],
          contextProvider: () =>
              _context(isIncognito: incognito),
          hostFactory: (contextProvider) =>
              hutatsuProductionExecutorHost(
            contextProvider: contextProvider,
            transport: (url,
                    {required timeout,
                    required maxResponseBytes,
                    required abortSignal}) async =>
                throw StateError('tidak boleh fetch'),
          ),
        );
        final result = await route.loadEntries();
        incognito = true;
        expect(
          route.createCaller(result.entries.single),
          isNull,
        );
      },
    );

    test(
      'createCaller produksi: katalog tampil lewat '
      'host, persetujuan fetch dari consent binding',
      () async {
        var fetches = 0;
        final route = HutatsuDeclarativeHubRoute(
          recordsLoader: () async => [_record()],
          contextProvider: _context,
          hostFactory: (contextProvider) =>
              hutatsuProductionExecutorHost(
            contextProvider: contextProvider,
            nowMs: () => 5000,
            transport: (url,
                {required timeout,
                required maxResponseBytes,
                required abortSignal}) async {
              fetches++;
              return HutatsuExecutorHostFetchResponse(
                statusCode: 200,
                body: Stream.fromIterable([
                  utf8.encode(
                    '{"items":[{"id":"a1",'
                    '"title":"Judul Hub"}],'
                    '"hasNext":false}',
                  ),
                ]),
              );
            },
          ),
        );
        final result = await route.loadEntries();
        final caller =
            route.createCaller(result.entries.single);
        expect(caller, isNotNull);
        final state = await caller!.loadCatalog();
        expect(state.phase, HutatsuDeclarativeUiPhase.ready);
        expect(state.items.single.title, 'Judul Hub');
        expect(fetches, 1);
        caller.dispose();
      },
    );

    test(
      'tanpa consent binding: fetch tidak disetujui '
      'rute, host menahan sebelum transport',
      () async {
        var fetches = 0;
        final route = HutatsuDeclarativeHubRoute(
          recordsLoader: () async =>
              [_record(withBinding: false)],
          contextProvider: _context,
          hostFactory: (contextProvider) =>
              hutatsuProductionExecutorHost(
            contextProvider: contextProvider,
            nowMs: () => 5000,
            transport: (url,
                {required timeout,
                required maxResponseBytes,
                required abortSignal}) async {
              fetches++;
              throw StateError('tidak boleh fetch');
            },
          ),
        );
        final result = await route.loadEntries();
        final caller =
            route.createCaller(result.entries.single)!;
        final state = await caller.loadCatalog();
        expect(
          state.phase,
          isNot(HutatsuDeclarativeUiPhase.ready),
        );
        expect(fetches, 0);
        caller.dispose();
      },
    );

    test('contentIsAdult hanya toggle pada gate terbuka',
        () {
      HutatsuDeclarativeHubRoute routeFor(
        HutatsuPluginGateContext context,
      ) =>
          HutatsuDeclarativeHubRoute(
            recordsLoader: () async => const [],
            contextProvider: () => context,
          );
      expect(
        routeFor(_context(adultToggle18: true))
            .contentIsAdult(),
        isTrue,
      );
      expect(routeFor(_context()).contentIsAdult(), isFalse);
      expect(
        routeFor(
          _context(adultToggle18: true, isIncognito: true),
        ).contentIsAdult(),
        isFalse,
      );
    });
  });
}
