import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';
import 'package:hutatsu/features/player/chapter_markers.dart';

SkipInterval iv(int startS, int endS, String type) => SkipInterval(
  start: Duration(seconds: startS),
  end: Duration(seconds: endS),
  type: type,
);

void main() {
  const dur = Duration(minutes: 24);

  group('buildChapterMarkers', () {
    test('labels opening ending recap and sorts by start', () {
      final markers = buildChapterMarkers([
        iv(1320, 1410, 'ed'),
        iv(90, 180, 'op'),
        iv(0, 60, 'recap'),
      ], dur);
      expect(markers.map((m) => m.label), ['Recap', 'Opening', 'Ending']);
      expect(markers[1].startFraction, closeTo(90 / 1440, 1e-9));
      expect(markers[1].endFraction, closeTo(180 / 1440, 1e-9));
    });

    test('mixed types keep their side', () {
      final markers = buildChapterMarkers([
        iv(10, 20, 'mixed-op'),
        iv(30, 40, 'mixed-ed'),
      ], dur);
      expect(markers.map((m) => m.label), ['Opening', 'Ending']);
    });

    test('drops invalid rows and clamps ends to duration', () {
      final markers = buildChapterMarkers([
        iv(50, 50, 'op'), // empty
        iv(80, 70, 'op'), // inverted
        iv(2000, 2100, 'ed'), // starts past the media
        iv(1400, 9999, 'ed'), // end clamps
      ], dur);
      expect(markers, hasLength(1));
      expect(markers.single.end, dur);
      expect(markers.single.endFraction, 1.0);
    });

    test('zero duration yields no markers', () {
      expect(buildChapterMarkers([iv(0, 90, 'op')], Duration.zero), isEmpty);
    });

    test('duplicate start keeps longest, contained same-type dropped', () {
      final markers = buildChapterMarkers([
        iv(90, 150, 'op'),
        iv(90, 180, 'op'),
        iv(100, 120, 'op'), // contained in the kept opening
        iv(100, 120, 'recap'), // different type survives
      ], dur);
      expect(markers, hasLength(2));
      expect(markers.first.end, const Duration(seconds: 180));
      expect(markers.last.label, 'Recap');
    });
  });

  group('chapterMarkerAt', () {
    test('inside, boundary and between chapters', () {
      final markers = buildChapterMarkers([
        iv(0, 60, 'recap'),
        iv(90, 180, 'op'),
      ], dur);
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 30))?.label,
        'Recap',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 90))?.label,
        'Opening',
      );
      expect(chapterMarkerAt(markers, const Duration(seconds: 60)), isNull);
      expect(chapterMarkerAt(markers, const Duration(seconds: 180)), isNull);
    });
  });

  testWidgets('chips jump in one tap and highlight the active chapter', (
    tester,
  ) async {
    final markers = buildChapterMarkers([
      iv(0, 60, 'recap'),
      iv(90, 180, 'op'),
      iv(1320, 1410, 'ed'),
    ], dur);
    ChapterMarker? jumped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterMarkerChips(
            markers: markers,
            position: const Duration(seconds: 100),
            onJump: (m) => jumped = m,
          ),
        ),
      ),
    );
    expect(find.text('Recap 00:00'), findsOneWidget);
    expect(find.text('Opening 01:30'), findsOneWidget);
    expect(find.text('Ending 22:00'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Jump to Ending at 22:00'),
      findsOneWidget,
    );
    await tester.tap(find.text('Ending 22:00'));
    expect(jumped?.start, const Duration(seconds: 1320));
    await tester.tap(find.text('Recap 00:00'));
    expect(jumped?.start, Duration.zero);
  });

  testWidgets('no markers renders nothing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterMarkerChips(
            markers: const [],
            position: Duration.zero,
            onJump: (_) {},
          ),
        ),
      ),
    );
    expect(find.byType(GestureDetector), findsNothing);
  });
}
