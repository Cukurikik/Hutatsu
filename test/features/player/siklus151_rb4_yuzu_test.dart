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

  test('siklus151 partially overlapping same label merges to one chip', () {
    final markers = buildChapterMarkers([
      iv(90, 180, 'op'),
      iv(100, 120, 'recap'),
      iv(170, 200, 'mixed-op'),
    ], dur);
    expect(markers.map((m) => m.label), ['Opening', 'Recap']);
    expect(markers.first.start, const Duration(seconds: 90));
    expect(markers.first.end, const Duration(seconds: 200));
  });

  test('siklus151 touching same label merges, chained overlap merges', () {
    final markers = buildChapterMarkers([
      iv(1320, 1380, 'mixed-ed'),
      iv(1380, 1400, 'ed'),
      iv(1395, 1410, 'mixed-ed'),
    ], dur);
    expect(markers, hasLength(1));
    expect(markers.single.label, 'Ending');
    expect(markers.single.start, const Duration(seconds: 1320));
    expect(markers.single.end, const Duration(seconds: 1410));
  });

  test('siklus151 separated same label and distinct labels survive', () {
    final markers = buildChapterMarkers([
      iv(0, 60, 'recap'),
      iv(90, 180, 'op'),
      iv(600, 660, 'mixed-op'),
      iv(1320, 1410, 'ed'),
    ], dur);
    expect(markers.map((m) => m.label), [
      'Recap',
      'Opening',
      'Opening',
      'Ending',
    ]);
    expect(markers[1].end, const Duration(seconds: 180));
    expect(markers[2].start, const Duration(seconds: 600));
  });
}
