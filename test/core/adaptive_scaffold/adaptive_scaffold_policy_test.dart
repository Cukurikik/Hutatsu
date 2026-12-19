import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/adaptive_scaffold/adaptive_scaffold_policy.dart';
import 'package:hutatsu/core/ui/adaptive_layout.dart';

const _openGate = AdaptiveScaffoldAdoptionGate(
  pinExact: AdaptiveScaffoldAdoptionGate.auditedPin,
  licenseVerified: true,
  valueOverOwnLayoutProven: true,
  tvDpadRegressionChecked: true,
);

AdaptiveScaffoldDecision _decide({
  double width = 1280,
  double height = 800,
  bool isTv = false,
  int destinationCount = 4,
  FoldPosture posture = FoldPosture.flat,
  double hingeWidth = 0,
  ScaffoldMode? previousMode,
  AdaptiveScaffoldAdoptionGate gate = _openGate,
}) =>
    AdaptiveScaffoldPolicy.decide(
      width: width,
      height: height,
      isTv: isTv,
      destinationCount: destinationCount,
      posture: posture,
      hingeWidth: hingeWidth,
      previousMode: previousMode,
      gate: gate,
    );

void main() {
  test('thresholds stay pinned to the own adaptive layout', () {
    expect(AdaptiveScaffoldPolicy.tabletShortestSide, kTabletShortestSide);
    expect(AdaptiveScaffoldPolicy.wideWidth, kTabletWideWidth);
    expect(AdaptiveScaffoldAdoptionGate.auditedPin, '1.1.0');
  });

  test('gate is closed by default and each condition is required', () {
    const closed = AdaptiveScaffoldAdoptionGate();
    expect(closed.isOpen, isFalse);
    expect(_openGate.isOpen, isTrue);
    for (final gate in [
      const AdaptiveScaffoldAdoptionGate(
        pinExact: '1.0.0',
        licenseVerified: true,
        valueOverOwnLayoutProven: true,
        tvDpadRegressionChecked: true,
      ),
      const AdaptiveScaffoldAdoptionGate(
        pinExact: '1.1.0',
        valueOverOwnLayoutProven: true,
        tvDpadRegressionChecked: true,
      ),
      const AdaptiveScaffoldAdoptionGate(
        pinExact: '1.1.0',
        licenseVerified: true,
        tvDpadRegressionChecked: true,
      ),
      const AdaptiveScaffoldAdoptionGate(
        pinExact: '1.1.0',
        licenseVerified: true,
        valueOverOwnLayoutProven: true,
      ),
    ]) {
      expect(gate.isOpen, isFalse);
      final d = _decide(gate: gate);
      expect(d.mode, ScaffoldMode.wideExtendedRail);
      expect(d.usePackageScaffold, isFalse);
      expect(d.blocks, [AdaptiveScaffoldBlock.adoptionGateClosed]);
    }
  });

  test('phone, even sideways, keeps the own dock', () {
    for (final size in [(400.0, 800.0), (800.0, 400.0), (599.0, 900.0)]) {
      final d = _decide(width: size.$1, height: size.$2);
      expect(d.mode, ScaffoldMode.phoneDock);
      expect(d.usePackageScaffold, isFalse);
      expect(d.showAllLabels, isFalse);
    }
  });

  test('tablet portrait is a rail, wide tablet an extended rail', () {
    final rail = _decide(width: 800, height: 1280);
    expect(rail.mode, ScaffoldMode.tabletRail);
    expect(rail.usePackageScaffold, isTrue);
    expect(rail.showAllLabels, isFalse);
    final wide = _decide();
    expect(wide.mode, ScaffoldMode.wideExtendedRail);
    expect(wide.usePackageScaffold, isTrue);
    expect(wide.showAllLabels, isTrue);
    // Exact thresholds belong to the larger mode.
    expect(_decide(width: 840, height: 600).mode,
        ScaffoldMode.wideExtendedRail);
    expect(_decide(width: 839, height: 600).mode, ScaffoldMode.tabletRail);
    expect(_decide(width: 600, height: 900).mode, ScaffoldMode.tabletRail);
  });

  test('TV always keeps its own D-pad rail, gate or not', () {
    final d = _decide(width: 1920, height: 1080, isTv: true);
    expect(d.mode, ScaffoldMode.tvRailOwn);
    expect(d.usePackageScaffold, isFalse);
    expect(d.blocks, [AdaptiveScaffoldBlock.tvOwnShell]);
  });

  test('folded closed is a phone; half-open hinge eats width', () {
    expect(_decide(posture: FoldPosture.foldedClosed).mode,
        ScaffoldMode.phoneDock);
    final half = _decide(
      width: 900,
      height: 700,
      posture: FoldPosture.halfOpened,
      hingeWidth: 100,
    );
    expect(half.effectiveWidth, 800);
    expect(half.mode, ScaffoldMode.tabletRail);
    // Hinge only counts half-open; flat ignores it.
    final flat = _decide(width: 900, height: 700, hingeWidth: 100);
    expect(flat.effectiveWidth, 900);
    expect(flat.mode, ScaffoldMode.wideExtendedRail);
  });

  test('hysteresis holds rail modes while shrinking, then releases', () {
    final held = _decide(
      width: 800,
      height: 580,
      previousMode: ScaffoldMode.tabletRail,
    );
    expect(held.mode, ScaffoldMode.tabletRail);
    final released = _decide(
      width: 800,
      height: 575,
      previousMode: ScaffoldMode.tabletRail,
    );
    expect(released.mode, ScaffoldMode.phoneDock);
    // No previous rail, no hold: growing from dock uses the
    // exact threshold.
    expect(_decide(width: 800, height: 580).mode, ScaffoldMode.phoneDock);
    final heldWide = _decide(
      width: 820,
      height: 700,
      previousMode: ScaffoldMode.wideExtendedRail,
    );
    expect(heldWide.mode, ScaffoldMode.wideExtendedRail);
    expect(
      _decide(
        width: 815,
        height: 700,
        previousMode: ScaffoldMode.wideExtendedRail,
      ).mode,
      ScaffoldMode.tabletRail,
    );
  });

  test('destination count outside the dock bounds withholds package', () {
    for (final count in [0, 2, 6, 20]) {
      final d = _decide(destinationCount: count);
      expect(d.usePackageScaffold, isFalse);
      expect(d.blocks,
          contains(AdaptiveScaffoldBlock.destinationCountOutOfRange));
    }
    for (final count in [3, 5]) {
      expect(_decide(destinationCount: count).usePackageScaffold, isTrue);
    }
  });

  test('invalid sizes fail closed to the own dock', () {
    for (final d in [
      _decide(width: 0),
      _decide(width: -10),
      _decide(height: double.nan),
      _decide(width: double.infinity),
      _decide(hingeWidth: -1),
      _decide(hingeWidth: 1280),
    ]) {
      expect(d.mode, ScaffoldMode.phoneDock);
      expect(d.usePackageScaffold, isFalse);
      expect(d.effectiveWidth, 0);
      expect(d.blocks, contains(AdaptiveScaffoldBlock.invalidInput));
    }
  });

  test('every applicable block is reported in check order', () {
    final d = _decide(
      width: 1920,
      height: 1080,
      isTv: true,
      destinationCount: 9,
      gate: const AdaptiveScaffoldAdoptionGate(),
    );
    expect(d.blocks, [
      AdaptiveScaffoldBlock.destinationCountOutOfRange,
      AdaptiveScaffoldBlock.tvOwnShell,
      AdaptiveScaffoldBlock.adoptionGateClosed,
    ]);
    expect(() => d.blocks.add(AdaptiveScaffoldBlock.invalidInput),
        throwsUnsupportedError);
  });
}
