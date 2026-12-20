// Audit R8: the legacy auth-connection overlay must never trap focus
// indefinitely. `preparing` only resolves when boot completes, yet it
// covers (ExcludeFocus + full-screen) whatever boot is waiting on —
// including a boot-gate tap. `ready` relied solely on an animation
// completing. Both now have an escape; boot continues locally.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    ValueNotifier<AuthConnectionPhase> phase,
  ) => tester.pumpWidget(
    MaterialApp(
      home: AuthConnectionOverlay(
        phase: phase,
        child: const Scaffold(body: Text('Saved library')),
      ),
    ),
  );

  testWidgets('preparing offers Continue after the grace period', (
    tester,
  ) async {
    final phase = ValueNotifier(AuthConnectionPhase.preparing);
    await show(tester, phase);
    expect(find.text('Continue'), findsNothing,
        reason: 'normal fast check shows no escape hatch');
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(phase.value, AuthConnectionPhase.idle);
    expect(find.text('Saved library'), findsOneWidget);
  });

  testWidgets('ready offers Continue immediately, not only animation', (
    tester,
  ) async {
    final phase = ValueNotifier(AuthConnectionPhase.ready);
    await show(tester, phase);
    expect(find.text('All set. Welcome back!'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(phase.value, AuthConnectionPhase.idle);
  });

  testWidgets('ready auto-dismisses even if animation never completes', (
    tester,
  ) async {
    final phase = ValueNotifier(AuthConnectionPhase.ready);
    await show(tester, phase);
    // No pump of animation frames beyond the fallback timer: advance
    // fake time past readyFallback in one step; the timer, not the
    // ticker, must release the app.
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
    expect(phase.value, AuthConnectionPhase.idle);
    expect(find.text('All set. Welcome back!'), findsNothing);
  });

  testWidgets('escape resets: a later preparing gets a fresh grace', (
    tester,
  ) async {
    final phase = ValueNotifier(AuthConnectionPhase.preparing);
    await show(tester, phase);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    phase.value = AuthConnectionPhase.preparing;
    await tester.pump();
    expect(find.text('Continue'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
  });
}
