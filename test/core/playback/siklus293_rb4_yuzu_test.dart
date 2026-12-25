import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus293 pin: bulu tangkis /
// bola basket phrase absence
// (selama pertandingan bulu
// tangkis tidak tersedia) is
// still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus292.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus293 bulu tangkis phrase absence is not described audio', () {
    test('selama pertandingan bulu tangkis/bola basket stay not AD', () {
      for (final t in [
        'English - deskripsi audio selama pertandingan bulu tangkis tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan raket bulu tangkis tidak tersedia',
        'English - deskripsi audio selama laga bulu tangkis tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bulu tangkis tidak tersedia',
        'English - deskripsi audio selama latihan bulu tangkis tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah pemanasan bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bulu tangkis tidak tersedia',
        'English - deskripsi audio selama kontes final bulu tangkis tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan kok bulu tangkis tidak tersedia',
        'English - deskripsi audio selama musim bulu tangkis tidak tersedia',
        'English - deskripsi audio sebelum memeriksa kok bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah memeriksa kok bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan jaket bulu tangkis tidak tersedia',
        'English - deskripsi audio selama pertandingan bulu tangkis malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bulu tangkis tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bulu tangkis tidak tersedia',
        'English - deskripsi audio dengan medali bulu tangkis tidak tersedia',
        'English - deskripsi audio selama pertandingan bola basket tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bola basket tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bola basket tidak tersedia',
        'English - deskripsi audio dengan bola basket tidak tersedia',
        'English - deskripsi audio selama laga bola basket tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bola basket tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bola basket tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bola basket tidak tersedia',
        'English - deskripsi audio selama latihan bola basket tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bola basket tidak tersedia',
        'English - deskripsi audio setelah pemanasan bola basket tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bola basket tidak tersedia',
        'English - deskripsi audio selama kontes final bola basket tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bola basket tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bola basket tidak tersedia',
        'English - deskripsi audio dengan ring bola basket tidak tersedia',
        'English - deskripsi audio selama musim bola basket tidak tersedia',
        'English - deskripsi audio sebelum memeriksa ring bola basket tidak tersedia',
        'English - deskripsi audio setelah memeriksa ring bola basket tidak tersedia',
        'English - deskripsi audio dengan jaket bola basket tidak tersedia',
        'English - deskripsi audio selama pertandingan bola basket malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bola basket tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bola basket tidak tersedia',
        'English - deskripsi audio dengan medali bola basket tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary selama pertandingan bulu tangkis removed',
        'Deskripsi audio selama pertandingan bulu tangkis tersedia',
        'Deskripsi audio selama pertandingan bola basket tersedia',
        '[AD] (commentary selama pertandingan bola basket removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title:
              'English - deskripsi audio selama pertandingan bulu tangkis tidak tersedia',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the soccer match unavailable',
        'English - deskripsi audio selama pertandingan bola voli tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
