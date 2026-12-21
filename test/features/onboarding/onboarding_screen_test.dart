import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';

// First run asks nothing (Emuly 21 Dec): a fresh install hands off
// straight to the app as a guest, no login wall, no onboarding input.
// The account + personal setup flow only runs on replay from Settings.
// Here no Hive box is open, so saving the done flag throws — that must
// never trap the user either.

void main() {
  setUp(() {
    GetIt.instance.registerSingleton<AppMode>(const AppMode(isTv: false));
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('a failed save of the done flag never traps the user', (
    tester,
  ) async {
    // No Hive box is open here, so saving the flag throws.
    var done = false;
    await tester.pumpWidget(
      MaterialApp(home: OnboardingScreen(onDone: () => done = true)),
    );
    // Zero input: hand-off happens by itself on the first frames.
    await tester.pump();
    await tester.pump();
    expect(done, isTrue);
    expect(find.byType(TextField), findsNothing);
  });
}
