import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus307 pin: cycling
// phrase absence (during the
// cycling contest
// unavailable; selama kontes
// balap sepeda tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus306.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus307 cycling phrase absence is not described audio', () {
    test('during the cycling contest/selama kontes balap sepeda stay not AD',
        () {
      for (final t in [
        'English - AD is during the cycling contest unavailable',
        'English - AD is before starting the cycling contest unavailable',
        'English - AD is after finishing the cycling contest unavailable',
        'English - AD is with a cycling bicycle unavailable',
        'English - AD is during a cycling competition unavailable',
        'English - AD is before the opening cycling contest unavailable',
        'English - AD is after the opening cycling contest unavailable',
        'English - AD is with a cycling bicycle bag unavailable',
        'English - AD is during cycling training unavailable',
        'English - AD is before the cycling warm-up unavailable',
        'English - AD is after the cycling warm-up unavailable',
        'English - AD is with a cycling kit bag unavailable',
        'English - AD is during the cycling final contest unavailable',
        'English - AD is before the final cycling contest unavailable',
        'English - AD is after the final cycling contest unavailable',
        'English - AD is with a cycling jersey unavailable',
        'English - AD is during cycling season unavailable',
        'English - AD is before checking the cycling track unavailable',
        'English - AD is after checking the cycling track unavailable',
        'English - AD is with a cycling jacket unavailable',
        'English - AD is during a night cycling contest unavailable',
        'English - AD is before stepping onto the cycling track unavailable',
        'English - AD is after stepping off the cycling track unavailable',
        'English - AD is with a cycling medal unavailable',
        'English - deskripsi audio selama kontes balap sepeda tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes balap sepeda tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes balap sepeda tidak tersedia',
        'English - deskripsi audio dengan sepeda balap sepeda tidak tersedia',
        'English - deskripsi audio selama kompetisi balap sepeda tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka balap sepeda tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka balap sepeda tidak tersedia',
        'English - deskripsi audio dengan tas sepeda balap sepeda tidak tersedia',
        'English - deskripsi audio selama latihan balap sepeda tidak tersedia',
        'English - deskripsi audio sebelum pemanasan balap sepeda tidak tersedia',
        'English - deskripsi audio setelah pemanasan balap sepeda tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan balap sepeda tidak tersedia',
        'English - deskripsi audio selama kontes final balap sepeda tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir balap sepeda tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir balap sepeda tidak tersedia',
        'English - deskripsi audio dengan seragam balap sepeda tidak tersedia',
        'English - deskripsi audio selama musim balap sepeda tidak tersedia',
        'English - deskripsi audio sebelum memeriksa lintasan balap sepeda tidak tersedia',
        'English - deskripsi audio setelah memeriksa lintasan balap sepeda tidak tersedia',
        'English - deskripsi audio dengan jaket balap sepeda tidak tersedia',
        'English - deskripsi audio selama kontes balap sepeda malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lintasan balap sepeda tidak tersedia',
        'English - deskripsi audio setelah turun dari lintasan balap sepeda tidak tersedia',
        'English - deskripsi audio dengan medali balap sepeda tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the cycling contest removed',
        'Audio Description during the cycling contest available',
        'Deskripsi audio selama kontes balap sepeda tersedia',
        '[AD] (commentary selama kontes balap sepeda removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the cycling contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the weightlifting contest unavailable',
        'English - deskripsi audio selama kontes angkat besi tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
