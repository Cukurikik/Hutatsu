// P0 RB4 isi ulang 4: PersonPage had no load deadline (shared Dio has
// no receive timeout) and its error state had no Retry — a hung or
// failed AniList/TMDB profile load was a dead end on phone and TV.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/people/person_page.dart';

const _ref = PersonRef(
  id: EntityNumericId(1),
  source: PersonSource.anilistCharacter,
  name: 'Anya Forger',
);

Widget _app(Future<PersonProfile?> Function(PersonRef) loader) =>
    MaterialApp(
      home: PersonPage(
        person: _ref,
        loader: loader,
        loadTimeout: const Duration(milliseconds: 50),
      ),
    );

void main() {
  testWidgets('hung load times out into error state with Retry',
      (tester) async {
    await tester.pumpWidget(_app((_) => Completer<PersonProfile?>().future));
    await tester.pump();
    expect(find.text('Retry'), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.text('Couldn’t load this profile'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('Retry reloads and shows the profile', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app((_) async {
      calls++;
      return calls == 1
          ? null
          : const PersonProfile(name: 'Anya Forger', subtitle: 'Character');
    }));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Character'), findsOneWidget);
  });
}
