import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/adaptive_scaffold/adaptive_scaffold_policy.dart';

// Siklus203 durian: a TV reporting an invalid size fell through to
// the own phone dock — the one chrome a D-pad TV cannot use. TV
// always keeps its own rail; invalid size only zeroes the
// effective width and withholds the package, exactly as a valid
// TV decision does.
void main() {
  test('TV with invalid size keeps its own rail, package withheld', () {
    for (final (w, h) in [
      (0.0, 1080.0),
      (1920.0, double.nan),
      (double.infinity, 1080.0),
      (-10.0, -10.0),
    ]) {
      final d = AdaptiveScaffoldPolicy.decide(
        width: w,
        height: h,
        isTv: true,
        destinationCount: 4,
      );
      expect(d.mode, ScaffoldMode.tvRailOwn);
      expect(d.usePackageScaffold, isFalse);
      expect(d.showAllLabels, isTrue);
      expect(d.effectiveWidth, 0);
      expect(d.blocks, contains(AdaptiveScaffoldBlock.invalidInput));
      expect(d.blocks, contains(AdaptiveScaffoldBlock.tvOwnShell));
    }
  });

  test('valid TV and invalid non-TV behave exactly as before', () {
    final tv = AdaptiveScaffoldPolicy.decide(
      width: 1920,
      height: 1080,
      isTv: true,
      destinationCount: 4,
    );
    expect(tv.mode, ScaffoldMode.tvRailOwn);
    expect(tv.effectiveWidth, 1920);
    expect(tv.blocks, [
      AdaptiveScaffoldBlock.tvOwnShell,
      AdaptiveScaffoldBlock.adoptionGateClosed,
    ]);
    final phone = AdaptiveScaffoldPolicy.decide(
      width: 0,
      height: 800,
      isTv: false,
      destinationCount: 4,
    );
    expect(phone.mode, ScaffoldMode.phoneDock);
    expect(phone.effectiveWidth, 0);
    expect(phone.showAllLabels, isFalse);
  });
}
