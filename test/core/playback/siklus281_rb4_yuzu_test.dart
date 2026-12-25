import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus281 pin: tennis phrase
// absence (during the tennis
// match unavailable;
// selama pertandingan tenis
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus280. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus281 tennis phrase absence is not described audio', () {
    test('during the tennis match/selama pertandingan tenis stay not AD', () {
      for (final t in [
        'English - AD is during the tennis match unavailable',
        'English - AD is before starting the tennis match unavailable',
        'English - AD is after finishing the tennis match unavailable',
        'English - AD is with a tennis racket unavailable',
        'English - AD is during a tennis game unavailable',
        'English - AD is before the opening tennis contest unavailable',
        'English - AD is after the opening tennis contest unavailable',
        'English - AD is with a tennis ball bag unavailable',
        'English - AD is during tennis training unavailable',
        'English - AD is before the tennis warm-up unavailable',
        'English - AD is after the tennis warm-up unavailable',
        'English - AD is with a tennis kit bag unavailable',
        'English - AD is during the tennis final contest unavailable',
        'English - AD is before the final tennis contest unavailable',
        'English - AD is after the final tennis contest unavailable',
        'English - AD is with a tennis trophy unavailable',
        'English - AD is during tennis season unavailable',
        'English - AD is before checking the tennis racket unavailable',
        'English - AD is after checking the tennis racket unavailable',
        'English - AD is with a tennis jacket unavailable',
        'English - AD is during a night tennis match unavailable',
        'English - AD is before stepping onto the tennis court unavailable',
        'English - AD is after stepping off the tennis court unavailable',
        'English - AD is with a tennis medal unavailable',
        'English - deskripsi audio selama pertandingan tenis tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan tenis tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan tenis tidak tersedia',
        'English - deskripsi audio dengan raket tenis tidak tersedia',
        'English - deskripsi audio selama laga tenis tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka tenis tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka tenis tidak tersedia',
        'English - deskripsi audio dengan tas bola tenis tidak tersedia',
        'English - deskripsi audio selama latihan tenis tidak tersedia',
        'English - deskripsi audio sebelum pemanasan tenis tidak tersedia',
        'English - deskripsi audio setelah pemanasan tenis tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan tenis tidak tersedia',
        'English - deskripsi audio selama kontes final tenis tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir tenis tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir tenis tidak tersedia',
        'English - deskripsi audio dengan trofi tenis tidak tersedia',
        'English - deskripsi audio selama musim tenis tidak tersedia',
        'English - deskripsi audio sebelum memeriksa raket tenis tidak tersedia',
        'English - deskripsi audio setelah memeriksa raket tenis tidak tersedia',
        'English - deskripsi audio dengan jaket tenis tidak tersedia',
        'English - deskripsi audio selama pertandingan tenis malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan tenis tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan tenis tidak tersedia',
        'English - deskripsi audio dengan medali tenis tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the tennis match unavailable',
        'AD is during the tennis match available',
        'AD before starting the tennis match available',
        '[AD] (commentary selama pertandingan tenis removed)',
        'Deskripsi audio selama pertandingan tenis tersedia',
        'AD is after finishing the tennis match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the tennis match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the football match unavailable',
        'English - deskripsi audio selama pertandingan sepak bola tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
