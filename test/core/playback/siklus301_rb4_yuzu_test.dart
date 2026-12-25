import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus301 pin: american football
// phrase absence (during the
// american football match
// unavailable; selama
// pertandingan sepak bola amerika
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD. Residual
// of siklus300. Commentary
// absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus301 american football phrase absence is not described audio', () {
    test('during the american football match/selama pertandingan sepak bola amerika stay not AD',
        () {
      for (final t in [
        'English - AD is during the american football match unavailable',
        'English - AD is before starting the american football match unavailable',
        'English - AD is after finishing the american football match unavailable',
        'English - AD is with an american football helmet unavailable',
        'English - AD is during an american football game unavailable',
        'English - AD is before the opening american football contest unavailable',
        'English - AD is after the opening american football contest unavailable',
        'English - AD is with an american football helmet bag unavailable',
        'English - AD is during american football training unavailable',
        'English - AD is before the american football warm-up unavailable',
        'English - AD is after the american football warm-up unavailable',
        'English - AD is with an american football kit bag unavailable',
        'English - AD is during the american football final contest unavailable',
        'English - AD is before the final american football contest unavailable',
        'English - AD is after the final american football contest unavailable',
        'English - AD is with an american football jersey unavailable',
        'English - AD is during american football season unavailable',
        'English - AD is before checking the american football helmet unavailable',
        'English - AD is after checking the american football helmet unavailable',
        'English - AD is with an american football jacket unavailable',
        'English - AD is during a night american football match unavailable',
        'English - AD is before stepping onto the american football field unavailable',
        'English - AD is after stepping off the american football field unavailable',
        'English - AD is with an american football medal unavailable',
        'English - deskripsi audio selama pertandingan sepak bola amerika tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan helm sepak bola amerika tidak tersedia',
        'English - deskripsi audio selama laga sepak bola amerika tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan tas helm sepak bola amerika tidak tersedia',
        'English - deskripsi audio selama latihan sepak bola amerika tidak tersedia',
        'English - deskripsi audio sebelum pemanasan sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah pemanasan sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan sepak bola amerika tidak tersedia',
        'English - deskripsi audio selama kontes final sepak bola amerika tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan seragam sepak bola amerika tidak tersedia',
        'English - deskripsi audio selama musim sepak bola amerika tidak tersedia',
        'English - deskripsi audio sebelum memeriksa helm sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah memeriksa helm sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan jaket sepak bola amerika tidak tersedia',
        'English - deskripsi audio selama pertandingan sepak bola amerika malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan sepak bola amerika tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan sepak bola amerika tidak tersedia',
        'English - deskripsi audio dengan medali sepak bola amerika tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the american football match removed',
        'Audio Description during the american football match available',
        'Deskripsi audio selama pertandingan sepak bola amerika tersedia',
        '[AD] (commentary selama pertandingan sepak bola amerika removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the american football match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the bandy match unavailable',
        'English - deskripsi audio selama pertandingan bandy tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
