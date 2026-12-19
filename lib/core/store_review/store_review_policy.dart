/// Pure policy foundation for a future store rating prompt
/// (pub.dev round 20, `in_app_review` candidate pin 2.0.12).
///
/// This file deliberately does NOT depend on the package, does not
/// show any prompt, and does not wire any surface. Adoption stays
/// behind the owner gate: the Paket 5 distribution decision
/// (store listing vs direct APK). On a direct-APK build a store
/// review prompt is useless, so that channel is blocked by
/// construction, and the default adoption gate is closed.
library;

/// How this build reached the user. Only real store listings can
/// ever show a store review prompt.
enum StoreChannel { playStore, appStore, directApk, unknown }

/// Closed set of reasons a prompt is withheld. Every applicable
/// reason is reported, in declaration order of the checks, so a
/// caller (or a test) sees the full picture instead of one cause.
enum StoreReviewBlock {
  adoptionGateClosed,
  directApkChannel,
  unknownChannel,
  tvUnsupported,
  incognito,
  optedOut,
  alreadyRated,
  invalidInput,
  installTooNew,
  tooFewSessions,
  tooFewPositiveMoments,
  cooldown,
  versionCapReached,
  lifetimeCapReached,
  recentCrash,
  busySurface,
}

/// Adoption gate for the package itself. Closed by default: all
/// three conditions must hold before any prompt may be considered.
/// The pin must be the exact audited candidate; a floating or
/// different version reopens the audit instead of slipping in.
final class StoreReviewAdoptionGate {
  const StoreReviewAdoptionGate({
    this.ownerStoreDecisionMade = false,
    this.pinExact,
    this.licenseVerified = false,
  });

  /// The audited candidate pin from the pub.dev queue.
  static const String auditedPin = '2.0.12';

  /// Owner decided a store listing exists (Paket 5).
  final bool ownerStoreDecisionMade;

  /// Exact dependency pin that was resolved and audited, if any.
  final String? pinExact;

  /// Licence of the pinned version verified from its pub.dev page.
  final bool licenseVerified;

  bool get isOpen =>
      ownerStoreDecisionMade && pinExact == auditedPin && licenseVerified;
}

/// Everything the policy needs, supplied by the caller. No clock,
/// storage or platform read happens inside the policy.
final class StoreReviewInput {
  const StoreReviewInput({
    required this.channel,
    required this.now,
    required this.firstInstallAt,
    required this.sessionCount,
    required this.positiveMomentCount,
    required this.promptsThisVersion,
    required this.lifetimePrompts,
    this.lastPromptAt,
    this.lastCrashAt,
    this.isTv = false,
    this.incognito = false,
    this.optedOut = false,
    this.alreadyRated = false,
    this.busySurface = false,
  });

  final StoreChannel channel;
  final DateTime now;
  final DateTime firstInstallAt;
  final int sessionCount;

  /// Completed, satisfying moments (finished episode/chapter/book)
  /// counted only outside incognito; see
  /// [StoreReviewPolicy.shouldCountPositiveMoment].
  final int positiveMomentCount;
  final int promptsThisVersion;
  final int lifetimePrompts;
  final DateTime? lastPromptAt;
  final DateTime? lastCrashAt;

  /// Store review prompts do not exist on TV form factors.
  final bool isTv;
  final bool incognito;

  /// User said never ask again. Permanent.
  final bool optedOut;

  /// User already rated this listing. Permanent for this policy.
  final bool alreadyRated;

  /// Playback/reading in progress: never interrupt.
  final bool busySurface;
}

final class StoreReviewDecision {
  const StoreReviewDecision(this.blocks);

  final List<StoreReviewBlock> blocks;

  bool get allowed => blocks.isEmpty;
}

abstract final class StoreReviewPolicy {
  static const int minInstallAgeDays = 14;
  static const int minSessions = 5;
  static const int minPositiveMoments = 3;
  static const int cooldownDays = 90;
  static const int maxPromptsPerVersion = 1;
  static const int maxLifetimePrompts = 3;
  static const int recentCrashWindowDays = 2;

  /// A positive moment is only counted when it may later justify a
  /// prompt: never in incognito (nothing is recorded there) and
  /// never on TV (no prompt exists there).
  static bool shouldCountPositiveMoment({
    required bool incognito,
    required bool isTv,
  }) => !incognito && !isTv;

