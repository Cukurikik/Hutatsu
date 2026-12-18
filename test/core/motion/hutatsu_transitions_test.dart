import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/motion/hutatsu_transitions.dart';

Widget _app({
  required Widget child,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    builder: (context, appChild) => MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: appChild!,
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('HutatsuTransitionSwitcher', () {
    testWidgets('reduced motion renders child with no transition', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          disableAnimations: true,
          child: const HutatsuTransitionSwitcher(
            child: Text('page', key: ValueKey('a')),
          ),
        ),
      );
      expect(find.text('page'), findsOneWidget);
      expect(find.byType(PageTransitionSwitcher), findsNothing);
      expect(find.byType(FadeThroughTransition), findsNothing);
    });

    testWidgets('TV renders child with no transition (D-pad focus safe)', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          child: HutatsuTransitionSwitcher(
            isTv: true,
            child: Focus(
              key: const ValueKey('tv'),
              focusNode: node,
              autofocus: true,
              child: const Text('tv page'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(PageTransitionSwitcher), findsNothing);
      expect(node.hasFocus, isTrue);
      // A D-pad key press reaches the focused child immediately;
      // nothing transitional intercepts it.
      var keys = 0;
      await tester.pumpWidget(
        _app(
          child: HutatsuTransitionSwitcher(
            isTv: true,
            child: Focus(
              key: const ValueKey('tv'),
              focusNode: node,
              autofocus: true,
              onKeyEvent: (n, e) {
                keys++;
                return KeyEventResult.handled;
              },
              child: const Text('tv page'),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(keys, greaterThan(0));
      expect(node.hasFocus, isTrue);
    });

    testWidgets('phone with motion on uses fade-through switcher', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          child: const HutatsuTransitionSwitcher(
            child: Text('page', key: ValueKey('a')),
          ),
        ),
      );
      expect(find.byType(PageTransitionSwitcher), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('page'), findsOneWidget);
    });

    testWidgets('switching pages settles on the new page', (tester) async {
      Widget page(String label) => _app(
        child: HutatsuTransitionSwitcher(
          child: Text(label, key: ValueKey(label)),
        ),
      );
      await tester.pumpWidget(page('one'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpWidget(page('two'));
      await tester.pumpAndSettle();
      expect(find.text('two'), findsOneWidget);
      expect(find.text('one'), findsNothing);
    });

    testWidgets('reduced-motion page switch is instant, no residue', (
      tester,
    ) async {
      Widget page(String label) => _app(
        disableAnimations: true,
        child: HutatsuTransitionSwitcher(
          child: Text(label, key: ValueKey(label)),
        ),
      );
      await tester.pumpWidget(page('one'));
      await tester.pumpWidget(page('two'));
      // No pumpAndSettle: with reduced motion there is no animation
      // to settle, the new page is simply there.
      expect(find.text('two'), findsOneWidget);
      expect(find.text('one'), findsNothing);
    });
  });

  group('hutatsuSharedAxisTransitions', () {
    Future<void> pushRoute(
      WidgetTester tester, {
      required bool isTv,
      required bool disableAnimations,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, appChild) => MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: appChild!,
          ),
          home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      pageBuilder: (context, a, s) =>
                          const Scaffold(body: Text('pushed')),
                      transitionsBuilder: hutatsuSharedAxisTransitions(
                        isTv: isTv,
                      ),
                    ),
                  ),
                  child: const Text('go'),
                ),
              ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('reduced motion route has no shared-axis transition', (
      tester,
    ) async {
      await pushRoute(tester, isTv: false, disableAnimations: true);
      expect(find.byType(SharedAxisTransition), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
    });

    testWidgets('TV route has no shared-axis transition', (tester) async {
      await pushRoute(tester, isTv: true, disableAnimations: false);
      expect(find.byType(SharedAxisTransition), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
    });

    testWidgets('phone route uses shared-axis transition', (tester) async {
      await pushRoute(tester, isTv: false, disableAnimations: false);
      expect(find.byType(SharedAxisTransition), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
    });
  });

  testWidgets('hutatsuMotionReduced mirrors the same rule', (tester) async {
    late bool phone;
    late bool reduced;
    late bool tv;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            phone = hutatsuMotionReduced(context);
            tv = hutatsuMotionReduced(context, isTv: true);
            return MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Builder(
                builder: (context) {
                  reduced = hutatsuMotionReduced(context);
                  return const SizedBox.shrink();
                },
              ),
            );
          },
        ),
      ),
    );
    expect(phone, isFalse);
    expect(tv, isTrue);
    expect(reduced, isTrue);
  });
}
