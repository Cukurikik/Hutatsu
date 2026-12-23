import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_state_overlay.dart';

void main() {
  testWidgets('loading state shows a visible Back that pops', (tester) async {
    var backs = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerStateOverlay(
          onBack: () => backs++,
          child: const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('player-state-back')), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-state-back')));
    await tester.pump();
    expect(backs, 1);
  });

  testWidgets('error state keeps Try again and gains Back', (tester) async {
    var backs = 0;
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerStateOverlay(
          onBack: () => backs++,
          child: Center(
            child: TextButton(
              onPressed: () => retries++,
              child: const Text('Try again'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Try again'));
    await tester.tap(find.byKey(const ValueKey('player-state-back')));
    await tester.pump();
    expect(retries, 1);
    expect(backs, 1);
  });
}
