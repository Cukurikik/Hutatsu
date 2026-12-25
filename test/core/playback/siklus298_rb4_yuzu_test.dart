import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus298 pin: inline hockey /
// hoki inline phrase absence
// (during the inline hockey match
// unavailable; selama
// pertandingan hoki inline
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD. Residual
// of siklus297. Commentary
// absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus298 inline hockey phrase absence is not described audio', () {
    test('during the inline hockey match/selama pertandingan hoki inline stay not AD',
        () {
      for (final t in [
        'English - AD is during the inline hockey match unavailable',
        'English - AD is before starting the inline hockey match unavailable',
        'English - AD is after finishing the inline hockey match unavailable',
        'English - AD is with an inline hockey stick unavailable',
        'English - AD is during an inline hockey game unavailable',
        'English - AD is before the opening inline hockey contest unavailable',
        'English - AD is after the opening inline hockey contest unavailable',
        'English - AD is with an inline hockey stick bag unavailable',
        'English - AD is during inline hockey training unavailable',
        'English - AD is before the inline hockey warm-up unavailable',
        'English - AD is after the inline hockey warm-up unavailable',
        'English - AD is with an inline hockey kit bag unavailable',
        'English - AD is during the inline hockey final contest unavailable',
        'English - AD is before the final inline hockey contest unavailable',
        'English - AD is after the final inline hockey contest unavailable',
        'English - AD is with an inline hockey jersey unavailable',
        'English - AD is during inline hockey season unavailable',
        'English - AD is before checking the inline hockey stick unavailable',
        'English - AD is after checking the inline hockey stick unavailable',
        'English - AD is with an inline hockey jacket unavailable',
        'English - AD is during a night inline hockey match unavailable',
        'English - AD is before stepping onto the inline hockey rink unavailable',
        'English - AD is after stepping off the inline hockey rink unavailable',
        'English - AD is with an inline hockey medal unavailable',
        'English - deskripsi audio selama pertandingan hoki inline tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan hoki inline tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan hoki inline tidak tersedia',
        'English - deskripsi audio dengan stik hoki inline tidak tersedia',
        'English - deskripsi audio selama laga hoki inline tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka hoki inline tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka hoki inline tidak tersedia',
        'English - deskripsi audio dengan tas stik hoki inline tidak tersedia',
        'English - deskripsi audio selama latihan hoki inline tidak tersedia',
        'English - deskripsi audio sebelum pemanasan hoki inline tidak tersedia',
        'English - deskripsi audio setelah pemanasan hoki inline tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan hoki inline tidak tersedia',
        'English - deskripsi audio selama kontes final hoki inline tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir hoki inline tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir hoki inline tidak tersedia',
        'English - deskripsi audio dengan seragam hoki inline tidak tersedia',
        'English - deskripsi audio selama musim hoki inline tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik hoki inline tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik hoki inline tidak tersedia',
        'English - deskripsi audio dengan jaket hoki inline tidak tersedia',
        'English - deskripsi audio selama pertandingan hoki inline malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke gelanggang hoki inline tidak tersedia',
        'English - deskripsi audio setelah turun dari gelanggang hoki inline tidak tersedia',
        'English - deskripsi audio dengan medali hoki inline tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the inline hockey match removed',
        'Audio Description during the inline hockey match available',
        'Deskripsi audio selama pertandingan hoki inline tersedia',
        '[AD] (commentary selama pertandingan hoki inline removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the inline hockey match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the roller hockey match unavailable',
        'English - deskripsi audio selama pertandingan hoki roller tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
