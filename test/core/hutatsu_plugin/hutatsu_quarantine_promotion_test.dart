import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/extension/'
    'hutatsu_quarantine_promotion.dart';

final _now = DateTime.utc(2026, 12, 19, 4);
final _signer = 'a' * 64;
final _hash = 'b' * 64;

HutatsuQuarantineCandidate candidate({
  String packageId = 'komunitas.situs-b',
  String? siteId = 'situs-b',
  String? sourceHost = 'index.example.org',
  DateTime? quarantinedAt,
  bool omitQuarantinedAt = false,
  String? signerFingerprint,
  String? pinnedSignerFingerprint,
  bool? signerHistoryConsistent = true,
  String? expectedSha256,
  String? actualSha256,
  HutatsuQuarantineScanStatus scanStatus =
      HutatsuQuarantineScanStatus.passed,
  HutatsuQuarantineNsfwDeclaration nsfwDeclaration =
      HutatsuQuarantineNsfwDeclaration.declaredSafe,
  bool claimsVerified = false,
  bool claimsOfficial = false,
}) {
  return HutatsuQuarantineCandidate(
    packageId: packageId,
    siteId: siteId,
    sourceHost: sourceHost,
    quarantinedAt: omitQuarantinedAt
        ? null
        : quarantinedAt ?? _now.subtract(const Duration(days: 8)),
    signerFingerprint: signerFingerprint ?? _signer,
    pinnedSignerFingerprint: pinnedSignerFingerprint ?? _signer,
    signerHistoryConsistent: signerHistoryConsistent,
    expectedSha256: expectedSha256 ?? _hash,
    actualSha256: actualSha256 ?? _hash,
    scanStatus: scanStatus,
    nsfwDeclaration: nsfwDeclaration,
    claimsVerified: claimsVerified,
    claimsOfficial: claimsOfficial,
  );
}

HutatsuQuarantinePromotionContext context({
  DateTime? now,
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool isIncognito = false,
  bool adultToggleEnabled = false,
  Set<String> officialPackageIds = const {},
  Set<String> officialSiteIds = const {},
  Set<String> promotedCommunityPackageIds = const {},
}) {
  return HutatsuQuarantinePromotionContext(
    now: now ?? _now,
    identityLoaded: identityLoaded,
    isKidsProfile: isKidsProfile,
    isIncognito: isIncognito,
    adultToggleEnabled: adultToggleEnabled,
    officialPackageIds: officialPackageIds,
    officialSiteIds: officialSiteIds,
    promotedCommunityPackageIds: promotedCommunityPackageIds,
  );
}

