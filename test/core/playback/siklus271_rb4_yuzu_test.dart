import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus271 pin: karate phrase
// absence (during the karate
// match unavailable; selama
// pertandingan karate tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus270. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus271 karate phrase absence is not described audio', () {
    test('during the karate match/selama pertandingan karate stay not AD', () {
      for (final t in [
        'English - AD is during the karate match unavailable',
        'English - AD is before starting the karate match unavailable',
        'English - AD is after finishing the karate match unavailable',
        'English - AD is with a karate gi unavailable',
        'English - AD is during a karate bout unavailable',
        'English - AD is before the opening karate contest unavailable',
        'English - AD is after the opening karate contest unavailable',
        'English - AD is with a karate belt unavailable',
        'English - AD is during karate training unavailable',
        'English - AD is before the karate weigh-in unavailable',
        'English - AD is after the karate weigh-in unavailable',
        'English - AD is with a karate kit bag unavailable',
        'English - AD is during the karate final contest unavailable',
        'English - AD is before the final karate contest unavailable',
        'English - AD is after the final karate contest unavailable',
        'English - AD is with a karate tatami mat unavailable',
        'English - AD is during karate season unavailable',
        'English - AD is before checking the karate gi unavailable',
        'English - AD is after checking the karate gi unavailable',
        'English - AD is with a karate jacket unavailable',
        'English - AD is during a night karate match unavailable',
        'English - AD is before stepping onto the karate tatami unavailable',
        'English - AD is after stepping off the karate tatami unavailable',
        'English - AD is with a karate medal unavailable',
        'English - deskripsi audio selama pertandingan karate tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan karate tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan karate tidak tersedia',
        'English - deskripsi audio dengan gi karate tidak tersedia',
        'English - deskripsi audio selama laga karate tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka karate tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka karate tidak tersedia',
        'English - deskripsi audio dengan sabuk karate tidak tersedia',
        'English - deskripsi audio selama latihan karate tidak tersedia',
        'English - deskripsi audio sebelum timbang badan karate tidak tersedia',
        'English - deskripsi audio setelah timbang badan karate tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan karate tidak tersedia',
        'English - deskripsi audio selama kontes final karate tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir karate tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir karate tidak tersedia',
        'English - deskripsi audio dengan matras tatami karate tidak tersedia',
        'English - deskripsi audio selama musim karate tidak tersedia',
        'English - deskripsi audio sebelum memeriksa gi karate tidak tersedia',
        'English - deskripsi audio setelah memeriksa gi karate tidak tersedia',
        'English - deskripsi audio dengan jaket karate tidak tersedia',
        'English - deskripsi audio selama pertandingan karate malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke tatami karate tidak tersedia',
        'English - deskripsi audio setelah turun dari tatami karate tidak tersedia',
        'English - deskripsi audio dengan medali karate tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the karate match unavailable',
        'AD is during the karate match available',
        'AD before starting the karate match available',
        '[AD] (commentary selama pertandingan karate removed)',
        'Deskripsi audio selama pertandingan karate tersedia',
        'AD is after finishing the karate match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the karate match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the judo match unavailable',
        'English - deskripsi audio selama pertandingan judo tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
