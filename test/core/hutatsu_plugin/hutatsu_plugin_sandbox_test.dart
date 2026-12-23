import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> entryBytes({
  String id = 'contoh.ekstensi',
  String version = '1.0.0',
  String runtime = 'declarative',
  List<String> hooks = const [
    'catalogProvide',
    'networkFetch',
    'ownStorage',
  ],
  Map<String, Object?> extra = const {},
}) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'version': version,
      'kind': 'extension',
      'runtime': runtime,
      'hooks': hooks,
      'provides': {'catalog': true, 'search': false},
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  bool nsfw = false,
  String entryUrl = 'https://plugins.example.com/ext/entry.json',
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.catalogProvide,
    HutatsuPluginCapability.networkFetch,
    HutatsuPluginCapability.ownStorage,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: 'https://cdn.example.com/ext.zip',
    sha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
    entrySha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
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

HutatsuPluginSandboxOpenResult open({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  List<int>? entry,
  String? pin,
  bool enabled = true,
  int budget = hutatsuPluginSandboxMaxInvocations,
}) {
  final entryData = entry ?? entryBytes();
  return HutatsuPluginSandbox.open(
    context: ctx ?? context(),
    manifest: plugin ?? manifest(),
    entryBytes: entryData,
    entrySha256: pin ?? hutatsuPluginSha256Hex(entryData),
    enabledForProfile: enabled,
    invocationBudget: budget,
  );
}

