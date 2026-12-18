import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/provider_self_heal.dart';

void main() {
  final now = DateTime.utc(2026, 12, 19, 2);
  const openGate = ProviderSelfHealGate(
    identityLoaded: true,
    isKidsProfile: false,
    incognito: false,
    adultSourcesAllowed: false,
  );
  const hashA =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const hashB =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

  ProviderIdentity official({
    String host = 'provider.example.com',
    String version = '1.4.2',
    ProviderContentClass contentClass = ProviderContentClass.safe,
  }) =>
      ProviderIdentity(
        id: 'site.example',
        host: host,
        origin: ProviderOrigin.official,
        currentVersion: version,
        contentClass: contentClass,
      );

  ProviderSignal fail(
    ProviderFailureKind kind, {
    int hoursAgo = 1,
    int? httpStatus,
  }) =>
      ProviderSignal(
        kind: ProviderSignalKind.healthProbe,
        observedAt: now.subtract(Duration(hours: hoursAgo)),
        succeeded: false,
        failureKind: kind,
        httpStatus: httpStatus,
      );

  ProviderSignal ok({int hoursAgo = 1}) => ProviderSignal(
        kind: ProviderSignalKind.healthProbe,
        observedAt: now.subtract(Duration(hours: hoursAgo)),
        succeeded: true,
      );

  ProviderRegressionFixture fixture() => ProviderRegressionFixture(
        id: 'search-structure',
        providerId: 'site.example',
        structureHash: hashA,
        maxBytes: 65536,
        capturedAt: now.subtract(const Duration(days: 1)),
        expectedFieldCount: 12,
      );

  group('provider self-heal 6.2', () {
    test('sinyal sukses terbaru = healthy, tanpa aksi', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [fail(ProviderFailureKind.parseMismatch, hoursAgo: 5), ok()],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.healthy);
      expect(plan.decision, ProviderHealDecision.noAction);
      expect(plan.proposal, isNull);
      expect(plan.publishesAutomatically, isFalse);
    });

    test('tanpa sinyal = unknown jujur, bukan healthy/broken', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: const [],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.unknown);
      expect(plan.decision, ProviderHealDecision.monitor);
      expect(plan.reasons, contains(ProviderHealReason.noFreshSignal));
    });

    test('sinyal basi saja = unknown + alasan basi', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          ProviderSignal(
            kind: ProviderSignalKind.healthProbe,
            observedAt: now.subtract(const Duration(days: 30)),
            succeeded: false,
            failureKind: ProviderFailureKind.parseMismatch,
          ),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.unknown);
      expect(plan.reasons, contains(ProviderHealReason.staleSignalOnly));
      expect(plan.proposal, isNull);
    });

    test('3 kegagalan definitif beruntun = broken + usulan patch', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 1),
          fail(ProviderFailureKind.extractorBroken, hoursAgo: 2),
          fail(ProviderFailureKind.httpClientError,
              hoursAgo: 3, httpStatus: 404),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.broken);
      expect(plan.decision, ProviderHealDecision.proposeVersionBump);
      expect(plan.automaticAllowed, isTrue);
      expect(plan.proposal!.fromVersion, '1.4.2');
      expect(plan.proposal!.toVersion, '1.4.3');
      expect(plan.proposal!.kind, ProviderVersionBumpKind.patch);
      expect(plan.proposal!.publishesAutomatically, isFalse);
      expect(plan.proposal!.requiresHostApproval, isTrue);
    });

    test('1 kegagalan definitif = degraded + usulan patch', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [fail(ProviderFailureKind.emptyResult)],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.proposal!.toVersion, '1.4.3');
    });

    test('429 = degraded monitor, bump tidak menyembuhkan rate-limit', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          fail(ProviderFailureKind.rateLimited, httpStatus: 429),
          fail(ProviderFailureKind.rateLimited, hoursAgo: 2, httpStatus: 429),
          fail(ProviderFailureKind.rateLimited, hoursAgo: 3, httpStatus: 429),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.decision, ProviderHealDecision.monitor);
      expect(plan.proposal, isNull);
      expect(plan.reasons, contains(ProviderHealReason.rateLimited));
    });

    test('403 blocked = degraded, bukan broken/mati', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [fail(ProviderFailureKind.blocked, httpStatus: 403)],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.decision, ProviderHealDecision.monitor);
      expect(plan.reasons, contains(ProviderHealReason.blockedBySite));
    });

    test('transien 1x = unknown; 3x = degraded manual review', () {
      final once = evaluateProviderSelfHeal(
        identity: official(),
        signals: [fail(ProviderFailureKind.timeout)],
        gate: openGate,
        now: now,
      );
      expect(once.status, ProviderHealthStatus.unknown);
      final thrice = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          fail(ProviderFailureKind.httpServerError, httpStatus: 502),
          fail(ProviderFailureKind.timeout, hoursAgo: 2),
          fail(ProviderFailureKind.networkUnreachable, hoursAgo: 3),
        ],
        gate: openGate,
        now: now,
      );
      expect(thrice.status, ProviderHealthStatus.degraded);
      expect(thrice.decision, ProviderHealDecision.manualReview);
      expect(thrice.proposal, isNull);
    });

    test('host migrasi = usulan minor, major tidak pernah otomatis', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(version: '2.9.7'),
        signals: [
          fail(ProviderFailureKind.hostMigrated),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 2),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 3),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.broken);
      expect(plan.proposal!.kind, ProviderVersionBumpKind.minor);
      expect(plan.proposal!.toVersion, '2.10.0');
    });

    test('fixture drift saja = degraded + usulan patch', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [ok()],
        gate: openGate,
        now: now,
        fixtures: [fixture()],
        fixtureResults: [
          ProviderFixtureResult(
            fixtureId: 'search-structure',
            actualStructureHash: hashB,
            actualBytes: 4096,
            checkedAt: now,
          ),
        ],
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.driftedFixtureIds, ['search-structure']);
      expect(plan.proposal!.toVersion, '1.4.3');
    });

    test('fixture drift + kegagalan definitif = broken', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [fail(ProviderFailureKind.parseMismatch)],
        gate: openGate,
        now: now,
        fixtures: [fixture()],
        fixtureResults: [
          ProviderFixtureResult(
            fixtureId: 'search-structure',
            actualStructureHash: hashB,
            actualBytes: 4096,
            checkedAt: now,
          ),
        ],
      );
      expect(plan.status, ProviderHealthStatus.broken);
    });

    test('fixture cocok + oversize dilaporkan terstruktur', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [ok()],
        gate: openGate,
        now: now,
        fixtures: [fixture()],
        fixtureResults: [
          ProviderFixtureResult(
            fixtureId: 'search-structure',
            actualStructureHash: hashA,
            actualBytes: 999999,
            checkedAt: now,
            actualFieldCount: 12,
          ),
        ],
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.reasons, contains(ProviderHealReason.fixtureOversize));
      expect(plan.driftedFixtureIds, isEmpty);
    });

    test('gate Kids/incognito/identitas fail-closed: tidak dinilai', () {
      for (final gate in [
        const ProviderSelfHealGate(),
        const ProviderSelfHealGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
        ),
        const ProviderSelfHealGate(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
        ),
        const ProviderSelfHealGate(
          identityLoaded: false,
          isKidsProfile: false,
          incognito: false,
        ),
      ]) {
        final plan = evaluateProviderSelfHeal(
          identity: official(),
          signals: [
            fail(ProviderFailureKind.parseMismatch),
            fail(ProviderFailureKind.parseMismatch, hoursAgo: 2),
            fail(ProviderFailureKind.parseMismatch, hoursAgo: 3),
          ],
          gate: gate,
          now: now,
        );
        expect(plan.status, ProviderHealthStatus.unknown);
        expect(plan.decision, ProviderHealDecision.blockedByGate);
        expect(plan.proposal, isNull);
        expect(plan.automaticAllowed, isFalse);
      }
    });

    test('NSFW/unclassified tanpa toggle 18+ fail-closed', () {
      for (final contentClass in [
        ProviderContentClass.adult,
        ProviderContentClass.unclassified,
      ]) {
        final plan = evaluateProviderSelfHeal(
          identity: official(contentClass: contentClass),
          signals: [ok()],
          gate: openGate,
          now: now,
        );
        expect(plan.decision, ProviderHealDecision.blockedByGate);
        expect(plan.reasons, contains(ProviderHealReason.adultNotAllowed));
      }
      final allowed = evaluateProviderSelfHeal(
        identity: official(contentClass: ProviderContentClass.adult),
        signals: [ok()],
        gate: const ProviderSelfHealGate(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          adultSourcesAllowed: true,
        ),
        now: now,
      );
      expect(allowed.status, ProviderHealthStatus.healthy);
    });

    test('blacklist animeindo.cloud + myanimeku ditolak sebelum gate', () {
      for (final host in [
        'animeindo.cloud',
        'www.animeindo.cloud',
        'ANIMEINDO.CLOUD.',
        'myanimeku.com',
        'www.myanimeku.com',
        'myanimeku.example.org',
      ]) {
        final plan = evaluateProviderSelfHeal(
          identity: official(host: host),
          signals: [ok()],
          gate: const ProviderSelfHealGate(),
          now: now,
        );
        expect(plan.decision, ProviderHealDecision.rejectedBlacklist,
            reason: host);
        expect(plan.proposal, isNull);
      }
      for (final host in ['bukanmyanimeku.com', 'myanimeku-fake.com']) {
        final plan = evaluateProviderSelfHeal(
          identity: official(host: host),
          signals: [ok()],
          gate: openGate,
          now: now,
        );
        expect(plan.status, ProviderHealthStatus.healthy, reason: host);
      }
    });

    test('komunitas broken = manual user, nol otomatis/usulan', () {
      final plan = evaluateProviderSelfHeal(
        identity: const ProviderIdentity(
          id: 'community.example',
          host: 'community.example.com',
          origin: ProviderOrigin.community,
          currentVersion: '0.9.0',
          contentClass: ProviderContentClass.safe,
        ),
        signals: [
          fail(ProviderFailureKind.parseMismatch),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 2),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 3),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.broken);
      expect(plan.decision, ProviderHealDecision.manualCommunityReview);
      expect(plan.automaticAllowed, isFalse);
      expect(plan.requiresUserAction, isTrue);
      expect(plan.proposal, isNull);
      expect(plan.reasons, contains(ProviderHealReason.communityManualOnly));
    });

    test('anggaran heal habis = karantina, bukan bump loop', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          fail(ProviderFailureKind.parseMismatch),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 2),
          fail(ProviderFailureKind.parseMismatch, hoursAgo: 3),
        ],
        gate: openGate,
        now: now,
        healAttemptsInWindow: providerSelfHealMaxHealAttemptsPerWindow,
      );
      expect(plan.decision, ProviderHealDecision.quarantineProvider);
      expect(plan.proposal, isNull);
      expect(plan.requiresUserAction, isTrue);
    });

    test('fixture JSON field tertutup: konten/kredensial ditolak', () {
      final parsed = ProviderRegressionFixture.fromJson(fixture().toJson());
      expect(parsed.structureHash, hashA);
      for (final badKey in ['title', 'url', 'token', 'password', 'html']) {
        final json = fixture().toJson()..[badKey] = 'x';
        expect(
          () => ProviderRegressionFixture.fromJson(json),
          throwsArgumentError,
          reason: badKey,
        );
      }
    });

    test('input malformed fail-closed ArgumentError', () {
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(version: '1.4'),
          signals: const [],
          gate: openGate,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(version: '1.4.2-beta.1'),
          signals: const [],
          gate: openGate,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(host: 'https://provider.example.com/path'),
          signals: const [],
          gate: openGate,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(),
          signals: [ok()],
          gate: openGate,
          now: now,
          fixtures: [
            ProviderRegressionFixture(
              id: 'x',
              providerId: 'site.example',
              structureHash: 'BUKAN-HASH',
              maxBytes: 10,
              capturedAt: now,
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(),
          signals: [ok()],
          gate: openGate,
          now: now,
          fixtures: [fixture(), fixture()],
        ),
        throwsArgumentError,
      );
    });

    test('sinyal masa depan diabaikan, bukan bukti sehat', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [
          ProviderSignal(
            kind: ProviderSignalKind.healthProbe,
            observedAt: now.add(const Duration(days: 1)),
            succeeded: true,
          ),
        ],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.unknown);
      expect(plan.reasons, contains(ProviderHealReason.futureSignalIgnored));
    });

    test('sinyal se-waktu bertentangan = degraded deterministik', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [ok(), fail(ProviderFailureKind.parseMismatch)],
        gate: openGate,
        now: now,
      );
      expect(plan.status, ProviderHealthStatus.degraded);
      expect(plan.reasons, contains(ProviderHealReason.conflictingSignals));
      expect(plan.proposal, isNull);
    });

    test('hasil fixture basi = fixtureMissingResult, bukan drift', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [ok()],
        gate: openGate,
        now: now,
        fixtures: [fixture()],
        fixtureResults: [
          ProviderFixtureResult(
            fixtureId: 'search-structure',
            actualStructureHash: hashB,
            actualBytes: 10,
            checkedAt: now.subtract(const Duration(days: 30)),
            actualFieldCount: 12,
          ),
        ],
      );
      expect(plan.status, ProviderHealthStatus.healthy);
      expect(
        plan.reasons,
        contains(ProviderHealReason.fixtureMissingResult),
      );
      expect(plan.driftedFixtureIds, isEmpty);
    });

    test('fieldCount fixture berubah = drift; fixture tua ditolak', () {
      final plan = evaluateProviderSelfHeal(
        identity: official(),
        signals: [ok()],
        gate: openGate,
        now: now,
        fixtures: [fixture()],
        fixtureResults: [
          ProviderFixtureResult(
            fixtureId: 'search-structure',
            actualStructureHash: hashA,
            actualBytes: 10,
            checkedAt: now,
            actualFieldCount: 3,
          ),
        ],
      );
      expect(plan.driftedFixtureIds, ['search-structure']);
      expect(
        () => evaluateProviderSelfHeal(
          identity: official(),
          signals: [ok()],
          gate: openGate,
          now: now,
          fixtures: [
            ProviderRegressionFixture(
              id: 'old',
              providerId: 'site.example',
              structureHash: hashA,
              maxBytes: 10,
              capturedAt: now.subtract(const Duration(days: 365)),
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('kanonikalisasi host: titik unicode + trailing dot', () {
      expect(
        canonicalizeProviderHost('Provider。Example.COM.'),
        'provider.example.com',
      );
      expect(canonicalizeProviderHost('127.0.0.1'), isNull);
      expect(canonicalizeProviderHost('user@provider.example.com'), isNull);
      expect(canonicalizeProviderHost('provider.example.com:8443'), isNull);
    });
  });
}
