import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/episode_sources_loading_dialog.dart';

void main() {
  testWidgets('mirror loading shows spinner and a live Cancel',
      (tester) async {
    var cancels = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: EpisodeSourcesLoadingDialog(onCancel: () => cancels++),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.byKey(const ValueKey('episode-sources-cancel')),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('episode-sources-cancel')));
    await tester.pump();
    expect(cancels, 1);
  });
}
