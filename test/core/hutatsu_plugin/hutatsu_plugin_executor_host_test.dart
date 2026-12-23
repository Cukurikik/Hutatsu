import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureHash =
    hutatsuPluginSha256Hex(utf8.encode('artefak-host-fixture'));
final entryPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-host-fixture'));
final otherPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-lain-host'));

HutatsuPluginManifest manifest({
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.searchProvide,
    HutatsuPluginCapability.networkFetch,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: '1.2.3',
    kind: HutatsuPluginKind.extension,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: fixtureHash,
    entrySha256: entryPin,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.metadataProvide,
      HutatsuPluginCapability.chapterProvide,
      HutatsuPluginCapability.pageProvide,
      HutatsuPluginCapability.subtitleProvide,
  },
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

HutatsuExecutorHostPlan plan(
  HutatsuPluginManifest plugin, {
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool communityExplicitlySelected = false,
  int? quarantineUntilMs,
  String? fetchUrl = 'https://plugins.example.com/search?q=uji',
  Map<String, Object> parameters = const {'query': 'uji'},
  String? pin,
  bool enabledForProfile = true,
  bool contentIsAdult = false,
  HutatsuRuntimeQuotaRequest quotaRequest =
      const HutatsuRuntimeQuotaRequest(),
}) {
  return HutatsuExecutorHostPlan(
    manifest: plugin,
    hook: HutatsuPluginCapability.searchProvide,
    declaredEntryHooks: plugin.capabilities.toSet(),
    entrySha256Pin: entryPin,
    entrySha256Actual: pin ?? entryPin,
    enabledForProfile: enabledForProfile,
    provenance: provenance,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(plugin),
    companionHooks: const {
      HutatsuPluginCapability.networkFetch,
    },
    contentIsAdult: contentIsAdult,
    communityExplicitlySelected: communityExplicitlySelected,
    quarantineUntilMs: quarantineUntilMs,
    fetchUrl: fetchUrl,
    parameters: parameters,
    quotaRequest: quotaRequest,
  );
}

class Fixture {
  Fixture({
    HutatsuPluginGateContext? ctx,
    this.statusCode = 200,
    List<List<int>>? chunks,
    this.declaredLength,
    this.retryAfterSeconds,
    this.transportThrows = false,
    this.transportErrorKind,
    this.streamErrorKind,
    this.interpreterThrows = false,
    HutatsuRuntimeQuotaPolicy policy =
        const HutatsuRuntimeQuotaPolicy(),
    bool withInterpreter = true,
    this.onFetch,
  })  : ctx = ctx ?? context(),
        chunks = chunks ?? [utf8.encode('{"items":[]}')] {
    host = HutatsuExecutorHost(
      contextProvider: () => this.ctx,
      transport: (url,
          {required timeout,
          required maxResponseBytes,
          required abortSignal}) async {
        fetchCalls++;
        onFetch?.call();
        lastUrl = url;
        lastMaxBytes = maxResponseBytes;
        lastTimeout = timeout;
        if (transportErrorKind != null) {
          throw HutatsuExecutorTransportException(
            transportErrorKind!,
          );
        }
        if (transportThrows) {
          throw StateError('bocor https://x/?q=rahasia');
        }
        final kind = streamErrorKind;
        return HutatsuExecutorHostFetchResponse(
          statusCode: statusCode,
          declaredLength: declaredLength,
          retryAfterSeconds: retryAfterSeconds,
          body: kind == null
              ? Stream.fromIterable(this.chunks)
              : Stream<List<int>>.error(
                  HutatsuExecutorTransportException(kind),
                ),
        );
      },
      interpreters: withInterpreter
          ? {
              HutatsuPluginCapability.searchProvide: (inv) {
                interpretCalls++;
                lastBytes = inv.responseBytes;
                if (interpreterThrows) {
                  throw StateError('judul rahasia bocor');
                }
                return 'hasil:${inv.responseBytes.length}';
              },
            }
          : const {},
      policy: policy,
      nowMs: () => now,
    );
  }

  HutatsuPluginGateContext ctx;
  final int statusCode;
  final List<List<int>> chunks;
  final int? declaredLength;
  final int? retryAfterSeconds;
  final bool transportThrows;
  final HutatsuExecutorTransportErrorKind?
      transportErrorKind;
  final HutatsuExecutorTransportErrorKind? streamErrorKind;
  final bool interpreterThrows;
  final void Function()? onFetch;
  late HutatsuExecutorHost host;
  int now = 100000;
  int fetchCalls = 0;
  int interpretCalls = 0;
  Uri? lastUrl;
  int? lastMaxBytes;
  Duration? lastTimeout;
  List<int>? lastBytes;
}

void main() {
  group('executor host wiring', () {
    test('rencana resmi fetch+interpret sukses terkuota',
        () async {
      final f = Fixture();
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.succeeded, isTrue);
      expect(result.value, 'hasil:12');
      expect(f.fetchCalls, 1);
      expect(f.interpretCalls, 1);
      expect(f.lastMaxBytes, hutatsuExecutorHostMaxFetchBytes);
      expect(f.host.status.state,
          HutatsuExecutorHostState.succeeded);
      expect(f.host.status.succeededCount, 1);
      expect(
        f.host.quotaStatus('contoh.ekstensi').inFlight,
        0,
      );
    });

    test(
        'incognito/identitas tertutup sebelum fetch, '
        'isKids jalan siklus107', () async {
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final f = Fixture(ctx: ctx);
        final result =
            await f.host.execute<String>(plan(manifest()));
        expect(result.block,
            HutatsuExecutorHostBlock.capabilityGate);
        expect(f.fetchCalls, 0);
        expect(f.interpretCalls, 0);
      }
      final kids = Fixture(
        ctx: context(isKids: true, adultToggle18: true),
      );
      final kidsResult =
          await kids.host.execute<String>(plan(manifest()));
      expect(kidsResult.succeeded, isTrue);
      expect(kids.fetchCalls, 1);
      expect(kids.interpretCalls, 1);
    });

    test(
        'konteks segar: berubah jadi isKids sesudah '
        'rencana tetap jalan siklus107', () async {
      final f = Fixture();
      final p = plan(manifest());
      f.ctx = context(isKids: true);
      final result = await f.host.execute<String>(p);
      expect(result.succeeded, isTrue);
      expect(f.fetchCalls, 1);
      expect(f.interpretCalls, 1);
    });

    test('pin entry beda ditolak gate sebelum fetch',
        () async {
      final f = Fixture();
      final result = await f.host
          .execute<String>(plan(manifest(), pin: otherPin));
      expect(result.gateDecision,
          HutatsuPluginCapabilityGateDecision.entryPinMismatch);
      expect(f.fetchCalls, 0);
    });

    test('NSFW tanpa toggle dan konten dewasa ditahan',
        () async {
      final f = Fixture();
      final nsfw = await f.host
          .execute<String>(plan(manifest(nsfw: true)));
      expect(nsfw.block,
          HutatsuExecutorHostBlock.capabilityGate);
      final adult = await f.host.execute<String>(
        plan(manifest(), contentIsAdult: true),
      );
      expect(adult.block,
          HutatsuExecutorHostBlock.capabilityGate);
      expect(f.fetchCalls, 0);
    });

    test('fetch host asing/subdomain/port/blacklist ditolak',
        () async {
      for (final url in [
        'https://evil.example.com/search?q=uji',
        'https://sub.plugins.example.com/search?q=uji',
        'https://plugins.example.com:8443/search?q=uji',
        'https://animeindo.cloud/search?q=uji',
        'https://plugins.example.com/search?token=abc',
        'http://plugins.example.com/search?q=uji',
      ]) {
        final f = Fixture();
        final result = await f.host
            .execute<String>(plan(manifest(), fetchUrl: url));
        expect(result.block,
            HutatsuExecutorHostBlock.invalidPlan,
            reason: url);
        expect(f.fetchCalls, 0, reason: url);
      }
    });

    test('parameter kredensial/kontrol/bersarang ditolak',
        () async {
      for (final params in <Map<String, Object>>[
        {'token': 'abc'},
        {'url': 'https://evil.example.com'},
        {'query': 'a\u0001b'},
        {'query': 'a\u202eb'},
        {'query': 'a\ud800b'},
      ]) {
        final f = Fixture();
        final result = await f.host.execute<String>(
          plan(manifest(), parameters: params),
        );
        expect(result.block,
            HutatsuExecutorHostBlock.invalidPlan);
        expect(f.fetchCalls, 0);
      }
    });

    test('komunitas wajib pilihan eksplisit + karantina + label',
        () async {
      final f = Fixture();
      final notSelected = await f.host.execute<String>(plan(
        manifest(),
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
      ));
      expect(notSelected.block,
          HutatsuExecutorHostBlock.communityNotSelected);
      expect(notSelected.unverifiedCommunityLabel, isTrue);

      final quarantined = await f.host.execute<String>(plan(
        manifest(),
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
        communityExplicitlySelected: true,
        quarantineUntilMs: f.now + 5000,
      ));
      expect(quarantined.block,
          HutatsuExecutorHostBlock.quarantined);
      expect(quarantined.retryAfterMs, 5000);
      expect(f.fetchCalls, 0);

      final ok = await f.host.execute<String>(plan(
        manifest(),
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
        communityExplicitlySelected: true,
        quarantineUntilMs: f.now - 1,
      ));
      expect(ok.succeeded, isTrue);
      expect(ok.unverifiedCommunityLabel, isTrue);
    });

    test('tanpa interpreter tidak mengonsumsi kuota',
        () async {
      final f = Fixture(withInterpreter: false);
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.block,
          HutatsuExecutorHostBlock.unsupportedHook);
      expect(f.fetchCalls, 0);
      expect(
        f.host.quotaStatus('contoh.ekstensi').callsInWindow,
        0,
      );
    });

    test('429 dihormati tanpa retry, retryAfter jujur',
        () async {
      final f = Fixture(statusCode: 429, retryAfterSeconds: 30);
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.failure,
          HutatsuExecutorHostFailure.upstreamRateLimited);
      expect(result.retryAfterMs, 30000);
      expect(f.fetchCalls, 1);
      expect(f.interpretCalls, 0);
    });

    test('redirect 3xx tidak diikuti', () async {
      final f = Fixture(statusCode: 302);
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.failure,
          HutatsuExecutorHostFailure.upstreamStatus);
      expect(f.interpretCalls, 0);
    });

    test('declared length di atas cap 2MiB ditolak awal',
        () async {
      final f = Fixture(
        declaredLength: hutatsuExecutorHostMaxFetchBytes + 1,
      );
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.failure,
          HutatsuExecutorHostFailure.responseTooLarge);
      expect(f.interpretCalls, 0);
    });

    test('chunk streaming melebihi cap memperketat entry',
        () async {
      final f = Fixture(chunks: [List.filled(2048, 65)]);
      final result = await f.host.execute<String>(plan(
        manifest(),
        quotaRequest: const HutatsuRuntimeQuotaRequest(
          maxResponseBytes: 1024,
        ),
      ));
      expect(result.failure,
          HutatsuExecutorHostFailure.responseTooLarge);
      expect(f.interpretCalls, 0);
    });

    test('galat transport/interpreter tidak bocor rincian',
        () async {
      final f = Fixture(transportThrows: true);
      final r1 =
          await f.host.execute<String>(plan(manifest()));
      expect(r1.failure,
          HutatsuExecutorHostFailure.fetchFailed);
      expect(r1.messageId.contains('rahasia'), isFalse);

      final g = Fixture(interpreterThrows: true);
      final r2 =
          await g.host.execute<String>(plan(manifest()));
      expect(r2.failure,
          HutatsuExecutorHostFailure.interpreterFailed);
      expect(r2.messageId.contains('rahasia'), isFalse);
    });

    test('rate-limit kuota menahan sebelum fetch berikutnya',
        () async {
      final f = Fixture(
        policy: const HutatsuRuntimeQuotaPolicy(
          maxCallsPerWindow: 1,
        ),
      );
      final first =
          await f.host.execute<String>(plan(manifest()));
      expect(first.succeeded, isTrue);
      final second =
          await f.host.execute<String>(plan(manifest()));
      expect(second.block, HutatsuExecutorHostBlock.quota);
      expect(second.quotaDecision,
          HutatsuRuntimeQuotaDecision.rateLimited);
      expect(f.fetchCalls, 1);
    });

    test('timeout deadline lease ditegakkan host', () async {
      final host = HutatsuExecutorHost(
        contextProvider: context,
        transport: (url,
            {required timeout,
            required maxResponseBytes,
            required abortSignal}) async {
          await Future<void>.delayed(
            const Duration(milliseconds: 400),
          );
          return HutatsuExecutorHostFetchResponse(
            statusCode: 200,
            body: Stream.value(utf8.encode('{}')),
          );
        },
        interpreters: {
          HutatsuPluginCapability.searchProvide: (_) => 'x',
        },
        policy: const HutatsuRuntimeQuotaPolicy(
          timeoutMs: 100,
        ),
      );
      final result =
          await host.execute<String>(plan(manifest()));
      expect(result.failure,
          HutatsuExecutorHostFailure.timedOut);
      expect(host.status.failedCount, 1);
      expect(host.status.succeededCount, 0);
    });

    test('dispose membatalkan berjalan + menahan baru',
        () async {
      final gate = Completer<void>();
      final host = HutatsuExecutorHost(
        contextProvider: context,
        transport: (url,
            {required timeout,
            required maxResponseBytes,
            required abortSignal}) async {
          await gate.future;
          return HutatsuExecutorHostFetchResponse(
            statusCode: 200,
            body: Stream.value(utf8.encode('{}')),
          );
        },
        interpreters: {
          HutatsuPluginCapability.searchProvide: (_) => 'x',
        },
      );
      final running = host.execute<String>(plan(manifest()));
      await Future<void>.delayed(
        const Duration(milliseconds: 20),
      );
      host.dispose();
      final result = await running;
      expect(result.failure,
          HutatsuExecutorHostFailure.cancelled);
      gate.complete();
      final after =
          await host.execute<String>(plan(manifest()));
      expect(after.block, HutatsuExecutorHostBlock.disposed);
      expect(host.status.state,
          HutatsuExecutorHostState.disposed);
    });

    test('rencana tanpa fetch tetap gate+kuota+interpret',
        () async {
      final f = Fixture();
      final result = await f.host
          .execute<String>(plan(manifest(), fetchUrl: null));
      expect(result.succeeded, isTrue);
      expect(result.value, 'hasil:0');
      expect(f.fetchCalls, 0);
    });

    test('emoji pasangan surrogate sah lolos parameter',
        () async {
      final f = Fixture();
      final result = await f.host.execute<String>(plan(
        manifest(),
        parameters: const {'query': 'uji \ud83d\ude00'},
      ));
      expect(result.succeeded, isTrue);
    });

    test('listener melempar tidak menggagalkan operasi',
        () async {
      final f = Fixture();
      f.host.addListener((_) => throw StateError('ui'));
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.succeeded, isTrue);
    });

    test(
        'flip ke isKids selama fetch tidak membuang '
        'byte respons siklus107', () async {
      late Fixture f;
      f = Fixture(onFetch: () {
        f.ctx = context(isKids: true, adultToggle18: true);
      });
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.succeeded, isTrue);
      expect(f.fetchCalls, 1);
      expect(f.interpretCalls, 1);
      expect(result.value, isNotNull);
      expect(f.host.status.blockedCount, 0);
      expect(f.host.status.succeededCount, 1);
    });

    test('persetujuan dicabut selama fetch ditahan ulang',
        () async {
      late Fixture f;
      f = Fixture(onFetch: () {
        f.ctx = context(approved: const {});
      });
      final result =
          await f.host.execute<String>(plan(manifest()));
      expect(result.block,
          HutatsuExecutorHostBlock.capabilityGate);
      expect(f.interpretCalls, 0);
    });

    test('komunitas tanpa catatan karantina fail-closed',
        () async {
      final f = Fixture();
      final result = await f.host.execute<String>(plan(
        manifest(),
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
        communityExplicitlySelected: true,
      ));
      expect(result.block,
          HutatsuExecutorHostBlock.quarantined);
      expect(result.unverifiedCommunityLabel, isTrue);
      expect(f.fetchCalls, 0);
      expect(f.interpretCalls, 0);
    });

    test('galat transport tersanitasi dipetakan jujur',
        () async {
      final tooLarge = Fixture(
        transportErrorKind: HutatsuExecutorTransportErrorKind
            .responseTooLarge,
      );
      final r1 = await tooLarge.host
          .execute<String>(plan(manifest()));
      expect(r1.failure,
          HutatsuExecutorHostFailure.responseTooLarge);
      expect(tooLarge.lastTimeout, isNotNull);
      expect(tooLarge.lastTimeout! > Duration.zero, isTrue);

      final timedOut = Fixture(
        transportErrorKind:
            HutatsuExecutorTransportErrorKind.timedOut,
      );
      final r2 = await timedOut.host
          .execute<String>(plan(manifest()));
      expect(
          r2.failure, HutatsuExecutorHostFailure.timedOut);

      final network = Fixture(
        transportErrorKind:
            HutatsuExecutorTransportErrorKind.network,
      );
      final r3 = await network.host
          .execute<String>(plan(manifest()));
      expect(r3.failure,
          HutatsuExecutorHostFailure.fetchFailed);
      expect(r3.messageId.contains('rahasia'), isFalse);
    });

    test('galat stream tersanitasi dipetakan jujur',
        () async {
      final tooLarge = Fixture(
        streamErrorKind: HutatsuExecutorTransportErrorKind
            .responseTooLarge,
      );
      final r1 = await tooLarge.host
          .execute<String>(plan(manifest()));
      expect(r1.failure,
          HutatsuExecutorHostFailure.responseTooLarge);
      expect(tooLarge.interpretCalls, 0);

      final timedOut = Fixture(
        streamErrorKind:
            HutatsuExecutorTransportErrorKind.timedOut,
      );
      final r2 = await timedOut.host
          .execute<String>(plan(manifest()));
      expect(
          r2.failure, HutatsuExecutorHostFailure.timedOut);
    });
  });
}