  static StoreReviewDecision evaluate(
    StoreReviewInput input, {
    StoreReviewAdoptionGate gate = const StoreReviewAdoptionGate(),
  }) {
    final blocks = <StoreReviewBlock>[];
    if (!gate.isOpen) blocks.add(StoreReviewBlock.adoptionGateClosed);
    switch (input.channel) {
      case StoreChannel.directApk:
        blocks.add(StoreReviewBlock.directApkChannel);
      case StoreChannel.unknown:
        blocks.add(StoreReviewBlock.unknownChannel);
      case StoreChannel.playStore:
      case StoreChannel.appStore:
        break;
    }
    if (input.isTv) blocks.add(StoreReviewBlock.tvUnsupported);
    if (input.incognito) blocks.add(StoreReviewBlock.incognito);
    if (input.optedOut) blocks.add(StoreReviewBlock.optedOut);
    if (input.alreadyRated) blocks.add(StoreReviewBlock.alreadyRated);

    final invalid = input.sessionCount < 0 ||
        input.positiveMomentCount < 0 ||
        input.promptsThisVersion < 0 ||
        input.lifetimePrompts < 0 ||
        input.promptsThisVersion > input.lifetimePrompts ||
        input.firstInstallAt.isAfter(input.now) ||
        (input.lastPromptAt?.isAfter(input.now) ?? false) ||
        (input.lastCrashAt?.isAfter(input.now) ?? false);
    if (invalid) {
      blocks.add(StoreReviewBlock.invalidInput);
      return StoreReviewDecision(List.unmodifiable(blocks));
    }

    if (input.now.difference(input.firstInstallAt).inDays <
        minInstallAgeDays) {
      blocks.add(StoreReviewBlock.installTooNew);
    }
    if (input.sessionCount < minSessions) {
      blocks.add(StoreReviewBlock.tooFewSessions);
    }
    if (input.positiveMomentCount < minPositiveMoments) {
      blocks.add(StoreReviewBlock.tooFewPositiveMoments);
    }
    final lastPrompt = input.lastPromptAt;
    if (lastPrompt != null &&
        input.now.difference(lastPrompt).inDays < cooldownDays) {
      blocks.add(StoreReviewBlock.cooldown);
    }
    if (input.promptsThisVersion >= maxPromptsPerVersion) {
      blocks.add(StoreReviewBlock.versionCapReached);
    }
    if (input.lifetimePrompts >= maxLifetimePrompts) {
      blocks.add(StoreReviewBlock.lifetimeCapReached);
    }
    final lastCrash = input.lastCrashAt;
    if (lastCrash != null &&
        input.now.difference(lastCrash).inDays < recentCrashWindowDays) {
      blocks.add(StoreReviewBlock.recentCrash);
    }
    if (input.busySurface) blocks.add(StoreReviewBlock.busySurface);
    return StoreReviewDecision(List.unmodifiable(blocks));
  }

  /// Earliest moment the time-based blocks could clear, or null
  /// when a permanent/structural block applies (gate, channel, TV,
  /// opt-out, already rated, caps, invalid input) or when nothing
  /// time-based blocks at all. Session/moment counts are not
  /// time-based and are not projected here.
  static DateTime? earliestTimeEligible(
    StoreReviewInput input, {
    StoreReviewAdoptionGate gate = const StoreReviewAdoptionGate(),
  }) {
    final decision = evaluate(input, gate: gate);
    const structural = {
      StoreReviewBlock.adoptionGateClosed,
      StoreReviewBlock.directApkChannel,
      StoreReviewBlock.unknownChannel,
      StoreReviewBlock.tvUnsupported,
      StoreReviewBlock.optedOut,
      StoreReviewBlock.alreadyRated,
      StoreReviewBlock.invalidInput,
      StoreReviewBlock.versionCapReached,
      StoreReviewBlock.lifetimeCapReached,
    };
    if (decision.blocks.any(structural.contains)) return null;
    DateTime? latest;
    void consider(DateTime candidate) {
      if (latest == null || candidate.isAfter(latest!)) latest = candidate;
    }

    if (decision.blocks.contains(StoreReviewBlock.installTooNew)) {
      consider(
        input.firstInstallAt.add(const Duration(days: minInstallAgeDays)),
      );
    }
    if (decision.blocks.contains(StoreReviewBlock.cooldown)) {
      consider(input.lastPromptAt!.add(const Duration(days: cooldownDays)));
    }
    if (decision.blocks.contains(StoreReviewBlock.recentCrash)) {
      consider(
        input.lastCrashAt!.add(const Duration(days: recentCrashWindowDays)),
      );
    }
    return latest;
  }
}
