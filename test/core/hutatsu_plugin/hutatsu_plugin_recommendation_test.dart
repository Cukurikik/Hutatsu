import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-rekomendasi-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.rekomendasi',
  String version = '1.2.3',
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
    name: 'Contoh Rekomendasi',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/rekomendasi/entry.json',
    artifactUrl: 'https://cdn.example.com/rekomendasi.zip',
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
  HutatsuPluginGateAction action = HutatsuPluginGateAction.activate,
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
    consentBinding:
        needsBinding ? HutatsuPluginConsentBinding.fromManifest(plugin) : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

Map<String, dynamic> profileDoc({
  String pluginId = 'contoh.rekomendasi',
  String pluginVersion = '1.2.3',
  String profileId = 'mirip-benih',
  bool adult = false,
}) {
  return {
    'schemaVersion': 1,
    'pluginId': pluginId,
    'pluginVersion': pluginVersion,
    'profileId': profileId,
    'name': 'Mirip Benih',
    'mediaKinds': ['anime', 'manga'],
    'adult': adult,
    'weights': {
      'genreAffinity': 50,
      'rating': 30,
      'popularity': 10,
      'recency': 10,
    },
    'genreBoosts': [
      {'genre': 'Action', 'weight': 20},
    ],
    'genreExcludes': ['Horror'],
    'minRatingPercent': 50,
    'limit': 10,
  };
}

