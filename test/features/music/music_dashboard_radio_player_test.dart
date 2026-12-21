import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/builtin_radio.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';
import 'package:hutatsu/features/music/music_dashboard_screen.dart';
import 'package:hutatsu/features/sources/echo_player_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  var plays = 0;
  var pauses = 0;
  final _completed = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setEqChain(String chain) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Stream<bool> get completed => _completed.stream;
  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<Duration> get duration => _duration.stream;
  @override
  Future<void> dispose() async {
    await _completed.close();
    await _position.close();
    await _duration.close();
  }
}

EchoTrack _station(String id, String title) => EchoTrack(
  extensionKey: builtinRadioExtensionKey,
  id: id,
  title: title,
  artists: const ['Germany', 'MP3 128 kbps'],
  album: 'Radio Browser',
  trackJson: {'streamUrl': 'https://example.com/$id'},
);

void main() {
  late Directory dir;
  late _FakeBackend backend;
  late EchoPlayer player;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('radio_player_test');
    Hive.init(dir.path);
    await MusicLibraryStore.init();
    await EchoLibraryStore.init();
    if (!sl.isRegistered<EchoLibraryStore>()) {
      sl.registerSingleton<EchoLibraryStore>(EchoLibraryStore());
    }
    if (!sl.isRegistered<MusicLibraryStore>()) {
      sl.registerSingleton<MusicLibraryStore>(
        MusicLibraryStore(profileId: () => 'default'),
      );
    }
    final manager = EchoManager(
      dio: Dio(),
      identityLoaded: () => true,
      isGuest: () => true,
    );
    backend = _FakeBackend();
    player = EchoPlayer(manager: manager, backend: backend);
    if (!sl.isRegistered<EchoManager>()) {
      sl.registerSingleton<EchoManager>(manager);
    }
    if (!sl.isRegistered<EchoPlayer>()) {
      sl.registerSingleton<EchoPlayer>(player);
    }
  });

  tearDown(() async {
    player.dispose();
    if (sl.isRegistered<EchoPlayer>()) {
      await sl.unregister<EchoPlayer>();
    }
    if (sl.isRegistered<EchoManager>()) {
      await sl.unregister<EchoManager>();
    }
    if (sl.isRegistered<EchoLibraryStore>()) {
      await sl.unregister<EchoLibraryStore>();
    }
    if (sl.isRegistered<MusicLibraryStore>()) {
      await sl.unregister<MusicLibraryStore>();
    }
    await Hive.close().timeout(const Duration(seconds: 5), onTimeout: () => <void>[]);
    await dir.delete(recursive: true);
  });

  testWidgets(
    'dashboard search/filter radio, play, pause, full player, next',
    (tester) async {
      final stations = [
        _station('jazz', 'Smooth Jazz Radio'),
        _station('mango', 'MANGORADIO'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MusicDashboardScreen(
            radioLoader: () async => stations,
            radioSearchLoader: (query) async =>
                filterBuiltinRadioStations(stations, query),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Radio filter chip is visible and selectable.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Radio'));
      await tester.pumpAndSettle();

      // Typing filters the radio shelf live.
      await tester.enterText(find.byType(TextField), 'jazz');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Smooth Jazz Radio'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Smooth Jazz Radio'), findsWidgets);
      expect(find.text('MANGORADIO'), findsNothing);

      // Submitting search finds the station with no extension.
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Cari'));
      await tester.pumpAndSettle();
      expect(find.text('Smooth Jazz Radio'), findsWidgets);

      // Play the station: backend opens its stream, mini-bar
      // shows it with a pause control.
      final row = find.ancestor(
        of: find.text('Smooth Jazz Radio').first,
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      // Audio-session yield is bounded at 3s; advance past it
      // (no session channel exists in the test environment).
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 600));
      expect(backend.opened, contains('https://example.com/jazz'));
      expect(player.state, EchoPlaybackState.playing);
      expect(find.byIcon(Icons.pause_rounded), findsWidgets);

      // Pause from the mini-bar: honest paused state.
      await tester.tap(find.byIcon(Icons.pause_rounded).last);
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.pauses, greaterThan(0));

      // Tap the mini-bar title: full player opens, resume
      // there, then next switches station in the queue.
      await tester.tap(find.byKey(const Key('echo-mini-bar-title')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(EchoPlayerScreen), findsOneWidget);
      final resume = find.byIcon(Icons.play_circle_filled_rounded);
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.state, EchoPlaybackState.playing);

      // Next switches to the other station in the queue.
      final next = find.byIcon(Icons.skip_next_rounded).last;
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.current?.title, 'MANGORADIO');
      expect(backend.opened, contains('https://example.com/mango'));
      unawaited(player.stop());
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 600));
    },
  );

  testWidgets('radio see more appends raw-offset page, empty ends', (
    tester,
  ) async {
    final offsets = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(
          radioLoader: () async => [_station('a', 'Station A')],
          radioPageLoader: (offset) async {
            offsets.add(offset);
            if (offset == builtinRadioRawPageSize) {
              return [_station('a', 'Station A'), _station('b', 'Station B')];
            }
            return const [];
          },
          radioSearchLoader: (query) async => const [],
          librivoxLoader: () async => const [],
          librivoxSearchLoader: (query) async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seeMore = find.text(
      lookupAppLocalizations(const Locale('id')).watchSeeMore,
    );
    await tester.scrollUntilVisible(
      seeMore.first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(seeMore.first);
    await tester.pumpAndSettle();
    await tester.tap(seeMore.first);
    await tester.pumpAndSettle();
    expect(offsets, [builtinRadioRawPageSize]);
    await tester.scrollUntilVisible(
      find.text('Station B'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Station B'), findsWidgets);
    expect(find.text('Station A'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('radio search see more appends next raw page', (
    tester,
  ) async {
    final calls = <(String, int)>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(
          radioLoader: () async => const [],
          radioSearchLoader: (query) async => [
            _station('j1', 'Jazz One'),
          ],
          radioSearchPageLoader: (query, offset) async {
            calls.add((query, offset));
            if (offset == builtinRadioRawPageSize) {
              return [
                _station('j1', 'Jazz One'),
                _station('j2', 'Jazz Two'),
              ];
            }
            return const [];
          },
          librivoxLoader: () async => const [],
          librivoxSearchLoader: (query) async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'jazz');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari'));
    await tester.pumpAndSettle();
    expect(find.text('Jazz One'), findsWidgets);
    final seeMore = find.text(
      lookupAppLocalizations(const Locale('id')).watchSeeMore,
    );
    await tester.scrollUntilVisible(
      seeMore.first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(seeMore.first);
    await tester.pumpAndSettle();
    await tester.tap(seeMore.first);
    await tester.pumpAndSettle();
    expect(calls, [('jazz', builtinRadioRawPageSize)]);
    await tester.scrollUntilVisible(
      find.text('Jazz Two'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Jazz Two'), findsWidgets);
    // Overlap from the next page never duplicates a result.
    expect(find.text('Jazz One'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });
}
