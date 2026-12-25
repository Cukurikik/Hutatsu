import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus270 pin: judo phrase
// absence (during the judo
// match unavailable; selama
// pertandingan judo tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus269. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus270 judo phrase absence is not described audio', () {
    test('during the judo match/selama pertandingan judo stay not AD', () {
      for (final t in [
        'English - AD is during the judo match unavailable',
        'English - AD is before starting the judo match unavailable',
        'English - AD is after finishing the judo match unavailable',
        'English - AD is with a judo gi unavailable',
        'English - AD is during a judo bout unavailable',
        'English - AD is before the opening judo contest unavailable',
        'English - AD is after the opening judo contest unavailable',
        'English - AD is with a judo belt unavailable',
        'English - AD is during judo training unavailable',
        'English - AD is before the judo weigh-in unavailable',
        'English - AD is after the judo weigh-in unavailable',
        'English - AD is with a judo kit bag unavailable',
        'English - AD is during the judo final contest unavailable',
        'English - AD is before the final judo contest unavailable',
        'English - AD is after the final judo contest unavailable',
        'English - AD is with a judo tatami mat unavailable',
        'English - AD is during judo season unavailable',
        'English - AD is before checking the judo gi unavailable',
        'English - AD is after checking the judo gi unavailable',
        'English - AD is with a judo jacket unavailable',
        'English - AD is during a night judo match unavailable',
        'English - AD is before stepping onto the judo tatami unavailable',
        'English - AD is after stepping off the judo tatami unavailable',
        'English - AD is with a judo medal unavailable',
        'English - deskripsi audio selama pertandingan judo tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan judo tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan judo tidak tersedia',
        'English - deskripsi audio dengan gi judo tidak tersedia',
        'English - deskripsi audio selama laga judo tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka judo tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka judo tidak tersedia',
        'English - deskripsi audio dengan sabuk judo tidak tersedia',
        'English - deskripsi audio selama latihan judo tidak tersedia',
        'English - deskripsi audio sebelum timbang badan judo tidak tersedia',
        'English - deskripsi audio setelah timbang badan judo tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan judo tidak tersedia',
        'English - deskripsi audio selama kontes final judo tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir judo tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir judo tidak tersedia',
        'English - deskripsi audio dengan matras tatami judo tidak tersedia',
        'English - deskripsi audio selama musim judo tidak tersedia',
        'English - deskripsi audio sebelum memeriksa gi judo tidak tersedia',
        'English - deskripsi audio setelah memeriksa gi judo tidak tersedia',
        'English - deskripsi audio dengan jaket judo tidak tersedia',
        'English - deskripsi audio selama pertandingan judo malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke tatami judo tidak tersedia',
        'English - deskripsi audio setelah turun dari tatami judo tidak tersedia',
        'English - deskripsi audio dengan medali judo tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the judo match unavailable',
        'AD is during the judo match available',
        'AD before starting the judo match available',
        '[AD] (commentary selama pertandingan judo removed)',
        'Deskripsi audio selama pertandingan judo tersedia',
        'AD is after finishing the judo match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the judo match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the boxing match unavailable',
        'English - deskripsi audio selama pertandingan tinju tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
