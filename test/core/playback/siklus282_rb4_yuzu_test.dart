import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus282 pin: baseball phrase
// absence (during the baseball
// match unavailable; selama
// pertandingan bisbol tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus281. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus282 baseball phrase absence is not described audio', () {
    test('during the baseball match/selama pertandingan bisbol stay not AD', () {
      for (final t in [
        'English - AD is during the baseball match unavailable',
        'English - AD is before starting the baseball match unavailable',
        'English - AD is after finishing the baseball match unavailable',
        'English - AD is with a baseball glove unavailable',
        'English - AD is during a baseball game unavailable',
        'English - AD is before the opening baseball contest unavailable',
        'English - AD is after the opening baseball contest unavailable',
        'English - AD is with a baseball bag unavailable',
        'English - AD is during baseball training unavailable',
        'English - AD is before the baseball warm-up unavailable',
        'English - AD is after the baseball warm-up unavailable',
        'English - AD is with a baseball kit bag unavailable',
        'English - AD is during the baseball final contest unavailable',
        'English - AD is before the final baseball contest unavailable',
        'English - AD is after the final baseball contest unavailable',
        'English - AD is with a baseball trophy unavailable',
        'English - AD is during baseball season unavailable',
        'English - AD is before checking the baseball glove unavailable',
        'English - AD is after checking the baseball glove unavailable',
        'English - AD is with a baseball jacket unavailable',
        'English - AD is during a night baseball match unavailable',
        'English - AD is before stepping onto the baseball court unavailable',
        'English - AD is after stepping off the baseball court unavailable',
        'English - AD is with a baseball medal unavailable',
        'English - deskripsi audio selama pertandingan bisbol tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bisbol tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bisbol tidak tersedia',
        'English - deskripsi audio dengan sarung tangan bisbol tidak tersedia',
        'English - deskripsi audio selama laga bisbol tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bisbol tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bisbol tidak tersedia',
        'English - deskripsi audio dengan tas bola bisbol tidak tersedia',
        'English - deskripsi audio selama latihan bisbol tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bisbol tidak tersedia',
        'English - deskripsi audio setelah pemanasan bisbol tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bisbol tidak tersedia',
        'English - deskripsi audio selama kontes final bisbol tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bisbol tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bisbol tidak tersedia',
        'English - deskripsi audio dengan trofi bisbol tidak tersedia',
        'English - deskripsi audio selama musim bisbol tidak tersedia',
        'English - deskripsi audio sebelum memeriksa sarung tangan bisbol tidak tersedia',
        'English - deskripsi audio setelah memeriksa sarung tangan bisbol tidak tersedia',
        'English - deskripsi audio dengan jaket bisbol tidak tersedia',
        'English - deskripsi audio selama pertandingan bisbol malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bisbol tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bisbol tidak tersedia',
        'English - deskripsi audio dengan medali bisbol tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the baseball match unavailable',
        'AD is during the baseball match available',
        'AD before starting the baseball match available',
        '[AD] (commentary selama pertandingan bisbol removed)',
        'Deskripsi audio selama pertandingan bisbol tersedia',
        'AD is after finishing the baseball match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the baseball match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the tennis match unavailable',
        'English - deskripsi audio selama pertandingan tenis tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