void main() {
  group('sandbox deklaratif 4.1', () {
    test('buka + invokasi rencana fetch ter-proxy host '
        'allowlist persis', () {
      final result = open();
      expect(result.isOpened, isTrue);
      final session = result.session!;
      expect(session.allowedFetchHosts, {
        'plugins.example.com',
        'cdn.example.com',
      });
      expect(session.provides, {'catalog': true, 'search': false});
      expect(
        () => session.provides['catalog'] = false,
        throwsUnsupportedError,
      );

      final params = <String, Object?>{'query': 'naruto', 'page': 1};
      final invoke = session.invoke(
        context: context(),
        hook: HutatsuPluginCapability.catalogProvide,
        parameters: params,
        fetchUrl:
            'https://plugins.example.com/api/catalog?q=naruto',
      );
      expect(invoke.isAllowed, isTrue);
      final plan = invoke.plan!;
      expect(plan.fetch!.method, 'GET');
      expect(plan.fetch!.host, 'plugins.example.com');
      expect(plan.fetch!.headers, isEmpty);
      expect(
        plan.fetch!.maxResponseBytes,
        hutatsuPluginSandboxFetchMaxResponseBytes,
      );
      expect(plan.storageAllowed, isTrue);
      params['query'] = 'diubah';
      expect(plan.parameters['query'], 'naruto');
      expect(
        () => plan.parameters['query'] = 'x',
        throwsUnsupportedError,
      );
    });

    test('incognito/identitas/NSFW menolak sebelum '
        'entry ditafsirkan, konteks umur tidak memblokir', () {
      // Entry runtime js: bila entry ditafsirkan lebih
      // dulu keputusannya runtimeNotDeclarative.
      final jsEntry = entryBytes(runtime: 'js');
      expect(
        open(ctx: context(isKids: true), entry: jsEntry).decision,
        HutatsuPluginSandboxOpenDecision.runtimeNotDeclarative,
      );
      expect(open(ctx: context(isKids: true)).isOpened, isTrue);
      expect(
        open(
          ctx: context(isKids: true, isIncognito: true),
          entry: jsEntry,
        ).decision,
        HutatsuPluginSandboxOpenDecision.incognito,
      );
      expect(
        open(ctx: context(isIncognito: true), entry: jsEntry)
            .decision,
        HutatsuPluginSandboxOpenDecision.incognito,
      );
      expect(
        open(ctx: context(identityLoaded: false), entry: jsEntry)
            .decision,
        HutatsuPluginSandboxOpenDecision.identityNotLoaded,
      );
      expect(
        open(plugin: manifest(nsfw: true), entry: jsEntry).decision,
        HutatsuPluginSandboxOpenDecision.nsfwNeedsAdultToggle,
      );
      expect(
        open(
          plugin: manifest(nsfw: true),
          ctx: context(adultToggle18: true),
        ).isOpened,
        isTrue,
      );
    });

    test('hash pin, runtime, identitas, hooks subset, '
        'kredensial, duplikat fail-closed', () {
      expect(
        open(pin: '0' * 64).decision,
        HutatsuPluginSandboxOpenDecision.entryHashMismatch,
      );
      expect(
        open(entry: entryBytes(runtime: 'js')).decision,
        HutatsuPluginSandboxOpenDecision.runtimeNotDeclarative,
      );
      expect(
        open(entry: entryBytes(runtime: 'dart')).decision,
        HutatsuPluginSandboxOpenDecision.runtimeNotDeclarative,
      );
      expect(
        open(entry: entryBytes(id: 'lain.ekstensi')).decision,
        HutatsuPluginSandboxOpenDecision.identityMismatch,
      );
      expect(
        open(
          entry: entryBytes(hooks: const ['searchProvide']),
        ).decision,
        HutatsuPluginSandboxOpenDecision.hooksNotSubset,
      );
      expect(
        open(
          entry: entryBytes(extra: const {'apiKey': 'rahasia'}),
        ).decision,
        HutatsuPluginSandboxOpenDecision.credentialField,
      );
      final duplicate = utf8.encode(
        '{"schemaVersion":1,"id":"contoh.ekstensi",'
        '"id":"contoh.ekstensi","version":"1.0.0",'
        '"kind":"extension","runtime":"declarative",'
        '"hooks":["catalogProvide"]}',
      );
      expect(
        open(entry: duplicate).decision,
        HutatsuPluginSandboxOpenDecision.duplicateKey,
      );
    });

    test('belum aktif per profil, hook sensitif tanpa '
        'persetujuan, budget rusak, manifest URL '
        'non-kanonik ditolak', () {
      expect(
        open(enabled: false).decision,
        HutatsuPluginSandboxOpenDecision.notEnabledForProfile,
      );
      expect(
        open(ctx: context(approved: const {})).decision,
        HutatsuPluginSandboxOpenDecision
            .sensitiveHookNotApproved,
      );
      expect(
        open(budget: 0).decision,
        HutatsuPluginSandboxOpenDecision.budgetInvalid,
      );
      expect(
        open(budget: hutatsuPluginSandboxMaxInvocations + 1)
            .decision,
        HutatsuPluginSandboxOpenDecision.budgetInvalid,
      );
      expect(
        open(
          plugin: manifest(
            entryUrl: 'https://animeindo.cloud/entry.json',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
      expect(
        open(
          plugin: manifest(
            entryUrl: 'https://PLUGINS.example.com/entry.json',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    });

    test('konteks segar invokasi: incognito/NSFW '
        'berubah sesudah buka tetap tertutup, konteks umur '
        'tidak memblokir, budget tidak terpakai', () {
      final session = open().session!;
      final before = session.remainingInvocations;
      expect(
        session
            .invoke(
              context: context(isKids: true),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .isAllowed,
        isTrue,
      );
      expect(
        session
            .invoke(
              context: context(isKids: true, isIncognito: true),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.incognito,
      );
      expect(
        session
            .invoke(
              context: context(isIncognito: true),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.incognito,
      );
      expect(
        session
            .invoke(
              context: context(identityLoaded: false),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.identityNotLoaded,
      );
      expect(session.remainingInvocations, before - 1);

      final nsfwSession = open(
        plugin: manifest(nsfw: true),
        ctx: context(adultToggle18: true),
      ).session!;
      expect(
        nsfwSession
            .invoke(
              context: context(adultToggle18: false),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision
            .nsfwNeedsAdultToggle,
      );
    });

    test('hook tak terdeklarasi dan persetujuan sensitif '
        'dicabut ditolak', () {
      final session = open().session!;
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.searchProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.hookNotDeclared,
      );
      expect(
        session
            .invoke(
              context: context(approved: const {}),
              hook: HutatsuPluginCapability.networkFetch,
              fetchUrl: 'https://plugins.example.com/api',
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision
            .sensitiveHookNotApproved,
      );
    });

    test('parameter kredensial/kontrol/bersarang/kontrol '
        'teks/terlalu banyak ditolak', () {
      final session = open().session!;
      HutatsuPluginSandboxInvokeDecision invokeWith(
        Map<String, Object?> params,
      ) => session
          .invoke(
            context: context(),
            hook: HutatsuPluginCapability.catalogProvide,
            parameters: params,
          )
          .decision;
      expect(
        invokeWith(const {'token': 'abc'}),
        HutatsuPluginSandboxInvokeDecision.credentialParameter,
      );
      expect(
        invokeWith(const {'url': 'https://evil.example.com'}),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith(const {'headers': 'x'}),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith(const {
          'nested': {'a': 1},
        }),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith(const {'query': 'a\u202eb'}),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith({
          for (var i = 0; i < 17; i++) 'k$i': i,
        }),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith({'query': 'x' * 513}),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
      expect(
        invokeWith(const {'query': '\ud800'}),
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
    });

    test('fetch host lain/subdomain/blacklist/http/query '
        'kredensial ditolak; tanpa hook networkFetch '
        'ditolak', () {
      final session = open().session!;
      HutatsuPluginSandboxInvokeDecision fetch(String url) =>
          session
              .invoke(
                context: context(),
                hook: HutatsuPluginCapability.catalogProvide,
                fetchUrl: url,
              )
              .decision;
      expect(
        fetch('https://evil.example.com/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('https://sub.plugins.example.com/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('https://animeindo.cloud/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('http://plugins.example.com/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('https://plugins.example.com/api?token=abc'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('https://user@plugins.example.com/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
      expect(
        fetch('https://plugins.example.com:8443/api'),
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );

      final noNetwork = open(
        plugin: manifest(
          capabilities: const [
            HutatsuPluginCapability.catalogProvide,
          ],
        ),
        entry: entryBytes(hooks: const ['catalogProvide']),
        ctx: context(approved: const {}),
      ).session!;
      expect(
        noNetwork
            .invoke(
              context: context(approved: const {}),
              hook: HutatsuPluginCapability.catalogProvide,
              fetchUrl: 'https://plugins.example.com/api',
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.fetchNotAllowed,
      );
      // Hook networkFetch wajib menyebut target.
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.networkFetch,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
    });

    test('budget habis dan close reversibel fail-closed',
        () {
      final session = open(budget: 2).session!;
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.catalogProvide,
              parameters: const {'token': 'x'},
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.credentialParameter,
      );
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .isAllowed,
        isTrue,
      );
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.budgetExhausted,
      );
      session.close();
      session.close();
      expect(session.isClosed, isTrue);
      expect(
        session.allowsHook(
          HutatsuPluginCapability.catalogProvide,
        ),
        isFalse,
      );
      expect(
        session
            .invoke(
              context: context(),
              hook: HutatsuPluginCapability.catalogProvide,
            )
            .decision,
        HutatsuPluginSandboxInvokeDecision.sessionClosed,
      );
    });
  });
}
