import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus276 pin: basketball/basket
// phrase absence (during the
// basketball game unavailable;
// selama pertandingan basket
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus275. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus276 basketball phrase absence is not described audio', () {
    test('during the basketball game/selama pertandingan basket stay not AD',
        () {
      for (final t in [
        'English - AD is during the basketball game unavailable',
        'English - AD is before starting the basketball game unavailable',
        'English - AD is after finishing the basketball game unavailable',
        'English - AD is with a basketball jersey unavailable',
        'English - AD is during a basketball drive unavailable',
        'English - AD is before the opening basketball contest unavailable',
        'English - AD is after the opening basketball contest unavailable',
        'English - AD is with a basketball shoe bag unavailable',
        'English - AD is during basketball training unavailable',
        'English - AD is before the basketball warm-up unavailable',
        'English - AD is after the basketball warm-up unavailable',
        'English - AD is with a basketball kit bag unavailable',
        'English - AD is during the basketball final contest unavailable',
        'English - AD is before the final basketball contest unavailable',
        'English - AD is after the final basketball contest unavailable',
        'English - AD is with a basketball hoop unavailable',
        'English - AD is during basketball season unavailable',
        'English - AD is before checking the basketball jersey unavailable',
        'English - AD is after checking the basketball jersey unavailable',
        'English - AD is with a basketball jacket unavailable',
        'English - AD is during a night basketball game unavailable',
        'English - AD is before stepping onto the basketball court unavailable',
        'English - AD is after stepping off the basketball court unavailable',
        'English - AD is with a basketball medal unavailable',
        'English - deskripsi audio selama pertandingan basket tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan basket tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan basket tidak tersedia',
        'English - deskripsi audio dengan jersey basket tidak tersedia',
        'English - deskripsi audio selama serangan basket tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka basket tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka basket tidak tersedia',
        'English - deskripsi audio dengan tas sepatu basket tidak tersedia',
        'English - deskripsi audio selama latihan basket tidak tersedia',
        'English - deskripsi audio sebelum pemanasan basket tidak tersedia',
        'English - deskripsi audio setelah pemanasan basket tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan basket tidak tersedia',
        'English - deskripsi audio selama kontes final basket tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir basket tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir basket tidak tersedia',
        'English - deskripsi audio dengan ring basket tidak tersedia',
        'English - deskripsi audio selama musim basket tidak tersedia',
        'English - deskripsi audio sebelum memeriksa jersey basket tidak tersedia',
        'English - deskripsi audio setelah memeriksa jersey basket tidak tersedia',
        'English - deskripsi audio dengan jaket basket tidak tersedia',
        'English - deskripsi audio selama pertandingan basket malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan basket tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan basket tidak tersedia',
        'English - deskripsi audio dengan medali basket tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the basketball game unavailable',
        'AD is during the basketball game available',
        'AD before starting the basketball game available',
        '[AD] (commentary selama pertandingan basket removed)',
        'Deskripsi audio selama pertandingan basket tersedia',
        'AD is after finishing the basketball game available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the basketball game unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the volleyball match unavailable',
        'English - deskripsi audio selama pertandingan voli tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
