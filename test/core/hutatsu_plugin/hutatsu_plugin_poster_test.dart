import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-poster-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> sourceBlock([Map<String, Object?>? overrides]) {
  return {
    'id': 'sumber-utama',
    'label': 'Sumber Utama',
    'kinds': ['poster', 'backdrop', 'logo'],
    'mediaKinds': ['movie', 'anime'],
    'hosts': ['image.example.com', 'cdn.example.net'],
    ...?overrides,
  };
}

Map<String, dynamic> posterBlock([Map<String, Object?>? overrides]) {
  return {
    'sources': [
      sourceBlock(),
      sourceBlock({
        'id': 'sumber-dewasa',
        'label': 'Sumber Dewasa',
        'hosts': ['adult.example.com'],
        'nsfw': true,
      }),
    ],
    'defaultSourceId': 'sumber-utama',
    'formats': ['jpg', 'png', 'webp'],
    'preferredLanguages': ['id', 'en'],
    'maxDecodeWidth': 1000,
    'maxDecodeHeight': 1500,
    'maxCacheBytes': 64 * 1024 * 1024,
    'maxCacheAgeDays': 30,
    ...?overrides,
  };
}

Map<String, dynamic> entryJson({
  String kind = 'metadata',
  List<Object?> hooks = const ['metadataProvide'],
  Map<String, dynamic>? poster,
  bool includePoster = true,
  Map<String, bool>? provides,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.poster',
    'version': '1.0.0',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    'provides': ?provides,
    if (includePoster) 'poster': poster ?? posterBlock(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  List<int>? entry,
  bool nsfw = false,
  HutatsuPluginKind kind = HutatsuPluginKind.metadata,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.metadataProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.poster',
    name: 'Contoh Poster',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/poster/entry.json',
    artifactUrl: 'https://cdn.example.com/poster.zip',
    sha256: artifactHash,
    entrySha256: hutatsuPluginSha256Hex(entry ?? entryBytesOf()),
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
    HutatsuPluginCapability.metadataProvide,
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

HutatsuPluginDeclarativePlan loadPlan({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  List<int>? entry,
}) {
  final effective = plugin ?? manifest(entry: entry);
  final result = hutatsuPluginPrepareExecution(
    ctx ?? context(),
    HutatsuPluginExecutionRequest(
      manifest: effective,
      artifactBytes: artifactBytes,
      entryBytes: entry ?? entryBytesOf(),
      consentBinding: HutatsuPluginConsentBinding.fromManifest(effective),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
  expect(result.isAllowed, isTrue, reason: result.message);
  return result.plan!;
}

HutatsuPluginPosterCandidate candidate({
  String sourceId = 'sumber-utama',
  HutatsuPluginArtworkKind kind = HutatsuPluginArtworkKind.poster,
  String url = 'https://image.example.com/poster/abc.jpg',
  int width = 1000,
  int height = 1500,
  String? languageTag,
  bool nsfw = false,
}) {
  return HutatsuPluginPosterCandidate(
    sourceId: sourceId,
    kind: kind,
    url: url,
    width: width,
    height: height,
    languageTag: languageTag,
    nsfw: nsfw,
  );
}

HutatsuPluginPosterResult planPoster(
  HutatsuPluginDeclarativePlan plan, {
  HutatsuPluginGateContext? ctx,
  HutatsuMetadataMediaKind mediaKind = HutatsuMetadataMediaKind.movie,
  List<HutatsuPluginPosterCandidate>? candidates,
  HutatsuPluginPosterHostCaps hostCaps =
      const HutatsuPluginPosterHostCaps(),
}) {
  return hutatsuPluginPlanPoster(
    context: ctx ?? context(),
    plan: plan,
    mediaKind: mediaKind,
    candidates: candidates ?? [candidate()],
    hostCaps: hostCaps,
  );
}

void main() {
  group('entry poster', () {
    test('entry sah membawa profil ke rencana load', () {
      final plan = loadPlan();
      expect(plan.kind, HutatsuPluginKind.metadata);
      expect(plan.posterProfile, isNotNull);
      expect(plan.posterProfile!.sources, hasLength(2));
      expect(plan.posterProfile!.defaultSource.id, 'sumber-utama');
      expect(plan.posterProfile!.declaredKinds, {
        HutatsuPluginArtworkKind.poster,
        HutatsuPluginArtworkKind.backdrop,
        HutatsuPluginArtworkKind.logo,
      });
      expect(plan.lockPolicy, isNull);
      expect(plan.castProfile, isNull);
    });

    test('entry metadata lama tanpa blok poster tetap terparse', () {
      final entry = entryBytesOf(entryJson(includePoster: false));
      final result = hutatsuPluginParseEntry(entry);
      expect(result.isOk, isTrue);
      expect(result.entry!.posterProfile, isNull);
    });

    test('blok poster di kind lain ditolak', () {
      final entry = entryBytesOf(entryJson(kind: 'reader'));
      expect(hutatsuPluginParseEntry(entry).reject,
          HutatsuPluginEntryReject.badPoster);
    });

    test('hook ekstra network/notifikasi/unduhan ditolak', () {
      for (final hooks in [
        ['metadataProvide', 'networkFetch'],
        ['metadataProvide', 'notificationShow'],
        ['metadataProvide', 'downloadWrite'],
        ['networkFetch'],
      ]) {
        final entry = entryBytesOf(entryJson(hooks: hooks));
        expect(hutatsuPluginParseEntry(entry).reject,
            HutatsuPluginEntryReject.badPoster,
            reason: '$hooks');
      }
    });

    test('provides mengklaim artwork tak dinyatakan ditolak', () {
      final entry = entryBytesOf(
        entryJson(provides: {'banner': true}),
      );
      expect(hutatsuPluginParseEntry(entry).reject,
          HutatsuPluginEntryReject.badPoster);
      final contradicting = entryBytesOf(
        entryJson(provides: {'poster': false}),
      );
      expect(hutatsuPluginParseEntry(contradicting).reject,
          HutatsuPluginEntryReject.badPoster);
      final honest = entryBytesOf(
        entryJson(provides: {'poster': true, 'logo': true}),
      );
      expect(hutatsuPluginParseEntry(honest).isOk, isTrue);
    });

    test('host wildcard/IP/privat/blacklist/punycode ditolak', () {
      for (final host in [
        '*.example.com',
        '127.0.0.1',
        '192.168.1.10',
        'localhost',
        'image.example.com.',
        'IMAGE.example.com',
        'xn--e1afmkfd.example.com',
        'image.animeindo.cloud',
        'image.example.com:8443',
        'user@image.example.com',
        'image.example.c',
        'image.example.123',
        '123.456.78.90',
      ]) {
        final entry = entryBytesOf(entryJson(
          poster: posterBlock({
            'sources': [
              sourceBlock({
                'hosts': [host]
              })
            ],
            'defaultSourceId': 'sumber-utama',
          }),
        ));
        expect(hutatsuPluginParseEntry(entry).reject,
            HutatsuPluginEntryReject.badPoster,
            reason: host);
      }
    });

    test('field kredensial dan field asing ditolak', () {
      final credential = entryBytesOf(entryJson(
        poster: posterBlock({
          'sources': [
            sourceBlock({'apiKey': 'rahasia'})
          ],
        }),
      ));
      expect(hutatsuPluginParseEntry(credential).isOk, isFalse);
      final unknown = entryBytesOf(entryJson(
        poster: posterBlock({'templateUrl': 'https://x.example.com/{id}'}),
      ));
      expect(hutatsuPluginParseEntry(unknown).reject,
          HutatsuPluginEntryReject.badPoster);
    });

    test('format svg, label klaim resmi, batas rusak ditolak', () {
      final svg = entryBytesOf(entryJson(
        poster: posterBlock({
          'formats': ['svg']
        }),
      ));
      expect(hutatsuPluginParseEntry(svg).reject,
          HutatsuPluginEntryReject.badPoster);
      final official = entryBytesOf(entryJson(
        poster: posterBlock({
          'sources': [
            sourceBlock({'label': 'Hutatsu Official Posters'})
          ],
        }),
      ));
      expect(hutatsuPluginParseEntry(official).reject,
          HutatsuPluginEntryReject.badPoster);
      for (final overrides in [
        {'maxDecodeWidth': 8},
        {'maxDecodeHeight': 9000},
        {'maxCacheBytes': 1024},
        {'maxCacheAgeDays': 0},
        {'maxCacheAgeDays': 366},
        {'preferredLanguages': ['id', 'ID']},
        {'preferredLanguages': ['bukan tag!']},
        {'defaultSourceId': 'tidak-ada'},
        {'sources': <Object?>[]},
      ]) {
        final entry =
            entryBytesOf(entryJson(poster: posterBlock(overrides)));
        expect(hutatsuPluginParseEntry(entry).reject,
            HutatsuPluginEntryReject.badPoster,
            reason: '$overrides');
      }
    });

    test('hash entry berubah ditahan seam eksekusi', () {
      final tampered = entryBytesOf(entryJson(
        poster: posterBlock({
          'sources': [
            sourceBlock({
              'hosts': ['evil.example.com']
            })
          ],
          'defaultSourceId': 'sumber-utama',
        }),
      ));
      final result = hutatsuPluginPrepareExecution(
        context(),
        HutatsuPluginExecutionRequest(
          manifest: manifest(),
          artifactBytes: artifactBytes,
          entryBytes: tampered,
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(manifest()),
          enabledForProfile: true,
        ),
        phase: HutatsuPluginExecutionPhase.load,
      );
      expect(result.isAllowed, isFalse);
      expect(result.decision,
          HutatsuPluginExecutionDecision.entryHashMismatch);
    });
  });

  group('planner poster', () {
    test('kandidat sah terpilih dengan decode dan cache cap', () {
      final result = planPoster(
        loadPlan(),
        candidates: [
          candidate(width: 2000, height: 3000),
          candidate(
            kind: HutatsuPluginArtworkKind.backdrop,
            url: 'https://cdn.example.net/backdrop/abc.webp',
            width: 1920,
            height: 1080,
          ),
        ],
        hostCaps: const HutatsuPluginPosterHostCaps(
          maxCacheBytes: 32 * 1024 * 1024,
          maxCacheAgeDays: 90,
        ),
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      final plan = result.plan!;
      final poster =
          plan.selectionFor(HutatsuPluginArtworkKind.poster)!;
      // Profil membatasi decode 1000x1500 walau sumber 2000x3000.
      expect(poster.decodeWidth, 1000);
      expect(poster.decodeHeight, 1500);
      expect(poster.cacheKey, hasLength(64));
      expect(poster.nsfw, isFalse);
      final backdrop =
          plan.selectionFor(HutatsuPluginArtworkKind.backdrop)!;
      expect(backdrop.decodeWidth, 1000);
      expect(backdrop.decodeHeight, 562);
      // Cache: minimum host/profil, profil tidak melonggarkan.
      expect(plan.maxCacheBytes, 32 * 1024 * 1024);
      expect(plan.maxCacheAgeDays, 30);
      expect(plan.logSummary, isNot(contains('example.com')));
      expect(plan.logSummary, isNot(contains('https://')));
    });

    test('decode tidak pernah upscale sumber kecil', () {
      final result = planPoster(
        loadPlan(),
        candidates: [candidate(width: 200, height: 300)],
      );
      final poster =
          result.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!;
      expect(poster.decodeWidth, 200);
      expect(poster.decodeHeight, 300);
    });

    test('konteks umur terbuka, incognito/identitas ditolak', () {
      final plan = loadPlan();
      expect(
        planPoster(plan, ctx: context(isKids: true)).isAllowed,
        isTrue,
      );
      expect(
        planPoster(
          plan,
          ctx: context(isKids: true, isIncognito: true),
        ).decision,
        HutatsuPluginPosterDecision.incognito,
      );
      expect(
        planPoster(plan, ctx: context(isIncognito: true)).decision,
        HutatsuPluginPosterDecision.incognito,
      );
      expect(
        planPoster(plan, ctx: context(identityLoaded: false)).decision,
        HutatsuPluginPosterDecision.identityNotLoaded,
      );
    });

    test('tanpa persetujuan eksplisit metadata ditolak', () {
      final result = planPoster(
        loadPlan(),
        ctx: context(approved: const {}),
      );
      expect(result.decision,
          HutatsuPluginPosterDecision.capabilityNotApproved);
    });

    test('poster NSFW tidak bocor saat toggle 18+ mati', () {
      final plan = loadPlan();
      // Flag kandidat NSFW dari sumber biasa disaring.
      final flagged = planPoster(plan, candidates: [
        candidate(nsfw: true),
        candidate(url: 'https://image.example.com/poster/aman.jpg'),
      ]);
      expect(flagged.isAllowed, isTrue);
      expect(
        flagged.plan!
            .selectionFor(HutatsuPluginArtworkKind.poster)!
            .url,
        contains('aman'),
      );
      expect(flagged.dropped[HutatsuPluginPosterDrop.nsfwFiltered], 1);
      // Sumber NSFW disaring walau flag kandidat false.
      final fromAdultSource = planPoster(plan, candidates: [
        candidate(
          sourceId: 'sumber-dewasa',
          url: 'https://adult.example.com/poster/abc.jpg',
        ),
      ]);
      expect(fromAdultSource.decision,
          HutatsuPluginPosterDecision.noArtwork);
      expect(
        fromAdultSource.dropped[HutatsuPluginPosterDrop.nsfwFiltered],
        1,
      );
      // Toggle menyala: sumber dewasa boleh, ditandai nsfw.
      final adult = planPoster(
        plan,
        ctx: context(adultToggle18: true),
        candidates: [
          candidate(
            sourceId: 'sumber-dewasa',
            url: 'https://adult.example.com/poster/abc.jpg',
          ),
        ],
      );
      expect(adult.isAllowed, isTrue);
      expect(
        adult.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!.nsfw,
        isTrue,
      );
    });

    test('plugin NSFW utuh ditahan tanpa toggle 18+', () {
      final entry = entryBytesOf();
      final plan = loadPlan(
        ctx: context(adultToggle18: true),
        plugin: manifest(entry: entry, nsfw: true),
        entry: entry,
      );
      expect(planPoster(plan).decision,
          HutatsuPluginPosterDecision.pluginNsfwBlocked);
      expect(
        planPoster(plan, ctx: context(adultToggle18: true)).isAllowed,
        isTrue,
      );
    });

    test('kandidat di luar profil dibuang per alasan', () {
      final result = planPoster(loadPlan(), candidates: [
        candidate(sourceId: 'tidak-ada'),
        candidate(kind: HutatsuPluginArtworkKind.banner),
        candidate(url: 'https://lain.example.com/poster/abc.jpg'),
        candidate(url: 'http://image.example.com/poster/abc.jpg'),
        candidate(
            url: 'https://image.example.com/poster/abc.jpg?token=x'),
        candidate(url: 'https://image.example.com/poster/abc.gif'),
        candidate(width: 8, height: 12),
        candidate(width: 1920, height: 1080),
        candidate(languageTag: 'bukan tag!'),
        candidate(),
        candidate(),
      ]);
      expect(result.isAllowed, isTrue, reason: result.message);
      final dropped = result.dropped;
      expect(dropped[HutatsuPluginPosterDrop.unknownSource], 1);
      expect(dropped[HutatsuPluginPosterDrop.kindNotDeclared], 1);
      expect(dropped[HutatsuPluginPosterDrop.hostNotDeclared], 1);
      expect(dropped[HutatsuPluginPosterDrop.invalidUrl], 2);
      expect(dropped[HutatsuPluginPosterDrop.formatNotDeclared], 1);
      expect(dropped[HutatsuPluginPosterDrop.invalidDimensions], 1);
      expect(dropped[HutatsuPluginPosterDrop.aspectMismatch], 1);
      expect(dropped[HutatsuPluginPosterDrop.invalidLanguage], 1);
      expect(dropped[HutatsuPluginPosterDrop.duplicateUrl], 1);
    });

    test('media kind tak dinyatakan sumber dibuang', () {
      final result = planPoster(
        loadPlan(),
        mediaKind: HutatsuMetadataMediaKind.manga,
      );
      expect(result.decision, HutatsuPluginPosterDecision.noArtwork);
      expect(
        result.dropped[HutatsuPluginPosterDrop.mediaKindNotDeclared],
        1,
      );
    });

    test('prioritas sumber lalu bahasa pilihan deterministik', () {
      final result = planPoster(loadPlan(), candidates: [
        candidate(
          url: 'https://image.example.com/poster/en.jpg',
          languageTag: 'en',
        ),
        candidate(
          url: 'https://image.example.com/poster/id.jpg',
          languageTag: 'id',
        ),
        candidate(url: 'https://image.example.com/poster/tanpa.jpg'),
      ]);
      expect(
        result.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!.url,
        contains('/id.jpg'),
      );
    });

    test('sumber default menang walau bukan deklarasi pertama', () {
      final entry = entryBytesOf(entryJson(
        poster: posterBlock({'defaultSourceId': 'sumber-dewasa'}),
      ));
      final plan = loadPlan(
        ctx: context(adultToggle18: true),
        entry: entry,
      );
      final result = planPoster(
        plan,
        ctx: context(adultToggle18: true),
        candidates: [
          candidate(url: 'https://image.example.com/poster/biasa.jpg'),
          candidate(
            sourceId: 'sumber-dewasa',
            url: 'https://adult.example.com/poster/default.jpg',
          ),
        ],
      );
      expect(
        result.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!.url,
        contains('default.jpg'),
      );
    });

    test('bahasa id-ID cocok pilihan id', () {
      final result = planPoster(loadPlan(), candidates: [
        candidate(
          url: 'https://image.example.com/poster/en.jpg',
          languageTag: 'en',
        ),
        candidate(
          url: 'https://image.example.com/poster/id-id.jpg',
          languageTag: 'id-ID',
        ),
      ]);
      expect(
        result.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!.url,
        contains('id-id.jpg'),
      );
    });

    test('rencana tanpa profil poster ditolak fail-closed', () {
      final entry = entryBytesOf(entryJson(includePoster: false));
      final plan = loadPlan(entry: entry);
      expect(planPoster(plan).decision,
          HutatsuPluginPosterDecision.noPosterProfile);
    });

    test('permintaan host rusak ditolak', () {
      final plan = loadPlan();
      expect(
        planPoster(
          plan,
          candidates: List.generate(
            hutatsuPluginPosterMaxCandidates + 1,
            (i) => candidate(
              url: 'https://image.example.com/poster/$i.jpg',
            ),
          ),
        ).decision,
        HutatsuPluginPosterDecision.invalidRequest,
      );
      expect(
        planPoster(
          plan,
          hostCaps:
              const HutatsuPluginPosterHostCaps(maxCacheAgeDays: 0),
        ).decision,
        HutatsuPluginPosterDecision.invalidRequest,
      );
    });

    test('hasil rencana immutable', () {
      final result = planPoster(loadPlan());
      expect(
        () => result.plan!.selections.clear(),
        throwsUnsupportedError,
      );
      expect(
        () => result.plan!.dropped.clear(),
        throwsUnsupportedError,
      );
      final profile = loadPlan().posterProfile!;
      expect(() => profile.sources.clear(), throwsUnsupportedError);
      expect(
        () => profile.sources.first.hosts.clear(),
        throwsUnsupportedError,
      );
    });
  });
}
