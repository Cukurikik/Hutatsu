import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/ui/poster_card.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 184, height: 276, child: child)),
  ),
);

void main() {
  group('visiblePosterBadges hierarchy (UR3)', () {
    test('nothing candidate, nothing visible', () {
      final v = visiblePosterBadges();
      expect(v.kinds, isEmpty);
      expect(v.tagSlots, 0);
    });

    test('one or two candidates pass through untouched', () {
      expect(visiblePosterBadges(score: true).kinds, {
        PosterBadgeKind.score,
      });
      expect(visiblePosterBadges(quality: true, audio: true).kinds, {
        PosterBadgeKind.quality,
        PosterBadgeKind.audio,
      });
    });

    test('age rating and source mark outrank everything else', () {
      final v = visiblePosterBadges(
        adult: true,
        sourceMark: true,
        behind: true,
        progress: true,
        episode: true,
        quality: true,
        audio: true,
        tagCount: 2,
        score: true,
        genre: true,
      );
      expect(v.kinds, {PosterBadgeKind.adult, PosterBadgeKind.sourceMark});
      expect(v.tagSlots, 0);
    });

    test('personal state outranks freshness and catalogue facts', () {
      final v = visiblePosterBadges(
        behind: true,
        progress: true,
        episode: true,
        quality: true,
        score: true,
        genre: true,
      );
      expect(v.kinds, {PosterBadgeKind.behind, PosterBadgeKind.progress});
    });

    test('episode pill and quality beat audio, tags, score, genre', () {
      final v = visiblePosterBadges(
        episode: true,
        quality: true,
        audio: true,
        tagCount: 3,
        score: true,
        genre: true,
      );
      expect(v.kinds, {PosterBadgeKind.episode, PosterBadgeKind.quality});
      expect(v.tagSlots, 0);
    });

    test('every caller tag spends one of the two slots', () {
      final alone = visiblePosterBadges(tagCount: 3);
      expect(alone.kinds, {PosterBadgeKind.tag});
      expect(alone.tagSlots, 2);

      final afterAudio = visiblePosterBadges(audio: true, tagCount: 3);
      expect(afterAudio.kinds, {
        PosterBadgeKind.audio,
        PosterBadgeKind.tag,
      });
      expect(afterAudio.tagSlots, 1);
    });

    test('genre is the first to yield, score the second', () {
      final v = visiblePosterBadges(tagCount: 1, score: true, genre: true);
      expect(v.kinds, {PosterBadgeKind.tag, PosterBadgeKind.score});
      expect(v.tagSlots, 1);
    });
  });

  group('PosterCard renders at most two badges', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('poster_badge_hierarchy');
      Hive.init(dir.path);
      await Hive.openBox(PlaybackPrefs.boxName);
      GetIt.I.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    });

    tearDown(() async {
      await GetIt.I.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    testWidgets('behind count and quality survive; audio and tags yield', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const PosterCard(
            title: 'Example',
            topLeftBadge: '3/12',
            dubBadge: 'SUB',
            qualityBadge: 'HD',
            tags: ['MOVIE'],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('3/12'), findsOneWidget);
      expect(find.text('HD'), findsOneWidget);
      expect(find.text('SUB'), findsNothing);
      expect(find.text('MOVIE'), findsNothing);
    });

    testWidgets('three caller tags alone still render as two', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const PosterCard(title: 'Example', tags: ['DUB', 'SUB', 'MOVIE']),
        ),
      );
      await tester.pump();
      expect(find.text('DUB'), findsOneWidget);
      expect(find.text('SUB'), findsOneWidget);
      expect(find.text('MOVIE'), findsNothing);
    });

    testWidgets('age rating stays visible over personal badges', (
      tester,
    ) async {
      await tester.runAsync(
        () => PlaybackPrefs().setPosterAdultBadge(true),
      );
      await tester.pumpWidget(
        _wrap(
          const PosterCard(
            title: 'Example',
            isAdult: true,
            topLeftBadge: '3/12',
            qualityBadge: 'HD',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('18+'), findsOneWidget);
      expect(find.text('3/12'), findsOneWidget);
      expect(find.text('HD'), findsNothing);
    });

    testWidgets('two badges or fewer render exactly as before', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const PosterCard(
            title: 'Example',
            qualityBadge: 'HD',
            dubBadge: 'SUB',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('HD'), findsOneWidget);
      expect(find.text('SUB'), findsOneWidget);
    });
  });
}