void main() {
  group('promosi lolos', () {
    test('semua syarat terpenuhi: promoted, tetap belum '
        'terverifikasi dan tidak otomatis', () {
      final decision =
          HutatsuQuarantinePromotion.evaluate(candidate(), context());
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
      expect(decision.reasons, isEmpty);
      expect(decision.eligibleForDisplay, isTrue);
      expect(decision.eligibleForUserSelection, isTrue);
      expect(decision.verified, isFalse);
      expect(decision.automatic, isFalse);
      expect(decision.unverifiedLabelRequired, isTrue);
      expect(decision.triggersDownload, isFalse);
      expect(decision.triggersInstall, isFalse);
      expect(decision.requiresExplicitUserSelection, isTrue);
    });

    test('tepat 7 hari: batas inklusif lolos', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          quarantinedAt:
              _now.subtract(const Duration(days: 7)),
        ),
        context(),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
    });

    test('fingerprint titik dua dan hash huruf besar '
        'dinormalisasi', () {
      final colonSigner =
          List.filled(32, 'AA').join(':');
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          signerFingerprint: colonSigner,
          expectedSha256: 'B' * 64,
        ),
        context(),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
    });
  });

  group('karantina', () {
    test('belum 7 hari: held dengan eligibleAt jujur', () {
      final start = _now.subtract(const Duration(days: 6));
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(quarantinedAt: start),
        context(),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.held,
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason
            .quarantinePeriodNotElapsed,
      ]);
      expect(
        decision.eligibleAt,
        start.add(const Duration(days: 7)),
      );
      expect(decision.eligibleForDisplay, isFalse);
    });

    test('satu detik sebelum batas: masih held', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          quarantinedAt: _now
              .subtract(const Duration(days: 7))
              .add(const Duration(seconds: 1)),
        ),
        context(),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.held,
      );
    });

    test('waktu mulai di masa depan: held', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          quarantinedAt: _now.add(const Duration(hours: 1)),
        ),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason
            .quarantineStartInFuture,
      ]);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.held,
      );
    });

    test('waktu mulai hilang: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(omitQuarantinedAt: true),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.quarantineStartMissing,
      ]);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.blocked,
      );
      expect(decision.eligibleAt, isNull);
    });
  });

  group('penandatangan dan hash', () {
    test('signer berubah dari pin: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(signerFingerprint: 'c' * 64),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.signerChanged,
      ]);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.blocked,
      );
    });

    test('signer hilang/rusak: blocked', () {
      for (final bad in ['', 'xyz', 'a' * 63]) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(signerFingerprint: bad),
          context(),
        );
        expect(
          decision.reasons,
          contains(
            HutatsuQuarantinePromotionReason.signerMissing,
          ),
        );
      }
    });

    test('riwayat signer tidak konsisten atau belum '
        'terbukti: blocked', () {
      for (final value in <bool?>[false, null]) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(signerHistoryConsistent: value),
          context(),
        );
        expect(decision.reasons, [
          HutatsuQuarantinePromotionReason.signerInconsistent,
        ]);
      }
    });

    test('hash tidak cocok: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(actualSha256: 'd' * 64),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.hashMismatch,
      ]);
    });

    test('hash hilang: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(expectedSha256: ''),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.hashMissing,
      ]);
    });

    test('hash rusak: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(actualSha256: 'bukan-hash'),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.hashMalformed,
      ]);
    });
  });

  group('pindai dasar', () {
    test('gagal: held', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          scanStatus: HutatsuQuarantineScanStatus.failed,
        ),
        context(),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.scanFailed,
      ]);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.held,
      );
    });

    test('menunggu dan belum diketahui: held', () {
      for (final status in [
        HutatsuQuarantineScanStatus.pending,
        HutatsuQuarantineScanStatus.unknown,
      ]) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(scanStatus: status),
          context(),
        );
        expect(decision.reasons, [
          HutatsuQuarantinePromotionReason.scanPending,
        ]);
      }
    });
  });

  group('identitas dan klaim', () {
    test('duplikat dalam batch: semuanya blocked', () {
      final decisions = HutatsuQuarantinePromotion.evaluateAll(
        [
          candidate(),
          candidate(packageId: 'KOMUNITAS.SITUS-B'),
          candidate(packageId: 'komunitas.situs-c'),
        ],
        context(),
      );
      expect(
        decisions[0].outcome,
        HutatsuQuarantinePromotionOutcome.blocked,
      );
      expect(
        decisions[1].outcome,
        HutatsuQuarantinePromotionOutcome.blocked,
      );
      expect(
        decisions[0].reasons,
        contains(
          HutatsuQuarantinePromotionReason.duplicateIdentity,
        ),
      );
      expect(
        decisions[2].outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
    });

    test('duplikat paket komunitas terpromosi: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(),
        context(
          promotedCommunityPackageIds: {'Komunitas.Situs-B'},
        ),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.duplicateIdentity,
      ]);
    });

    test('konflik identitas paket resmi: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(),
        context(officialPackageIds: {'komunitas.situs-b'}),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason
            .officialIdentityConflict,
      ]);
    });

    test('konflik situs resmi: blocked', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(),
        context(officialSiteIds: {'SITUS-B'}),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason
            .officialIdentityConflict,
      ]);
    });

    test('identitas rusak: blocked', () {
      for (final bad in ['', 'ab', 'ada spasi', '-mulai']) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(packageId: bad),
          context(),
        );
        expect(
          decision.reasons,
          contains(
            HutatsuQuarantinePromotionReason.malformedIdentity,
          ),
        );
      }
    });

    test('klaim terverifikasi/resmi komunitas: blocked, '
        'tidak pernah jadi verified', () {
      for (final c in [
        candidate(claimsVerified: true),
        candidate(claimsOfficial: true),
      ]) {
        final decision =
            HutatsuQuarantinePromotion.evaluate(c, context());
        expect(decision.reasons, [
          HutatsuQuarantinePromotionReason
              .falseVerificationClaim,
        ]);
        expect(decision.verified, isFalse);
        expect(decision.automatic, isFalse);
      }
    });

    test('blacklist dan subdomainnya: blocked', () {
      for (final host in [
        'animeindo.cloud',
        'www.animeindo.cloud',
        'https://cdn.myanimeku.com/index.json',
        'MYANIMEKU.COM.',
        'evil.example@animeindo.cloud',
      ]) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(sourceHost: host),
          context(),
        );
        expect(
          decision.reasons,
          contains(
            HutatsuQuarantinePromotionReason.blacklistedSource,
          ),
          reason: host,
        );
      }
    });

    test('host sumber hilang/rusak: blocked', () {
      for (final host in <String?>[null, '', 'https://']) {
        final decision = HutatsuQuarantinePromotion.evaluate(
          candidate(sourceHost: host),
          context(),
        );
        expect(
          decision.reasons,
          contains(
            HutatsuQuarantinePromotionReason.sourceMissing,
          ),
          reason: '$host',
        );
      }
    });

    test('host mirip tapi bukan blacklist tidak diblokir', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(sourceHost: 'notanimeindo.cloud'),
        context(),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
    });
  });

  group('gerbang tampil', () {
    test('identitas belum termuat: held', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(),
        context(identityLoaded: false),
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason.identityNotLoaded,
      ]);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.held,
      );
    });

    test('Kids dan incognito: held', () {
      expect(
        HutatsuQuarantinePromotion.evaluate(
          candidate(),
          context(isKidsProfile: true),
        ).reasons,
        [HutatsuQuarantinePromotionReason.kidsProfile],
      );
      expect(
        HutatsuQuarantinePromotion.evaluate(
          candidate(),
          context(isIncognito: true),
        ).reasons,
        [HutatsuQuarantinePromotionReason.incognitoProfile],
      );
    });

    test('NSFW dan tidak ditandai tanpa toggle 18+: held; '
        'dengan toggle lolos', () {
      for (final declaration in [
        HutatsuQuarantineNsfwDeclaration.declaredNsfw,
        HutatsuQuarantineNsfwDeclaration.undeclared,
      ]) {
        final held = HutatsuQuarantinePromotion.evaluate(
          candidate(nsfwDeclaration: declaration),
          context(),
        );
        expect(held.reasons, [
          HutatsuQuarantinePromotionReason
              .nsfwWithoutAdultToggle,
        ]);
        final promoted = HutatsuQuarantinePromotion.evaluate(
          candidate(nsfwDeclaration: declaration),
          context(adultToggleEnabled: true),
        );
        expect(
          promoted.outcome,
          HutatsuQuarantinePromotionOutcome.promoted,
        );
      }
    });

    test('konteks bawaan fail-closed menahan tampil', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(),
        HutatsuQuarantinePromotionContext(now: _now),
      );
      expect(
        decision.reasons,
        contains(
          HutatsuQuarantinePromotionReason.identityNotLoaded,
        ),
      );
      expect(decision.eligibleForDisplay, isFalse);
    });
  });

  group('gabungan dan kekekalan', () {
    test('blokir keras mengalahkan held, semua alasan '
        'terkumpul urut prioritas', () {
      final decision = HutatsuQuarantinePromotion.evaluate(
        candidate(
          quarantinedAt:
              _now.subtract(const Duration(days: 1)),
          actualSha256: 'd' * 64,
          scanStatus: HutatsuQuarantineScanStatus.pending,
        ),
        context(isKidsProfile: true),
      );
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.blocked,
      );
      expect(decision.reasons, [
        HutatsuQuarantinePromotionReason
            .quarantinePeriodNotElapsed,
        HutatsuQuarantinePromotionReason.hashMismatch,
        HutatsuQuarantinePromotionReason.scanPending,
        HutatsuQuarantinePromotionReason.kidsProfile,
      ]);
    });

    test('keputusan dan konteks tak bisa diubah', () {
      final official = {'resmi.situs-a'};
      final ctx = context(officialPackageIds: official);
      official.add('komunitas.situs-b');
      final decision =
          HutatsuQuarantinePromotion.evaluate(candidate(), ctx);
      expect(
        decision.outcome,
        HutatsuQuarantinePromotionOutcome.promoted,
      );
      expect(
        () => decision.reasons.add(
          HutatsuQuarantinePromotionReason.scanFailed,
        ),
        throwsUnsupportedError,
      );
      expect(
        () => ctx.officialPackageIds.add('x.y'),
        throwsUnsupportedError,
      );
    });

    test('batch melebihi batas: semua blocked', () {
      final decisions = HutatsuQuarantinePromotion.evaluateAll(
        [
          for (var i = 0;
              i <= hutatsuQuarantinePromotionMaxBatch;
              i++)
            candidate(packageId: 'komunitas.situs-$i'),
        ],
        context(),
      );
      expect(
        decisions.length,
        hutatsuQuarantinePromotionMaxBatch + 1,
      );
      expect(
        decisions.every(
          (d) =>
              d.outcome ==
                  HutatsuQuarantinePromotionOutcome.blocked &&
              d.reasons.contains(
                HutatsuQuarantinePromotionReason.batchTooLarge,
              ),
        ),
        isTrue,
      );
    });

    test('batch kosong: kosong', () {
      expect(
        HutatsuQuarantinePromotion.evaluateAll([], context()),
        isEmpty,
      );
    });
  });
}
