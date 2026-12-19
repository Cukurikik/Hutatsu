import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/states.dart';

void main() {
  group('EmptyState', () {
    testWidgets('renders icon + message with no button by default', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EmptyState(icon: Icons.dns_rounded, message: 'Nothing here'),
          ),
        ),
      );

      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.byIcon(Icons.dns_rounded), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets(
      'renders an action button when actionLabel + onAction are both given, '
      'and tapping it invokes onAction',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EmptyState(
                icon: Icons.dns_rounded,
                message: 'Nothing here',
                actionLabel: 'Add one',
                onAction: () => tapped = true,
              ),
            ),
          ),
        );

        expect(find.widgetWithText(FilledButton, 'Add one'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Add one'));
        await tester.pump();
        expect(tapped, isTrue);
      },
    );

    testWidgets('UR14: title renders above message with the action', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyState(
              icon: Icons.history_rounded,
              title: 'Nothing watched yet',
              message: 'Shows you watch will appear here',
              actionLabel: 'Find something',
              onAction: () => tapped = true,
            ),
          ),
        ),
      );
      expect(find.text('Nothing watched yet'), findsOneWidget);
      expect(find.text('Shows you watch will appear here'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Find something'));
      expect(tapped, isTrue);
    });

    testWidgets('UR14: autofocus reaches the action button (TV D-pad)', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyState(
              icon: Icons.bookmark_outline,
              message: 'Titles you add appear here',
              actionLabel: 'Find something',
              autofocus: true,
              onAction: () => tapped = true,
            ),
          ),
        ),
      );
      await tester.pump();
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.autofocus, isTrue);
      // The button actually holds primary focus: D-pad OK (Enter) fires it
      // without any tap or traversal.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('UR14: large font scale does not overflow a narrow screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2),
              size: Size(320, 480),
            ),
            child: Scaffold(
              body: EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'No notifications yet',
                message:
                    'Tap the bell on a show to get alerted when a new '
                    'episode is out.',
                actionLabel: 'Find something',
                onAction: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, 'Find something'), findsOneWidget);
    });

    testWidgets('no button when only actionLabel is given (onAction missing)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EmptyState(
              icon: Icons.dns_rounded,
              message: 'Nothing here',
              actionLabel: 'Add one',
            ),
          ),
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
