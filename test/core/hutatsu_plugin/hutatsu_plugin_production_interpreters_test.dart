import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureHash =
    hutatsuPluginSha256Hex(utf8.encode('artefak-produksi'));
final entryPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-produksi'));

HutatsuPluginManifest manifest(
  HutatsuPluginCapability hook, {
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.produksi',
    name: 'Contoh Produksi',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: [hook, HutatsuPluginCapability.networkFetch],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: fixtureHash,
    entrySha256: entryPin,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuExecutorHostPlan plan(
  HutatsuPluginCapability hook, {
  bool manifestNsfw = false,
  Map<String, Object> parameters = const {'query': 'uji'},
  String? actualPin,
  bool enabledForProfile = true,
  bool contentIsAdult = false,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool communityExplicitlySelected = false,
  int? quarantineUntilMs,
  String? fetchUrl = 'https://plugins.example.com/search?q=uji',
  Set<HutatsuPluginCapability>? companions,
  Set<HutatsuPluginCapability>? declared,
}) {
  final plugin = manifest(hook, nsfw: manifestNsfw);
  return HutatsuExecutorHostPlan(
    manifest: plugin,
    hook: hook,
    declaredEntryHooks:
        declared ?? plugin.capabilities.toSet(),
    entrySha256Pin: entryPin,
    entrySha256Actual: actualPin ?? entryPin,
    enabledForProfile: enabledForProfile,
    provenance: provenance,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(plugin),
    companionHooks: companions ??
        const {HutatsuPluginCapability.networkFetch},
    contentIsAdult: contentIsAdult,
    communityExplicitlySelected: communityExplicitlySelected,
    quarantineUntilMs: quarantineUntilMs,
    fetchUrl: fetchUrl,
    parameters: parameters,
  );
}

HutatsuPluginGateContext context({
  bool isKids = false,
  bool isIncognito = false,
  bool identityLoaded = true,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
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

void main() {
  group('interpreter produksi deklaratif', () {
    test('registry berisi 6 hook, fetch wajib, anti dobel',
        () {
      final registry = hutatsuProductionInterpreterRegistry();
      expect(registry.status.count, 6);
      expect(
        registry.status.hooks.toSet(),
        hutatsuProductionInterpreterHooks,
      );
      for (final hook in hutatsuProductionInterpreterHooks) {
        final descriptor = registry.descriptorFor(hook)!;
        expect(
          descriptor.fetchMode,
          HutatsuInterpreterFetchMode.required,
        );
        expect(
          descriptor.requiredCompanions,
          {HutatsuPluginCapability.networkFetch},
        );
      }
      expect(
        registry.register(
          HutatsuInterpreterDescriptor(
            hook: HutatsuPluginCapability.searchProvide,
            fetchMode: HutatsuInterpreterFetchMode.required,
            requiredCompanions: const {
              HutatsuPluginCapability.networkFetch,
            },
          ),
          hutatsuProductionInterpreter(
            HutatsuPluginCapability.searchProvide,
          ),
        ),
        HutatsuInterpreterRegisterResult.duplicateHook,
      );
      expect(
        () => hutatsuProductionInterpreter(
          HutatsuPluginCapability.mediaResolve,
        ),
        throwsArgumentError,
      );
    });

    test('host produksi: search resmi sukses end-to-end',
        () async {
      var fetchCalls = 0;
      final host = hutatsuProductionExecutorHost(
        contextProvider: () => context(),
        transport: (url,
            {required timeout,
            required maxResponseBytes,
            required abortSignal}) async {
          fetchCalls++;
          expect(maxResponseBytes,
              hutatsuExecutorHostMaxFetchBytes);
          return HutatsuExecutorHostFetchResponse(
            statusCode: 200,
            body: Stream.fromIterable([
              utf8.encode(
                '{"items":[{"id":"a1","title":"Judul A",'
                '"coverUrl":"https://cdn.example.com/a.jpg",'
                '"url":"https://example.com/a1",'
                '"number":1}],"hasNext":true}',
              ),
            ]),
          );
        },
      );
      final result =
          await host.execute<HutatsuDeclarativeCatalogResult>(
        plan(HutatsuPluginCapability.searchProvide),
      );
      expect(result.succeeded, isTrue);
      expect(fetchCalls, 1);
      expect(result.value!.items.single.id, 'a1');
      expect(result.value!.items.single.title, 'Judul A');
      expect(result.value!.hasNext, isTrue);
      expect(result.value!.droppedCount, 0);
      expect(result.value!.unverifiedCommunityLabel, isFalse);
      expect(host.interpreterStatus.frozen, isTrue);
      expect(host.interpreterStatus.count, 6);
      host.dispose();
    });

    test(
        'incognito/identitas tertutup sebelum fetch, '
        'isKids fetch jalan siklus107', () async {
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        var fetchCalls = 0;
        final host = hutatsuProductionExecutorHost(
          contextProvider: () => ctx,
          transport: (url,
              {required timeout,
              required maxResponseBytes,
              required abortSignal}) async {
            fetchCalls++;
            return HutatsuExecutorHostFetchResponse(
              statusCode: 200,
              body: const Stream.empty(),
            );
          },
        );
        final result =
            await host.execute<HutatsuDeclarativeCatalogResult>(
          plan(HutatsuPluginCapability.searchProvide),
        );
        expect(result.succeeded, isFalse);
        expect(fetchCalls, 0);
        host.dispose();
      }
      var kidsFetchCalls = 0;
      final kidsHost = hutatsuProductionExecutorHost(
        contextProvider: () =>
            context(isKids: true, adultToggle18: true),
        transport: (url,
            {required timeout,
            required maxResponseBytes,
            required abortSignal}) async {
          kidsFetchCalls++;
          return HutatsuExecutorHostFetchResponse(
            statusCode: 200,
            body: const Stream.empty(),
          );
        },
      );
      final kidsResult = await kidsHost
          .execute<HutatsuDeclarativeCatalogResult>(
        plan(HutatsuPluginCapability.searchProvide),
      );
      expect(kidsFetchCalls, 1);
      expect(kidsResult.block,
          isNot(HutatsuExecutorHostBlock.capabilityGate));
      kidsHost.dispose();
    });

    test('pin entrySha256 tak cocok ditolak sebelum parse',
        () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      expect(
        () => interpreter(
          HutatsuExecutorHostInvocation(
            plan: plan(
              HutatsuPluginCapability.searchProvide,
              actualPin:
                  hutatsuPluginSha256Hex(utf8.encode('lain')),
            ),
            responseBytes: utf8.encode('{"items":[]}'),
          ),
        ),
        throwsA(
          isA<HutatsuProductionInterpreterException>().having(
            (e) => e.kind,
            'kind',
            HutatsuProductionInterpreterErrorKind.invalidPlan,
          ),
        ),
      );
    });

    test('komunitas tanpa pilihan eksplisit/karantina ditolak, '
        'dengan pilihan berlabel belum terverifikasi', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      HutatsuExecutorHostInvocation invocation(
        HutatsuExecutorHostPlan p,
      ) =>
          HutatsuExecutorHostInvocation(
            plan: p,
            responseBytes: utf8.encode('{"items":[]}'),
          );
      expect(
        () => interpreter(
          invocation(
            plan(
              HutatsuPluginCapability.searchProvide,
              provenance: HutatsuExtensionProvenance
                  .communityUnverified,
            ),
          ),
        ),
        throwsA(isA<HutatsuProductionInterpreterException>()),
      );
      final result = interpreter(
        invocation(
          plan(
            HutatsuPluginCapability.searchProvide,
            provenance:
                HutatsuExtensionProvenance.communityUnverified,
            communityExplicitlySelected: true,
            quarantineUntilMs: 0,
          ),
        ),
      );
      expect(result.unverifiedCommunityLabel, isTrue);
    });

    test('parameter tertutup per hook ditegakkan', () {
      final search = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      for (final params in <Map<String, Object>>[
        const {},
        const {'query': ''},
        const {'query': 'uji', 'page': 0},
        const {'query': 'uji', 'url': 'https://x.example.com'},
        const {'query': 'uji', 'extra': 1},
      ]) {
        expect(
          () => search(
            HutatsuExecutorHostInvocation(
              plan: plan(
                HutatsuPluginCapability.searchProvide,
                parameters: params,
              ),
              responseBytes: utf8.encode('{"items":[]}'),
            ),
          ),
          throwsA(
            isA<HutatsuProductionInterpreterException>().having(
              (e) => e.kind,
              'kind',
              HutatsuProductionInterpreterErrorKind
                  .invalidParameters,
            ),
          ),
        );
      }
    });

    test('respons ketat: duplikat kunci/kredensial/field '
        'asing/UTF-8 rusak ditolak utuh', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.catalogProvide,
      );
      final p = plan(
        HutatsuPluginCapability.catalogProvide,
        parameters: const {'page': 1},
      );
      for (final body in [
        '{"items":[],"items":[]}',
        '{"items":[],"apiKey":"x"}',
        '{"items":[],"script":"eval(1)"}',
        '{"items":{}}',
        '[]',
        '',
      ]) {
        expect(
          () => interpreter(
            HutatsuExecutorHostInvocation(
              plan: p,
              responseBytes: utf8.encode(body),
            ),
          ),
          throwsA(isA<HutatsuProductionInterpreterException>()),
          reason: body,
        );
      }
      expect(
        () => interpreter(
          HutatsuExecutorHostInvocation(
            plan: p,
            responseBytes: const [0xff, 0xfe, 0x7b],
          ),
        ),
        throwsA(isA<HutatsuProductionInterpreterException>()),
      );
    });

    test('item tidak sah dibuang jujur, cover rusak null, '
        'NSFW dibuang tanpa rencana dewasa', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      final body = jsonEncode({
        'items': [
          {'id': 'ok', 'title': 'Bagus'},
          {'id': 'ok', 'title': 'Duplikat'},
          {'id': 'bad url', 'title': 'Spasi'},
          {
            'id': 'http',
            'title': 'Http',
            'url': 'http://example.com/x',
          },
          {
            'id': 'blacklist',
            'title': 'Blokir',
            'url': 'https://animeindo.cloud/x',
          },
          {
            'id': 'cover',
            'title': 'Cover rusak',
            'coverUrl': 'http://example.com/c.jpg',
          },
          {'id': 'adult', 'title': 'Dewasa', 'nsfw': true},
          {'id': 'nsfwstr', 'title': 'Aneh', 'nsfw': 'yes'},
          {'id': 'bidi', 'title': 'Judul\u202e jahat'},
          {
            'id': 'asing',
            'title': 'Field asing',
            'script': 'x',
          },
        ],
      });
      final result = interpreter(
        HutatsuExecutorHostInvocation(
          plan: plan(HutatsuPluginCapability.searchProvide),
          responseBytes: utf8.encode(body),
        ),
      );
      expect(
        result.items.map((i) => i.id),
        ['ok', 'cover'],
      );
      expect(result.items.last.coverUrl, isNull);
      expect(result.droppedCount, 8);
      // Rencana dewasa (gate host sudah lolos toggle):
      // item NSFW boolean sah kini ikut.
      final adult = interpreter(
        HutatsuExecutorHostInvocation(
          plan: plan(
            HutatsuPluginCapability.searchProvide,
            contentIsAdult: true,
          ),
          responseBytes: utf8.encode(body),
        ),
      );
      expect(
        adult.items.map((i) => i.id),
        contains('adult'),
      );
    });

    test('cap item + truncated dinyatakan jujur', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.catalogProvide,
      );
      final body = jsonEncode({
        'items': [
          for (var i = 0; i < 250; i++)
            {'id': 'i$i', 'title': 'Item $i'},
        ],
      });
      final result = interpreter(
        HutatsuExecutorHostInvocation(
          plan: plan(
            HutatsuPluginCapability.catalogProvide,
            parameters: const {},
          ),
          responseBytes: utf8.encode(body),
        ),
      );
      expect(result.items.length, hutatsuProductionMaxItems);
      expect(result.truncated, isTrue);
      expect(result.droppedCount, 0);
    });

    test('hook metadata/chapter/page/subtitle parameter id',
        () {
      for (final hook in [
        HutatsuPluginCapability.metadataProvide,
        HutatsuPluginCapability.chapterProvide,
        HutatsuPluginCapability.subtitleProvide,
      ]) {
        final result = hutatsuProductionInterpreter(hook)(
          HutatsuExecutorHostInvocation(
            plan: plan(
              hook,
              parameters: const {'id': 'item-1'},
            ),
            responseBytes: utf8.encode(
              '{"items":[{"id":"s1","title":"Sub",'
              '"language":"id"}]}',
            ),
          ),
        );
        expect(result.hook, hook);
        expect(result.items.single.language, 'id');
      }
      final page = hutatsuProductionInterpreter(
        HutatsuPluginCapability.pageProvide,
      )(
        HutatsuExecutorHostInvocation(
          plan: plan(
            HutatsuPluginCapability.pageProvide,
            parameters: const {'id': 'bab-1', 'page': 2},
          ),
          responseBytes: utf8.encode('{"items":[]}'),
        ),
      );
      expect(page.items, isEmpty);
    });

    test('manifest NSFW tanpa rencana dewasa ditolak, '
        'id rusak tidak meracuni duplikat sah', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      expect(
        () => interpreter(
          HutatsuExecutorHostInvocation(
            plan: plan(
              HutatsuPluginCapability.searchProvide,
              manifestNsfw: true,
            ),
            responseBytes: utf8.encode('{"items":[]}'),
          ),
        ),
        throwsA(isA<HutatsuProductionInterpreterException>()),
      );
      final result = interpreter(
        HutatsuExecutorHostInvocation(
          plan: plan(HutatsuPluginCapability.searchProvide),
          responseBytes: utf8.encode(
            '{"items":[{"id":"x","title":"Rusak",'
            '"url":"http://example.com"},'
            '{"id":"x","title":"Sah"}]}',
          ),
        ),
      );
      expect(result.items.single.title, 'Sah');
      expect(result.droppedCount, 1);
    });

    test('tanpa fetch/pendamping/opt-in ditolak langsung', () {
      final interpreter = hutatsuProductionInterpreter(
        HutatsuPluginCapability.searchProvide,
      );
      for (final p in [
        plan(
          HutatsuPluginCapability.searchProvide,
          fetchUrl: null,
        ),
        plan(
          HutatsuPluginCapability.searchProvide,
          companions: const {},
        ),
        plan(
          HutatsuPluginCapability.searchProvide,
          enabledForProfile: false,
        ),
        plan(
          HutatsuPluginCapability.searchProvide,
          declared: const {
            HutatsuPluginCapability.searchProvide,
          },
        ),
      ]) {
        expect(
          () => interpreter(
            HutatsuExecutorHostInvocation(
              plan: p,
              responseBytes: utf8.encode('{"items":[]}'),
            ),
          ),
          throwsA(isA<HutatsuProductionInterpreterException>()),
        );
      }
    });
  });
}
