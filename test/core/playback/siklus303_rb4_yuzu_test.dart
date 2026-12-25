import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus303 pin: skateboarding
// phrase absence (during the
// skateboarding contest
// unavailable; selama kontes
// papan luncur tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus302.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus303 skateboarding phrase absence is not described audio', () {
    test('during the skateboarding contest/selama kontes papan luncur stay not AD', () {
      for (final t in [
        'English - AD is during the skateboarding contest unavailable',
        'English - AD is before starting the skateboarding contest unavailable',
        'English - AD is after finishing the skateboarding contest unavailable',
        'English - AD is with a skateboarding board unavailable',
        'English - AD is during a skateboarding competition unavailable',
        'English - AD is before the opening skateboarding contest unavailable',
        'English - AD is after the opening skateboarding contest unavailable',
        'English - AD is with a skateboarding board bag unavailable',
        'English - AD is during skateboarding training unavailable',
        'English - AD is before the skateboarding warm-up unavailable',
        'English - AD is after the skateboarding warm-up unavailable',
        'English - AD is with a skateboarding kit bag unavailable',
        'English - AD is during the skateboarding final contest unavailable',
        'English - AD is before the final skateboarding contest unavailable',
        'English - AD is after the final skateboarding contest unavailable',
        'English - AD is with a skateboarding jersey unavailable',
        'English - AD is during skateboarding season unavailable',
        'English - AD is before checking the skateboarding ramp unavailable',
        'English - AD is after checking the skateboarding ramp unavailable',
        'English - AD is with a skateboarding jacket unavailable',
        'English - AD is during a night skateboarding contest unavailable',
        'English - AD is before stepping onto the skateboarding ramp unavailable',
        'English - AD is after stepping off the skateboarding ramp unavailable',
        'English - AD is with a skateboarding medal unavailable',
        'English - deskripsi audio selama kontes papan luncur tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes papan luncur tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes papan luncur tidak tersedia',
        'English - deskripsi audio dengan papan luncur tidak tersedia',
        'English - deskripsi audio selama kompetisi papan luncur tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka papan luncur tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka papan luncur tidak tersedia',
        'English - deskripsi audio dengan tas papan luncur tidak tersedia',
        'English - deskripsi audio selama latihan papan luncur tidak tersedia',
        'English - deskripsi audio sebelum pemanasan papan luncur tidak tersedia',
        'English - deskripsi audio setelah pemanasan papan luncur tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan papan luncur tidak tersedia',
        'English - deskripsi audio selama kontes final papan luncur tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir papan luncur tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir papan luncur tidak tersedia',
        'English - deskripsi audio dengan seragam papan luncur tidak tersedia',
        'English - deskripsi audio selama musim papan luncur tidak tersedia',
        'English - deskripsi audio sebelum memeriksa ramp papan luncur tidak tersedia',
        'English - deskripsi audio setelah memeriksa ramp papan luncur tidak tersedia',
        'English - deskripsi audio dengan jaket papan luncur tidak tersedia',
        'English - deskripsi audio selama kontes papan luncur malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke ramp papan luncur tidak tersedia',
        'English - deskripsi audio setelah turun dari ramp papan luncur tidak tersedia',
        'English - deskripsi audio dengan medali papan luncur tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the skateboarding contest removed',
        'Audio Description during the skateboarding contest available',
        'Deskripsi audio selama kontes papan luncur tersedia',
        '[AD] (commentary selama kontes papan luncur removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the skateboarding contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the rowing regatta unavailable',
        'English - deskripsi audio selama regata dayung tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
