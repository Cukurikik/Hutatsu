import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureHash =
    hutatsuPluginSha256Hex(utf8.encode('artefak-ui'));
final entryPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-ui'));

HutatsuPluginManifest manifest({
  bool nsfw = false,
  List<HutatsuPluginCapability>? capabilities,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ui',
    name: 'Contoh UI',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: capabilities ??
        const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: fixtureHash,
    entrySha256: entryPin,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuDeclarativeUiRecord record({
  HutatsuPluginManifest? plugin,
  Map<HutatsuPluginCapability, String>? templates,
  bool enabledForProfile = true,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool communityExplicitlySelected = false,
  int? quarantineUntilWallClockMs,
  String? actualPin,
}) {
  final manifestValue = plugin ?? manifest();
  return HutatsuDeclarativeUiRecord(
    manifest: manifestValue,
    declaredEntryHooks: manifestValue.capabilities.toSet(),
    entrySha256Pin: entryPin,
    entrySha256Actual: actualPin ?? entryPin,
    enabledForProfile: enabledForProfile,
    provenance: provenance,
    endpointTemplates: templates ??
        const {
          HutatsuPluginCapability.catalogProvide:
              'https://plugins.example.com/catalog'
                  '?page={page}',
          HutatsuPluginCapability.searchProvide:
              'https://plugins.example.com/search'
                  '?q={query}&page={page}',
        },
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(
      manifestValue,
    ),
    communityExplicitlySelected:
        communityExplicitlySelected,
    quarantineUntilWallClockMs:
        quarantineUntilWallClockMs,
  );
}

HutatsuPluginGateContext context({
  bool isKids = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: true,
    isKids: isKids,
    isIncognito: false,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {
      HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.metadataProvide,
      HutatsuPluginCapability.chapterProvide,
      HutatsuPluginCapability.pageProvide,
      HutatsuPluginCapability.subtitleProvide,
    },
  );
}

HutatsuExecutorHost hostWith(
  Future<HutatsuExecutorHostFetchResponse> Function(
    Uri url,
  ) handler, {
  HutatsuPluginGateContext? ctx,
  int Function()? nowMs,
}) {
  return hutatsuProductionExecutorHost(
    contextProvider: () => ctx ?? context(),
    nowMs: nowMs,
    transport: (url,
        {required timeout,
        required maxResponseBytes,
        required abortSignal}) {
      return handler(url);
    },
  );
}

HutatsuExecutorHostFetchResponse jsonResponse(
  String body, {
  int statusCode = 200,
  int? retryAfterSeconds,
}) {
  return HutatsuExecutorHostFetchResponse(
    statusCode: statusCode,
    body: Stream.fromIterable([utf8.encode(body)]),
    retryAfterSeconds: retryAfterSeconds,
  );
}

void main() {
  group('pemanggil UI interpreter deklaratif', () {
    test('search resmi: template ter-encode, ready jujur',
        () async {
      final urls = <Uri>[];
      final host = hostWith((url) async {
        urls.add(url);
        return jsonResponse(
          '{"items":[{"id":"a1","title":"Judul A",'
          '"url":"https://example.com/a1"}],'
          '"hasNext":true}',
        );
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      final phases = <HutatsuDeclarativeUiPhase>[];
      caller.addListener((s) => phases.add(s.phase));

      final state = await caller.search('a b&c');
      expect(state.isReady, isTrue);
      expect(state.items.single.title, 'Judul A');
      expect(state.hasNext, isTrue);
      expect(state.page, 1);
      expect(state.unverifiedCommunityLabel, isFalse);
      expect(phases, [
        HutatsuDeclarativeUiPhase.loading,
        HutatsuDeclarativeUiPhase.ready,
      ]);
      expect(
        urls.single.toString(),
        'https://plugins.example.com/search'
        '?q=a%20b%26c&page=1',
      );
      caller.dispose();
      host.dispose();
    });

    test('halaman berikut memakai permintaan terakhir',
        () async {
      final urls = <Uri>[];
      final host = hostWith((url) async {
        urls.add(url);
        return jsonResponse(
          '{"items":[{"id":"p${urls.length}",'
          '"title":"Halaman ${urls.length}"},'
          '{"id":"p1","title":"Duplikat"}],'
          '"hasNext":${urls.length == 1}}',
        );
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      await caller.loadCatalog();
      final page2 = await caller.loadNextPage();
      expect(page2.page, 2);
      // Halaman berikut menambah, bukan mengganti;
      // id duplikat antar halaman dibuang jujur.
      expect(
        page2.items.map((i) => i.id),
        ['p1', 'p2'],
      );
      expect(page2.droppedCount, 1);
      expect(page2.hasNext, isFalse);
      expect(urls.last.queryParameters['page'], '2');
      // hasNext habis: tidak ada fetch tambahan.
      await caller.loadNextPage();
      expect(urls.length, 2);
      caller.dispose();
      host.dispose();
    });

    test('template rusak/tak dikenal: blocked tanpa fetch',
        () async {
      var fetchCalls = 0;
      final host = hostWith((url) async {
        fetchCalls++;
        return jsonResponse('{"items":[]}');
      });
      for (final template in [
        'https://plugins.example.com/search?q={token}',
        'https://plugins.example.com/search?q={query}'
            '&x={query}',
        'https://plugins.example.com/search?q={query',
        'https://plugins.example.com/search',
        'https://plugins.example.com/search?q=}',
        'https://plugins.example.com/search'
            '?q={query}#frag',
      ]) {
        final caller = HutatsuDeclarativeUiCaller(
          host: host,
          record: record(
            templates: {
              HutatsuPluginCapability.searchProvide:
                  template,
            },
          ),
        );
        final state = await caller.search('uji');
        expect(
          state.phase,
          HutatsuDeclarativeUiPhase.blocked,
          reason: template,
        );
        caller.dispose();
      }
      expect(fetchCalls, 0);
      host.dispose();
    });

    test('parameter UI tidak sah: blocked tanpa fetch',
        () async {
      var fetchCalls = 0;
      final host = hostWith((url) async {
        fetchCalls++;
        return jsonResponse('{"items":[]}');
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      expect(
        (await caller.search('   ')).phase,
        HutatsuDeclarativeUiPhase.blocked,
      );
      expect(
        (await caller.search('x' * 201)).phase,
        HutatsuDeclarativeUiPhase.blocked,
      );
      expect(
        (await caller.loadCatalog(page: 0)).phase,
        HutatsuDeclarativeUiPhase.blocked,
      );
      expect(
        (await caller.loadCatalog(page: 1001)).phase,
        HutatsuDeclarativeUiPhase.blocked,
      );
      // Hook tanpa template/manifest tidak bisa dipanggil.
      expect(
        (await caller.loadMetadata('a1')).phase,
        HutatsuDeclarativeUiPhase.blocked,
      );
      expect(fetchCalls, 0);
      caller.dispose();
      host.dispose();
    });

    test('Kids tertutup gate host sebelum fetch', () async {
      var fetchCalls = 0;
      final host = hostWith(
        (url) async {
          fetchCalls++;
          return jsonResponse('{"items":[]}');
        },
        ctx: context(isKids: true, adultToggle18: true),
      );
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      final state = await caller.loadCatalog();
      expect(state.phase, HutatsuDeclarativeUiPhase.blocked);
      expect(fetchCalls, 0);
      caller.dispose();
      host.dispose();
    });

    test('komunitas: label wajib, karantina wall-clock '
        'dikonversi monotonik', () async {
      var fetchCalls = 0;
      final host = hostWith(
        (url) async {
          fetchCalls++;
          return jsonResponse(
            '{"items":[{"id":"c1","title":"Komunitas"}]}',
          );
        },
        nowMs: () => 5000,
      );
      // Karantina masih 60 detik lagi: tertahan.
      final quarantined = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          communityExplicitlySelected: true,
          quarantineUntilWallClockMs: 61000,
        ),
        wallClockMs: () => 1000,
      );
      final held = await quarantined.loadCatalog();
      expect(held.phase, HutatsuDeclarativeUiPhase.blocked);
      expect(held.unverifiedCommunityLabel, isTrue);
      expect(held.retryAfterMs, isNotNull);
      expect(fetchCalls, 0);
      quarantined.dispose();

      // Karantina lewat + pilihan eksplisit: jalan,
      // label tetap tampil.
      final released = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          communityExplicitlySelected: true,
          quarantineUntilWallClockMs: 1000,
        ),
        wallClockMs: () => 2000,
      );
      final ready = await released.loadCatalog();
      expect(ready.isReady, isTrue);
      expect(ready.unverifiedCommunityLabel, isTrue);
      expect(fetchCalls, 1);
      released.dispose();
      host.dispose();
    });

    test('komunitas tanpa catatan karantina fail-closed',
        () async {
      var fetchCalls = 0;
      final host = hostWith((url) async {
        fetchCalls++;
        return jsonResponse('{"items":[]}');
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          communityExplicitlySelected: true,
        ),
      );
      final state = await caller.loadCatalog();
      expect(state.phase, HutatsuDeclarativeUiPhase.blocked);
      expect(fetchCalls, 0);
      caller.dispose();
      host.dispose();
    });

    test('hasil basi tidak menimpa permintaan baru',
        () async {
      final gates = <Completer<void>>[];
      var call = 0;
      final host = hostWith((url) async {
        call++;
        final mine = call;
        final gate = Completer<void>();
        gates.add(gate);
        await gate.future;
        return jsonResponse(
          '{"items":[{"id":"i$mine",'
          '"title":"Hasil $mine"}]}',
        );
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      final first = caller.search('pertama');
      final second = caller.search('kedua');
      // Selesaikan yang kedua lebih dulu.
      gates[1].complete();
      final secondState = await second;
      expect(secondState.items.single.title, 'Hasil 2');
      gates[0].complete();
      await first;
      expect(caller.state.items.single.title, 'Hasil 2');
      caller.dispose();
      host.dispose();
    });

    test('retry menghormati sisa tunggu 429', () async {
      var fetchCalls = 0;
      var monotonic = 10000;
      final host = hostWith(
        (url) async {
          fetchCalls++;
          if (fetchCalls == 1) {
            return jsonResponse(
              '{}',
              statusCode: 429,
              retryAfterSeconds: 30,
            );
          }
          return jsonResponse('{"items":[]}');
        },
        nowMs: () => monotonic,
      );
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      final failed = await caller.loadCatalog();
      expect(failed.phase, HutatsuDeclarativeUiPhase.failed);
      expect(failed.retryAfterMs, isNotNull);
      final early = await caller.retry();
      expect(early.phase, HutatsuDeclarativeUiPhase.blocked);
      expect(fetchCalls, 1);
      monotonic += 31000;
      final retried = await caller.retry();
      expect(retried.isReady, isTrue);
      expect(fetchCalls, 2);
      caller.dispose();
      host.dispose();
    });

    test('dispose membuang hasil berjalan + panggilan '
        'baru tidak fetch', () async {
      final gate = Completer<void>();
      var fetchCalls = 0;
      final host = hostWith((url) async {
        fetchCalls++;
        await gate.future;
        return jsonResponse('{"items":[]}');
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(),
      );
      final pending = caller.loadCatalog();
      caller.dispose();
      gate.complete();
      await pending;
      expect(
        caller.state.phase,
        HutatsuDeclarativeUiPhase.disposed,
      );
      await caller.loadCatalog();
      expect(fetchCalls, 1);
      host.dispose();
    });

    test('callableHooks hanya irisan manifest/entry/'
        'template/interpreter', () {
      final rec = record(
        templates: const {
          HutatsuPluginCapability.catalogProvide:
              'https://plugins.example.com/catalog',
          HutatsuPluginCapability.mediaResolve:
              'https://plugins.example.com/resolve',
        },
      );
      expect(rec.callableHooks, [
        HutatsuPluginCapability.catalogProvide,
      ]);
    });

    test('pin tidak cocok ditahan host tanpa fetch',
        () async {
      var fetchCalls = 0;
      final host = hostWith((url) async {
        fetchCalls++;
        return jsonResponse('{"items":[]}');
      });
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: record(
          actualPin:
              hutatsuPluginSha256Hex(utf8.encode('lain')),
        ),
      );
      final state = await caller.loadCatalog();
      expect(state.phase, HutatsuDeclarativeUiPhase.blocked);
      expect(fetchCalls, 0);
      caller.dispose();
      host.dispose();
    });
  });
}
