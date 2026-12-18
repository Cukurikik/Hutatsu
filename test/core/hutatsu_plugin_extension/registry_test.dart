import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

HutatsuExtPluginHooks hooks({
  HutatsuExtPluginCatalogHook? catalog,
  HutatsuExtPluginSearchHook? search,
  HutatsuExtPluginDetailHook? detail,
  HutatsuExtPluginEpisodesHook? episodes,
  HutatsuExtPluginSourcesHook? sources,
  HutatsuExtPluginSubtitlesHook? subtitles,
}) {
  return HutatsuExtPluginHooks(
    catalog: catalog ??
        (_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                title: 'Judul Contoh',
                url: Uri.parse('https://film.example/detail/1'),
                coverUrl: Uri.parse('https://embed.example/cover/1.jpg'),
              ),
            ],
    search: search ??
        (input) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                title: 'Hasil ${input.query}',
                url: Uri.parse('https://film.example/detail/2'),
              ),
            ],
    detail: detail ??
        (input) => HutatsuExtPluginDetail(
              title: 'Judul Contoh',
              url: input.url,
              description: 'Deskripsi contoh.',
              genres: const <String>['Drama'],
              year: 2026,
            ),
    episodes: episodes ??
        (_) => <HutatsuExtPluginEpisode>[
              HutatsuExtPluginEpisode(
                title: 'Episode 1',
                url: Uri.parse('https://film.example/watch/1'),
                number: 1,
              ),
            ],
    sources: sources ??
        (_) => <HutatsuExtPluginSourceItem>[
              HutatsuExtPluginSourceItem(
                label: 'Server Contoh',
                url: Uri.parse('https://embed.example/play/1'),
                kind: HutatsuExtPluginSourceKind.embed,
              ),
            ],
    subtitles: subtitles ??
        (_) => <HutatsuExtPluginSubtitle>[
              HutatsuExtPluginSubtitle(
                label: 'Indonesia',
                language: 'id',
                url: Uri.parse('https://film.example/sub/1.vtt'),
              ),
            ],
  );
}

HutatsuExtPluginRegistry activeRegistry({
  HutatsuExtPluginManifest? m,
  HutatsuExtPluginHooks? pluginHooks,
  int priority = 0,
  Duration timeout = hutatsuExtPluginMaxHookTimeout,
}) {
  final manifestValue = m ?? manifest();
  final registry = HutatsuExtPluginRegistry();
  final installed = registry.install(
    manifest: manifestValue,
    hooks: pluginHooks ?? hooks(),
    context: context(),
    source: HutatsuExtPluginSource.officialIndex,
    hashVerdict: HutatsuExtPluginHashVerdict.match,
    priority: priority,
    timeout: timeout,
  );
  expect(installed.ok, isTrue);
  final activated = registry.activate(
    pluginId: manifestValue.id,
    context: context(),
    consent: consent(manifestValue),
    hashVerdict: HutatsuExtPluginHashVerdict.match,
  );
  expect(activated.ok, isTrue);
  return registry;
}

