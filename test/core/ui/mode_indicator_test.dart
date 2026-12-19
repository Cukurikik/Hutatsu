import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/mode_indicator.dart';

void main() {
  group('resolveModeIndicators', () {
    test('no modes, nothing shown', () {
      expect(
        resolveModeIndicators(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
    });

    test('kids only when identity proven loaded and profile is Kids', () {
      expect(
        resolveModeIndicators(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          online: true,
        ),
        [ModeIndicatorKind.kids],
      );
      // Fail-closed: unloaded identity asserts nothing about Kids,
      // even if the fallback profile happened to read as Kids.
      expect(
        resolveModeIndicators(
          identityLoaded: false,
          isKids: true,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
    });

    test('incognito shows even while identity is unloaded', () {
      expect(
        resolveModeIndicators(
          identityLoaded: false,
          isKids: false,
          incognito: true,
          online: true,
        ),
        [ModeIndicatorKind.incognito],
      );
    });

    test('offline only on proven offline, never on unknown', () {
      expect(
        resolveModeIndicators(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: false,
        ),
        [ModeIndicatorKind.offline],
      );
      expect(
        resolveModeIndicators(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: null,
        ),
        isEmpty,
      );
    });

    test('all three modes keep kids, incognito, offline order', () {
      expect(
        resolveModeIndicators(
          identityLoaded: true,
          isKids: true,
          incognito: true,
          online: false,
        ),
        [
          ModeIndicatorKind.kids,
          ModeIndicatorKind.incognito,
          ModeIndicatorKind.offline,
        ],
      );
    });
  });

  group('ModeIndicatorChips', () {
    Future<void> pump(WidgetTester tester, List<ModeIndicatorKind> kinds) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ModeIndicatorChips(kinds: kinds)),
          ),
        );

    testWidgets('empty kinds render nothing', (tester) async {
      await pump(tester, const []);
      expect(find.byType(Wrap), findsNothing);
    });

    testWidgets('each kind renders its keyed chip with a label', (
      tester,
    ) async {
      await pump(tester, ModeIndicatorKind.values);
      for (final kind in ModeIndicatorKind.values) {
        expect(find.byKey(ValueKey('mode-indicator-${kind.name}')), findsOne);
      }
      // English fallback labels (no delegates pumped).
      expect(find.text('Kids'), findsOne);
      expect(find.text('Incognito'), findsOne);
      expect(find.text('Offline'), findsOne);
    });

    testWidgets('chips never take taps or focus', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const ColoredBox(color: Colors.blue),
                  ),
                ),
                const PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: ModeIndicatorChips(kinds: ModeIndicatorKind.values),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('mode-indicator-kids')),
        warnIfMissed: false,
      );
      expect(taps, 1, reason: 'tap must pass through the overlay chips');
      // ExcludeFocus makes the whole subtree unfocusable, so D-pad
      // traversal can never land on a chip.
      expect(
        find.descendant(
          of: find.byType(ModeIndicatorChips),
          matching: find.byType(ExcludeFocus),
        ),
        findsOne,
      );
      final focus = tester.widget<Focus>(
        find.descendant(
          of: find.byType(ModeIndicatorChips),
          matching: find.byType(Focus),
        ),
      );
      expect(focus.canRequestFocus, isFalse);
      expect(focus.descendantsAreFocusable, isFalse);
    });
  });
}
