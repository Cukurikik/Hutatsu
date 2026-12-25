import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus304 pin: snowboarding
// phrase absence (during the
// snowboarding contest
// unavailable; selama kontes
// papan salju tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus303.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus304 snowboarding phrase absence is not described audio', () {
    test('during the snowboarding contest/selama kontes papan salju stay not AD', () {
      for (final t in [
        'English - AD is during the snowboarding contest unavailable',
        'English - AD is before starting the snowboarding contest unavailable',
        'English - AD is after finishing the snowboarding contest unavailable',
        'English - AD is with a snowboarding board unavailable',
        'English - AD is during a snowboarding competition unavailable',
        'English - AD is before the opening snowboarding contest unavailable',
        'English - AD is after the opening snowboarding contest unavailable',
        'English - AD is with a snowboarding board bag unavailable',
        'English - AD is during snowboarding training unavailable',
        'English - AD is before the snowboarding warm-up unavailable',
        'English - AD is after the snowboarding warm-up unavailable',
        'English - AD is with a snowboarding kit bag unavailable',
        'English - AD is during the snowboarding final contest unavailable',
        'English - AD is before the final snowboarding contest unavailable',
        'English - AD is after the final snowboarding contest unavailable',
        'English - AD is with a snowboarding jersey unavailable',
        'English - AD is during snowboarding season unavailable',
        'English - AD is before checking the snowboarding slope unavailable',
        'English - AD is after checking the snowboarding slope unavailable',
        'English - AD is with a snowboarding jacket unavailable',
        'English - AD is during a night snowboarding contest unavailable',
        'English - AD is before stepping onto the snowboarding slope unavailable',
        'English - AD is after stepping off the snowboarding slope unavailable',
        'English - AD is with a snowboarding medal unavailable',
        'English - deskripsi audio selama kontes papan salju tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes papan salju tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes papan salju tidak tersedia',
        'English - deskripsi audio dengan papan salju tidak tersedia',
        'English - deskripsi audio selama kompetisi papan salju tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka papan salju tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka papan salju tidak tersedia',
        'English - deskripsi audio dengan tas papan salju tidak tersedia',
        'English - deskripsi audio selama latihan papan salju tidak tersedia',
        'English - deskripsi audio sebelum pemanasan papan salju tidak tersedia',
        'English - deskripsi audio setelah pemanasan papan salju tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan papan salju tidak tersedia',
        'English - deskripsi audio selama kontes final papan salju tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir papan salju tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir papan salju tidak tersedia',
        'English - deskripsi audio dengan seragam papan salju tidak tersedia',
        'English - deskripsi audio selama musim papan salju tidak tersedia',
        'English - deskripsi audio sebelum memeriksa lereng papan salju tidak tersedia',
        'English - deskripsi audio setelah memeriksa lereng papan salju tidak tersedia',
        'English - deskripsi audio dengan jaket papan salju tidak tersedia',
        'English - deskripsi audio selama kontes papan salju malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lereng papan salju tidak tersedia',
        'English - deskripsi audio setelah turun dari lereng papan salju tidak tersedia',
        'English - deskripsi audio dengan medali papan salju tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the snowboarding contest removed',
        'Audio Description during the snowboarding contest available',
        'Deskripsi audio selama kontes papan salju tersedia',
        '[AD] (commentary selama kontes papan salju removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the snowboarding contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the skateboarding contest unavailable',
        'English - deskripsi audio selama kontes papan luncur tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
