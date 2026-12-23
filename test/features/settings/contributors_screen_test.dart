import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/team_section.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/contributors_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  Future<List<TeamMember>> Function() fetch, {
  Duration loadTimeout = const Duration(seconds: 15),
}) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ContributorsScreen(fetchOverride: fetch, loadTimeout: loadTimeout),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('failed fetch is honest with Retry that refetches',
      (tester) async {
    var calls = 0;
    await _pump(tester, () async {
      calls++;
      if (calls == 1) throw StateError('offline');
      return const [
        TeamMember(
            name: 'newHelper', role: 'Contributor', link: WebUrl('https://x')),
      ];
    });
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('No community contributors yet.'), findsNothing);
    final retry = find.byKey(const ValueKey('contributors-retry'));
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls, 2);
    expect(find.text('newHelper'), findsOneWidget);
    expect(find.byKey(const ValueKey('contributors-retry')), findsNothing);
  });

  testWidgets('hung fetch hits the deadline and offers Retry',
      (tester) async {
    await _pump(
      tester,
      () => Completer<List<TeamMember>>().future,
      loadTimeout: const Duration(milliseconds: 50),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.byKey(const ValueKey('contributors-retry')), findsOneWidget);
  });

  testWidgets('loaded empty is the honest empty claim, no Retry',
      (tester) async {
    await _pump(tester, () async => const []);
    expect(find.text('No community contributors yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('contributors-retry')), findsNothing);
  });
}
