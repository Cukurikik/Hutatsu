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

  test('siklus152 unknown types drop, never extend the real opening', () {
    final markers = buildChapterMarkers([
      iv(90, 180, 'op'),
      iv(170, 300, 'preview'),
      iv(1320, 1410, 'credits'),
      iv(600, 660, ''),
    ], dur);
    expect(markers.map((m) => m.label), ['Opening']);
    expect(markers.single.start, const Duration(seconds: 90));
    expect(markers.single.end, const Duration(seconds: 180));
  });

  test('siklus152 case and whitespace variants keep their side', () {
    final markers = buildChapterMarkers([
      iv(0, 60, 'Recap'),
      iv(90, 180, 'op'),
      iv(170, 200, ' Mixed-Op '),
      iv(1320, 1410, ' ED '),
    ], dur);
    expect(markers.map((m) => m.label), ['Recap', 'Opening', 'Ending']);
    expect(markers[1].end, const Duration(seconds: 200));
    expect(markers[2].start, const Duration(seconds: 1320));
  });

  test('siklus152 exact known types survive unchanged', () {
    final markers = buildChapterMarkers([
      iv(0, 60, 'recap'),
      iv(90, 180, 'mixed-op'),
      iv(1320, 1410, 'mixed-ed'),
    ], dur);
    expect(markers.map((m) => m.label), ['Recap', 'Opening', 'Ending']);
    expect(markers.map((m) => m.type), ['recap', 'mixed-op', 'mixed-ed']);
    expect(markers[1].start, const Duration(seconds: 90));
    expect(markers[1].end, const Duration(seconds: 180));
  });
}
