import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus292 pin: soccer /
// bola voli phrase absence
// (during the soccer match
// unavailable; selama
// pertandingan bola voli tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus291. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus292 soccer phrase absence is not described audio', () {
    test('during the soccer match/selama pertandingan bola voli stay not AD',
        () {
      for (final t in [
        'English - AD is during the soccer match unavailable',
        'English - AD is before starting the soccer match unavailable',
        'English - AD is after finishing the soccer match unavailable',
        'English - AD is with a soccer ball unavailable',
        'English - AD is during a soccer game unavailable',
        'English - AD is before the opening soccer contest unavailable',
        'English - AD is after the opening soccer contest unavailable',
        'English - AD is with a soccer shoe bag unavailable',
        'English - AD is during soccer training unavailable',
        'English - AD is before the soccer warm-up unavailable',
        'English - AD is after the soccer warm-up unavailable',
        'English - AD is with a soccer kit bag unavailable',
        'English - AD is during the soccer final contest unavailable',
        'English - AD is before the final soccer contest unavailable',
        'English - AD is after the final soccer contest unavailable',
        'English - AD is with a soccer jersey unavailable',
        'English - AD is during soccer season unavailable',
        'English - AD is before checking the soccer ball unavailable',
        'English - AD is after checking the soccer ball unavailable',
        'English - AD is with a soccer jacket unavailable',
        'English - AD is during a night soccer match unavailable',
        'English - AD is before stepping onto the soccer field unavailable',
        'English - AD is after stepping off the soccer field unavailable',
        'English - AD is with a soccer medal unavailable',
        'English - deskripsi audio selama pertandingan bola voli tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bola voli tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bola voli tidak tersedia',
        'English - deskripsi audio dengan bola voli tidak tersedia',
        'English - deskripsi audio selama laga bola voli tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bola voli tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bola voli tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bola voli tidak tersedia',
        'English - deskripsi audio selama latihan bola voli tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bola voli tidak tersedia',
        'English - deskripsi audio setelah pemanasan bola voli tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bola voli tidak tersedia',
        'English - deskripsi audio selama kontes final bola voli tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bola voli tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bola voli tidak tersedia',
        'English - deskripsi audio dengan net bola voli tidak tersedia',
        'English - deskripsi audio selama musim bola voli tidak tersedia',
        'English - deskripsi audio sebelum memeriksa net bola voli tidak tersedia',
        'English - deskripsi audio setelah memeriksa net bola voli tidak tersedia',
        'English - deskripsi audio dengan jaket bola voli tidak tersedia',
        'English - deskripsi audio selama pertandingan bola voli malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bola voli tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bola voli tidak tersedia',
        'English - deskripsi audio dengan medali bola voli tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the soccer match unavailable',
        'AD is during the soccer match available',
        'AD before starting the soccer match available',
        '[AD] (commentary selama pertandingan bola voli removed)',
        'Deskripsi audio selama pertandingan bola voli tersedia',
        'AD is after finishing the soccer match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the soccer match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the softball match unavailable',
        'English - deskripsi audio selama pertandingan sofbol tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
