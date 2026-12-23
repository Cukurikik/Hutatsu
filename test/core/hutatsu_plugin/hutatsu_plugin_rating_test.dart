import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-rating-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
final now = DateTime.utc(2026, 12, 19, 12);

Map<String, dynamic> sourceBlock([Map<String, Object?>? overrides]) {
  return {
    'id': 'sumber-utama',
    'label': 'Sumber Utama',
    'scale': 'tenPoint',
    'mediaKinds': ['movie', 'anime'],
    ...?overrides,
  };
}

Map<String, dynamic> ratingBlock([Map<String, Object?>? overrides]) {
  return {
    'sources': [
      sourceBlock(),
      sourceBlock({
        'id': 'sumber-persen',
        'label': 'Sumber Persen',
        'scale': 'hundredPoint',
      }),
      sourceBlock({
        'id': 'sumber-bintang',
        'label': 'Sumber Bintang',
        'scale': 'fiveStar',
        'mediaKinds': ['movie'],
      }),
      sourceBlock({
        'id': 'sumber-dewasa',
        'label': 'Sumber Dewasa',
        'nsfw': true,
      }),
    ],
    'defaultSourceId': 'sumber-utama',
    'mergeStrategy': 'weightedByVotes',
    ...?overrides,
  };
}

Map<String, dynamic> entryJson({
  String kind = 'metadata',
  List<Object?> hooks = const ['metadataProvide'],
  Map<String, dynamic>? rating,
  bool includeRating = true,
  Map<String, dynamic>? poster,
  Map<String, bool>? provides,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.rating',
    'version': '1.0.0',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    'provides': ?provides,
    'poster': ?poster,
    if (includeRating) 'rating': rating ?? ratingBlock(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  List<int>? entry,
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.rating',
    name: 'Contoh Rating',
    version: '1.0.0',
    kind: HutatsuPluginKind.metadata,
    capabilities: const [HutatsuPluginCapability.metadataProvide],
    entryUrl: 'https://plugins.example.com/rating/entry.json',
    artifactUrl: 'https://cdn.example.com/rating.zip',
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

HutatsuPluginRatingResult planRating(
  List<HutatsuPluginRatingCandidate> candidates, {
  HutatsuPluginGateContext? ctx,
  HutatsuPluginDeclarativePlan? plan,
  HutatsuMetadataMediaKind mediaKind = HutatsuMetadataMediaKind.movie,
  HutatsuPluginRatingHostCaps hostCaps =
      const HutatsuPluginRatingHostCaps(),
}) {
  return hutatsuPluginPlanRating(
    context: ctx ?? context(),
    plan: plan ?? loadPlan(),
    mediaKind: mediaKind,
    candidates: candidates,
    now: now,
    hostCaps: hostCaps,
  );
}

HutatsuPluginEntryReject? rejectOf(Map<String, dynamic> map) =>
    hutatsuPluginParseEntry(entryBytesOf(map)).reject;

void main() {
  group('profil rating deklaratif', () {
    test('entry sah memuat profil rating terverifikasi hash', () {
      final plan = loadPlan();
      final profile = plan.ratingProfile;
      expect(profile, isNotNull);
      expect(profile!.sources, hasLength(4));
      expect(profile.defaultSourceId, 'sumber-utama');
      expect(
        profile.mergeStrategy,
        HutatsuPluginRatingMergeStrategy.weightedByVotes,
      );
      expect(profile.displayDecimals, 1);
      expect(
        profile.sourceById('sumber-persen')!.scale,
        HutatsuPluginRatingScale.hundredPoint,
      );
    });

    test('rating di kind lain dan hook ekstra ditolak', () {
      expect(
        rejectOf(entryJson(kind: 'player')),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(hooks: const ['metadataProvide', 'networkFetch']),
        ),
        HutatsuPluginEntryReject.badRating,
      );
    });

    test('field asing/kredensial di blok rating ditolak', () {
      final withTemplate = ratingBlock({'templateUrl': 'https://x.example/'});
      expect(
        rejectOf(entryJson(rating: withTemplate)),
        HutatsuPluginEntryReject.badRating,
      );
      final withKey = ratingBlock({
        'sources': [
          sourceBlock({'apiKey': 'rahasia'}),
        ],
      });
      expect(
        rejectOf(entryJson(rating: withKey)),
        HutatsuPluginEntryReject.credentialField,
      );
    });

    test('label klaim resmi, skala, dan strategi rusak ditolak', () {
      expect(
        rejectOf(
          entryJson(
            rating: ratingBlock({
              'sources': [
                sourceBlock({'label': 'Hutatsu Official Rating'}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(
            rating: ratingBlock({
              'sources': [
                sourceBlock({'scale': 'letterGrade'}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      final noStrategy = ratingBlock()..remove('mergeStrategy');
      expect(
        rejectOf(entryJson(rating: noStrategy)),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(rating: ratingBlock({'mergeStrategy': 'rataRata'})),
        ),
        HutatsuPluginEntryReject.badRating,
      );
    });

    test('default tak dikenal, id duplikat, batas rusak ditolak', () {
      expect(
        rejectOf(
          entryJson(rating: ratingBlock({'defaultSourceId': 'tidak-ada'})),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(
            rating: ratingBlock({
              'sources': [sourceBlock(), sourceBlock()],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(rating: ratingBlock({'displayDecimals': 3})),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(rating: ratingBlock({'minVoteCount': -1})),
        ),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(
          entryJson(rating: ratingBlock({'maxRatingAgeDays': 366})),
        ),
        HutatsuPluginEntryReject.badRating,
      );
    });

    test('provides rating jujur; klaim tanpa profil ditolak', () {
      expect(
        hutatsuPluginParseEntry(
          entryBytesOf(entryJson(provides: const {'rating': true})),
        ).isOk,
        isTrue,
      );
      expect(
        rejectOf(entryJson(provides: const {'poster': true})),
        HutatsuPluginEntryReject.badRating,
      );
      expect(
        rejectOf(entryJson(provides: const {'rating': false})),
        HutatsuPluginEntryReject.badRating,
      );
    });

    test('poster dan rating bersama dalam satu entry sah', () {
      final entry = entryJson(
        poster: {
          'sources': [
            {
              'id': 'gambar-utama',
              'label': 'Gambar Utama',
              'kinds': ['poster'],
              'mediaKinds': ['movie'],
              'hosts': ['image.example.com'],
            },
          ],
          'defaultSourceId': 'gambar-utama',
          'formats': ['jpg'],
        },
        provides: const {'poster': true, 'rating': true},
      );
      final plan = loadPlan(entry: entryBytesOf(entry));
      expect(plan.posterProfile, isNotNull);
      expect(plan.ratingProfile, isNotNull);
      // Klaim artwork tak terdeklarasi tetap reject poster
      // walau profil rating juga ada.
      final overclaim = Map<String, dynamic>.of(entry)
        ..['provides'] = {'backdrop': true, 'rating': true};
      expect(rejectOf(overclaim), HutatsuPluginEntryReject.badPoster);
    });

    test('byte entry berubah sesudah manifest ditahan hash', () {
      final plugin = manifest();
      final tampered = entryBytesOf(
        entryJson(rating: ratingBlock({'displayDecimals': 2})),
      );
      final result = hutatsuPluginPrepareExecution(
        context(),
        HutatsuPluginExecutionRequest(
          manifest: plugin,
          artifactBytes: artifactBytes,
          entryBytes: tampered,
          consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
          enabledForProfile: true,
        ),
        phase: HutatsuPluginExecutionPhase.load,
      );
      expect(result.isAllowed, isFalse);
      expect(result.plan, isNull);
    });
  });

  group('planner rating multi-sumber', () {
    test('weighted menormalisasi skala dan membobot suara', () {
      final result = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
          voteCount: 99,
        ),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-persen',
          score: 60,
          voteCount: 49,
        ),
      ]);
      expect(result.isAllowed, isTrue, reason: result.message);
      // (8*100 + 6*50) / 150 = 7,333...
      expect(result.plan!.score, closeTo(7.3333, 0.001));
      expect(result.plan!.displayScore, 7.3);
      expect(result.plan!.totalVoteCount, 148);
      expect(result.plan!.contributions, hasLength(2));
      expect(result.plan!.logSummary, isNot(contains('7.3')));
    });

    test('median tahan sumber menyimpang', () {
      final entry = entryBytesOf(
        entryJson(rating: ratingBlock({'mergeStrategy': 'median'})),
      );
      final result = planRating(
        const [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-bintang',
            score: 5,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 4,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-persen',
            score: 60,
          ),
        ],
        plan: loadPlan(entry: entry),
      );
      expect(result.plan!.score, 6);
    });

    test('priority memakai sumber default, unknown dilewati', () {
      final entry = entryBytesOf(
        entryJson(
          rating: ratingBlock({
            'mergeStrategy': 'priority',
            'defaultSourceId': 'sumber-persen',
          }),
        ),
      );
      final plan = loadPlan(entry: entry);
      final preferred = planRating(
        const [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 9,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-persen',
            score: 50,
          ),
        ],
        plan: plan,
      );
      expect(preferred.plan!.score, 5);
      final fallback = planRating(
        const [
          HutatsuPluginRatingCandidate(sourceId: 'sumber-persen'),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 9,
          ),
        ],
        plan: plan,
      );
      expect(fallback.plan!.score, 9);
      expect(fallback.plan!.unknownCount, 1);
    });

    test('semua unknown adalah unknown jujur, bukan nol', () {
      final result = planRating(const [
        HutatsuPluginRatingCandidate(sourceId: 'sumber-utama'),
        HutatsuPluginRatingCandidate(sourceId: 'sumber-persen'),
      ]);
      expect(result.decision, HutatsuPluginRatingDecision.noRating);
      expect(result.isUnknown, isTrue);
      expect(result.plan, isNull);
      expect(result.unknownCount, 2);
    });

    test('skor nol valid dibedakan dari unknown', () {
      final result = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 0,
          voteCount: 10,
        ),
      ]);
      expect(result.isAllowed, isTrue);
      expect(result.plan!.score, 0);
      expect(result.plan!.displayScore, 0);
      final negativeZero = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: -0.0,
        ),
      ]);
      expect(negativeZero.plan!.score.isNegative, isFalse);
      expect(negativeZero.plan!.displayScore.isNegative, isFalse);
    });

    test('unknown tidak menimpa dan tidak menghalangi valid', () {
      final after = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
        HutatsuPluginRatingCandidate(sourceId: 'sumber-utama'),
      ]);
      expect(after.plan!.score, 8);
      expect(after.plan!.unknownCount, 1);
      final before = planRating(const [
        HutatsuPluginRatingCandidate(sourceId: 'sumber-utama'),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
      ]);
      expect(before.plan!.score, 8);
      expect(before.plan!.unknownCount, 1);
    });

    test('satu sumber satu suara; duplikat valid dibuang', () {
      final result = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
          voteCount: 0,
        ),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 2,
          voteCount: 100000,
        ),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-persen',
          score: 40,
          voteCount: 0,
        ),
      ]);
      // Bobot sama (suara 0 + 1): (8 + 4) / 2, duplikat
      // bersuara raksasa tidak menggandakan bobot.
      expect(result.plan!.score, 6);
      expect(
        result.plan!.dropped[HutatsuPluginRatingDrop.duplicateSource],
        1,
      );
    });

    test('skor rusak dibuang, valid lain tetap menang', () {
      final result = planRating([
        const HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: double.nan,
        ),
        const HutatsuPluginRatingCandidate(
          sourceId: 'sumber-persen',
          score: 101,
        ),
        const HutatsuPluginRatingCandidate(
          sourceId: 'sumber-bintang',
          score: -1,
        ),
        const HutatsuPluginRatingCandidate(
          sourceId: 'sumber-dewasa',
          score: double.infinity,
        ),
      ]);
      expect(result.decision, HutatsuPluginRatingDecision.noRating);
      expect(
        result.dropped[HutatsuPluginRatingDrop.invalidScore],
        3,
      );
      // Sumber dewasa disaring NSFW lebih dulu (toggle mati).
      expect(
        result.dropped[HutatsuPluginRatingDrop.nsfwFiltered],
        1,
      );
    });

    test('sumber tak dikenal dan media tak dinyatakan dibuang', () {
      final result = planRating(
        const [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-asing',
            score: 9,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-bintang',
            score: 5,
          ),
        ],
        mediaKind: HutatsuMetadataMediaKind.anime,
      );
      expect(result.decision, HutatsuPluginRatingDecision.noRating);
      expect(
        result.dropped[HutatsuPluginRatingDrop.unknownSource],
        1,
      );
      expect(
        result.dropped[HutatsuPluginRatingDrop.mediaKindNotDeclared],
        1,
      );
    });

    test('suara minimum profil/host hanya memperketat', () {
      final entry = entryBytesOf(
        entryJson(rating: ratingBlock({'minVoteCount': 10})),
      );
      final plan = loadPlan(entry: entry);
      final below = planRating(
        const [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 8,
            voteCount: 9,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-persen',
            score: 80,
          ),
        ],
        plan: plan,
      );
      expect(below.decision, HutatsuPluginRatingDecision.noRating);
      expect(
        below.dropped[HutatsuPluginRatingDrop.insufficientVotes],
        2,
      );
      final hostTighter = planRating(
        const [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 8,
            voteCount: 50,
          ),
        ],
        plan: plan,
        hostCaps: const HutatsuPluginRatingHostCaps(minVoteCount: 100),
      );
      expect(hostTighter.decision, HutatsuPluginRatingDecision.noRating);
    });

    test('kesegaran: basi, masa depan, umur unknown dibuang', () {
      final entry = entryBytesOf(
        entryJson(rating: ratingBlock({'maxRatingAgeDays': 30})),
      );
      final plan = loadPlan(entry: entry);
      final result = planRating(
        [
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-utama',
            score: 8,
            observedAt: now.subtract(const Duration(days: 31)),
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-persen',
            score: 80,
            observedAt: now.add(const Duration(days: 2)),
          ),
          const HutatsuPluginRatingCandidate(
            sourceId: 'sumber-bintang',
            score: 4,
          ),
          HutatsuPluginRatingCandidate(
            sourceId: 'sumber-dewasa',
            score: 7,
            observedAt: now.subtract(const Duration(days: 1)),
          ),
        ],
        plan: plan,
        ctx: context(adultToggle18: true),
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      expect(result.plan!.score, 7);
      expect(result.plan!.dropped[HutatsuPluginRatingDrop.stale], 1);
      expect(
        result.plan!.dropped[HutatsuPluginRatingDrop.futureTimestamp],
        1,
      );
      expect(
        result.plan!.dropped[HutatsuPluginRatingDrop.unknownAge],
        1,
      );
    });

    test('total suara unknown jujur null, sebagian dijumlah', () {
      final unknownVotes = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
      ]);
      expect(unknownVotes.plan!.totalVoteCount, isNull);
      final partial = planRating(const [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-persen',
          score: 80,
          voteCount: 25,
        ),
      ]);
      expect(partial.plan!.totalVoteCount, 25);
    });
  });

  group('gate rating fail-closed', () {
    test('profil anak allowed, incognito/identitas ditolak', () {
      const candidates = [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
      ];
      // Siklus81: gate umur dicabut total — konteks
      // isKids (gate bersama) tidak lagi menggerbang
      // rating; incognito/identitas tetap fail-closed
      // dan NSFW tetap oleh toggle kebijakan di bawah.
      expect(
        planRating(candidates, ctx: context(isKids: true)).isAllowed,
        isTrue,
      );
      expect(
        planRating(candidates, ctx: context(isIncognito: true)).decision,
        HutatsuPluginRatingDecision.incognito,
      );
      expect(
        planRating(
          candidates,
          ctx: context(identityLoaded: false),
        ).decision,
        HutatsuPluginRatingDecision.identityNotLoaded,
      );
    });

    test('NSFW sumber/kandidat disaring tanpa toggle 18+', () {
      const candidates = [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-dewasa',
          score: 9,
        ),
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 9,
          nsfw: true,
        ),
      ];
      final blocked = planRating(candidates);
      expect(blocked.decision, HutatsuPluginRatingDecision.noRating);
      expect(
        blocked.dropped[HutatsuPluginRatingDrop.nsfwFiltered],
        2,
      );
      final allowed = planRating(
        candidates,
        ctx: context(adultToggle18: true),
      );
      expect(allowed.isAllowed, isTrue);
      expect(allowed.plan!.contributions.every((c) => c.nsfw), isTrue);
    });

    test('unknown NSFW tidak bocor lewat hitungan unknown', () {
      final result = planRating(const [
        HutatsuPluginRatingCandidate(sourceId: 'sumber-dewasa'),
      ]);
      expect(result.decision, HutatsuPluginRatingDecision.noRating);
      expect(result.unknownCount, 0);
      expect(
        result.dropped[HutatsuPluginRatingDrop.nsfwFiltered],
        1,
      );
    });

    test('persetujuan eksplisit dan profil wajib ada', () {
      const candidates = [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
      ];
      expect(
        planRating(candidates, ctx: context(approved: const {})).decision,
        HutatsuPluginRatingDecision.capabilityNotApproved,
      );
      final noProfileEntry = entryBytesOf(entryJson(includeRating: false));
      expect(
        planRating(
          candidates,
          plan: loadPlan(entry: noProfileEntry),
        ).decision,
        HutatsuPluginRatingDecision.noRatingProfile,
      );
    });

    test('plugin NSFW utuh ditahan tanpa toggle 18+', () {
      final entry = entryBytesOf();
      final plan = loadPlan(
        ctx: context(adultToggle18: true),
        plugin: manifest(entry: entry, nsfw: true),
        entry: entry,
      );
      expect(
        planRating(
          const [
            HutatsuPluginRatingCandidate(
              sourceId: 'sumber-utama',
              score: 8,
            ),
          ],
          plan: plan,
        ).decision,
        HutatsuPluginRatingDecision.pluginNsfwBlocked,
      );
    });

    test('permintaan rusak ditolak: cap dan kandidat berlebih', () {
      const candidates = [
        HutatsuPluginRatingCandidate(
          sourceId: 'sumber-utama',
          score: 8,
        ),
      ];
      expect(
        planRating(
          candidates,
          hostCaps: const HutatsuPluginRatingHostCaps(
            maxRatingAgeDays: 0,
          ),
        ).decision,
        HutatsuPluginRatingDecision.invalidRequest,
      );
      expect(
        planRating(
          List.filled(
            hutatsuPluginRatingMaxCandidates + 1,
            candidates.single,
          ),
        ).decision,
        HutatsuPluginRatingDecision.invalidRequest,
      );
    });
  });
}
