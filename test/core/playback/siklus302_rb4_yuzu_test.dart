import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus302 pin: rowing phrase
// absence (during the rowing
// regatta unavailable; selama
// regata dayung tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus301.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus302 rowing phrase absence is not described audio', () {
    test('during the rowing regatta/selama regata dayung stay not AD', () {
      for (final t in [
        'English - AD is during the rowing regatta unavailable',
        'English - AD is before starting the rowing regatta unavailable',
        'English - AD is after finishing the rowing regatta unavailable',
        'English - AD is with a rowing oar unavailable',
        'English - AD is during a rowing race unavailable',
        'English - AD is before the opening rowing contest unavailable',
        'English - AD is after the opening rowing contest unavailable',
        'English - AD is with a rowing oar bag unavailable',
        'English - AD is during rowing training unavailable',
        'English - AD is before the rowing warm-up unavailable',
        'English - AD is after the rowing warm-up unavailable',
        'English - AD is with a rowing kit bag unavailable',
        'English - AD is during the rowing final contest unavailable',
        'English - AD is before the final rowing contest unavailable',
        'English - AD is after the final rowing contest unavailable',
        'English - AD is with a rowing jersey unavailable',
        'English - AD is during rowing season unavailable',
        'English - AD is before checking the rowing boat unavailable',
        'English - AD is after checking the rowing boat unavailable',
        'English - AD is with a rowing jacket unavailable',
        'English - AD is during a night rowing regatta unavailable',
        'English - AD is before stepping onto the rowing dock unavailable',
        'English - AD is after stepping off the rowing dock unavailable',
        'English - AD is with a rowing medal unavailable',
        'English - deskripsi audio selama regata dayung tidak tersedia',
        'English - deskripsi audio sebelum memulai regata dayung tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan regata dayung tidak tersedia',
        'English - deskripsi audio dengan dayung perahu tidak tersedia',
        'English - deskripsi audio selama lomba dayung tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka dayung tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka dayung tidak tersedia',
        'English - deskripsi audio dengan tas dayung perahu tidak tersedia',
        'English - deskripsi audio selama latihan dayung tidak tersedia',
        'English - deskripsi audio sebelum pemanasan dayung tidak tersedia',
        'English - deskripsi audio setelah pemanasan dayung tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan dayung tidak tersedia',
        'English - deskripsi audio selama kontes final dayung tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir dayung tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir dayung tidak tersedia',
        'English - deskripsi audio dengan seragam dayung tidak tersedia',
        'English - deskripsi audio selama musim dayung tidak tersedia',
        'English - deskripsi audio sebelum memeriksa perahu dayung tidak tersedia',
        'English - deskripsi audio setelah memeriksa perahu dayung tidak tersedia',
        'English - deskripsi audio dengan jaket dayung tidak tersedia',
        'English - deskripsi audio selama regata dayung malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke dermaga dayung tidak tersedia',
        'English - deskripsi audio setelah turun dari dermaga dayung tidak tersedia',
        'English - deskripsi audio dengan medali dayung tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the rowing regatta removed',
        'Audio Description during the rowing regatta available',
        'Deskripsi audio selama regata dayung tersedia',
        '[AD] (commentary selama regata dayung removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the rowing regatta unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the american football match unavailable',
        'English - deskripsi audio selama pertandingan sepak bola amerika tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
