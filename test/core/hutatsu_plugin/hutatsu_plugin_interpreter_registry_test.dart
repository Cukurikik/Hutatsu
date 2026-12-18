import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureHash =
    hutatsuPluginSha256Hex(utf8.encode('artefak-registry'));
final entryPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-registry'));

HutatsuPluginManifest manifest({bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: '1.2.3',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.ownStorage,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: fixtureHash,
    entrySha256: entryPin,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool adultToggle18 = false,
  bool isKids = false,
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
      HutatsuPluginCapability.ownStorage,
    },
  );
}

HutatsuExecutorHostPlan plan(
  HutatsuPluginManifest plugin, {
  String? fetchUrl = 'https://plugins.example.com/search?q=uji',
  Map<String, Object> parameters = const {'query': 'uji'},
  Set<HutatsuPluginCapability> companionHooks = const {
    HutatsuPluginCapability.networkFetch,
  },
  bool contentIsAdult = false,
}) {
  return HutatsuExecutorHostPlan(
    manifest: plugin,
    hook: HutatsuPluginCapability.searchProvide,
    declaredEntryHooks: plugin.capabilities.toSet(),
    entrySha256Pin: entryPin,
    entrySha256Actual: entryPin,
    enabledForProfile: true,
    provenance: HutatsuExtensionProvenance.official,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(plugin),
    companionHooks: companionHooks,
    contentIsAdult: contentIsAdult,
    fetchUrl: fetchUrl,
    parameters: parameters,
  );
}

class Fixture {
  Fixture(
    HutatsuInterpreterRegistry registry, {
    HutatsuPluginGateContext? ctx,
  }) : ctx = ctx ?? context() {
    host = HutatsuExecutorHost(
      contextProvider: () => this.ctx,
      transport: (url,
          {required timeout,
          required maxResponseBytes,
          required abortSignal}) async {
        fetchCalls++;
        return HutatsuExecutorHostFetchResponse(
          statusCode: 200,
          body: Stream.fromIterable([utf8.encode('{}')]),
        );
      },
      interpreterRegistry: registry,
      nowMs: () => 100000,
    );
  }

  final HutatsuPluginGateContext ctx;
  late HutatsuExecutorHost host;
  int fetchCalls = 0;
}

HutatsuInterpreterDescriptor descriptor({
  HutatsuInterpreterFetchMode fetchMode =
      HutatsuInterpreterFetchMode.optional,
  Set<HutatsuPluginCapability> requiredCompanions = const {
    HutatsuPluginCapability.networkFetch,
  },
  int maxParameters = 16,
  bool allowsAdultContent = false,
}) {
  return HutatsuInterpreterDescriptor(
    hook: HutatsuPluginCapability.searchProvide,
    fetchMode: fetchMode,
    requiredCompanions: requiredCompanions,
    maxParameters: maxParameters,
    allowsAdultContent: allowsAdultContent,
  );
}

