import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/store_review/store_review_policy.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  const openGate = StoreReviewAdoptionGate(
    ownerStoreDecisionMade: true,
    pinExact: StoreReviewAdoptionGate.auditedPin,
    licenseVerified: true,
  );

  StoreReviewInput eligible({
    StoreChannel channel = StoreChannel.playStore,
    DateTime? firstInstallAt,
    int sessionCount = 9,
    int positiveMomentCount = 4,
    int promptsThisVersion = 0,
    int lifetimePrompts = 0,
    DateTime? lastPromptAt,
    DateTime? lastCrashAt,
    bool isTv = false,
    bool incognito = false,
    bool optedOut = false,
    bool alreadyRated = false,
    bool busySurface = false,
  }) {
    return StoreReviewInput(
      channel: channel,
      now: now,
      firstInstallAt:
          firstInstallAt ?? now.subtract(const Duration(days: 40)),
      sessionCount: sessionCount,
      positiveMomentCount: positiveMomentCount,
      promptsThisVersion: promptsThisVersion,
      lifetimePrompts: lifetimePrompts,
      lastPromptAt: lastPromptAt,
      lastCrashAt: lastCrashAt,
      isTv: isTv,
      incognito: incognito,
      optedOut: optedOut,
      alreadyRated: alreadyRated,
      busySurface: busySurface,
    );
  }

  group('adoption gate', () {
    test('closed by default even for an otherwise eligible user', () {
      final d = StoreReviewPolicy.evaluate(eligible());
      expect(d.allowed, isFalse);
      expect(d.blocks, [StoreReviewBlock.adoptionGateClosed]);
    });

    test('wrong pin or unverified licence keeps the gate closed', () {
      for (final gate in const [
        StoreReviewAdoptionGate(
          ownerStoreDecisionMade: true,
          pinExact: '2.0.13',
          licenseVerified: true,
        ),
        StoreReviewAdoptionGate(
          ownerStoreDecisionMade: true,
          pinExact: '2.0.12',
        ),
        StoreReviewAdoptionGate(
          pinExact: '2.0.12',
          licenseVerified: true,
        ),
      ]) {
        expect(gate.isOpen, isFalse);
        expect(
          StoreReviewPolicy.evaluate(eligible(), gate: gate).allowed,
          isFalse,
        );
      }
      expect(openGate.isOpen, isTrue);
    });
  });

  group('channel and form factor', () {
    test('direct APK and unknown channels never prompt', () {
      expect(
        StoreReviewPolicy.evaluate(
          eligible(channel: StoreChannel.directApk),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.directApkChannel],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(channel: StoreChannel.unknown),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.unknownChannel],
      );
    });

    test('app store channel can prompt; TV cannot', () {
      expect(
        StoreReviewPolicy.evaluate(
          eligible(channel: StoreChannel.appStore),
          gate: openGate,
        ).allowed,
        isTrue,
      );
      expect(
        StoreReviewPolicy.evaluate(eligible(isTv: true), gate: openGate)
            .blocks,
        [StoreReviewBlock.tvUnsupported],
      );
    });
  });

  group('user state', () {
    test('eligible baseline is allowed with no blocks', () {
      final d = StoreReviewPolicy.evaluate(eligible(), gate: openGate);
      expect(d.allowed, isTrue);
      expect(d.blocks, isEmpty);
    });

    test('incognito, opt-out, already rated and busy each block', () {
      expect(
        StoreReviewPolicy.evaluate(eligible(incognito: true), gate: openGate)
            .blocks,
        [StoreReviewBlock.incognito],
      );
      expect(
        StoreReviewPolicy.evaluate(eligible(optedOut: true), gate: openGate)
            .blocks,
        [StoreReviewBlock.optedOut],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(alreadyRated: true),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.alreadyRated],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(busySurface: true),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.busySurface],
      );
    });

    test('positive moments are not counted in incognito or on TV', () {
      expect(
        StoreReviewPolicy.shouldCountPositiveMoment(
          incognito: false,
          isTv: false,
        ),
        isTrue,
      );
      expect(
        StoreReviewPolicy.shouldCountPositiveMoment(
          incognito: true,
          isTv: false,
        ),
        isFalse,
      );
      expect(
        StoreReviewPolicy.shouldCountPositiveMoment(
          incognito: false,
          isTv: true,
        ),
        isFalse,
      );
    });
  });

  group('thresholds and caps', () {
    test('install age, sessions and moments have exact floors', () {
      expect(
        StoreReviewPolicy.evaluate(
          eligible(
            firstInstallAt: now.subtract(const Duration(days: 13)),
          ),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.installTooNew],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(
            firstInstallAt: now.subtract(const Duration(days: 14)),
            sessionCount: StoreReviewPolicy.minSessions,
            positiveMomentCount: StoreReviewPolicy.minPositiveMoments,
          ),
          gate: openGate,
        ).allowed,
        isTrue,
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(sessionCount: 4, positiveMomentCount: 2),
          gate: openGate,
        ).blocks,
        [
          StoreReviewBlock.tooFewSessions,
          StoreReviewBlock.tooFewPositiveMoments,
        ],
      );
    });

    test('cooldown, version cap and lifetime cap', () {
      expect(
        StoreReviewPolicy.evaluate(
          eligible(
            lastPromptAt: now.subtract(const Duration(days: 89)),
            lifetimePrompts: 1,
          ),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.cooldown],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(
            lastPromptAt: now.subtract(const Duration(days: 90)),
            lifetimePrompts: 1,
          ),
          gate: openGate,
        ).allowed,
        isTrue,
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(promptsThisVersion: 1, lifetimePrompts: 1),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.versionCapReached],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(lifetimePrompts: 3),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.lifetimeCapReached],
      );
    });

    test('recent crash blocks, older crash does not', () {
      expect(
        StoreReviewPolicy.evaluate(
          eligible(lastCrashAt: now.subtract(const Duration(days: 1))),
          gate: openGate,
        ).blocks,
        [StoreReviewBlock.recentCrash],
      );
      expect(
        StoreReviewPolicy.evaluate(
          eligible(lastCrashAt: now.subtract(const Duration(days: 2))),
          gate: openGate,
        ).allowed,
        isTrue,
      );
    });

    test('all applicable blocks are reported together', () {
      final d = StoreReviewPolicy.evaluate(
        eligible(
          channel: StoreChannel.directApk,
          isTv: true,
          incognito: true,
          sessionCount: 0,
        ),
      );
      expect(d.blocks, [
        StoreReviewBlock.adoptionGateClosed,
        StoreReviewBlock.directApkChannel,
        StoreReviewBlock.tvUnsupported,
        StoreReviewBlock.incognito,
        StoreReviewBlock.tooFewSessions,
      ]);
    });
  });

  group('invalid input fails closed', () {
    test('negative counts, future dates, version over lifetime', () {
      for (final input in [
        eligible(sessionCount: -1),
        eligible(positiveMomentCount: -1),
        eligible(promptsThisVersion: 2, lifetimePrompts: 1),
        eligible(firstInstallAt: now.add(const Duration(days: 1))),
        eligible(lastPromptAt: now.add(const Duration(hours: 1))),
        eligible(lastCrashAt: now.add(const Duration(hours: 1))),
      ]) {
        final d = StoreReviewPolicy.evaluate(input, gate: openGate);
        expect(d.allowed, isFalse);
        expect(d.blocks, contains(StoreReviewBlock.invalidInput));
      }
    });
  });

  group('earliestTimeEligible', () {
    test('projects install-age and cooldown ends, taking the later', () {
      final input = eligible(
        firstInstallAt: now.subtract(const Duration(days: 10)),
        lastPromptAt: now.subtract(const Duration(days: 80)),
        lifetimePrompts: 1,
      );
      expect(
        StoreReviewPolicy.earliestTimeEligible(input, gate: openGate),
        now.add(const Duration(days: 10)),
      );
    });

    test('null for structural blocks and for already-eligible', () {
      expect(
        StoreReviewPolicy.earliestTimeEligible(eligible(), gate: openGate),
        isNull,
      );
      expect(
        StoreReviewPolicy.earliestTimeEligible(
          eligible(channel: StoreChannel.directApk),
          gate: openGate,
        ),
        isNull,
      );
      expect(
        StoreReviewPolicy.earliestTimeEligible(
          eligible(optedOut: true),
          gate: openGate,
        ),
        isNull,
      );
      expect(StoreReviewPolicy.earliestTimeEligible(eligible()), isNull);
    });
  });
}
