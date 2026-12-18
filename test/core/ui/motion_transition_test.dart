import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';
import 'package:hutatsu/core/ui/motion_transition.dart';

Widget _host({
  required bool second,
  bool disableAnimations = false,
  MotionPattern pattern = MotionPattern.sharedAxisHorizontal,
  bool reverse = false,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(
        body: MotionSwitcher(
          pattern: pattern,
          reverse: reverse,
          child: second
              ? const Text('second', key: ValueKey('second'))
              : const Text('first', key: ValueKey('first')),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => AnimationPrefs.listAnimations = true);
  tearDown(() => AnimationPrefs.listAnimations = true);

  testWidgets('shared axis switch animates: both children mid-transition',
      (tester) async {
    await tester.pumpWidget(_host(second: false));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);

    await tester.pumpWidget(_host(second: true));
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-transition the outgoing and incoming children coexist.
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsOneWidget);
    expect(find.byType(PageTransitionSwitcher), findsOneWidget);
    expect(find.byType(SharedAxisTransition), findsWidgets);

    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('reverse shared axis still settles on the new child',
      (tester) async {
    await tester.pumpWidget(_host(second: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(second: false, reverse: true));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);
  });

  testWidgets('fadeThrough pattern uses FadeThroughTransition',
      (tester) async {
    await tester.pumpWidget(
        _host(second: false, pattern: MotionPattern.fadeThrough));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
        _host(second: true, pattern: MotionPattern.fadeThrough));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FadeThroughTransition), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(find.text('first'), findsNothing);
  });

  testWidgets('disableAnimations swaps instantly with no switcher mounted',
      (tester) async {
    await tester.pumpWidget(_host(second: false, disableAnimations: true));
    await tester.pump();
    expect(find.byType(PageTransitionSwitcher), findsNothing);

    await tester.pumpWidget(_host(second: true, disableAnimations: true));
    await tester.pump();
    // One frame later: new child only, old child never coexists.
    expect(find.text('second'), findsOneWidget);
    expect(find.text('first'), findsNothing);
    expect(find.byType(PageTransitionSwitcher), findsNothing);
  });

  testWidgets('AnimationPrefs off swaps instantly with no switcher mounted',
      (tester) async {
    AnimationPrefs.listAnimations = false;
    await tester.pumpWidget(_host(second: false));
    await tester.pump();
    await tester.pumpWidget(_host(second: true));
    await tester.pump();
    expect(find.text('second'), findsOneWidget);
    expect(find.text('first'), findsNothing);
    expect(find.byType(PageTransitionSwitcher), findsNothing);
  });

  testWidgets('same child key does not restart a transition',
      (tester) async {
    await tester.pumpWidget(_host(second: false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(second: false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('first'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
