import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-ekstensi-executor-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> operationsJson() => {
      'search': {
        'url': 'https://api.example.com/search?q={query}&page={page}',
        'items': 'data.results',
        'fields': {
          'id': 'slug',
          'title': 'name',
          'cover': 'poster',
          'url': 'link',
          'nsfw': 'adult',
        },
      },
      'detail': {
        'url': 'https://api.example.com/title/{id}',
        'fields': {
          'id': 'slug',
          'title': 'name',
          'synopsis': 'overview',
          'cover': 'poster',
          'url': 'link',
          'nsfw': 'adult',
        },
      },
      'episodes': {
        'url': 'https://api.example.com/title/{id}/episodes',
        'items': 'episodes',
        'fields': {
          'id': 'episodeId',
          'title': 'name',
          'number': 'number',
          'url': 'link',
          'nsfw': 'adult',
        },
      },
    };

Map<String, dynamic> entryJson({
  String kind = 'extension',
  List<Object?> hooks = const [
    'catalogProvide',
    'searchProvide',
    'networkFetch',
  ],
  Object? operations,
  bool includeOperations = true,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.ekstensi',
    'version': '1.2.3',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    if (includeOperations) 'operations': operations ?? operationsJson(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  required List<int> entryBytes,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.catalogProvide,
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
    entryUrl: 'https://plugins.example.com/ekstensi/entry.json',
    artifactUrl: 'https://cdn.example.com/ekstensi.zip',
    sha256: artifactHash,
    entrySha256: hutatsuPluginSha256Hex(entryBytes),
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
    HutatsuPluginCapability.searchProvide,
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

HutatsuPluginDeclarativePlan plan({
  Map<String, dynamic>? entry,
  bool nsfw = false,
  HutatsuPluginGateContext? ctx,
}) {
  final bytes = entryBytesOf(entry);
  final plugin = manifest(entryBytes: bytes, nsfw: nsfw);
  final result = hutatsuPluginPrepareExecution(
    ctx ?? context(adultToggle18: nsfw),
    HutatsuPluginExecutionRequest(
      manifest: plugin,
      artifactBytes: artifactBytes,
      entryBytes: bytes,
      consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
  expect(result.isAllowed, isTrue, reason: result.message);
  return result.plan!;
}

final searchFixture = utf8.encode(
  jsonEncode({
    'data': {
      'results': [
        {
          'slug': 'judul-satu',
          'name': 'Judul Satu',
          'poster': 'https://img.example.com/satu.jpg',
          'link': 'https://example.com/title/judul-satu',
          'adult': false,
        },
        {
          'slug': 42,
          'name': 'Judul Dua',
          'poster': 'http://img.example.com/dua.jpg',
          'link': 'https://example.com/title/42',
        },
        {
          'slug': 'dewasa',
          'name': 'Judul Dewasa',
          'link': 'https://example.com/title/dewasa',
          'adult': true,
        },
        {'name': 'Tanpa Id'},
        'bukan-objek',
        {
          'slug': 'url-rusak',
          'name': 'URL Rusak',
          'link': 'javascript:alert(1)',
        },
      ],
    },
  }),
);

final detailFixture = utf8.encode(
  jsonEncode({
    'slug': 'judul-satu',
    'name': 'Judul Satu',
    'overview': 'Sinopsis judul satu.',
    'poster': 'https://img.example.com/satu.jpg',
    'link': 'https://example.com/title/judul-satu',
    'adult': false,
  }),
);

final episodesFixture = utf8.encode(
  jsonEncode({
    'episodes': [
      {
        'episodeId': 'ep-1',
        'name': 'Episode 1',
        'number': 1,
        'link': 'https://example.com/watch/ep-1',
      },
      {
        'episodeId': 'ep-2',
        'name': 'Episode 2.5',
        'number': '2.5',
        'link': 'https://example.com/watch/ep-2',
      },
      {
        'episodeId': 'ep-x',
        'name': 'Episode Rusak Nomor',
        'number': 'bukan-angka',
      },
    ],
  }),
);

void main() {
  group('executor deklaratif end-to-end fixture nyata', () {
    test('search/detail/episodes lewat rencana load terverifikasi',
        () async {
      final fetched = <Uri>[];
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (uri) async {
          fetched.add(uri);
          if (uri.path == '/search') return searchFixture;
          if (uri.path.endsWith('/episodes')) return episodesFixture;
          return detailFixture;
        },
      );
      addTearDown(executor.dispose);

      final search = await executor.search(
        context(),
        query: 'judul satu & dua',
        page: 2,
      );
      expect(search.isOk, isTrue, reason: search.message);
      expect(
        fetched.last.toString(),
        'https://api.example.com/search?q=judul%20satu%20%26%20dua&page=2',
      );
      expect(search.value!.map((item) => item.id), ['judul-satu', '42']);
      expect(search.value!.first.title, 'Judul Satu');
      expect(
        search.value!.first.coverUrl,
        'https://img.example.com/satu.jpg',
      );
      // Cover http tidak bersih dibuang jadi null, item tetap.
      expect(search.value!.last.coverUrl, isNull);
      // Dewasa tanpa toggle + tanpa id + bukan objek + URL
      // rusak = 4 dibuang, dinyatakan jujur.
      expect(search.droppedCount, 4);
      expect(search.truncated, isFalse);
      expect(executor.status, HutatsuPluginExecutorStatus.succeeded);
      expect(executor.lastOperation, HutatsuPluginOperationKind.search);
      expect(executor.lastItemCount, 2);

      final detail = await executor.detail(context(), id: 'judul-satu');
      expect(detail.isOk, isTrue, reason: detail.message);
      expect(detail.value!.title, 'Judul Satu');
      expect(detail.value!.synopsis, 'Sinopsis judul satu.');
      expect(fetched.last.path, '/title/judul-satu');

      final episodes = await executor.episodes(
        context(),
        id: 'judul-satu',
      );
      expect(episodes.isOk, isTrue, reason: episodes.message);
      expect(episodes.value!.length, 3);
      expect(episodes.value![0].number, 1);
      expect(episodes.value![1].number, 2.5);
      expect(episodes.value![2].number, isNull);
      expect(executor.lastItemCount, 3);
    });

    test('item NSFW tampil hanya dengan toggle 18+', () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => searchFixture,
      );
      addTearDown(executor.dispose);
      final result = await executor.search(
        context(adultToggle18: true),
        query: 'judul',
      );
      expect(result.isOk, isTrue);
      expect(
        result.value!.map((item) => item.id),
        contains('dewasa'),
      );
      expect(
        result.value!.firstWhere((item) => item.id == 'dewasa').nsfw,
        isTrue,
      );
    });

    test('id ter-encode tidak mengubah host/path tujuan', () async {
      Uri? seen;
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (uri) async {
          seen = uri;
          return utf8.encode(jsonEncode({'name': 'Tanpa Slug'}));
        },
      );
      addTearDown(executor.dispose);
      final result = await executor.detail(
        context(),
        id: '../../admin?x=1#frag',
      );
      expect(result.isOk, isTrue, reason: result.message);
      expect(seen!.host, 'api.example.com');
      expect(seen!.query, isEmpty);
      expect(seen!.fragment, isEmpty);
      expect(seen!.path, contains('%2F'));
    });
  });

  group('gate profil/capability/NSFW fail-closed', () {
    test('Kids/incognito/identitas/NSFW ditahan sebelum fetch',
        () async {
      var fetchCount = 0;
      Future<List<int>> fetch(Uri uri) async {
        fetchCount++;
        return searchFixture;
      }

      final executor = HutatsuPluginExecutor(plan: plan(), fetch: fetch);
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(isKids: true), query: 'x'))
            .decision,
        HutatsuPluginExecutorDecision.kidsProfile,
      );
      expect(executor.status, HutatsuPluginExecutorStatus.blocked);
      expect(
        (await executor.search(context(isIncognito: true), query: 'x'))
            .decision,
        HutatsuPluginExecutorDecision.incognito,
      );
      expect(
        (await executor.search(
          context(identityLoaded: false),
          query: 'x',
        ))
            .decision,
        HutatsuPluginExecutorDecision.identityNotLoaded,
      );
      expect(fetchCount, 0);

      final nsfwExecutor = HutatsuPluginExecutor(
        plan: plan(nsfw: true),
        fetch: fetch,
      );
      addTearDown(nsfwExecutor.dispose);
      expect(nsfwExecutor.plan.nsfw, isTrue);
      expect(
        (await nsfwExecutor.search(context(), query: 'x')).decision,
        HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle,
      );
      expect(fetchCount, 0);
      final allowed = await nsfwExecutor.search(
        context(adultToggle18: true),
        query: 'x',
      );
      expect(allowed.isOk, isTrue);
      expect(fetchCount, 1);
    });

    test('networkFetch tanpa persetujuan eksplisit ditahan', () async {
      var fetchCount = 0;
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async {
          fetchCount++;
          return searchFixture;
        },
      );
      addTearDown(executor.dispose);
      final result = await executor.search(
        context(approved: const {}),
        query: 'x',
      );
      expect(
        result.decision,
        HutatsuPluginExecutorDecision.capabilityNotApproved,
      );
      expect(fetchCount, 0);
    });

    test('rencana manual tanpa hook operasi ditahan', () async {
      final spec = hutatsuPluginParseOperations(operationsJson(), const [
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.networkFetch,
      ])!;
      final manualPlan = HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.ekstensi',
        version: '1.2.3',
        kind: HutatsuPluginKind.extension,
        hooks: const {HutatsuPluginCapability.networkFetch},
        capabilities: const {
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        },
        provides: const {},
        operations: spec,
      );
      var fetchCount = 0;
      final executor = HutatsuPluginExecutor(
        plan: manualPlan,
        fetch: (_) async {
          fetchCount++;
          return searchFixture;
        },
      );
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(), query: 'x')).decision,
        HutatsuPluginExecutorDecision.capabilityNotApproved,
      );
      expect(fetchCount, 0);
    });

    test('entry lama tanpa operasi: operasi tidak dinyatakan',
        () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(entry: entryJson(includeOperations: false)),
        fetch: (_) async => searchFixture,
      );
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(), query: 'x')).decision,
        HutatsuPluginExecutorDecision.operationNotDeclared,
      );
    });

    test('detail NSFW tanpa toggle tidak mengembalikan data',
        () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => utf8.encode(
          jsonEncode({'name': 'Dewasa', 'adult': true}),
        ),
      );
      addTearDown(executor.dispose);
      final result = await executor.detail(context(), id: 'dewasa');
      expect(
        result.decision,
        HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle,
      );
      expect(result.value, isNull);
    });
  });

  group('batas timeout/cap/respons', () {
    test('timeout fetch dinyatakan timeout', () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        timeout: const Duration(milliseconds: 30),
        fetch: (_) => Future.delayed(
          const Duration(milliseconds: 300),
          () => searchFixture,
        ),
      );
      addTearDown(executor.dispose);
      final result = await executor.search(context(), query: 'x');
      expect(result.decision, HutatsuPluginExecutorDecision.timeout);
      expect(executor.status, HutatsuPluginExecutorStatus.failed);
    });

    test('respons melewati cap byte ditolak', () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        maxResponseBytes: 16,
        fetch: (_) async => searchFixture,
      );
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(), query: 'x')).decision,
        HutatsuPluginExecutorDecision.responseTooLarge,
      );
    });

    test('cap item memotong dan menyatakan truncated', () async {
      final many = utf8.encode(
        jsonEncode({
          'data': {
            'results': [
              for (var i = 0; i < 10; i++)
                {'slug': 'id-$i', 'name': 'Judul $i'},
            ],
          },
        }),
      );
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        maxItems: 3,
        fetch: (_) async => many,
      );
      addTearDown(executor.dispose);
      final result = await executor.search(context(), query: 'x');
      expect(result.isOk, isTrue);
      expect(result.value!.length, 3);
      expect(result.truncated, isTrue);
      expect(result.droppedCount, 7);
    });

    test('JSON kunci duplikat / bukan objek / items hilang ditolak',
        () async {
      for (final body in [
        '{"data":{"results":[]},"data":{"results":[]}}',
        '[]',
        '{"data":{}}',
        '{"data":{"results":{}}}',
        'bukan json',
      ]) {
        final executor = HutatsuPluginExecutor(
          plan: plan(),
          fetch: (_) async => utf8.encode(body),
        );
        final result = await executor.search(context(), query: 'x');
        expect(
          result.decision,
          HutatsuPluginExecutorDecision.responseInvalid,
          reason: body,
        );
        executor.dispose();
      }
    });

    test('fetch melempar dinyatakan fetchFailed tanpa rincian',
        () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => throw StateError('rahasia-query-pengguna'),
      );
      addTearDown(executor.dispose);
      final result = await executor.search(context(), query: 'x');
      expect(result.decision, HutatsuPluginExecutorDecision.fetchFailed);
      expect(result.message, isNot(contains('rahasia')));
    });

    test('operasi bersamaan busy, status tetap milik yang berjalan',
        () async {
      final completer = Completer<List<int>>();
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) => completer.future,
      );
      addTearDown(executor.dispose);
      final first = executor.search(context(), query: 'satu');
      final second = await executor.detail(context(), id: 'judul-satu');
      expect(second.decision, HutatsuPluginExecutorDecision.busy);
      expect(executor.status, HutatsuPluginExecutorStatus.running);
      completer.complete(searchFixture);
      expect((await first).isOk, isTrue);
      expect(executor.status, HutatsuPluginExecutorStatus.succeeded);
    });

    test('dispose saat fetch: hasil dibuang', () async {
      final completer = Completer<List<int>>();
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) => completer.future,
      );
      final pending = executor.search(context(), query: 'satu');
      executor.dispose();
      completer.complete(searchFixture);
      expect(
        (await pending).decision,
        HutatsuPluginExecutorDecision.disposed,
      );
      expect(
        (await executor.search(context(), query: 'dua')).decision,
        HutatsuPluginExecutorDecision.disposed,
      );
    });

    test('konfigurasi batas tidak sah ditolak konstruktor', () {
      expect(
        () => HutatsuPluginExecutor(
          plan: plan(),
          fetch: (_) async => searchFixture,
          timeout: Duration.zero,
        ),
        throwsArgumentError,
      );
      expect(
        () => HutatsuPluginExecutor(
          plan: plan(),
          fetch: (_) async => searchFixture,
          maxResponseBytes:
              hutatsuPluginExecutorMaxResponseBytesCap + 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => HutatsuPluginExecutor(
          plan: plan(),
          fetch: (_) async => searchFixture,
          maxItems: 0,
        ),
        throwsArgumentError,
      );
    });

    test('masukan tidak sah ditolak sebelum fetch', () async {
      var fetchCount = 0;
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async {
          fetchCount++;
          return searchFixture;
        },
      );
      addTearDown(executor.dispose);
      for (final query in ['', '   ', 'x' * 201, 'a\nb']) {
        expect(
          (await executor.search(context(), query: query)).decision,
          HutatsuPluginExecutorDecision.invalidInput,
          reason: query,
        );
      }
      expect(
        (await executor.search(context(), query: 'x', page: 0)).decision,
        HutatsuPluginExecutorDecision.invalidInput,
      );
      expect(
        (await executor.detail(context(), id: ' spasi')).decision,
        HutatsuPluginExecutorDecision.invalidInput,
      );
      expect(fetchCount, 0);
    });
  });

  group('parser operasi entry fail-closed', () {
    HutatsuPluginEntryReject? rejectOf(Map<String, dynamic> entry) =>
        hutatsuPluginParseEntry(entryBytesOf(entry)).reject;

    Map<String, dynamic> withSearch(Map<String, dynamic> search) {
      final operations = operationsJson();
      operations['search'] = search;
      return entryJson(operations: operations);
    }

    test('operasi sah terparse dan tak bisa diubah', () {
      final result = hutatsuPluginParseEntry(entryBytesOf());
      expect(result.isOk, isTrue);
      final operations = result.entry!.operations;
      expect(operations.length, 3);
      expect(
        operations[HutatsuPluginOperationKind.search]!.itemsPath,
        'data.results',
      );
      expect(
        () => operations.remove(HutatsuPluginOperationKind.search),
        throwsUnsupportedError,
      );
      expect(
        () => operations[HutatsuPluginOperationKind.search]!
            .fields['id'] = 'lain',
        throwsUnsupportedError,
      );
    });

    test('template tidak aman ditolak badOperations', () {
      final fields = {'id': 'slug', 'title': 'name'};
      for (final url in [
        'http://api.example.com/search?q={query}',
        'https://{query}.example.com/search',
        'https://api.example.com/search?q={token}',
        'https://api.example.com/search?api_key=abc&q={query}',
        'https://api.example.com/token/search?q={query}',
        'https://animeindo.cloud/search?q={query}',
        'https://sub.myanimeku.com/search?q={query}',
        'https://127.0.0.1/search?q={query}',
        'https://user:pass@api.example.com/search?q={query}',
        'https://api.example.com/search?q={query}#frag',
        'https://api.example.com/search',
        'https://api.example.com/search?q={query',
        'HTTPS://api.example.com/search?q={query}',
      ]) {
        expect(
          rejectOf(withSearch({
            'url': url,
            'items': 'data.results',
            'fields': fields,
          })),
          HutatsuPluginEntryReject.badOperations,
          reason: url,
        );
      }
    });

    test('bentuk operasi tidak sah ditolak', () {
      final fields = {'id': 'slug', 'title': 'name'};
      final cases = <Map<String, dynamic>>[
        // items hilang untuk search
        {
          'url': 'https://api.example.com/search?q={query}',
          'fields': fields,
        },
        // peran field tak dikenal
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'data.results',
          'fields': {...fields, 'stream': 'url'},
        },
        // field wajib hilang
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'data.results',
          'fields': {'id': 'slug'},
        },
        // nama field kredensial
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'data.results',
          'fields': {'id': 'slug', 'title': 'accessToken'},
        },
        // path item terlalu dalam / segmen kredensial
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'a.b.c.d.e',
          'fields': fields,
        },
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'data.token',
          'fields': fields,
        },
        // field operasi tak dikenal
        {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'data.results',
          'fields': fields,
          'headers': {'x': 'y'},
        },
      ];
      for (final search in cases) {
        expect(
          rejectOf(withSearch(search)),
          HutatsuPluginEntryReject.badOperations,
          reason: '$search',
        );
      }
      // detail tidak boleh membawa items
      final operations = operationsJson();
      (operations['detail'] as Map<String, dynamic>)['items'] = 'data';
      expect(
        rejectOf(entryJson(operations: operations)),
        HutatsuPluginEntryReject.badOperations,
      );
      // operasi tak dikenal
      final unknown = operationsJson();
      unknown['stream'] = unknown['search'];
      expect(
        rejectOf(entryJson(operations: unknown)),
        HutatsuPluginEntryReject.badOperations,
      );
      // operations kosong / bukan objek
      expect(
        rejectOf(entryJson(operations: <String, dynamic>{})),
        HutatsuPluginEntryReject.badOperations,
      );
      expect(
        rejectOf(entryJson(operations: 'search')),
        HutatsuPluginEntryReject.badOperations,
      );
    });

    test('operasi tanpa hook wajib / jenis bukan extension ditolak',
        () {
      expect(
        rejectOf(entryJson(hooks: const [
          'catalogProvide',
          'searchProvide',
        ])),
        HutatsuPluginEntryReject.badOperations,
        reason: 'tanpa networkFetch',
      );
      expect(
        rejectOf(entryJson(hooks: const [
          'searchProvide',
          'networkFetch',
        ])),
        HutatsuPluginEntryReject.badOperations,
        reason: 'detail/episodes tanpa catalogProvide',
      );
      expect(
        rejectOf(entryJson(
          kind: 'metadata',
          hooks: const ['metadataProvide', 'networkFetch'],
        )),
        HutatsuPluginEntryReject.badOperations,
      );
    });
  });

  group('review adversarial fix', () {
    test('NSFW non-bool fail-closed, judul bidi dibuang, duplikat id',
        () async {
      final body = utf8.encode(jsonEncode({
        'data': {
          'results': [
            {'slug': 'a', 'name': 'Aman', 'adult': 'true'},
            {'slug': 'b', 'name': 'Judul\u202ePalsu'},
            {'slug': 'c', 'name': 'Satu'},
            {'slug': 'c', 'name': 'Duplikat'},
          ],
        },
      }));
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => body,
      );
      addTearDown(executor.dispose);
      final result = await executor.search(context(), query: 'x');
      expect(result.isOk, isTrue);
      expect(result.value!.map((i) => i.id), ['c']);
      expect(result.droppedCount, 3);
    });

    test('detail id tak cocok / NSFW non-bool ditolak', () async {
      for (final body in [
        {'slug': 'lain', 'name': 'Lain'},
        {'slug': 'judul-satu', 'name': 'Satu', 'adult': 1},
      ]) {
        final executor = HutatsuPluginExecutor(
          plan: plan(),
          fetch: (_) async => utf8.encode(jsonEncode(body)),
        );
        final result =
            await executor.detail(context(), id: 'judul-satu');
        expect(
          result.decision,
          HutatsuPluginExecutorDecision.responseInvalid,
          reason: '$body',
        );
        executor.dispose();
      }
    });

    test('spec manual http tidak bypass parser', () async {
      var fetchCount = 0;
      final manualPlan = HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.ekstensi',
        version: '1.2.3',
        kind: HutatsuPluginKind.extension,
        hooks: const {
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        },
        capabilities: const {
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        },
        provides: const {},
        operations: {
          HutatsuPluginOperationKind.search: HutatsuPluginOperationSpec(
            kind: HutatsuPluginOperationKind.search,
            urlTemplate: 'http://api.example.com/search?q={query}',
            itemsPath: 'results',
            fields: const {'id': 'slug', 'title': 'name'},
          ),
        },
      );
      final executor = HutatsuPluginExecutor(
        plan: manualPlan,
        fetch: (_) async {
          fetchCount++;
          return searchFixture;
        },
      );
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(), query: 'x')).decision,
        HutatsuPluginExecutorDecision.operationNotDeclared,
      );
      expect(fetchCount, 0);
    });

    test('gate Kids mendahului validasi input', () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => searchFixture,
      );
      addTearDown(executor.dispose);
      expect(
        (await executor.search(context(isKids: true), query: ''))
            .decision,
        HutatsuPluginExecutorDecision.kidsProfile,
      );
      expect(executor.status, HutatsuPluginExecutorStatus.blocked);
    });

    test('listener melempar tidak menggagalkan operasi', () async {
      final executor = HutatsuPluginExecutor(
        plan: plan(),
        fetch: (_) async => searchFixture,
      );
      addTearDown(executor.dispose);
      executor.addListener(() => throw StateError('ui rusak'));
      final result = await executor.search(context(), query: 'x');
      expect(result.isOk, isTrue);
    });
  });
}
