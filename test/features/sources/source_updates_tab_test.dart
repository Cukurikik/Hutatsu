import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/sources_ui.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  Widget host(List<SourceUpdateItem> items) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SourceUpdatesTab(items: items)),
  );

  testWidgets('nothing outdated says so', (tester) async {
    await tester.pumpWidget(host(const []));
    expect(find.text('Everything is up to date'), findsOneWidget);
  });

  testWidgets('a row shows the change and Update runs its apply', (
    tester,
  ) async {
    var applied = 0;
    await tester.pumpWidget(
      host([
        SourceUpdateItem(
          id: EntityId('a'),
          name: 'Alpha',
          detail: 'v1 → v2',
          group: 'repo',
          apply: () async => applied++,
        ),
      ]),
    );
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('v1 → v2 • repo'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pump();
    expect(applied, 1);
  });

  testWidgets('a failing update reports it instead of crashing', (
    tester,
  ) async {
    await tester.pumpWidget(
      host([
        SourceUpdateItem(
          id: EntityId('a'),
          name: 'Alpha',
          detail: 'v1 → v2',
          apply: () async => throw Exception('boom'),
        ),
      ]),
    );
    await tester.tap(find.text('Update'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Update failed'), findsOneWidget);
    // P7: the raw exception never reaches the user; the human
    // sentence (cause + recovery) does.
    expect(find.textContaining('boom'), findsNothing);
    expect(
      find.textContaining('Something went wrong. Try again'),
      findsOneWidget,
    );
  });
}
