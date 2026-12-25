import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/episode_unavailable_dialog.dart';

// Siklus269: Episode.number non-finite must not kill the
// episode-unavailable dialog. showEpisodeUnavailable called
// number?.toInt(), which throws Unsupported operation for
// Infinity/-Infinity/NaN before the dialog ever shows, so
// the viewer gets a crash instead of the honest dead-end
// dialog with its check-other-sources sweep. Non-finite is
// treated like a null number (unnumbered wording);
// finite/null unchanged.
void main() {
  Future<void> openDialog(WidgetTester t, double? number) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showEpisodeUnavailable(
              ctx,
              Episode(
                id: EntityId('ep-1'),
                title: 'The Battle',
                number: number,
                url: WebUrl('https://example.com/ep-1'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pump();
  }

  Future<void> closeDialog(WidgetTester t) async {
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
  }

  testWidgets('non-finite number shows unnumbered dialog', (t) async {
    for (final n in [double.infinity, double.negativeInfinity, double.nan]) {
      await openDialog(t, n);
      expect(t.takeException(), isNull, reason: 'number=$n');
      expect(
        find.textContaining('checked for this episode'),
        findsOneWidget,
        reason: 'number=$n',
      );
      expect(find.text('Check other sources'), findsOneWidget);
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
      await closeDialog(t);
    }
  });

  testWidgets('finite and null numbers keep exact wording', (t) async {
    await openDialog(t, 7.5);
    expect(t.takeException(), isNull);
    expect(find.textContaining('checked for episode 7'), findsOneWidget);
    await closeDialog(t);
    await openDialog(t, 7);
    expect(t.takeException(), isNull);
    expect(find.textContaining('checked for episode 7'), findsOneWidget);
    await closeDialog(t);
    await openDialog(t, null);
    expect(t.takeException(), isNull);
    expect(
      find.textContaining('checked for this episode'),
      findsOneWidget,
    );
    await closeDialog(t);
  });
}
