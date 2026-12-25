import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus294 pin: pencak silat /
// angkat besi phrase absence
// (selama pertandingan pencak
// silat tidak tersedia) is
// still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus293.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus294 pencak silat phrase absence is not described audio', () {
    test('selama pertandingan pencak silat/angkat besi stay not AD', () {
      for (final t in [
        'English - deskripsi audio selama pertandingan pencak silat tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan pencak silat tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan pencak silat tidak tersedia',
        'English - deskripsi audio dengan seragam pencak silat tidak tersedia',
        'English - deskripsi audio selama laga pencak silat tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka pencak silat tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka pencak silat tidak tersedia',
        'English - deskripsi audio dengan tas sepatu pencak silat tidak tersedia',
        'English - deskripsi audio selama latihan pencak silat tidak tersedia',
        'English - deskripsi audio sebelum pemanasan pencak silat tidak tersedia',
        'English - deskripsi audio setelah pemanasan pencak silat tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan pencak silat tidak tersedia',
        'English - deskripsi audio selama kontes final pencak silat tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir pencak silat tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir pencak silat tidak tersedia',
        'English - deskripsi audio dengan sabuk pencak silat tidak tersedia',
        'English - deskripsi audio selama musim pencak silat tidak tersedia',
        'English - deskripsi audio sebelum memeriksa sabuk pencak silat tidak tersedia',
        'English - deskripsi audio setelah memeriksa sabuk pencak silat tidak tersedia',
        'English - deskripsi audio dengan jaket pencak silat tidak tersedia',
        'English - deskripsi audio selama pertandingan pencak silat malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan pencak silat tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan pencak silat tidak tersedia',
        'English - deskripsi audio dengan medali pencak silat tidak tersedia',
        'English - deskripsi audio selama pertandingan angkat besi tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan angkat besi tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan angkat besi tidak tersedia',
        'English - deskripsi audio dengan barbel angkat besi tidak tersedia',
        'English - deskripsi audio selama laga angkat besi tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka angkat besi tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka angkat besi tidak tersedia',
        'English - deskripsi audio dengan tas sepatu angkat besi tidak tersedia',
        'English - deskripsi audio selama latihan angkat besi tidak tersedia',
        'English - deskripsi audio sebelum pemanasan angkat besi tidak tersedia',
        'English - deskripsi audio setelah pemanasan angkat besi tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan angkat besi tidak tersedia',
        'English - deskripsi audio selama kontes final angkat besi tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir angkat besi tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir angkat besi tidak tersedia',
        'English - deskripsi audio dengan platform angkat besi tidak tersedia',
        'English - deskripsi audio selama musim angkat besi tidak tersedia',
        'English - deskripsi audio sebelum memeriksa platform angkat besi tidak tersedia',
        'English - deskripsi audio setelah memeriksa platform angkat besi tidak tersedia',
        'English - deskripsi audio dengan jaket angkat besi tidak tersedia',
        'English - deskripsi audio selama pertandingan angkat besi malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan angkat besi tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan angkat besi tidak tersedia',
        'English - deskripsi audio dengan medali angkat besi tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary selama pertandingan pencak silat removed',
        'Deskripsi audio selama pertandingan pencak silat tersedia',
        'Deskripsi audio selama pertandingan angkat besi tersedia',
        '[AD] (commentary selama pertandingan angkat besi removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title:
              'English - deskripsi audio selama pertandingan pencak silat tidak tersedia',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the soccer match unavailable',
        'English - deskripsi audio selama pertandingan bulu tangkis tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
