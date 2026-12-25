import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus308 pin: climbing
// phrase absence (during the
// climbing contest
// unavailable; selama kontes
// panjat tebing tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus307.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus308 climbing phrase absence is not described audio', () {
    test('during the climbing contest/selama kontes panjat tebing stay not AD',
        () {
      for (final t in [
        'English - AD is during the climbing contest unavailable',
        'English - AD is before starting the climbing contest unavailable',
        'English - AD is after finishing the climbing contest unavailable',
        'English - AD is with a climbing rope unavailable',
        'English - AD is during a climbing competition unavailable',
        'English - AD is before the opening climbing contest unavailable',
        'English - AD is after the opening climbing contest unavailable',
        'English - AD is with a climbing rope bag unavailable',
        'English - AD is during climbing training unavailable',
        'English - AD is before the climbing warm-up unavailable',
        'English - AD is after the climbing warm-up unavailable',
        'English - AD is with a climbing kit bag unavailable',
        'English - AD is during the climbing final contest unavailable',
        'English - AD is before the final climbing contest unavailable',
        'English - AD is after the final climbing contest unavailable',
        'English - AD is with a climbing jersey unavailable',
        'English - AD is during climbing season unavailable',
        'English - AD is before checking the climbing wall unavailable',
        'English - AD is after checking the climbing wall unavailable',
        'English - AD is with a climbing jacket unavailable',
        'English - AD is during a night climbing contest unavailable',
        'English - AD is before stepping onto the climbing wall unavailable',
        'English - AD is after stepping off the climbing wall unavailable',
        'English - AD is with a climbing medal unavailable',
        'English - deskripsi audio selama kontes panjat tebing tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes panjat tebing tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes panjat tebing tidak tersedia',
        'English - deskripsi audio dengan tali panjat tebing tidak tersedia',
        'English - deskripsi audio selama kompetisi panjat tebing tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka panjat tebing tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka panjat tebing tidak tersedia',
        'English - deskripsi audio dengan tas tali panjat tebing tidak tersedia',
        'English - deskripsi audio selama latihan panjat tebing tidak tersedia',
        'English - deskripsi audio sebelum pemanasan panjat tebing tidak tersedia',
        'English - deskripsi audio setelah pemanasan panjat tebing tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan panjat tebing tidak tersedia',
        'English - deskripsi audio selama kontes final panjat tebing tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir panjat tebing tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir panjat tebing tidak tersedia',
        'English - deskripsi audio dengan seragam panjat tebing tidak tersedia',
        'English - deskripsi audio selama musim panjat tebing tidak tersedia',
        'English - deskripsi audio sebelum memeriksa dinding panjat tebing tidak tersedia',
        'English - deskripsi audio setelah memeriksa dinding panjat tebing tidak tersedia',
        'English - deskripsi audio dengan jaket panjat tebing tidak tersedia',
        'English - deskripsi audio selama kontes panjat tebing malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke dinding panjat tebing tidak tersedia',
        'English - deskripsi audio setelah turun dari dinding panjat tebing tidak tersedia',
        'English - deskripsi audio dengan medali panjat tebing tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the climbing contest removed',
        'Audio Description during the climbing contest available',
        'Deskripsi audio selama kontes panjat tebing tersedia',
        '[AD] (commentary selama kontes panjat tebing removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the climbing contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the cycling contest unavailable',
        'English - deskripsi audio selama kontes balap sepeda tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
