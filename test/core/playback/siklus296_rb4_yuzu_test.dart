import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus296 pin: field hockey /
// hoki lapangan phrase absence
// (during the field hockey match
// unavailable; selama
// pertandingan hoki lapangan
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD. Residual
// of siklus295. Commentary
// absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus296 field hockey phrase absence is not described audio', () {
    test('during the field hockey match/selama pertandingan hoki lapangan stay not AD',
        () {
      for (final t in [
        'English - AD is during the field hockey match unavailable',
        'English - AD is before starting the field hockey match unavailable',
        'English - AD is after finishing the field hockey match unavailable',
        'English - AD is with a field hockey stick unavailable',
        'English - AD is during a field hockey game unavailable',
        'English - AD is before the opening field hockey contest unavailable',
        'English - AD is after the opening field hockey contest unavailable',
        'English - AD is with a field hockey stick bag unavailable',
        'English - AD is during field hockey training unavailable',
        'English - AD is before the field hockey warm-up unavailable',
        'English - AD is after the field hockey warm-up unavailable',
        'English - AD is with a field hockey kit bag unavailable',
        'English - AD is during the field hockey final contest unavailable',
        'English - AD is before the final field hockey contest unavailable',
        'English - AD is after the final field hockey contest unavailable',
        'English - AD is with a field hockey jersey unavailable',
        'English - AD is during field hockey season unavailable',
        'English - AD is before checking the field hockey stick unavailable',
        'English - AD is after checking the field hockey stick unavailable',
        'English - AD is with a field hockey jacket unavailable',
        'English - AD is during a night field hockey match unavailable',
        'English - AD is before stepping onto the field hockey pitch unavailable',
        'English - AD is after stepping off the field hockey pitch unavailable',
        'English - AD is with a field hockey medal unavailable',
        'English - deskripsi audio selama pertandingan hoki lapangan tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan stik hoki lapangan tidak tersedia',
        'English - deskripsi audio selama laga hoki lapangan tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan tas stik hoki lapangan tidak tersedia',
        'English - deskripsi audio selama latihan hoki lapangan tidak tersedia',
        'English - deskripsi audio sebelum pemanasan hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah pemanasan hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan hoki lapangan tidak tersedia',
        'English - deskripsi audio selama kontes final hoki lapangan tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan seragam hoki lapangan tidak tersedia',
        'English - deskripsi audio selama musim hoki lapangan tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan jaket hoki lapangan tidak tersedia',
        'English - deskripsi audio selama pertandingan hoki lapangan malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan hoki lapangan tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan hoki lapangan tidak tersedia',
        'English - deskripsi audio dengan medali hoki lapangan tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the field hockey match removed',
        'Audio Description during the field hockey match available',
        'Deskripsi audio selama pertandingan hoki lapangan tersedia',
        '[AD] (commentary selama pertandingan hoki lapangan removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the field hockey match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the ice hockey match unavailable',
        'English - deskripsi audio selama pertandingan hoki es tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
