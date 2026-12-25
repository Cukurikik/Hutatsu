/// Pure policy foundation for a future adaptive scaffold
/// (pub.dev round 25, `duskmoon_adaptive_scaffold` candidate
/// pin 1.1.0, a young community fork of the discontinued
/// `flutter_adaptive_scaffold`).
///
/// This file deliberately does NOT depend on the package, does not
/// build any widget, and does not wire the shell. Hutatsu already
/// has its own layout (`core/ui/adaptive_layout.dart`: tablet at
/// shortest side 600, wide at width 840, TV excluded) and its own
/// shells (phone dock with 3-5 tabs, TV D-pad rail). The package
/// may only replace the tablet/foldable middle ground after the
/// adoption gate proves value over that own layout; until then
/// every decision falls back to the own layout, fail-closed.
library;

/// Navigation chrome a surface should use. [tvRailOwn] is never
/// served by the package: TV keeps its own D-pad rail.
enum ScaffoldMode { phoneDock, tabletRail, wideExtendedRail, tvRailOwn }

/// Foldable posture as reported by the platform, if known.
enum FoldPosture { flat, halfOpened, foldedClosed, unknown }

/// Closed set of reasons the package scaffold is withheld. Every
/// applicable reason is reported, in check order.
enum AdaptiveScaffoldBlock {
  adoptionGateClosed,
  tvOwnShell,
  invalidInput,
  destinationCountOutOfRange,
}

/// Adoption gate for the package itself. Closed by default: all
/// conditions must hold before the package may render anything.
/// The pin must be the exact audited candidate; a floating or
/// different version reopens the audit instead of slipping in.
final class AdaptiveScaffoldAdoptionGate {
  const AdaptiveScaffoldAdoptionGate({
    this.pinExact,
    this.licenseVerified = false,
    this.valueOverOwnLayoutProven = false,
    this.tvDpadRegressionChecked = false,
  });

  /// The audited candidate pin from the pub.dev queue.
  static const String auditedPin = '1.1.0';

  /// Exact dependency pin that was resolved and audited, if any.
  final String? pinExact;

  /// Licence of the pinned version verified from its pub.dev page.
  final bool licenseVerified;

  /// Measured value over the own `adaptive_layout` + dock/rail
  /// shells (the queue gate for this young fork).
  final bool valueOverOwnLayoutProven;

  /// TV D-pad focus behaviour proven unregressed with the package
  /// present, even though TV never renders it.
  final bool tvDpadRegressionChecked;

  bool get isOpen =>
      pinExact == auditedPin &&
      licenseVerified &&
      valueOverOwnLayoutProven &&
      tvDpadRegressionChecked;
}

/// One scaffold decision: the chrome the surface wants, whether
/// the package may provide it, and why not when it may not.
final class AdaptiveScaffoldDecision {
  const AdaptiveScaffoldDecision({
    required this.mode,
    required this.blocks,
    required this.usePackageScaffold,
    required this.showAllLabels,
    required this.effectiveWidth,
  });

  final ScaffoldMode mode;
  final List<AdaptiveScaffoldBlock> blocks;

  /// True only when the gate is open, no block applies, and the
  /// mode is a tablet/foldable rail the package can serve.
  final bool usePackageScaffold;

  /// Wide surfaces show every destination label; the compact
  /// rail and the phone dock keep their existing label rules.
  final bool showAllLabels;

  /// Width actually available to chrome+content after a
  /// half-open hinge takes its share; equals the input width
  /// otherwise (0 for invalid input).
  final double effectiveWidth;
}

abstract final class AdaptiveScaffoldPolicy {
  /// Mirrors `kTabletShortestSide` in `core/ui/adaptive_layout.dart`
  /// (pinned equal by test): shortest side, so a phone turned
  /// sideways never counts as a tablet.
  static const double tabletShortestSide = 600;

  /// Mirrors `kTabletWideWidth` in `core/ui/adaptive_layout.dart`
  /// (pinned equal by test).
  static const double wideWidth = 840;

