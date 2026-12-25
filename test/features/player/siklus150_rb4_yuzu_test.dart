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

  test('siklus150 contained mixed variant does not duplicate opening chip', () {
    final markers = buildChapterMarkers([
      iv(90, 180, 'op'),
      iv(100, 120, 'mixed-op'),
      iv(100, 120, 'recap'),
    ], dur);
    expect(markers.map((m) => m.label), ['Opening', 'Recap']);
    expect(markers.first.end, const Duration(seconds: 180));
  });

  test('siklus150 duplicate start mixed variant keeps longest ending', () {
    final markers = buildChapterMarkers([
      iv(1320, 1380, 'mixed-ed'),
      iv(1320, 1410, 'ed'),
    ], dur);
    expect(markers, hasLength(1));
    expect(markers.single.label, 'Ending');
    expect(markers.single.end, const Duration(seconds: 1410));
  });

  test('siklus150 distinct labels at same start survive', () {
    final markers = buildChapterMarkers([
      iv(0, 60, 'recap'),
      iv(0, 90, 'op'),
      iv(1320, 1410, 'ed'),
    ], dur);
    expect(markers.map((m) => m.label), ['Opening', 'Recap', 'Ending']);
  });
}
