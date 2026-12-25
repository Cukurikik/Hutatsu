import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus288 pin: handball phrase
// absence (during the handball
// match unavailable; selama
// pertandingan bola tangan tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus287. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus288 handball phrase absence is not described audio', () {
    test('during the handball match/selama pertandingan bola tangan stay not AD', () {
      for (final t in [
        'English - AD is during the handball match unavailable',
        'English - AD is before starting the handball match unavailable',
        'English - AD is after finishing the handball match unavailable',
        'English - AD is with a handball unavailable',
        'English - AD is during a handball game unavailable',
        'English - AD is before the opening handball contest unavailable',
        'English - AD is after the opening handball contest unavailable',
        'English - AD is with a handball shoe bag unavailable',
        'English - AD is during handball training unavailable',
        'English - AD is before the handball warm-up unavailable',
        'English - AD is after the handball warm-up unavailable',
        'English - AD is with a handball kit bag unavailable',
        'English - AD is during the handball final contest unavailable',
        'English - AD is before the final handball contest unavailable',
        'English - AD is after the final handball contest unavailable',
        'English - AD is with a handball goal unavailable',
        'English - AD is during handball season unavailable',
        'English - AD is before checking the handball unavailable',
        'English - AD is after checking the handball unavailable',
        'English - AD is with a handball jacket unavailable',
        'English - AD is during a night handball match unavailable',
        'English - AD is before stepping onto the handball court unavailable',
        'English - AD is after stepping off the handball court unavailable',
        'English - AD is with a handball medal unavailable',
        'English - deskripsi audio selama pertandingan bola tangan tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bola tangan tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bola tangan tidak tersedia',
        'English - deskripsi audio dengan bola tangan tidak tersedia',
        'English - deskripsi audio selama laga bola tangan tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bola tangan tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bola tangan tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bola tangan tidak tersedia',
        'English - deskripsi audio selama latihan bola tangan tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bola tangan tidak tersedia',
        'English - deskripsi audio setelah pemanasan bola tangan tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bola tangan tidak tersedia',
        'English - deskripsi audio selama kontes final bola tangan tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bola tangan tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bola tangan tidak tersedia',
        'English - deskripsi audio dengan gawang bola tangan tidak tersedia',
        'English - deskripsi audio selama musim bola tangan tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bola tangan tidak tersedia',
        'English - deskripsi audio setelah memeriksa bola tangan tidak tersedia',
        'English - deskripsi audio dengan jaket bola tangan tidak tersedia',
        'English - deskripsi audio selama pertandingan bola tangan malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bola tangan tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bola tangan tidak tersedia',
        'English - deskripsi audio dengan medali bola tangan tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the handball match unavailable',
        'AD is during the handball match available',
        'AD before starting the handball match available',
        '[AD] (commentary selama pertandingan bola tangan removed)',
        'Deskripsi audio selama pertandingan bola tangan tersedia',
        'AD is after finishing the handball match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the handball match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the squash match unavailable',
        'English - deskripsi audio selama pertandingan skuasy tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
