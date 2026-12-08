import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:watch_app/core/playback/playback_prefs.dart';
import 'package:watch_app/core/ui/poster_card.dart';

/// Episode pill + rail width for the Home redesign (UI-UX-REF.md §2.5.B).
///
/// The pill is a pure function ([episodePillLabel]) over real data only, so
/// its branches are unit-tested directly; the widget tests prove the card
/// actually shows/hides the pill, the rating badge and the audio tag, and
/// that a rail card fills exactly the [posterRowWidth] cell (96dp standard
/// portrait — 3 full cards + a peek per 360dp viewport — not the 116 of the
/// earlier draft).
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('poster_episode_pill');
    Hive.init(temp.path);
    await PlaybackPrefs.init();
    GetIt.I.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
  });

  tearDown(() async {
    await GetIt.I.reset();
    await Hive.close();
    await temp.delete(recursive: true);
  });

  group('episodePillLabel', () {
    test('episode with SUB audio', () {
      expect(
        episodePillLabel(
          episodeNumber: 12,
          dubBadge: 'SUB',
          isNewRelease: false,
        ),
        'EP. 12 • SUB',
      );
    });

    test('episode with both audio tracks', () {
      expect(
        episodePillLabel(
          episodeNumber: 11,
          dubBadge: 'SUB DUB',
          isNewRelease: false,
        ),
        'EP. 11 • SUB/DUB',
      );
      expect(
        episodePillLabel(
          episodeNumber: 11,
          dubBadge: 'SUB/DUB',
          isNewRelease: false,
        ),
        'EP. 11 • SUB/DUB',
      );
    });

    test('episode with DUB audio', () {
      expect(
        episodePillLabel(
          episodeNumber: 7,
          dubBadge: 'DUB',
          isNewRelease: false,
        ),
        'EP. 7 • DUB',
      );
    });

    test('episode alone when no audio is reported', () {
      expect(
        episodePillLabel(
          episodeNumber: 5,
          dubBadge: null,
          isNewRelease: false,
        ),
        'EP. 5',
      );
    });

    test('episode alone when the audio label is unrelated', () {
      expect(
        episodePillLabel(
          episodeNumber: 5,
          dubBadge: 'CAM',
          isNewRelease: false,
        ),
        'EP. 5',
      );
    });

    test('lowercase audio still reads as SUB', () {
      expect(
        episodePillLabel(
          episodeNumber: 3,
          dubBadge: 'sub',
          isNewRelease: false,
        ),
        'EP. 3 • SUB',
      );
    });

    test('new release without an episode number', () {
      expect(
        episodePillLabel(
          episodeNumber: null,
          dubBadge: null,
          isNewRelease: true,
        ),
        'NEW RELEASE',
      );
    });

    test('episode wins over the new-release flag', () {
      expect(
        episodePillLabel(
          episodeNumber: 4,
          dubBadge: null,
          isNewRelease: true,
        ),
        'EP. 4',
      );
    });

    test('nothing renders when there is no episode data', () {
      expect(
        episodePillLabel(
          episodeNumber: null,
          dubBadge: null,
          isNewRelease: false,
        ),
        isNull,
      );
    });

    test('episode zero never renders as EP. 0', () {
      expect(
        episodePillLabel(
          episodeNumber: 0,
          dubBadge: 'SUB',
          isNewRelease: false,
        ),
        isNull,
      );
    });

    test('a negative episode number renders nothing', () {
      expect(
        episodePillLabel(
          episodeNumber: -1,
          dubBadge: null,
          isNewRelease: false,
        ),
        isNull,
      );
    });
  });

  Widget card({
    int? episodeNumber,
    String? dubBadge,
    bool isNewRelease = false,
    int? scoreBadge,
    double width = 96,
  }) => MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          height: 200,
          child: PosterCard(
            title: 'X',
            cellWidth: width,
            episodeNumber: episodeNumber,
            dubBadge: dubBadge,
            isNewRelease: isNewRelease,
            scoreBadge: scoreBadge,
          ),
        ),
      ),
    ),
  );

  testWidgets('episode pill shows EP. n • SUB from real counts', (
    tester,
  ) async {
    await tester.pumpWidget(card(episodeNumber: 12, dubBadge: 'SUB'));
    await tester.pump();
    expect(find.text('EP. 12 • SUB'), findsOneWidget);
    // The audio now lives inside the pill, so the separate top-left
    // SUB tag steps aside instead of saying the same thing twice.
    expect(find.text('SUB'), findsNothing);
  });

  testWidgets('episode pill shows SUB/DUB when both tracks are reported', (
    tester,
  ) async {
    await tester.pumpWidget(card(episodeNumber: 11, dubBadge: 'SUB DUB'));
    await tester.pump();
    expect(find.text('EP. 11 • SUB/DUB'), findsOneWidget);
  });

  testWidgets('episode pill shows DUB only', (tester) async {
    await tester.pumpWidget(card(episodeNumber: 7, dubBadge: 'DUB'));
    await tester.pump();
    expect(find.text('EP. 7 • DUB'), findsOneWidget);
  });

  testWidgets('episode pill shows just EP. n with no audio reported', (
    tester,
  ) async {
    await tester.pumpWidget(card(episodeNumber: 5));
    await tester.pump();
    expect(find.text('EP. 5'), findsOneWidget);
  });

  testWidgets('episode pill hides when there is no episode data', (
    tester,
  ) async {
    await tester.pumpWidget(card());
    await tester.pump();
    expect(find.textContaining('EP.'), findsNothing);
    expect(find.text('NEW RELEASE'), findsNothing);
  });

  testWidgets('episode pill hides EP. 0', (tester) async {
    await tester.pumpWidget(card(episodeNumber: 0, dubBadge: 'SUB'));
    await tester.pump();
    expect(find.text('EP. 0'), findsNothing);
    expect(find.textContaining('EP.'), findsNothing);
  });

  testWidgets('NEW RELEASE pill shows when flagged with no episode number', (
    tester,
  ) async {
    await tester.pumpWidget(card(isNewRelease: true));
    await tester.pump();
    expect(find.text('NEW RELEASE'), findsOneWidget);
  });

  testWidgets('audio tag shows on its own when there is no episode pill', (
    tester,
  ) async {
    await tester.pumpWidget(card(dubBadge: 'SUB'));
    await tester.pump();
    expect(find.text('SUB'), findsOneWidget);
  });

  testWidgets('score badge and episode pill share the card', (tester) async {
    await tester.pumpWidget(
      card(episodeNumber: 12, dubBadge: 'SUB', scoreBadge: 86),
    );
    await tester.pump();
    expect(find.text('8.6'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.text('EP. 12 • SUB'), findsOneWidget);
  });

  testWidgets('episode pill shows with no score badge to pair it with', (
    tester,
  ) async {
    await tester.pumpWidget(card(episodeNumber: 12, dubBadge: 'SUB'));
    await tester.pump();
    expect(find.text('EP. 12 • SUB'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  Widget widthReader() => MaterialApp(
    home: PosterCardScope(
      child: Scaffold(
        body: Builder(
          builder: (context) =>
              Text('row:${posterRowWidth(context).toStringAsFixed(1)}'),
        ),
      ),
    ),
  );

  Future<void> saveSize(
    WidgetTester tester,
    Future<void> Function() save,
  ) async {
    await tester.runAsync(() async {
      await save();
    });
    await tester.pump();
  }

  testWidgets('posterRowWidth is 96 standard, scaled by size preference', (
    tester,
  ) async {
    await tester.pumpWidget(widthReader());
    expect(find.text('row:96.0'), findsOneWidget);

    await saveSize(
      tester,
      () => PlaybackPrefs().setPosterPortraitSize(PosterCardSize.small),
    );
    expect(find.text('row:81.6'), findsOneWidget);

    await saveSize(
      tester,
      () => PlaybackPrefs().setPosterPortraitSize(PosterCardSize.large),
    );
    expect(find.text('row:110.4'), findsOneWidget);
  });

  testWidgets('posterRowWidth stays 184 for wide cards', (tester) async {
    await tester.pumpWidget(widthReader());
    await saveSize(
      tester,
      () => PlaybackPrefs().setPosterCardLayout(PosterCardLayout.wide),
    );
    expect(find.text('row:184.0'), findsOneWidget);
  });

  testWidgets('a rail card fills exactly the posterRowWidth cell', (
    tester,
  ) async {
    late double width;
    await tester.pumpWidget(
      MaterialApp(
        home: PosterCardScope(
          child: Scaffold(
            body: Builder(
              builder: (context) {
                width = posterRowWidth(context);
                return Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    height: 200,
                    child: PosterCard(title: 'X', cellWidth: width),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    expect(width, 96.0);
    expect(tester.getSize(find.byType(PosterCard)).width, 96.0);
  });
}
