import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus295 pin: ice hockey /
// hoki es phrase absence
// (during the ice hockey match
// unavailable; selama
// pertandingan hoki es tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus294. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus295 ice hockey phrase absence is not described audio', () {
    test('during the ice hockey match/selama pertandingan hoki es stay not AD',
        () {
      for (final t in [
        'English - AD is during the ice hockey match unavailable',
        'English - AD is before starting the ice hockey match unavailable',
        'English - AD is after finishing the ice hockey match unavailable',
        'English - AD is with an ice hockey puck unavailable',
        'English - AD is during an ice hockey game unavailable',
        'English - AD is before the opening ice hockey contest unavailable',
        'English - AD is after the opening ice hockey contest unavailable',
        'English - AD is with an ice hockey skate bag unavailable',
        'English - AD is during ice hockey training unavailable',
        'English - AD is before the ice hockey warm-up unavailable',
        'English - AD is after the ice hockey warm-up unavailable',
        'English - AD is with an ice hockey kit bag unavailable',
        'English - AD is during the ice hockey final contest unavailable',
        'English - AD is before the final ice hockey contest unavailable',
        'English - AD is after the final ice hockey contest unavailable',
        'English - AD is with an ice hockey jersey unavailable',
        'English - AD is during ice hockey season unavailable',
        'English - AD is before checking the ice hockey puck unavailable',
        'English - AD is after checking the ice hockey puck unavailable',
        'English - AD is with an ice hockey jacket unavailable',
        'English - AD is during a night ice hockey match unavailable',
        'English - AD is before stepping onto the ice hockey rink unavailable',
        'English - AD is after stepping off the ice hockey rink unavailable',
        'English - AD is with an ice hockey medal unavailable',
        'English - deskripsi audio selama pertandingan hoki es tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan hoki es tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan hoki es tidak tersedia',
        'English - deskripsi audio dengan keping hoki es tidak tersedia',
        'English - deskripsi audio selama laga hoki es tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka hoki es tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka hoki es tidak tersedia',
        'English - deskripsi audio dengan tas sepatu hoki es tidak tersedia',
        'English - deskripsi audio selama latihan hoki es tidak tersedia',
        'English - deskripsi audio sebelum pemanasan hoki es tidak tersedia',
        'English - deskripsi audio setelah pemanasan hoki es tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan hoki es tidak tersedia',
        'English - deskripsi audio selama kontes final hoki es tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir hoki es tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir hoki es tidak tersedia',
        'English - deskripsi audio dengan stik hoki es tidak tersedia',
        'English - deskripsi audio selama musim hoki es tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik hoki es tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik hoki es tidak tersedia',
        'English - deskripsi audio dengan jaket hoki es tidak tersedia',
        'English - deskripsi audio selama pertandingan hoki es malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke gelanggang hoki es tidak tersedia',
        'English - deskripsi audio setelah turun dari gelanggang hoki es tidak tersedia',
        'English - deskripsi audio dengan medali hoki es tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the ice hockey match removed',
        'Audio Description during the ice hockey match available',
        'Deskripsi audio selama pertandingan hoki es tersedia',
        '[AD] (commentary selama pertandingan hoki es removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the ice hockey match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the soccer match unavailable',
        'English - deskripsi audio selama pertandingan pencak silat tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