  /// Existing dock destination bounds (`NavPrefs`, 3-5 tabs). The
  /// scaffold serves the same destination set, never more.
  static const int minDestinations = 3;
  static const int maxDestinations = 5;

  /// Resize/fold hysteresis: a rail surface keeps its mode until
  /// it shrinks this far below the threshold, so fold animation
  /// and window dragging do not flap the chrome.
  static const double hysteresis = 24;

  static AdaptiveScaffoldDecision decide({
    required double width,
    required double height,
    required bool isTv,
    required int destinationCount,
    FoldPosture posture = FoldPosture.unknown,
    double hingeWidth = 0,
    ScaffoldMode? previousMode,
    AdaptiveScaffoldAdoptionGate gate =
        const AdaptiveScaffoldAdoptionGate(),
  }) {
    final blocks = <AdaptiveScaffoldBlock>[];
    final validSize = width.isFinite &&
        height.isFinite &&
        width > 0 &&
        height > 0 &&
        hingeWidth.isFinite &&
        hingeWidth >= 0 &&
        hingeWidth < width;
    if (!validSize) blocks.add(AdaptiveScaffoldBlock.invalidInput);
    if (destinationCount < minDestinations ||
        destinationCount > maxDestinations) {
      blocks.add(AdaptiveScaffoldBlock.destinationCountOutOfRange);
    }
    if (isTv) blocks.add(AdaptiveScaffoldBlock.tvOwnShell);
    if (!gate.isOpen) blocks.add(AdaptiveScaffoldBlock.adoptionGateClosed);

    if (isTv) {
      // TV keeps its own D-pad rail whatever the platform
      // reported: an invalid size zeroes the effective width and
      // withholds the package, but never drops a TV onto the
      // phone dock it cannot navigate.
      return AdaptiveScaffoldDecision(
        mode: ScaffoldMode.tvRailOwn,
        blocks: List.unmodifiable(blocks),
        usePackageScaffold: false,
        showAllLabels: true,
        effectiveWidth: validSize ? width : 0,
      );
    }
    if (!validSize) {
      // Fail closed to the own phone dock, the one chrome that is
      // always safe, whatever the platform reported.
      return AdaptiveScaffoldDecision(
        mode: ScaffoldMode.phoneDock,
        blocks: List.unmodifiable(blocks),
        usePackageScaffold: false,
        showAllLabels: false,
        effectiveWidth: 0,
      );
    }

    final effectiveWidth =
        posture == FoldPosture.halfOpened ? width - hingeWidth : width;
    final shortest = width < height ? width : height;

    var mode = ScaffoldMode.phoneDock;
    if (posture != FoldPosture.foldedClosed &&
        shortest >= tabletShortestSide) {
      mode = effectiveWidth >= wideWidth
          ? ScaffoldMode.wideExtendedRail
          : ScaffoldMode.tabletRail;
    } else if (posture != FoldPosture.foldedClosed &&
        (previousMode == ScaffoldMode.tabletRail ||
            previousMode == ScaffoldMode.wideExtendedRail) &&
        shortest >= tabletShortestSide - hysteresis) {
      // Shrinking through the threshold: hold the rail until the
      // surface is clearly phone-sized again.
      mode = ScaffoldMode.tabletRail;
    }
    if (mode == ScaffoldMode.tabletRail &&
        previousMode == ScaffoldMode.wideExtendedRail &&
        effectiveWidth >= wideWidth - hysteresis &&
        shortest >= tabletShortestSide) {
      mode = ScaffoldMode.wideExtendedRail;
    }

    final servable = mode == ScaffoldMode.tabletRail ||
        mode == ScaffoldMode.wideExtendedRail;
    return AdaptiveScaffoldDecision(
      mode: mode,
      blocks: List.unmodifiable(blocks),
      usePackageScaffold: servable && blocks.isEmpty,
      showAllLabels: mode == ScaffoldMode.wideExtendedRail,
      effectiveWidth: effectiveWidth,
    );
  }
}
