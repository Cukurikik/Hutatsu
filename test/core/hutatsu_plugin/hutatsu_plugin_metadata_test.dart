import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-metadata-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.metadata',
  HutatsuPluginKind kind = HutatsuPluginKind.metadata,
  bool nsfw = false,
  String minAppVersion = '2.3.0',
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.metadataProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Metadata',
    version: '1.2.3',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/metadata/entry.json',
    artifactUrl: 'https://cdn.example.com/metadata.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: nsfw,
    minAppVersion: minAppVersion,
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  String currentAppVersion = '2.3.7',
  Set<HutatsuPluginCapability> approved = const {},
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: currentAppVersion,
    approvedCapabilities: approved,
  );
}

HutatsuPluginGateRequest gateRequest(
  HutatsuPluginManifest plugin, {
  HutatsuPluginGateAction action =
      HutatsuPluginGateAction.activate,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
}) {
  final needsBinding = plugin.sensitiveCapabilities.isNotEmpty ||
      action == HutatsuPluginGateAction.sideload ||
      source == HutatsuPluginSource.manualSideload;
  return HutatsuPluginGateRequest(
    manifest: plugin,
    action: action,
    source: source,
    artifactBytes: fixtureBytes,
    consentBinding: needsBinding
        ? HutatsuPluginConsentBinding.fromManifest(plugin)
        : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

const lookup = HutatsuMetadataLookupRequest(
  kind: HutatsuMetadataMediaKind.movie,
  title: 'Film Contoh',
  year: 2024,
);

const goodPoster = HutatsuMetadataPosterResult(
  posterUrl: 'https://cdn.example.com/poster/film.jpg?w=500',
  width: 500,
  height: 750,
);

HutatsuMetadataPluginHooks posterHooks(
  HutatsuMetadataPosterResult? result,
) {
  return HutatsuMetadataPluginHooks(poster: (_) => result);
}

HutatsuMetadataPluginRegistry registryWith(
  HutatsuMetadataPluginHooks hooks, {
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateContext? registerContext,
  int priority = 0,
  Duration timeout = hutatsuMetadataPluginDefaultHookTimeout,
}) {
  final registry = HutatsuMetadataPluginRegistry();
  final result = registry.register(
    context: registerContext ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    hooks: hooks,
    priority: priority,
    timeout: timeout,
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

void main() {
  group('registry plugin metadata', () {
    test('plugin metadata sah terdaftar dan hook poster jalan',
        () async {
      final registry = registryWith(posterHooks(goodPoster));
      expect(registry.pluginIds, ['contoh.metadata']);
      final result = await registry.dispatchPoster(context(), lookup);
      expect(result.isBlocked, isFalse);
      expect(result.value?.posterUrl, goodPoster.posterUrl);
      expect(result.contributingPluginIds, ['contoh.metadata']);
      expect(result.diagnostics, isEmpty);
    });

    test('kind bukan metadata ditolak', () {
      final registry = HutatsuMetadataPluginRegistry();
      final plugin = manifest(
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ],
      );
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        hooks: posterHooks(goodPoster),
      );
      expect(
        result.reject,
        HutatsuMetadataRegisterReject.notMetadataKind,
      );
      expect(registry.length, 0);
    });

    test('aksi install bukan aktivasi ditolak', () {
      final registry = HutatsuMetadataPluginRegistry();
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.install,
        ),
        hooks: posterHooks(goodPoster),
      );
      expect(
        result.reject,
        HutatsuMetadataRegisterReject.installActionNotActivation,
      );
    });

    test('hook tanpa metadataProvide ditolak fail-closed', () {
      final registry = HutatsuMetadataPluginRegistry();
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final result = registry.register(
        context: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
        gateRequest: gateRequest(plugin),
        hooks: posterHooks(goodPoster),
      );
      expect(
        result.reject,
        HutatsuMetadataRegisterReject.hookWithoutCapability,
      );
      expect(registry.length, 0);
    });

    test('capability tak kompatibel kind ditolak gate', () {
      final registry = HutatsuMetadataPluginRegistry();
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
          HutatsuPluginCapability.playbackProvide,
        ],
      );
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        hooks: posterHooks(goodPoster),
      );
      expect(
        result.reject,
        HutatsuMetadataRegisterReject.gateDenied,
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
    });

    test('tanpa hook, prioritas dan timeout rusak ditolak', () {
      final registry = HutatsuMetadataPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: const HutatsuMetadataPluginHooks(),
            )
            .reject,
        HutatsuMetadataRegisterReject.noHooks,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: posterHooks(goodPoster),
              priority: 101,
            )
            .reject,
        HutatsuMetadataRegisterReject.badPriority,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: posterHooks(goodPoster),
              timeout: const Duration(seconds: 3),
            )
            .reject,
        HutatsuMetadataRegisterReject.badTimeout,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: posterHooks(goodPoster),
              timeout: Duration.zero,
            )
            .reject,
        HutatsuMetadataRegisterReject.badTimeout,
      );
    });

    test('id duplikat dan registry penuh ditolak', () {
      final registry = registryWith(posterHooks(goodPoster));
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: posterHooks(goodPoster),
            )
            .reject,
        HutatsuMetadataRegisterReject.duplicatePluginId,
      );
      final full = HutatsuMetadataPluginRegistry();
      for (var i = 0; i < hutatsuMetadataPluginMaxPlugins; i++) {
        final result = full.register(
          context: context(),
          gateRequest: gateRequest(manifest(id: 'contoh.meta$i')),
          hooks: posterHooks(goodPoster),
        );
        expect(result.isOk, isTrue, reason: '$i ${result.reject}');
      }
      expect(
        full
            .register(
              context: context(),
              gateRequest:
                  gateRequest(manifest(id: 'contoh.metaextra')),
              hooks: posterHooks(goodPoster),
            )
            .reject,
        HutatsuMetadataRegisterReject.registryFull,
      );
    });

    test(
        'gate pendaftaran: identitas/Kids/incognito/NSFW/'
        'sensitif/sideload fail-closed', () {
      HutatsuMetadataRegisterResult attempt(
        HutatsuPluginGateContext ctx,
        HutatsuPluginManifest plugin, {
        HutatsuPluginGateRequest? request,
      }) {
        return HutatsuMetadataPluginRegistry().register(
          context: ctx,
          gateRequest: request ?? gateRequest(plugin),
          hooks: posterHooks(goodPoster),
        );
      }

      expect(
        attempt(context(identityLoaded: false), manifest())
            .gateDecision,
        HutatsuPluginGateDecision.identityNotLoaded,
      );
      expect(
        attempt(context(isKids: true), manifest()).gateDecision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(
        attempt(context(isIncognito: true), manifest())
            .gateDecision,
        HutatsuPluginGateDecision.incognito,
      );
      final nsfwPlugin = manifest(nsfw: true);
      expect(
        attempt(context(), nsfwPlugin).gateDecision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(
        attempt(context(adultToggle18: true), nsfwPlugin).isOk,
        isTrue,
      );
      final sensitive = manifest(
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      expect(
        attempt(context(), sensitive).gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(
        attempt(
          context(
            approved: const {
              HutatsuPluginCapability.networkFetch,
            },
          ),
          sensitive,
        ).isOk,
        isTrue,
      );
      final plugin = manifest();
      expect(
        attempt(
          context(),
          plugin,
          request: gateRequest(
            plugin,
            action: HutatsuPluginGateAction.sideload,
            source: HutatsuPluginSource.manualSideload,
          ),
        ).gateDecision,
        HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
      );
      expect(
        attempt(
          context(),
          plugin,
          request: gateRequest(
            plugin,
            action: HutatsuPluginGateAction.sideload,
            source: HutatsuPluginSource.manualSideload,
            warning: true,
            consent: true,
            sideloadHash: fixtureHash,
          ),
        ).isOk,
        isTrue,
      );
    });

    test('manifest JSON metadata: parse sah, mismatch dan '
        'kredensial ditolak fondasi', () {
      String raw(List<String> capabilities, {String extra = ''}) {
        return jsonEncode({
          'schemaVersion': 1,
          'id': 'contoh.metadata',
          'name': 'Contoh Metadata',
          'version': '1.2.3',
          'kind': 'metadata',
          'capabilities': capabilities,
          'entry':
              'https://plugins.example.com/metadata/entry.json',
          'artifact': 'https://cdn.example.com/metadata.zip',
          'sha256': fixtureHash,
    'entrySha256': fixtureHash,
          'nsfw': false,
          'minAppVersion': '2.3.0',
          if (extra.isNotEmpty) extra: 'rahasia-fixture',
        });
      }

      final ok = hutatsuPluginParseManifest(
        raw(['metadataProvide']),
      );
      expect(ok.isOk, isTrue, reason: '${ok.reject}');
      expect(ok.manifest?.kind, HutatsuPluginKind.metadata);
      expect(
        hutatsuPluginParseManifest(
          raw(['metadataProvide', 'playbackProvide']),
        ).reject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
      expect(
        hutatsuPluginParseManifest(
          raw(['metadataProvide'], extra: 'apiKey'),
        ).reject,
        HutatsuPluginManifestReject.credentialField,
      );
    });
  });

  group('gate runtime dispatch metadata', () {
    test('isKids jalan siklus108, incognito/identitas '
        'belum termuat memblokir tanpa memanggil hook',
        () async {
      var calls = 0;
      final registry = registryWith(
        HutatsuMetadataPluginHooks(
          poster: (_) {
            calls++;
            return goodPoster;
          },
        ),
      );
      final kids =
          await registry.dispatchPoster(context(isKids: true), lookup);
      expect(kids.block, isNull);
      expect(kids.value?.posterUrl, goodPoster.posterUrl);
      expect(calls, 1);
      final incognito = await registry.dispatchPoster(
        context(isIncognito: true),
        lookup,
      );
      expect(
        incognito.block,
        HutatsuMetadataDispatchBlock.incognito,
      );
      final unknown = await registry.dispatchPoster(
        context(identityLoaded: false),
        lookup,
      );
      expect(
        unknown.block,
        HutatsuMetadataDispatchBlock.identityNotLoaded,
      );
      expect(calls, 1);
    });

    test('toggle NSFW mati, persetujuan sensitif dicabut, dan '
        'versi app turun mematikan plugin terkait', () async {
      final nsfwRegistry = registryWith(
        posterHooks(goodPoster),
        plugin: manifest(nsfw: true),
        registerContext: context(adultToggle18: true),
      );
      expect(
        (await nsfwRegistry.dispatchPoster(context(), lookup)).value,
        isNull,
      );
      expect(
        (await nsfwRegistry.dispatchPoster(
          context(adultToggle18: true),
          lookup,
        ))
            .value
            ?.posterUrl,
        goodPoster.posterUrl,
      );

      final sensitiveRegistry = registryWith(
        posterHooks(goodPoster),
        plugin: manifest(
          capabilities: const [
            HutatsuPluginCapability.metadataProvide,
            HutatsuPluginCapability.networkFetch,
          ],
        ),
        registerContext: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(
        (await sensitiveRegistry.dispatchPoster(context(), lookup))
            .value,
        isNull,
      );

      final versionRegistry = registryWith(
        posterHooks(goodPoster),
        plugin: manifest(minAppVersion: '2.3.7'),
      );
      expect(
        (await versionRegistry.dispatchPoster(
          context(currentAppVersion: '2.3.6'),
          lookup,
        ))
            .value,
        isNull,
      );
    });

    test('plugin dicabut di tengah dispatch berhenti pada '
        'giliran berikut', () async {
      final registry = HutatsuMetadataPluginRegistry();
      var secondCalls = 0;
      final first = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(id: 'contoh.pertama')),
        hooks: HutatsuMetadataPluginHooks(
          poster: (_) {
            registry.unregister('contoh.kedua');
            return null;
          },
        ),
        priority: -1,
      );
      expect(first.isOk, isTrue);
      final second = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(id: 'contoh.kedua')),
        hooks: HutatsuMetadataPluginHooks(
          poster: (_) {
            secondCalls++;
            return goodPoster;
          },
        ),
      );
      expect(second.isOk, isTrue);
      final result = await registry.dispatchPoster(context(), lookup);
      expect(result.value, isNull);
      expect(secondCalls, 0);
    });

    test('input rusak ditolak tanpa memanggil hook', () async {
      var calls = 0;
      final registry = registryWith(
        HutatsuMetadataPluginHooks(
          poster: (_) {
            calls++;
            return goodPoster;
          },
          lyrics: (_) {
            calls++;
            return HutatsuMetadataLyricsResult(text: 'lirik');
          },
          recommendations: (_) {
            calls++;
            return HutatsuMetadataRecommendationsResult(const []);
          },
        ),
      );
      final badLookups = <HutatsuMetadataLookupRequest>[
        const HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.movie,
          title: '',
        ),
        HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.movie,
          title: 'x' * 201,
        ),
        const HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.movie,
          title: 'Judul\u202Ejahat',
        ),
        const HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.movie,
          title: 'Film Contoh',
          year: 1700,
        ),
        const HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.movie,
          title: ' Film Contoh',
        ),
      ];
      for (final bad in badLookups) {
        final result =
            await registry.dispatchPoster(context(), bad);
        expect(
          result.block,
          HutatsuMetadataDispatchBlock.invalidInput,
          reason: bad.title,
        );
      }
      final badLyrics = await registry.dispatchLyrics(
        context(),
        const HutatsuMetadataLyricsRequest(
          title: 'Lagu',
          artist: 'Artis',
          languageTag: 'bukan tag!',
          durationMs: -1,
        ),
      );
      expect(
        badLyrics.block,
        HutatsuMetadataDispatchBlock.invalidInput,
      );
      final badRecommendations =
          await registry.dispatchRecommendations(
        context(),
        HutatsuMetadataRecommendationsRequest(
          kind: HutatsuMetadataMediaKind.movie,
          seedTitle: 'Film Contoh',
          genres: const ['Drama', 'drama'],
          limit: 51,
        ),
      );
      expect(
        badRecommendations.block,
        HutatsuMetadataDispatchBlock.invalidInput,
      );
      final credentialGenre =
          await registry.dispatchRecommendations(
        context(),
        HutatsuMetadataRecommendationsRequest(
          kind: HutatsuMetadataMediaKind.movie,
          seedTitle: 'Film Contoh',
          genres: const ['apiToken'],
        ),
      );
      expect(
        credentialGenre.block,
        HutatsuMetadataDispatchBlock.invalidInput,
      );
      expect(calls, 0);
    });

    test('urutan prioritas deterministik dan hasil rusak '
        'tidak menghalangi plugin berikutnya', () async {
      final registry = HutatsuMetadataPluginRegistry();
      // Daftar terbalik: prioritas besar dulu.
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.zeta')),
              hooks: posterHooks(
                const HutatsuMetadataPosterResult(
                  posterUrl:
                      'https://cdn.example.com/poster/zeta.jpg',
                ),
              ),
              priority: 10,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.alfa')),
              hooks: posterHooks(
                const HutatsuMetadataPosterResult(
                  posterUrl: 'http://cdn.example.com/poster/alfa.jpg',
                ),
              ),
              priority: -10,
            )
            .isOk,
        isTrue,
      );
      expect(registry.pluginIds, ['contoh.alfa', 'contoh.zeta']);
      final result = await registry.dispatchPoster(context(), lookup);
      expect(
        result.value?.posterUrl,
        'https://cdn.example.com/poster/zeta.jpg',
      );
      expect(result.contributingPluginIds, ['contoh.zeta']);
      expect(result.diagnostics, hasLength(1));
      expect(
        result.diagnostics.single.failure,
        HutatsuMetadataHookFailure.invalidResult,
      );
    });

    test('throw dan timeout terisolasi per plugin', () async {
      final registry = HutatsuMetadataPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.lempar')),
              hooks: HutatsuMetadataPluginHooks(
                poster: (_) => throw StateError('rahasia-fixture'),
              ),
              priority: -2,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.lambat')),
              hooks: HutatsuMetadataPluginHooks(
                poster: (_) async {
                  await Future<void>.delayed(
                    const Duration(milliseconds: 200),
                  );
                  return goodPoster;
                },
              ),
              priority: -1,
              timeout: const Duration(milliseconds: 20),
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.baik')),
              hooks: posterHooks(goodPoster),
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchPoster(context(), lookup);
      expect(result.value?.posterUrl, goodPoster.posterUrl);
      expect(
        result.diagnostics.map((d) => d.failure),
        [
          HutatsuMetadataHookFailure.threw,
          HutatsuMetadataHookFailure.timedOut,
        ],
      );
    });
  });

  group('validasi hasil metadata', () {
    test('poster URL jahat/privat/kredensial ditolak utuh',
        () async {
      final badUrls = <String>[
        'http://cdn.example.com/poster.jpg',
        '//cdn.example.com/poster.jpg',
        'data:image/png;base64,AAAA',
        'https://user:pass@cdn.example.com/poster.jpg',
        'https://127.0.0.1/poster.jpg',
        'https://192.168.1.10/poster.jpg',
        'https://2130706433/poster.jpg',
        'https://[::1]/poster.jpg',
        'https://localhost/poster.jpg',
        'https://poster.local/poster.jpg',
        'https://metadata.google.internal/poster.jpg',
        'https://cdn.animeindo.cloud/poster.jpg',
        'https://myanimeku.com/poster.jpg',
        'https://cdn.example.com/poster.jpg#fragmen',
        'https://cdn.example.com:8443/poster.jpg',
        'https://cdn.example.com:443/poster.jpg',
        'https://CDN.example.com/poster.jpg',
        'https://cdn.example.com./poster.jpg',
        r'https://cdn.example.com\poster.jpg',
        'https://cdn.example.com/poster.svg',
        'https://cdn.example.com/poster',
        'https://cdn.example.com/',
        'https://cdn.example.com/poster.jpg?',
        'https://cdn.example.com/poster.jpg;w=500',
        'https://cdn.example.com/poster.jpg?apiKey=abc',
        'https://cdn.example.com/poster.jpg?accessToken=abc',
        'https://cdn.example.com/poster.jpg?myOtpCode=abc',
        'https://cdn.example.com/poster.jpg?%2574oken=abc',
        'https://cdn.example.com/poster.jpg?pass+word=abc',
        'https://cdn.example.com/token/poster.jpg',
        'https://cdn.example.com/auth/poster.jpg',
        'https://cdn.example.com/otpCode.jpg',
        'https://cdn.example.com/%2574oken/poster.jpg',
        ' https://cdn.example.com/poster.jpg',
        'https://cdn.example.com/poster.jpg?w=500&token=abc',
        'https://cdn.example.com/poster.jpg?X-Amz-Signature=abc',
        'https://cdn.example.com/poster.jpg?w=500%26token%3Dabc',
        'https://cdn.example.com/x%2Ftoken%2Fposter.jpg',
        'https://cdn.example.com/pass+word/poster.jpg',
        'https://0x7f.1/poster.jpg',
        'https://cdn.example.com/poster.jpg?sig=abc',
        'https://cdn.example.com//poster.jpg',
      ];
      for (final url in badUrls) {
        final registry = registryWith(
          posterHooks(
            HutatsuMetadataPosterResult(posterUrl: url),
          ),
        );
        final result =
            await registry.dispatchPoster(context(), lookup);
        expect(result.value, isNull, reason: url);
        expect(
          result.diagnostics.single.failure,
          HutatsuMetadataHookFailure.invalidResult,
          reason: url,
        );
      }
    });

    test('poster dimensi rusak ditolak; poster NSFW disaring '
        'tanpa toggle 18+', () async {
      for (final bad in <HutatsuMetadataPosterResult>[
        const HutatsuMetadataPosterResult(
          posterUrl: 'https://cdn.example.com/poster.jpg',
          width: 500,
        ),
        const HutatsuMetadataPosterResult(
          posterUrl: 'https://cdn.example.com/poster.jpg',
          width: 8,
          height: 750,
        ),
        const HutatsuMetadataPosterResult(
          posterUrl: 'https://cdn.example.com/poster.jpg',
          width: 500,
          height: 9000,
        ),
      ]) {
        final registry = registryWith(posterHooks(bad));
        final result =
            await registry.dispatchPoster(context(), lookup);
        expect(result.value, isNull);
        expect(result.diagnostics, hasLength(1));
      }

      final registry = HutatsuMetadataPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.dewasa')),
              hooks: posterHooks(
                const HutatsuMetadataPosterResult(
                  posterUrl:
                      'https://cdn.example.com/poster/dewasa.jpg',
                  nsfw: true,
                ),
              ),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.umum')),
              hooks: posterHooks(goodPoster),
            )
            .isOk,
        isTrue,
      );
      final filtered =
          await registry.dispatchPoster(context(), lookup);
      expect(filtered.value?.posterUrl, goodPoster.posterUrl);
      final allowed = await registry.dispatchPoster(
        context(adultToggle18: true),
        lookup,
      );
      expect(
        allowed.value?.posterUrl,
        'https://cdn.example.com/poster/dewasa.jpg',
      );
    });

    test('rating sah jalan; skor/vote/label di luar batas '
        'ditolak', () async {
      final registry = registryWith(
        HutatsuMetadataPluginHooks(
          rating: (_) => const HutatsuMetadataRatingResult(
            score: 8.5,
            voteCount: 12345,
            sourceLabel: 'ContohDB',
          ),
        ),
      );
      final ok = await registry.dispatchRating(context(), lookup);
      expect(ok.value?.score, 8.5);
      expect(ok.value?.voteCount, 12345);

      final badResults = <HutatsuMetadataRatingResult>[
        const HutatsuMetadataRatingResult(score: -0.1),
        const HutatsuMetadataRatingResult(score: 10.1),
        const HutatsuMetadataRatingResult(score: double.nan),
        const HutatsuMetadataRatingResult(score: double.infinity),
        const HutatsuMetadataRatingResult(
          score: 8,
          voteCount: -1,
        ),
        const HutatsuMetadataRatingResult(
          score: 8,
          voteCount: 100000001,
        ),
        const HutatsuMetadataRatingResult(
          score: 8,
          sourceLabel: 'apiToken',
        ),
        const HutatsuMetadataRatingResult(
          score: 8,
          sourceLabel: 'Sumber\u202Ejahat',
        ),
        const HutatsuMetadataRatingResult(
          score: 8,
          sourceLabel: 'Hutatsu Official',
        ),
      ];
      for (final bad in badResults) {
        final badRegistry = registryWith(
          HutatsuMetadataPluginHooks(rating: (_) => bad),
        );
        final result =
            await badRegistry.dispatchRating(context(), lookup);
        expect(result.value, isNull, reason: '${bad.score}');
        expect(result.diagnostics, hasLength(1));
      }
      // Batas rentang persis sah.
      for (final edge in [0.0, 10.0]) {
        final edgeRegistry = registryWith(
          HutatsuMetadataPluginHooks(
            rating: (_) => HutatsuMetadataRatingResult(score: edge),
          ),
        );
        final result =
            await edgeRegistry.dispatchRating(context(), lookup);
        expect(result.value?.score, edge);
      }
    });

    test('lirik sah polos + sinkron jalan; kosong lanjut ke '
        'plugin berikut', () async {
      const request = HutatsuMetadataLyricsRequest(
        title: 'Lagu Contoh',
        artist: 'Artis Contoh',
        languageTag: 'id',
        durationMs: 180000,
      );
      final registry = HutatsuMetadataPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.kosong')),
              hooks: HutatsuMetadataPluginHooks(
                lyrics: (_) => HutatsuMetadataLyricsResult(),
              ),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.lirik')),
              hooks: HutatsuMetadataPluginHooks(
                lyrics: (_) => HutatsuMetadataLyricsResult(
                  text: 'Baris pertama\nBaris kedua',
                  languageTag: 'id-ID',
                  syncedLines: const [
                    HutatsuMetadataLyricsLine(
                      startMs: 0,
                      text: 'Baris pertama',
                    ),
                    HutatsuMetadataLyricsLine(
                      startMs: 5000,
                      text: 'Baris kedua',
                    ),
                  ],
                ),
              ),
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchLyrics(context(), request);
      expect(result.value?.text, contains('Baris pertama'));
      expect(result.value?.syncedLines, hasLength(2));
      expect(result.contributingPluginIds, ['contoh.lirik']);
      expect(result.diagnostics, isEmpty);
    });

    test('lirik oversize/kontrol/bidi/sinkron rusak/bahasa '
        'beda ditolak', () async {
      const request = HutatsuMetadataLyricsRequest(
        title: 'Lagu Contoh',
        artist: 'Artis Contoh',
        languageTag: 'id',
        durationMs: 180000,
      );
      final badResults = <HutatsuMetadataLyricsResult>[
        HutatsuMetadataLyricsResult(text: 'x' * 20001),
        HutatsuMetadataLyricsResult(text: 'x' * 501),
        HutatsuMetadataLyricsResult(
          text: List.filled(501, 'baris').join('\n'),
        ),
        HutatsuMetadataLyricsResult(text: 'baris\tjahat'),
        HutatsuMetadataLyricsResult(text: 'baris\rjahat'),
        HutatsuMetadataLyricsResult(text: 'baris\u202Ejahat'),
        HutatsuMetadataLyricsResult(text: 'baris\u0085jahat'),
        HutatsuMetadataLyricsResult(text: 'baris\u200Ejahat'),
        HutatsuMetadataLyricsResult(text: 'baris\u2028jahat'),
        HutatsuMetadataLyricsResult(text: 'baris\u2800jahat'),
        HutatsuMetadataLyricsResult(text: '   \n   '),
        HutatsuMetadataLyricsResult(
          text: 'lirik',
          languageTag: 'en',
        ),
        HutatsuMetadataLyricsResult(
          syncedLines: const [
            HutatsuMetadataLyricsLine(startMs: 5000, text: 'a'),
            HutatsuMetadataLyricsLine(startMs: 5000, text: 'b'),
          ],
        ),
        HutatsuMetadataLyricsResult(
          syncedLines: const [
            HutatsuMetadataLyricsLine(
              startMs: 180000,
              text: 'terlambat',
            ),
          ],
        ),
        HutatsuMetadataLyricsResult(
          syncedLines: [
            HutatsuMetadataLyricsLine(
              startMs: 0,
              text: 'x' * 501,
            ),
          ],
        ),
      ];
      for (final bad in badResults) {
        final registry = registryWith(
          HutatsuMetadataPluginHooks(lyrics: (_) => bad),
        );
        final result =
            await registry.dispatchLyrics(context(), request);
        expect(result.value, isNull);
        expect(
          result.diagnostics.single.failure,
          HutatsuMetadataHookFailure.invalidResult,
        );
      }
      // startMs raksasa tanpa durasi permintaan tetap
      // terbatas (maks durasi lirik yang diterima).
      final hugeRegistry = registryWith(
        HutatsuMetadataPluginHooks(
          lyrics: (_) => HutatsuMetadataLyricsResult(
            syncedLines: const [
              HutatsuMetadataLyricsLine(
                startMs: 999999999,
                text: 'terlalu jauh',
              ),
            ],
          ),
        ),
      );
      final huge = await hugeRegistry.dispatchLyrics(
        context(),
        const HutatsuMetadataLyricsRequest(
          title: 'Lagu Contoh',
          artist: 'Artis Contoh',
          languageTag: 'id',
        ),
      );
      expect(huge.value, isNull);
      expect(huge.diagnostics, hasLength(1));
    });

    test('rekomendasi sah jalan dan item NSFW disaring tanpa '
        'toggle 18+', () async {
      final request = HutatsuMetadataRecommendationsRequest(
        kind: HutatsuMetadataMediaKind.movie,
        seedTitle: 'Film Contoh',
        seedYear: 2024,
        genres: const ['Drama'],
        limit: 5,
      );
      final registry = registryWith(
        HutatsuMetadataPluginHooks(
          recommendations: (_) =>
              HutatsuMetadataRecommendationsResult(const [
            HutatsuMetadataRecommendationItem(
              title: 'Film Lain',
              year: 2023,
              posterUrl:
                  'https://cdn.example.com/poster/lain.webp',
              ratingScore: 7.5,
              reason: 'Genre sama',
            ),
            HutatsuMetadataRecommendationItem(
              title: 'Film Dewasa',
              year: 2022,
              nsfw: true,
            ),
          ]),
        ),
      );
      final filtered =
          await registry.dispatchRecommendations(context(), request);
      expect(
        filtered.value?.items.map((item) => item.title),
        ['Film Lain'],
      );
      final allowed = await registry.dispatchRecommendations(
        context(adultToggle18: true),
        request,
      );
      expect(allowed.value?.items, hasLength(2));
    });

    test('rekomendasi melebihi limit/duplikat/benih sendiri/'
        'poster jahat/rating rusak ditolak utuh', () async {
      final request = HutatsuMetadataRecommendationsRequest(
        kind: HutatsuMetadataMediaKind.movie,
        seedTitle: 'Film Contoh',
        seedYear: 2024,
        limit: 2,
      );
      HutatsuMetadataRecommendationItem item(
        String title, {
        int? year,
        String? posterUrl,
        double? ratingScore,
      }) {
        return HutatsuMetadataRecommendationItem(
          title: title,
          year: year,
          posterUrl: posterUrl,
          ratingScore: ratingScore,
        );
      }

      final badLists =
          <List<HutatsuMetadataRecommendationItem>>[
        [item('A'), item('B'), item('C')],
        [item('Film Lain', year: 2023), item('film  lain', year: 2023)],
        [item('Film Contoh', year: 2024)],
        [item('Film Contoh')],
        [
          item(
            'Film Lain',
            posterUrl: 'https://127.0.0.1/poster.jpg',
          ),
        ],
        [item('Film Lain', ratingScore: 11)],
        [item('Film Lain', year: 1700)],
        [item('Judul\u200Bjahat')],
      ];
      for (final bad in badLists) {
        final registry = registryWith(
          HutatsuMetadataPluginHooks(
            recommendations: (_) =>
                HutatsuMetadataRecommendationsResult(bad),
          ),
        );
        final result =
            await registry.dispatchRecommendations(context(), request);
        expect(result.value, isNull);
        expect(result.diagnostics, hasLength(1));
      }
    });

    test('alasan mengaku resmi ditolak; rekomendasi kosong '
        'lanjut; ZWJ/VS16 sah di judul', () async {
      final request = HutatsuMetadataRecommendationsRequest(
        kind: HutatsuMetadataMediaKind.movie,
        seedTitle: 'Film Contoh',
        limit: 5,
      );
      final claimRegistry = registryWith(
        HutatsuMetadataPluginHooks(
          recommendations: (_) =>
              HutatsuMetadataRecommendationsResult(const [
            HutatsuMetadataRecommendationItem(
              title: 'Film Lain',
              reason: 'Pilihan Hutatsu Official',
            ),
          ]),
        ),
      );
      final claim = await claimRegistry.dispatchRecommendations(
        context(),
        request,
      );
      expect(claim.value, isNull);
      expect(claim.diagnostics, hasLength(1));

      final registry = HutatsuMetadataPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.kosong')),
              hooks: HutatsuMetadataPluginHooks(
                recommendations: (_) =>
                    HutatsuMetadataRecommendationsResult(const []),
              ),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'contoh.emoji')),
              hooks: HutatsuMetadataPluginHooks(
                recommendations: (_) =>
                    HutatsuMetadataRecommendationsResult(const [
                  HutatsuMetadataRecommendationItem(
                    title: 'Keluarga \u{1F468}\u200D\u{1F469} '
                        '\u2764\uFE0F',
                  ),
                ]),
              ),
            )
            .isOk,
        isTrue,
      );
      final result =
          await registry.dispatchRecommendations(context(), request);
      expect(result.value?.items, hasLength(1));
      expect(result.contributingPluginIds, ['contoh.emoji']);
      expect(result.diagnostics, isEmpty);
    });
  });
}
