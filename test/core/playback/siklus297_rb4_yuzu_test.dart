import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus297 pin: roller hockey /
// hoki roller phrase absence
// (during the roller hockey match
// unavailable; selama
// pertandingan hoki roller
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD. Residual
// of siklus296. Commentary
// absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus297 roller hockey phrase absence is not described audio', () {
    test('during the roller hockey match/selama pertandingan hoki roller stay not AD',
        () {
      for (final t in [
        'English - AD is during the roller hockey match unavailable',
        'English - AD is before starting the roller hockey match unavailable',
        'English - AD is after finishing the roller hockey match unavailable',
        'English - AD is with a roller hockey stick unavailable',
        'English - AD is during a roller hockey game unavailable',
        'English - AD is before the opening roller hockey contest unavailable',
        'English - AD is after the opening roller hockey contest unavailable',
        'English - AD is with a roller hockey stick bag unavailable',
        'English - AD is during roller hockey training unavailable',
        'English - AD is before the roller hockey warm-up unavailable',
        'English - AD is after the roller hockey warm-up unavailable',
        'English - AD is with a roller hockey kit bag unavailable',
        'English - AD is during the roller hockey final contest unavailable',
        'English - AD is before the final roller hockey contest unavailable',
        'English - AD is after the final roller hockey contest unavailable',
        'English - AD is with a roller hockey jersey unavailable',
        'English - AD is during roller hockey season unavailable',
        'English - AD is before checking the roller hockey stick unavailable',
        'English - AD is after checking the roller hockey stick unavailable',
        'English - AD is with a roller hockey jacket unavailable',
        'English - AD is during a night roller hockey match unavailable',
        'English - AD is before stepping onto the roller hockey rink unavailable',
        'English - AD is after stepping off the roller hockey rink unavailable',
        'English - AD is with a roller hockey medal unavailable',
        'English - deskripsi audio selama pertandingan hoki roller tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan hoki roller tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan hoki roller tidak tersedia',
        'English - deskripsi audio dengan stik hoki roller tidak tersedia',
        'English - deskripsi audio selama laga hoki roller tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka hoki roller tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka hoki roller tidak tersedia',
        'English - deskripsi audio dengan tas stik hoki roller tidak tersedia',
        'English - deskripsi audio selama latihan hoki roller tidak tersedia',
        'English - deskripsi audio sebelum pemanasan hoki roller tidak tersedia',
        'English - deskripsi audio setelah pemanasan hoki roller tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan hoki roller tidak tersedia',
        'English - deskripsi audio selama kontes final hoki roller tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir hoki roller tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir hoki roller tidak tersedia',
        'English - deskripsi audio dengan seragam hoki roller tidak tersedia',
        'English - deskripsi audio selama musim hoki roller tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik hoki roller tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik hoki roller tidak tersedia',
        'English - deskripsi audio dengan jaket hoki roller tidak tersedia',
        'English - deskripsi audio selama pertandingan hoki roller malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke gelanggang hoki roller tidak tersedia',
        'English - deskripsi audio setelah turun dari gelanggang hoki roller tidak tersedia',
        'English - deskripsi audio dengan medali hoki roller tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the roller hockey match removed',
        'Audio Description during the roller hockey match available',
        'Deskripsi audio selama pertandingan hoki roller tersedia',
        '[AD] (commentary selama pertandingan hoki roller removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the roller hockey match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the field hockey match unavailable',
        'English - deskripsi audio selama pertandingan hoki lapangan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