void main() {
  group('registry interpreter', () {
    test('daftar sah, status terurut dan immutable', () {
      final registry = HutatsuInterpreterRegistry();
      expect(
        registry.register(descriptor(), (inv) => 'a'),
        HutatsuInterpreterRegisterResult.registered,
      );
      expect(
        registry.register(
          HutatsuInterpreterDescriptor(
            hook: HutatsuPluginCapability.catalogProvide,
            fetchMode: HutatsuInterpreterFetchMode.never,
          ),
          (inv) => 'b',
        ),
        HutatsuInterpreterRegisterResult.registered,
      );
      final status = registry.status;
      expect(status.frozen, isFalse);
      expect(status.count, 2);
      expect(status.hooks, [
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.searchProvide,
      ]);
      expect(
        () => status.hooks
            .add(HutatsuPluginCapability.mediaResolve),
        throwsUnsupportedError,
      );
      expect(
        registry.supports(
            HutatsuPluginCapability.searchProvide),
        isTrue,
      );
      expect(
        registry.supports(
            HutatsuPluginCapability.mediaResolve),
        isFalse,
      );
    });

    test('dobel ditolak, interpreter asal dipertahankan',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(descriptor(), (inv) => 'asal');
      expect(
        registry.register(descriptor(), (inv) => 'bajak'),
        HutatsuInterpreterRegisterResult.duplicateHook,
      );
      final interpreter = registry.interpreterFor(
        HutatsuPluginCapability.searchProvide,
      )!;
      final value = await interpreter(
        HutatsuExecutorHostInvocation(
          plan: plan(manifest()),
          responseBytes: const [],
        ),
      );
      expect(value, 'asal');
    });

    test('beku menolak pendaftaran, idempoten', () {
      final registry = HutatsuInterpreterRegistry();
      registry.register(descriptor(), (inv) => 'a');
      registry.freeze();
      registry.freeze();
      expect(registry.isFrozen, isTrue);
      expect(
        registry.register(
          HutatsuInterpreterDescriptor(
            hook: HutatsuPluginCapability.catalogProvide,
            fetchMode: HutatsuInterpreterFetchMode.never,
          ),
          (inv) => 'b',
        ),
        HutatsuInterpreterRegisterResult.frozen,
      );
      expect(registry.status.count, 1);
    });

    test('hook pendamping murni tidak bisa didaftarkan',
        () {
      final registry = HutatsuInterpreterRegistry();
      for (final hook
          in hutatsuInterpreterCompanionOnlyHooks) {
        expect(
          registry.register(
            HutatsuInterpreterDescriptor(
              hook: hook,
              fetchMode: HutatsuInterpreterFetchMode.never,
            ),
            (inv) => 'x',
          ),
          HutatsuInterpreterRegisterResult.invalidHook,
        );
      }
      expect(registry.status.count, 0);
    });

    test('deskriptor kontradiktif/tidak sah ditolak', () {
      final registry = HutatsuInterpreterRegistry();
      // Fetch wajib tanpa pendamping networkFetch.
      expect(
        registry.register(
          descriptor(
            fetchMode: HutatsuInterpreterFetchMode.required,
            requiredCompanions: const {},
          ),
          (inv) => 'x',
        ),
        HutatsuInterpreterRegisterResult.invalidDescriptor,
      );
      // never tapi menyatakan pendamping networkFetch.
      expect(
        registry.register(
          descriptor(
            fetchMode: HutatsuInterpreterFetchMode.never,
          ),
          (inv) => 'x',
        ),
        HutatsuInterpreterRegisterResult.invalidDescriptor,
      );
      // Pendamping bukan hook pendamping murni.
      expect(
        registry.register(
          descriptor(requiredCompanions: const {
            HutatsuPluginCapability.networkFetch,
            HutatsuPluginCapability.searchProvide,
          }),
          (inv) => 'x',
        ),
        HutatsuInterpreterRegisterResult.invalidDescriptor,
      );
      // Cap parameter di luar plafon host.
      expect(
        registry.register(
          descriptor(maxParameters: 17),
          (inv) => 'x',
        ),
        HutatsuInterpreterRegisterResult.invalidDescriptor,
      );
      expect(
        registry.register(
          descriptor(maxParameters: -1),
          (inv) => 'x',
        ),
        HutatsuInterpreterRegisterResult.invalidDescriptor,
      );
      expect(registry.status.count, 0);
    });

    test('fromInterpreters beku, pendamping dibuang', () {
      final registry =
          HutatsuInterpreterRegistry.fromInterpreters({
        HutatsuPluginCapability.searchProvide: (inv) => 'a',
        HutatsuPluginCapability.networkFetch: (inv) => 'b',
      });
      expect(registry.isFrozen, isTrue);
      expect(registry.status.hooks,
          [HutatsuPluginCapability.searchProvide]);
      final d = registry.descriptorFor(
        HutatsuPluginCapability.searchProvide,
      )!;
      expect(d.fetchMode,
          HutatsuInterpreterFetchMode.optional);
      expect(d.allowsAdultContent, isTrue);
      expect(d.maxParameters,
          hutatsuInterpreterMaxParametersCeiling);
    });

    test('empty beku tanpa hook', () {
      final registry = HutatsuInterpreterRegistry.empty();
      expect(registry.isFrozen, isTrue);
      expect(registry.status.count, 0);
    });
  });

  group('integrasi executor host', () {
    test('registry sah: fetch+interpret sukses', () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(
          fetchMode: HutatsuInterpreterFetchMode.required,
        ),
        (inv) => 'hasil:${inv.responseBytes.length}',
      );
      final f = Fixture(registry);
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.succeeded, isTrue);
      expect(result.value, 'hasil:2');
      expect(f.fetchCalls, 1);
      expect(f.host.interpreterStatus.frozen, isTrue);
      expect(f.host.interpreterStatus.count, 1);
    });

    test('host membekukan registry saat konstruksi', () {
      final registry = HutatsuInterpreterRegistry();
      registry.register(descriptor(), (inv) => 'a');
      Fixture(registry);
      expect(registry.isFrozen, isTrue);
      expect(
        registry.register(
          HutatsuInterpreterDescriptor(
            hook: HutatsuPluginCapability.catalogProvide,
            fetchMode: HutatsuInterpreterFetchMode.never,
          ),
          (inv) => 'b',
        ),
        HutatsuInterpreterRegisterResult.frozen,
      );
    });

    test('peta + registry bersamaan ditolak', () {
      expect(
        () => HutatsuExecutorHost(
          contextProvider: context,
          transport: (url,
                  {required timeout,
                  required maxResponseBytes,
                  required abortSignal}) async =>
              HutatsuExecutorHostFetchResponse(
            statusCode: 200,
            body: const Stream.empty(),
          ),
          interpreters: const {},
          interpreterRegistry:
              HutatsuInterpreterRegistry.empty(),
        ),
        throwsArgumentError,
      );
    });

    test('tanpa interpreter: unsupportedHook', () async {
      final f = Fixture(HutatsuInterpreterRegistry.empty());
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.succeeded, isFalse);
      expect(result.block,
          HutatsuExecutorHostBlock.unsupportedHook);
      expect(f.fetchCalls, 0);
    });

    test('fetchMode never menahan rencana fetch', () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(
          fetchMode: HutatsuInterpreterFetchMode.never,
          requiredCompanions: const {},
        ),
        (inv) => 'a',
      );
      final f = Fixture(registry);
      final result = await f.host.execute<String>(
        plan(manifest(), companionHooks: const {}),
      );
      expect(result.block,
          HutatsuExecutorHostBlock.invalidPlan);
      expect(f.fetchCalls, 0);
      // Tanpa fetch rencana yang sama lolos.
      final ok = await f.host.execute<String>(
        plan(
          manifest(),
          fetchUrl: null,
          companionHooks: const {},
        ),
      );
      expect(ok.succeeded, isTrue);
    });

    test('fetchMode required menahan rencana tanpa fetch',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(
          fetchMode: HutatsuInterpreterFetchMode.required,
        ),
        (inv) => 'a',
      );
      final f = Fixture(registry);
      final result = await f.host.execute<String>(
        plan(manifest(), fetchUrl: null),
      );
      expect(result.block,
          HutatsuExecutorHostBlock.invalidPlan);
      expect(f.fetchCalls, 0);
    });

    test('pendamping wajib hilang menahan sebelum fetch',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(requiredCompanions: const {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.ownStorage,
        }),
        (inv) => 'a',
      );
      final f = Fixture(registry);
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.block,
          HutatsuExecutorHostBlock.invalidPlan);
      expect(f.fetchCalls, 0);
      final ok = await f.host.execute<String>(
        plan(manifest(), companionHooks: const {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.ownStorage,
        }),
      );
      expect(ok.succeeded, isTrue);
    });

    test('cap parameter deskriptor memperketat host',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(maxParameters: 1),
        (inv) => 'a',
      );
      final f = Fixture(registry);
      final result = await f.host.execute<String>(
        plan(manifest(), parameters: const {
          'query': 'uji',
          'page': 2,
        }),
      );
      expect(result.block,
          HutatsuExecutorHostBlock.invalidPlan);
      expect(f.fetchCalls, 0);
    });

    test('dewasa ditahan tanpa opt-in interpreter',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(descriptor(), (inv) => 'a');
      final f = Fixture(
        registry,
        ctx: context(adultToggle18: true),
      );
      final result = await f.host.execute<String>(
        plan(manifest(nsfw: true), contentIsAdult: true),
      );
      expect(result.block,
          HutatsuExecutorHostBlock.invalidPlan);
      expect(f.fetchCalls, 0);
    });

    test('dewasa lolos dengan opt-in + toggle 18+',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(allowsAdultContent: true),
        (inv) => 'a',
      );
      final f = Fixture(
        registry,
        ctx: context(adultToggle18: true),
      );
      final result = await f.host.execute<String>(
        plan(manifest(nsfw: true), contentIsAdult: true),
      );
      expect(result.succeeded, isTrue);
    });

    test('Kids tetap tertutup walau registry sah',
        () async {
      final registry = HutatsuInterpreterRegistry();
      registry.register(
        descriptor(allowsAdultContent: true),
        (inv) => 'a',
      );
      final f = Fixture(
        registry,
        ctx: context(adultToggle18: true, isKids: true),
      );
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.block,
          HutatsuExecutorHostBlock.capabilityGate);
      expect(f.fetchCalls, 0);
    });
  });
}
