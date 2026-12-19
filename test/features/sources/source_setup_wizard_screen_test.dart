import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/features/sources/source_setup_wizard_screen.dart';

/// UX24 wizard screen: with no identity/registrations loaded
/// the gate fails closed — the wizard names no sources and
/// offers no step actions.
void main() {
  setUp(() async => sl.reset());
  tearDown(() async => sl.reset());

  testWidgets('unloaded identity hides the whole wizard', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SourceSetupWizardScreen()),
    );
    await tester.pump();
    expect(
      find.text('Source setup is hidden in this profile or mode.'),
      findsOneWidget,
    );
    expect(find.text('Browse extensions'), findsNothing);
    expect(find.text('Run a check'), findsNothing);
    expect(find.text('Adjust order'), findsNothing);
  });
}
