import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/player_episodes_panel.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

// Siklus268: Episode.number non-finite must not kill the
// player episodes panel. matches()/card() called
// number?.toInt(), which throws Unsupported operation for
// Infinity/-Infinity/NaN during build, so the episode row
// never rendered. Non-finite is treated like a null number
// (index+1 fallback); finite/null unchanged.
void main() {
  Future<void> pumpPanel(WidgetTester t, double? number) async {
    final ep = Episode(
      id: EntityId('ep-1'),
      title: 'The Battle',
      number: number,
      url: WebUrl('https://example.com/ep-1'),
    );
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 600,
            child: EpisodesPanel(
              episodes: [ep],
              currentIndex: 0,
              cover: null,
              coverHeaders: null,
              fillerEps: const {},
              onSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('non-finite number falls back to index label', (t) async {
    for (final n in [double.infinity, double.negativeInfinity, double.nan]) {
      await pumpPanel(t, n);
      expect(t.takeException(), isNull, reason: 'number=$n');
      expect(find.text('E1'), findsOneWidget, reason: 'number=$n');
      expect(find.text('The Battle'), findsOneWidget, reason: 'number=$n');
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
    }
  });

  testWidgets('finite and null numbers keep exact labels', (t) async {
    await pumpPanel(t, 7.5);
    expect(t.takeException(), isNull);
    expect(find.text('E7'), findsOneWidget);
    await pumpPanel(t, 7);
    expect(t.takeException(), isNull);
    expect(find.text('E7'), findsOneWidget);
    await pumpPanel(t, null);
    expect(t.takeException(), isNull);
    expect(find.text('E1'), findsOneWidget);
    expect(find.text('The Battle'), findsOneWidget);
  });
}
