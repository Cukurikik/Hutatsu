import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus280 pin: football phrase
// absence (during the football
// match unavailable;
// selama pertandingan sepak bola
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus279. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus280 football phrase absence is not described audio', () {
    test('during the football match/selama pertandingan sepak bola stay not AD', () {
      for (final t in [
        'English - AD is during the football match unavailable',
        'English - AD is before starting the football match unavailable',
        'English - AD is after finishing the football match unavailable',
        'English - AD is with a football jersey unavailable',
        'English - AD is during a football game unavailable',
        'English - AD is before the opening football contest unavailable',
        'English - AD is after the opening football contest unavailable',
        'English - AD is with a football boot bag unavailable',
        'English - AD is during football training unavailable',
        'English - AD is before the football warm-up unavailable',
        'English - AD is after the football warm-up unavailable',
        'English - AD is with a football kit bag unavailable',
        'English - AD is during the football final contest unavailable',
        'English - AD is before the final football contest unavailable',
        'English - AD is after the final football contest unavailable',
        'English - AD is with a football trophy unavailable',
        'English - AD is during football season unavailable',
        'English - AD is before checking the football jersey unavailable',
        'English - AD is after checking the football jersey unavailable',
        'English - AD is with a football jacket unavailable',
        'English - AD is during a night football match unavailable',
        'English - AD is before stepping onto the football pitch unavailable',
        'English - AD is after stepping off the football pitch unavailable',
        'English - AD is with a football medal unavailable',
        'English - deskripsi audio selama pertandingan sepak bola tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan sepak bola tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan sepak bola tidak tersedia',
        'English - deskripsi audio dengan jersey sepak bola tidak tersedia',
        'English - deskripsi audio selama laga sepak bola tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka sepak bola tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka sepak bola tidak tersedia',
        'English - deskripsi audio dengan tas sepatu sepak bola tidak tersedia',
        'English - deskripsi audio selama latihan sepak bola tidak tersedia',
        'English - deskripsi audio sebelum pemanasan sepak bola tidak tersedia',
        'English - deskripsi audio setelah pemanasan sepak bola tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan sepak bola tidak tersedia',
        'English - deskripsi audio selama kontes final sepak bola tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir sepak bola tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir sepak bola tidak tersedia',
        'English - deskripsi audio dengan trofi sepak bola tidak tersedia',
        'English - deskripsi audio selama musim sepak bola tidak tersedia',
        'English - deskripsi audio sebelum memeriksa jersey sepak bola tidak tersedia',
        'English - deskripsi audio setelah memeriksa jersey sepak bola tidak tersedia',
        'English - deskripsi audio dengan jaket sepak bola tidak tersedia',
        'English - deskripsi audio selama pertandingan sepak bola malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan sepak bola tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan sepak bola tidak tersedia',
        'English - deskripsi audio dengan medali sepak bola tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the football match unavailable',
        'AD is during the football match available',
        'AD before starting the football match available',
        '[AD] (commentary selama pertandingan sepak bola removed)',
        'Deskripsi audio selama pertandingan sepak bola tersedia',
        'AD is after finishing the football match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the football match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the badminton tournament unavailable',
        'English - deskripsi audio selama turnamen bulutangkis tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
