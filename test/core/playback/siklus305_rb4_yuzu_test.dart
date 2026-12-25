import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus305 pin: equestrian
// phrase absence (during the
// equestrian contest
// unavailable; selama kontes
// berkuda tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus304.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus305 equestrian phrase absence is not described audio', () {
    test('during the equestrian contest/selama kontes berkuda stay not AD', () {
      for (final t in [
        'English - AD is during the equestrian contest unavailable',
        'English - AD is before starting the equestrian contest unavailable',
        'English - AD is after finishing the equestrian contest unavailable',
        'English - AD is with an equestrian saddle unavailable',
        'English - AD is during an equestrian competition unavailable',
        'English - AD is before the opening equestrian contest unavailable',
        'English - AD is after the opening equestrian contest unavailable',
        'English - AD is with an equestrian saddle bag unavailable',
        'English - AD is during equestrian training unavailable',
        'English - AD is before the equestrian warm-up unavailable',
        'English - AD is after the equestrian warm-up unavailable',
        'English - AD is with an equestrian kit bag unavailable',
        'English - AD is during the equestrian final contest unavailable',
        'English - AD is before the final equestrian contest unavailable',
        'English - AD is after the final equestrian contest unavailable',
        'English - AD is with an equestrian jersey unavailable',
        'English - AD is during equestrian season unavailable',
        'English - AD is before checking the equestrian arena unavailable',
        'English - AD is after checking the equestrian arena unavailable',
        'English - AD is with an equestrian jacket unavailable',
        'English - AD is during a night equestrian contest unavailable',
        'English - AD is before stepping onto the equestrian arena unavailable',
        'English - AD is after stepping off the equestrian arena unavailable',
        'English - AD is with an equestrian medal unavailable',
        'English - deskripsi audio selama kontes berkuda tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes berkuda tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes berkuda tidak tersedia',
        'English - deskripsi audio dengan pelana berkuda tidak tersedia',
        'English - deskripsi audio selama kompetisi berkuda tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka berkuda tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka berkuda tidak tersedia',
        'English - deskripsi audio dengan tas pelana berkuda tidak tersedia',
        'English - deskripsi audio selama latihan berkuda tidak tersedia',
        'English - deskripsi audio sebelum pemanasan berkuda tidak tersedia',
        'English - deskripsi audio setelah pemanasan berkuda tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan berkuda tidak tersedia',
        'English - deskripsi audio selama kontes final berkuda tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir berkuda tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir berkuda tidak tersedia',
        'English - deskripsi audio dengan seragam berkuda tidak tersedia',
        'English - deskripsi audio selama musim berkuda tidak tersedia',
        'English - deskripsi audio sebelum memeriksa arena berkuda tidak tersedia',
        'English - deskripsi audio setelah memeriksa arena berkuda tidak tersedia',
        'English - deskripsi audio dengan jaket berkuda tidak tersedia',
        'English - deskripsi audio selama kontes berkuda malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke arena berkuda tidak tersedia',
        'English - deskripsi audio setelah turun dari arena berkuda tidak tersedia',
        'English - deskripsi audio dengan medali berkuda tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the equestrian contest removed',
        'Audio Description during the equestrian contest available',
        'Deskripsi audio selama kontes berkuda tersedia',
        '[AD] (commentary selama kontes berkuda removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the equestrian contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the snowboarding contest unavailable',
        'English - deskripsi audio selama kontes papan salju tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
