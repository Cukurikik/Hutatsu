import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/features/watch_together/ui/watch_party_lobby_screen.dart';
import 'package:hutatsu/features/watch_together/ui/watch_together_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

RoomState _room() => const RoomState(
      code: '',
      hostId: HostId(''),
      hostName: '',
      hostAvatar: ImageUrl(''),
      sourceId: SourceId(''),
      sourceLabel: '',
      showUrl: ShowUrl(''),
      showTitle: '',
      cover: ImageUrl(''),
      episodeId: EpisodeId(''),
      episodeNumber: null,
      episodeUrl: EpisodeUrl(''),
      category: 'sub',
      malId: null,
      tmdbId: null,
      positionMs: 0,
      playing: false,
      rate: 1.0,
      updatedAt: 0,
      status: 'active',
      mode: 'lobby',
    );

Widget _app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  testWidgets('lobby join hang hits deadline, error honest, buttons recover',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(WatchPartyLobbyScreen(
      actionTimeout: const Duration(milliseconds: 50),
      isLoggedInOverride: () => true,
      inPartyOverride: () => false,
      joinOverride: (code) {
        calls++;
        if (calls == 1) return Completer<bool>().future;
        return Future.value(false);
      },
    )));
    await tester.pump();
    await tester.tap(find.text('Join with a code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'ABC234');
    await tester.tap(find.text('Join'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Something went wrong'), findsOneWidget);
    // Buttons recovered: a second join reaches the action again.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Join with a code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'ABC234');
    await tester.tap(find.text('Join'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 2);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('lobby create hang hits deadline with honest error',
      (tester) async {
    await tester.pumpWidget(_app(WatchPartyLobbyScreen(
      actionTimeout: const Duration(milliseconds: 50),
      isLoggedInOverride: () => true,
      inPartyOverride: () => false,
      hostOverride: (_) => Completer<void>().future,
    )));
    await tester.pump();
    await tester.tap(find.text('Create a party'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining("Couldn't create party"), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('sheet create throw is honest and retry reaches host again',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showWatchTogetherSheet(
            context,
            buildInitialRoom: _room,
            hostOverride: (_) async {
              calls++;
              if (calls == 1) throw StateError('offline');
            },
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Create a room'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Create a room'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Create a room'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, 2);
    expect(find.text('Create a room'), findsNothing);
  });

  testWidgets('join by code hang hits deadline with honest error',
      (tester) async {
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => joinWatchPartyByCode(
            context,
            'ABC234',
            actionTimeout: const Duration(milliseconds: 50),
            roomFetcher: (_) => Completer<RoomState?>().future,
          ),
          child: const Text('join'),
        ),
      ),
    )));
    await tester.pump();
    await tester.tap(find.text('join'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Something went wrong'), findsOneWidget);
  });
}