void main() {
  group('registry pasang/aktifkan', () {
    test('terpasang bukan aktif: dispatch kosong sebelum activate',
        () async {
      final registry = HutatsuExtPluginRegistry();
      final m = manifest();
      expect(
        registry
            .install(
              manifest: m,
              hooks: hooks(),
              context: context(),
              source: HutatsuExtPluginSource.officialIndex,
              hashVerdict: HutatsuExtPluginHashVerdict.match,
            )
            .ok,
        isTrue,
      );
      expect(registry.isActive(m.id), isFalse);
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);

      expect(
        registry
            .activate(
              pluginId: m.id,
              context: context(),
              consent: consent(m),
              hashVerdict: HutatsuExtPluginHashVerdict.match,
            )
            .ok,
        isTrue,
      );
      final after = await registry.dispatchCatalog(context(), page: 1);
      expect(after.pluginId, m.id);
      expect(after.value!.single.title, 'Judul Contoh');
    });

    test('install ditolak gate Kids dan hash tidak cocok', () {
      final registry = HutatsuExtPluginRegistry();
      final kids = registry.install(
        manifest: manifest(),
        hooks: hooks(),
        context: context(isKids: true),
        source: HutatsuExtPluginSource.officialIndex,
        hashVerdict: HutatsuExtPluginHashVerdict.match,
      );
      expect(kids.ok, isFalse);
      expect(kids.gateDecision!.reason,
          HutatsuExtPluginGateReason.kidsProfile);
      final hash = registry.install(
        manifest: manifest(),
        hooks: hooks(),
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        hashVerdict: HutatsuExtPluginHashVerdict.mismatch,
      );
      expect(hash.ok, isFalse);
      expect(registry.installedCount, 0);
    });

    test('id duplikat, prioritas, timeout, hook mismatch ditolak', () {
      final registry = HutatsuExtPluginRegistry();
      final m = manifest();
      HutatsuExtPluginRegistryResult attempt({
        HutatsuExtPluginManifest? manifestValue,
        HutatsuExtPluginHooks? pluginHooks,
        int priority = 0,
        Duration timeout = hutatsuExtPluginMaxHookTimeout,
      }) =>
          registry.install(
            manifest: manifestValue ?? m,
            hooks: pluginHooks ?? hooks(),
            context: context(),
            source: HutatsuExtPluginSource.officialIndex,
            hashVerdict: HutatsuExtPluginHashVerdict.match,
            priority: priority,
            timeout: timeout,
          );

      expect(attempt(priority: 101).reject,
          HutatsuExtPluginRegistryReject.badPriority);
      expect(attempt(priority: -101).reject,
          HutatsuExtPluginRegistryReject.badPriority);
      expect(attempt(timeout: const Duration(seconds: 3)).reject,
          HutatsuExtPluginRegistryReject.badTimeout);
      expect(attempt(timeout: Duration.zero).reject,
          HutatsuExtPluginRegistryReject.badTimeout);
      expect(
        attempt(
                pluginHooks: const HutatsuExtPluginHooks(
                    catalog: _emptyCatalog))
            .reject,
        HutatsuExtPluginRegistryReject.hooksMismatch,
      );
      expect(attempt().ok, isTrue);
      expect(attempt().reject,
          HutatsuExtPluginRegistryReject.duplicateId);
    });

    test('maks 32 plugin', () {
      final registry = HutatsuExtPluginRegistry();
      for (var i = 0; i < 32; i++) {
        final m = manifest(
          id: 'plugin-$i',
          siteId: 'situs-$i',
          capabilities: const <String>['catalog'],
        );
        final result = registry.install(
          manifest: m,
          hooks: const HutatsuExtPluginHooks(catalog: _emptyCatalog),
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          hashVerdict: HutatsuExtPluginHashVerdict.match,
        );
        expect(result.ok, isTrue, reason: 'plugin-$i');
      }
      final overflow = manifest(
        id: 'plugin-32',
        siteId: 'situs-32',
        capabilities: const <String>['catalog'],
      );
      expect(
        registry
            .install(
              manifest: overflow,
              hooks: const HutatsuExtPluginHooks(catalog: _emptyCatalog),
              context: context(),
              source: HutatsuExtPluginSource.officialIndex,
              hashVerdict: HutatsuExtPluginHashVerdict.match,
            )
            .reject,
        HutatsuExtPluginRegistryReject.registryFull,
      );
    });

    test('sideload wajib peringatan+hash, lalu langsung aktif',
        () async {
      final registry = HutatsuExtPluginRegistry();
      final m = manifest();
      final denied = registry.sideload(
        manifest: m,
        hooks: hooks(),
        context: context(),
        consent: consent(m),
        hashVerdict: HutatsuExtPluginHashVerdict.match,
      );
      expect(denied.ok, isFalse);
      expect(denied.gateDecision!.reason,
          HutatsuExtPluginGateReason.sideloadNotAcknowledged);
      final ok = registry.sideload(
        manifest: m,
        hooks: hooks(),
        context: context(),
        consent: consent(m, sideloadWarning: true, hashAck: true),
        hashVerdict: HutatsuExtPluginHashVerdict.match,
      );
      expect(ok.ok, isTrue);
      expect(registry.isActive(m.id), isTrue);
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isTrue);
    });

    test('deactivate/uninstall menghentikan dispatch', () async {
      final registry = activeRegistry();
      expect(registry.deactivate('contoh-film'), isTrue);
      expect(
          (await registry.dispatchCatalog(context(), page: 1)).hasValue,
          isFalse);
      expect(registry.uninstall('contoh-film'), isTrue);
      expect(registry.isInstalled('contoh-film'), isFalse);
      expect(registry.uninstall('contoh-film'), isFalse);
    });
  });

  group('dispatch + gate runtime', () {
    test('semua capability dispatch sah', () async {
      final registry = activeRegistry();
      final catalog = await registry.dispatchCatalog(context(), page: 1);
      expect(catalog.value, hasLength(1));
      final search =
          await registry.dispatchSearch(context(), query: 'contoh', page: 1);
      expect(search.value!.single.title, 'Hasil contoh');
      final detail = await registry.dispatchDetail(context(),
          url: Uri.parse('https://film.example/detail/1'));
      expect(detail.value!.title, 'Judul Contoh');
      final episodes = await registry.dispatchEpisodes(context(),
          url: Uri.parse('https://film.example/detail/1'));
      expect(episodes.value!.single.number, 1);
      final sources = await registry.dispatchSources(context(),
          url: Uri.parse('https://film.example/watch/1'));
      expect(sources.value!.single.kind,
          HutatsuExtPluginSourceKind.embed);
      final subtitles = await registry.dispatchSubtitles(context(),
          url: Uri.parse('https://film.example/watch/1'));
      expect(subtitles.value!.single.language, 'id');
    });

    test('Kids/incognito memblokir sebelum hook dipanggil', () async {
      var calls = 0;
      final registry = activeRegistry(
        pluginHooks: hooks(search: (_) {
          calls++;
          return const <HutatsuExtPluginItem>[];
        }),
      );
      final kids = await registry.dispatchSearch(context(isKids: true),
          query: 'rahasia', page: 1);
      expect(kids.hasValue, isFalse);
      expect(kids.diagnostics.single.kind,
          HutatsuExtPluginDiagnosticKind.gateBlocked);
      final incognito = await registry.dispatchSearch(
          context(incognito: true),
          query: 'rahasia',
          page: 1);
      expect(incognito.hasValue, isFalse);
      expect(calls, 0);
    });

    test('query/halaman tidak valid: hook tidak dipanggil', () async {
      var calls = 0;
      final registry = activeRegistry(
        pluginHooks: hooks(search: (_) {
          calls++;
          return const <HutatsuExtPluginItem>[];
        }),
      );
      expect(
          (await registry.dispatchSearch(context(), query: '  ', page: 1))
              .hasValue,
          isFalse);
      expect(
          (await registry.dispatchSearch(context(),
                  query: 'x' * 121, page: 1))
              .hasValue,
          isFalse);
      expect(
          (await registry.dispatchCatalog(context(), page: 0)).hasValue,
          isFalse);
      expect(calls, 0);
    });

    test('target luar situs: hook tidak dipanggil, diagnostik site',
        () async {
      var calls = 0;
      final registry = activeRegistry(
        pluginHooks: hooks(detail: (_) {
          calls++;
          return null;
        }),
      );
      final result = await registry.dispatchDetail(context(),
          url: Uri.parse('https://lain.example/detail/1'));
      expect(result.hasValue, isFalse);
      expect(result.diagnostics.single.kind,
          HutatsuExtPluginDiagnosticKind.siteMismatch);
      expect(calls, 0);
    });

    test('determinisme prioritas lalu id, hasil sah pertama menang',
        () async {
      final registry = HutatsuExtPluginRegistry();
      void add(String id, String siteId, int priority, String title) {
        final m = manifest(
          id: id,
          siteId: siteId,
          capabilities: const <String>['catalog'],
        );
        expect(
          registry
              .install(
                manifest: m,
                hooks: HutatsuExtPluginHooks(
                  catalog: (_) => <HutatsuExtPluginItem>[
                    HutatsuExtPluginItem(
                      title: title,
                      url: Uri.parse('https://film.example/detail/$id'),
                    ),
                  ],
                ),
                context: context(),
                source: HutatsuExtPluginSource.officialIndex,
                hashVerdict: HutatsuExtPluginHashVerdict.match,
                priority: priority,
              )
              .ok,
          isTrue,
        );
        expect(
          registry
              .activate(
                pluginId: id,
                context: context(),
                consent: consent(m),
                hashVerdict: HutatsuExtPluginHashVerdict.match,
              )
              .ok,
          isTrue,
        );
      }

      add('plugin-b', 'situs-b', 10, 'B');
      add('plugin-a', 'situs-a', 10, 'A');
      add('plugin-c', 'situs-c', 20, 'C');
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.pluginId, 'plugin-c');
      registry.deactivate('plugin-c');
      final next = await registry.dispatchCatalog(context(), page: 1);
      expect(next.pluginId, 'plugin-a');
    });

    test('error/timeout/output tidak sah terisolasi ke plugin berikut',
        () async {
      final registry = HutatsuExtPluginRegistry();
      void add(String id, int priority, HutatsuExtPluginCatalogHook hook,
          {Duration timeout = hutatsuExtPluginMaxHookTimeout}) {
        final m = manifest(
          id: id,
          siteId: 'situs-$id',
          capabilities: const <String>['catalog'],
        );
        registry.install(
          manifest: m,
          hooks: HutatsuExtPluginHooks(catalog: hook),
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          hashVerdict: HutatsuExtPluginHashVerdict.match,
          priority: priority,
          timeout: timeout,
        );
        registry.activate(
          pluginId: id,
          context: context(),
          consent: consent(m),
          hashVerdict: HutatsuExtPluginHashVerdict.match,
        );
      }

      add('plugin-error', 30, (_) => throw StateError('boom rahasia'));
      add(
        'plugin-lambat',
        20,
        (_) => Future<List<HutatsuExtPluginItem>>.delayed(
            const Duration(milliseconds: 300),
            () => const <HutatsuExtPluginItem>[]),
        timeout: const Duration(milliseconds: 50),
      );
      add(
        'plugin-rusak',
        10,
        (_) => <HutatsuExtPluginItem>[
          HutatsuExtPluginItem(
            title: 'Keluar Host',
            url: Uri.parse('https://lain.example/detail/1'),
          ),
        ],
      );
      add(
        'plugin-sah',
        0,
        (_) => <HutatsuExtPluginItem>[
          HutatsuExtPluginItem(
            title: 'Sah',
            url: Uri.parse('https://film.example/detail/9'),
          ),
        ],
      );
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.pluginId, 'plugin-sah');
      expect(
        result.diagnostics.map((d) => d.kind).toList(),
        <HutatsuExtPluginDiagnosticKind>[
          HutatsuExtPluginDiagnosticKind.hookError,
          HutatsuExtPluginDiagnosticKind.hookTimeout,
          HutatsuExtPluginDiagnosticKind.invalidOutput,
        ],
      );
    });
  });

  group('validasi output fail-closed', () {
    Future<bool> catalogWins(HutatsuExtPluginCatalogHook hook,
        {HutatsuExtPluginGateContext? ctx}) async {
      final registry = activeRegistry(pluginHooks: hooks(catalog: hook));
      final result =
          await registry.dispatchCatalog(ctx ?? context(), page: 1);
      return result.hasValue;
    }

    test('URL item keluar host / non-https / kredensial ditolak',
        () async {
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'X',
                  url: Uri.parse('https://sub.film.example/detail/1')),
            ]),
        isFalse,
      );
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'X',
                  url: Uri.parse('http://film.example/detail/1')),
            ]),
        isFalse,
      );
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'X',
                  url: Uri.parse(
                      'https://film.example/detail/1?token=abc')),
            ]),
        isFalse,
      );
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'X',
                  url: Uri.parse('https://film.example/detail/1'),
                  coverUrl: Uri.parse('https://lain.example/c.jpg')),
            ]),
        isFalse,
      );
    });

    test('judul kotor, duplikat URL, cap jumlah ditolak utuh', () async {
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'Judul\u202ePalsu',
                  url: Uri.parse('https://film.example/detail/1')),
            ]),
        isFalse,
      );
      expect(
        await catalogWins((_) => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                  title: 'Satu',
                  url: Uri.parse('https://film.example/detail/1')),
              HutatsuExtPluginItem(
                  title: 'Dua',
                  url: Uri.parse('https://film.example/detail/1')),
            ]),
        isFalse,
      );
      expect(
        await catalogWins((_) => List<HutatsuExtPluginItem>.generate(
              101,
              (i) => HutatsuExtPluginItem(
                  title: 'Judul $i',
                  url: Uri.parse('https://film.example/detail/$i')),
            )),
        isFalse,
      );
    });

    test('item nsfw disaring saat toggle mati, tampil saat menyala',
        () async {
      List<HutatsuExtPluginItem> hook(HutatsuExtPluginCatalogInput _) =>
          <HutatsuExtPluginItem>[
            HutatsuExtPluginItem(
                title: 'Aman',
                url: Uri.parse('https://film.example/detail/1')),
            HutatsuExtPluginItem(
                title: 'Dewasa',
                url: Uri.parse('https://film.example/detail/2'),
                nsfw: true),
          ];
      final registry = activeRegistry(pluginHooks: hooks(catalog: hook));
      final filtered = await registry.dispatchCatalog(context(), page: 1);
      expect(filtered.value!.map((i) => i.title), <String>['Aman']);
      final shown = await registry.dispatchCatalog(
          context(adultToggleEnabled: true),
          page: 1);
      expect(shown.value, hasLength(2));
    });

    test('sumber hanya host situs/embed terdeklarasi', () async {
      final bad = activeRegistry(
        pluginHooks: hooks(
          sources: (_) => <HutatsuExtPluginSourceItem>[
            HutatsuExtPluginSourceItem(
              label: 'Asing',
              url: Uri.parse('https://asing.example/play/1'),
              kind: HutatsuExtPluginSourceKind.embed,
            ),
          ],
        ),
      );
      expect(
        (await bad.dispatchSources(context(),
                url: Uri.parse('https://film.example/watch/1')))
            .hasValue,
        isFalse,
      );
      final good = activeRegistry(
        pluginHooks: hooks(
          sources: (_) => <HutatsuExtPluginSourceItem>[
            HutatsuExtPluginSourceItem(
              label: 'HLS Situs',
              url: Uri.parse('https://film.example/hls/1.m3u8'),
              kind: HutatsuExtPluginSourceKind.directHls,
            ),
          ],
        ),
      );
      expect(
        (await good.dispatchSources(context(),
                url: Uri.parse('https://film.example/watch/1')))
            .hasValue,
        isTrue,
      );
    });

    test('detail null / nsfw tanpa toggle bukan hasil sah', () async {
      final nullDetail =
          activeRegistry(pluginHooks: hooks(detail: (_) => null));
      expect(
        (await nullDetail.dispatchDetail(context(),
                url: Uri.parse('https://film.example/detail/1')))
            .hasValue,
        isFalse,
      );
      final nsfwDetail = activeRegistry(
        pluginHooks: hooks(
          detail: (input) => HutatsuExtPluginDetail(
            title: 'Dewasa',
            url: input.url,
            nsfw: true,
          ),
        ),
      );
      expect(
        (await nsfwDetail.dispatchDetail(context(),
                url: Uri.parse('https://film.example/detail/1')))
            .hasValue,
        isFalse,
      );
    });

    test('episode/subtitle cap dan bahasa divalidasi', () async {
      final manyEpisodes = activeRegistry(
        pluginHooks: hooks(
          episodes: (_) => List<HutatsuExtPluginEpisode>.generate(
            501,
            (i) => HutatsuExtPluginEpisode(
                title: 'Episode $i',
                url: Uri.parse('https://film.example/watch/$i')),
          ),
        ),
      );
      expect(
        (await manyEpisodes.dispatchEpisodes(context(),
                url: Uri.parse('https://film.example/detail/1')))
            .hasValue,
        isFalse,
      );
      final badSubtitle = activeRegistry(
        pluginHooks: hooks(
          subtitles: (_) => <HutatsuExtPluginSubtitle>[
            HutatsuExtPluginSubtitle(
              label: 'Aneh',
              language: 'bahasa-aneh!',
              url: Uri.parse('https://film.example/sub/1.vtt'),
            ),
          ],
        ),
      );
      expect(
        (await badSubtitle.dispatchSubtitles(context(),
                url: Uri.parse('https://film.example/watch/1')))
            .hasValue,
        isFalse,
      );
    });
  });
}

List<HutatsuExtPluginItem> _emptyCatalog(
        HutatsuExtPluginCatalogInput input) =>
    const <HutatsuExtPluginItem>[];