HutatsuRecommendationProfile parseOk(Map<String, dynamic> doc) {
  final result = hutatsuRecommendationParseProfile(
    utf8.encode(jsonEncode(doc)),
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return result.profile!;
}

HutatsuRecommendationPluginRegistry registryWith(
  List<HutatsuRecommendationProfile> profiles, {
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateContext? registerContext,
}) {
  final registry = HutatsuRecommendationPluginRegistry();
  final result = registry.register(
    context: registerContext ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    profiles: profiles,
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuRecommendationCandidate candidate(
  String id,
  String title, {
  HutatsuMetadataMediaKind kind = HutatsuMetadataMediaKind.anime,
  int? year = 2024,
  List<String> genres = const ['Action'],
  double? ratingScore = 8.5,
  int? popularityPercent = 90,
  bool nsfw = false,
}) {
  return HutatsuRecommendationCandidate(
    id: id,
    title: title,
    kind: kind,
    year: year,
    genres: genres,
    ratingScore: ratingScore,
    popularityPercent: popularityPercent,
    nsfw: nsfw,
  );
}

HutatsuRecommendationRankRequest request(
  List<HutatsuRecommendationCandidate> candidates,
) {
  return HutatsuRecommendationRankRequest(
    seedTitle: 'Benih Contoh',
    seedYear: 2023,
    seedGenres: const ['Action', 'Drama'],
    candidates: candidates,
  );
}

void main() {
  group('parser profil rekomendasi', () {
    test('profil sah terparse utuh', () {
      final profile = parseOk(profileDoc());
      expect(profile.profileId, 'mirip-benih');
      expect(profile.mediaKinds, [
        HutatsuMetadataMediaKind.anime,
        HutatsuMetadataMediaKind.manga,
      ]);
      expect(profile.weights.total, 100);
      expect(profile.genreBoosts.single.weight, 20);
      expect(profile.genreExcludes, ['Horror']);
      expect(profile.limit, 10);
    });

    test('kunci duplikat dan field kredensial ditolak', () {
      final dup = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(
        hutatsuRecommendationParseProfile(dup).reject,
        HutatsuRecommendationProfileReject.duplicateKey,
      );
      final doc = profileDoc()..['apiToken'] = 'x';
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(doc)),
        ).reject,
        HutatsuRecommendationProfileReject.credentialField,
      );
      final nested = profileDoc();
      (nested['weights'] as Map<String, dynamic>)['password'] = 1;
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(nested)),
        ).reject,
        HutatsuRecommendationProfileReject.credentialField,
      );
    });

    test('field asing, schema double, byte rusak ditolak', () {
      final unknown = profileDoc()..['history'] = [];
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(unknown)),
        ).reject,
        HutatsuRecommendationProfileReject.unknownField,
      );
      final schema = profileDoc()..['schemaVersion'] = 1.0;
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(schema)),
        ).reject,
        HutatsuRecommendationProfileReject.badSchemaVersion,
      );
      expect(
        hutatsuRecommendationParseProfile([0xff, 0xfe]).reject,
        HutatsuRecommendationProfileReject.badBytes,
      );
      expect(
        hutatsuRecommendationParseProfile([256]).reject,
        HutatsuRecommendationProfileReject.badBytes,
      );
      expect(
        hutatsuRecommendationParseProfile(
          List.filled(hutatsuRecommendationPluginMaxBytes + 1, 0x20),
        ).reject,
        HutatsuRecommendationProfileReject.tooLarge,
      );
    });

    test('genre di luar allowlist dan boost dewasa non-dewasa '
        'ditolak', () {
      final badGenre = profileDoc()
        ..['genreBoosts'] = [
          {'genre': 'Judul Bebas', 'weight': 10},
        ];
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(badGenre)),
        ).reject,
        HutatsuRecommendationProfileReject.badProfile,
      );
      final adultBoost = profileDoc()
        ..['genreBoosts'] = [
          {'genre': 'Hentai', 'weight': 10},
        ];
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(adultBoost)),
        ).reject,
        HutatsuRecommendationProfileReject.badProfile,
      );
      final adultOk = profileDoc(adult: true)
        ..['genreBoosts'] = [
          {'genre': 'Hentai', 'weight': 10},
        ];
      expect(parseOk(adultOk).adult, isTrue);
      // Exclude genre dewasa selalu boleh (lebih ketat).
      final excludeAdult = profileDoc()
        ..['genreExcludes'] = ['Hentai'];
      expect(parseOk(excludeAdult).genreExcludes, ['Hentai']);
    });

    test('tumpang tindih boost/exclude, bobot rusak, profil '
        'kosong ditolak', () {
      final overlap = profileDoc()..['genreExcludes'] = ['Action'];
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(overlap)),
        ).reject,
        HutatsuRecommendationProfileReject.badProfile,
      );
      final badWeight = profileDoc();
      (badWeight['weights'] as Map<String, dynamic>)['rating'] = 101;
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(badWeight)),
        ).reject,
        HutatsuRecommendationProfileReject.badProfile,
      );
      final empty = profileDoc()
        ..['weights'] = {
          'genreAffinity': 0,
          'rating': 0,
          'popularity': 0,
          'recency': 0,
        }
        ..remove('genreBoosts')
        ..remove('genreExcludes')
        ..remove('minRatingPercent');
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(empty)),
        ).reject,
        HutatsuRecommendationProfileReject.emptyProfile,
      );
      final badYear = profileDoc()
        ..['yearFrom'] = 2025
        ..['yearTo'] = 2020;
      expect(
        hutatsuRecommendationParseProfile(
          utf8.encode(jsonEncode(badYear)),
        ).reject,
        HutatsuRecommendationProfileReject.badProfile,
      );
    });
  });

  group('registry rekomendasi', () {
    test('profil sah terdaftar dan tampil', () {
      final registry = registryWith([parseOk(profileDoc())]);
      expect(registry.length, 1);
      expect(
        registry.listProfiles(context()).single.profileId,
        'mirip-benih',
      );
    });

    test('kind/install/capability/identitas profil ditolak', () {
      final registry = HutatsuRecommendationPluginRegistry();
      final player = manifest(
        kind: HutatsuPluginKind.player,
        capabilities: const [HutatsuPluginCapability.playbackProvide],
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(player),
              profiles: [parseOk(profileDoc())],
            )
            .reject,
        HutatsuRecommendationRegisterReject.notMetadataKind,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(
                manifest(),
                action: HutatsuPluginGateAction.install,
              ),
              profiles: [parseOk(profileDoc())],
            )
            .reject,
        HutatsuRecommendationRegisterReject.installActionNotActivation,
      );
      final noCap = manifest(
        capabilities: const [HutatsuPluginCapability.networkFetch],
      );
      expect(
        registry
            .register(
              context: context(
                approved: const {HutatsuPluginCapability.networkFetch},
              ),
              gateRequest: gateRequest(noCap),
              profiles: [parseOk(profileDoc())],
            )
            .reject,
        HutatsuRecommendationRegisterReject.profileWithoutCapability,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              profiles: [parseOk(profileDoc(pluginVersion: '9.9.9'))],
            )
            .reject,
        HutatsuRecommendationRegisterReject.profileIdentityMismatch,
      );
      expect(registry.length, 0);
    });

    test('profil dewasa hanya plugin NSFW; gate Kids menolak', () {
      final registry = HutatsuRecommendationPluginRegistry();
      expect(
        registry
            .register(
              context: context(adultToggle18: true),
              gateRequest: gateRequest(manifest()),
              profiles: [parseOk(profileDoc(adult: true))],
            )
            .reject,
        HutatsuRecommendationRegisterReject.adultProfileOnNonNsfwPlugin,
      );
      final kids = registry.register(
        context: context(isKids: true),
        gateRequest: gateRequest(manifest()),
        profiles: [parseOk(profileDoc())],
      );
      expect(
        kids.reject,
        HutatsuRecommendationRegisterReject.gateDenied,
      );
      expect(kids.gateDecision, HutatsuPluginGateDecision.kidsProfile);
    });

    test('sideload tanpa persetujuan/hash ditolak gate', () {
      final registry = HutatsuRecommendationPluginRegistry();
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
        ),
        profiles: [parseOk(profileDoc())],
      );
      expect(
        result.reject,
        HutatsuRecommendationRegisterReject.gateDenied,
      );
      final ok = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
          warning: true,
          consent: true,
          sideloadHash: fixtureHash,
        ),
        profiles: [parseOk(profileDoc())],
      );
      expect(ok.isOk, isTrue, reason: '${ok.gateDecision}');
    });
  });

  group('ranking rekomendasi', () {
    test('peringkat deterministik + saring benih/exclude/'
        'rating/kind/nsfw', () {
      final registry = registryWith([parseOk(profileDoc())]);
      final result = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('b', 'Beta', genres: ['Drama'], ratingScore: 9),
          candidate('a', 'Alpha'),
          candidate('seed', 'Benih Contoh', year: 2023),
          candidate('horror', 'Seram', genres: ['Action', 'Horror']),
          candidate('low', 'Rendah', ratingScore: 4),
          candidate('norating', 'Tanpa Rating', ratingScore: null),
          candidate(
            'film',
            'Film',
            kind: HutatsuMetadataMediaKind.movie,
          ),
          candidate('nsfw', 'Dewasa', nsfw: true),
          candidate(
            'adultgenre',
            'Genre Dewasa',
            genres: ['Action', 'Hentai'],
          ),
        ]),
      );
      expect(result.isBlocked, isFalse);
      expect(
        result.items.map((i) => i.candidate.id).toList(),
        ['a', 'b'],
      );
      expect(
        result.items.first.reasons,
        contains(HutatsuRecommendationReason.genreBoost),
      );
      expect(result.pluginId, 'contoh.rekomendasi');
    });

    test('incognito/identitas terblokir sebelum ranking, '
        'konteks umur terbuka', () {
      final registry = registryWith([parseOk(profileDoc())]);
      for (final (ctx, block) in [
        (
          context(isIncognito: true),
          HutatsuRecommendationBlock.incognito,
        ),
        (
          context(isKids: true, isIncognito: true),
          HutatsuRecommendationBlock.incognito,
        ),
        (
          context(identityLoaded: false),
          HutatsuRecommendationBlock.identityNotLoaded,
        ),
      ]) {
        final result = registry.rank(
          context: ctx,
          pluginId: 'contoh.rekomendasi',
          profileId: 'mirip-benih',
          request: request([candidate('a', 'Alpha')]),
        );
        expect(result.block, block);
        expect(result.items, isEmpty);
        expect(registry.listProfiles(ctx), isEmpty);
      }
      final open = registry.rank(
        context: context(isKids: true),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([candidate('a', 'Alpha')]),
      );
      expect(open.isBlocked, isFalse);
      expect(open.items.map((i) => i.candidate.id), ['a']);
      expect(
        registry.listProfiles(context(isKids: true)),
        isNotEmpty,
      );
    });

    test('profil dewasa tersembunyi & nonaktif toggle mati, '
        'aktif toggle menyala', () {
      final plugin = manifest(nsfw: true);
      final registry = registryWith(
        [parseOk(profileDoc(adult: true))],
        plugin: plugin,
        registerContext: context(adultToggle18: true),
      );
      expect(registry.listProfiles(context()), isEmpty);
      final off = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([candidate('x', 'Dewasa', nsfw: true)]),
      );
      expect(off.block, HutatsuRecommendationBlock.profileInactive);
      final on = registry.rank(
        context: context(adultToggle18: true),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('x', 'Dewasa', nsfw: true),
          candidate('y', 'Biasa'),
        ]),
      );
      expect(on.items.map((i) => i.candidate.id), contains('x'));
    });

    test('input rusak menolak utuh; profil tak dikenal', () {
      final registry = registryWith([parseOk(profileDoc())]);
      final dup = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('a', 'Alpha'),
          candidate('a', 'Beta'),
        ]),
      );
      expect(dup.block, HutatsuRecommendationBlock.invalidInput);
      final nan = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('a', 'Alpha', ratingScore: double.nan),
        ]),
      );
      expect(nan.block, HutatsuRecommendationBlock.invalidInput);
      final badGenre = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('a', 'Alpha', genres: ['Genre Karangan']),
        ]),
      );
      expect(badGenre.block, HutatsuRecommendationBlock.invalidInput);
      final unknown = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'tidak-ada',
        request: request([candidate('a', 'Alpha')]),
      );
      expect(unknown.block, HutatsuRecommendationBlock.unknownProfile);
    });

    test('diversitas maxPerGenre + limit ditegakkan', () {
      final doc = profileDoc()
        ..['maxPerGenre'] = 1
        ..['limit'] = 2;
      final registry = registryWith([parseOk(doc)]);
      final result = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([
          candidate('a', 'Alpha', ratingScore: 9.5),
          candidate('b', 'Beta', ratingScore: 9.4),
          candidate(
            'c',
            'Gamma',
            genres: ['Drama'],
            ratingScore: 9.3,
          ),
          candidate(
            'd',
            'Delta',
            genres: ['Comedy'],
            ratingScore: 9.2,
          ),
        ]),
      );
      // b terlewat (Action sudah 1), limit 2: a lalu c.
      expect(result.items.map((i) => i.candidate.id), ['a', 'c']);
    });

    test('persetujuan sensitif dicabut / versi turun '
        'mematikan plugin', () {
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final registry = registryWith(
        [parseOk(profileDoc())],
        plugin: plugin,
        registerContext: context(
          approved: const {HutatsuPluginCapability.networkFetch},
        ),
      );
      final revoked = registry.rank(
        context: context(),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([candidate('a', 'Alpha')]),
      );
      expect(revoked.block, HutatsuRecommendationBlock.profileInactive);
      final oldApp = registry.rank(
        context: context(
          currentAppVersion: '2.2.0',
          approved: const {HutatsuPluginCapability.networkFetch},
        ),
        pluginId: 'contoh.rekomendasi',
        profileId: 'mirip-benih',
        request: request([candidate('a', 'Alpha')]),
      );
      expect(oldApp.block, HutatsuRecommendationBlock.profileInactive);
    });
  });
}
