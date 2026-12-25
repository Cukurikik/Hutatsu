import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus272 pin: taekwondo phrase
// absence (during the taekwondo
// match unavailable; selama
// pertandingan taekwondo tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus271. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus272 taekwondo phrase absence is not described audio', () {
    test('during the taekwondo match/selama pertandingan taekwondo stay not AD', () {
      for (final t in [
        'English - AD is during the taekwondo match unavailable',
        'English - AD is before starting the taekwondo match unavailable',
        'English - AD is after finishing the taekwondo match unavailable',
        'English - AD is with a taekwondo dobok unavailable',
        'English - AD is during a taekwondo bout unavailable',
        'English - AD is before the opening taekwondo contest unavailable',
        'English - AD is after the opening taekwondo contest unavailable',
        'English - AD is with a taekwondo belt unavailable',
        'English - AD is during taekwondo training unavailable',
        'English - AD is before the taekwondo weigh-in unavailable',
        'English - AD is after the taekwondo weigh-in unavailable',
        'English - AD is with a taekwondo kit bag unavailable',
        'English - AD is during the taekwondo final contest unavailable',
        'English - AD is before the final taekwondo contest unavailable',
        'English - AD is after the final taekwondo contest unavailable',
        'English - AD is with a taekwondo mat unavailable',
        'English - AD is during taekwondo season unavailable',
        'English - AD is before checking the taekwondo dobok unavailable',
        'English - AD is after checking the taekwondo dobok unavailable',
        'English - AD is with a taekwondo jacket unavailable',
        'English - AD is during a night taekwondo match unavailable',
        'English - AD is before stepping onto the taekwondo mat unavailable',
        'English - AD is after stepping off the taekwondo mat unavailable',
        'English - AD is with a taekwondo medal unavailable',
        'English - deskripsi audio selama pertandingan taekwondo tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan taekwondo tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan taekwondo tidak tersedia',
        'English - deskripsi audio dengan dobok taekwondo tidak tersedia',
        'English - deskripsi audio selama laga taekwondo tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka taekwondo tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka taekwondo tidak tersedia',
        'English - deskripsi audio dengan sabuk taekwondo tidak tersedia',
        'English - deskripsi audio selama latihan taekwondo tidak tersedia',
        'English - deskripsi audio sebelum timbang badan taekwondo tidak tersedia',
        'English - deskripsi audio setelah timbang badan taekwondo tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan taekwondo tidak tersedia',
        'English - deskripsi audio selama kontes final taekwondo tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir taekwondo tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir taekwondo tidak tersedia',
        'English - deskripsi audio dengan matras taekwondo tidak tersedia',
        'English - deskripsi audio selama musim taekwondo tidak tersedia',
        'English - deskripsi audio sebelum memeriksa dobok taekwondo tidak tersedia',
        'English - deskripsi audio setelah memeriksa dobok taekwondo tidak tersedia',
        'English - deskripsi audio dengan jaket taekwondo tidak tersedia',
        'English - deskripsi audio selama pertandingan taekwondo malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke matras taekwondo tidak tersedia',
        'English - deskripsi audio setelah turun dari matras taekwondo tidak tersedia',
        'English - deskripsi audio dengan medali taekwondo tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the taekwondo match unavailable',
        'AD is during the taekwondo match available',
        'AD before starting the taekwondo match available',
        '[AD] (commentary selama pertandingan taekwondo removed)',
        'Deskripsi audio selama pertandingan taekwondo tersedia',
        'AD is after finishing the taekwondo match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the taekwondo match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the karate match unavailable',
        'English - deskripsi audio selama pertandingan karate tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
