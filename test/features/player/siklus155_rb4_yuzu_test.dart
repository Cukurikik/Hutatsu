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

  group('siklus155 chapterMarkerAt overlap label-beda', () {
    test('chapter terkandung jadi aktif di dalam span-nya', () {
      final markers = buildChapterMarkers([
        iv(90, 180, 'op'),
        iv(100, 120, 'recap'),
      ], dur);
      expect(markers, hasLength(2));
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 110))?.label,
        'Recap',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 95))?.label,
        'Opening',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 130))?.label,
        'Opening',
      );
    });

    test('overlap transisi menyorot chapter yang paling akhir mulai', () {
      final markers = buildChapterMarkers([
        iv(0, 90, 'recap'),
        iv(80, 170, 'op'),
      ], dur);
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 79))?.label,
        'Recap',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 85))?.label,
        'Opening',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 90))?.label,
        'Opening',
      );
    });

    test('urutan daftar tidak mengubah pemenang overlap', () {
      final markers = buildChapterMarkers([
        iv(90, 180, 'op'),
        iv(100, 120, 'recap'),
      ], dur);
      expect(
        chapterMarkerAt(
          markers.reversed.toList(),
          const Duration(seconds: 110),
        )?.label,
        'Recap',
      );
    });

    test('start sama pertahankan span terpanjang persis', () {
      final markers = buildChapterMarkers([
        iv(90, 120, 'recap'),
        iv(90, 180, 'op'),
      ], dur);
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 100))?.label,
        'Opening',
      );
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 150))?.label,
        'Opening',
      );
    });

    test('non-overlap dan batas dipertahankan persis', () {
      final markers = buildChapterMarkers([
        iv(0, 60, 'recap'),
        iv(90, 180, 'op'),
      ], dur);
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 30))?.label,
        'Recap',
      );
      expect(chapterMarkerAt(markers, const Duration(seconds: 60)), isNull);
      expect(
        chapterMarkerAt(markers, const Duration(seconds: 90))?.label,
        'Opening',
      );
      expect(chapterMarkerAt(markers, const Duration(seconds: 180)), isNull);
    });
  });
}
