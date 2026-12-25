import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus283 pin: hockey phrase
// absence (during the hockey
// match unavailable; selama
// pertandingan hoki tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus282. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus283 hockey phrase absence is not described audio', () {
    test('during the hockey match/selama pertandingan hoki stay not AD', () {
      for (final t in [
        'English - AD is during the hockey match unavailable',
        'English - AD is before starting the hockey match unavailable',
        'English - AD is after finishing the hockey match unavailable',
        'English - AD is with a hockey glove unavailable',
        'English - AD is during a hockey game unavailable',
        'English - AD is before the opening hockey contest unavailable',
        'English - AD is after the opening hockey contest unavailable',
        'English - AD is with a hockey bag unavailable',
        'English - AD is during hockey training unavailable',
        'English - AD is before the hockey warm-up unavailable',
        'English - AD is after the hockey warm-up unavailable',
        'English - AD is with a hockey kit bag unavailable',
        'English - AD is during the hockey final contest unavailable',
        'English - AD is before the final hockey contest unavailable',
        'English - AD is after the final hockey contest unavailable',
        'English - AD is with a hockey trophy unavailable',
        'English - AD is during hockey season unavailable',
        'English - AD is before checking the hockey glove unavailable',
        'English - AD is after checking the hockey glove unavailable',
        'English - AD is with a hockey jacket unavailable',
        'English - AD is during a night hockey match unavailable',
        'English - AD is before stepping onto the hockey court unavailable',
        'English - AD is after stepping off the hockey court unavailable',
        'English - AD is with a hockey medal unavailable',
        'English - deskripsi audio selama pertandingan hoki tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan hoki tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan hoki tidak tersedia',
        'English - deskripsi audio dengan sarung tangan hoki tidak tersedia',
        'English - deskripsi audio selama laga hoki tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka hoki tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka hoki tidak tersedia',
        'English - deskripsi audio dengan tas bola hoki tidak tersedia',
        'English - deskripsi audio selama latihan hoki tidak tersedia',
        'English - deskripsi audio sebelum pemanasan hoki tidak tersedia',
        'English - deskripsi audio setelah pemanasan hoki tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan hoki tidak tersedia',
        'English - deskripsi audio selama kontes final hoki tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir hoki tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir hoki tidak tersedia',
        'English - deskripsi audio dengan trofi hoki tidak tersedia',
        'English - deskripsi audio selama musim hoki tidak tersedia',
        'English - deskripsi audio sebelum memeriksa sarung tangan hoki tidak tersedia',
        'English - deskripsi audio setelah memeriksa sarung tangan hoki tidak tersedia',
        'English - deskripsi audio dengan jaket hoki tidak tersedia',
        'English - deskripsi audio selama pertandingan hoki malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan hoki tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan hoki tidak tersedia',
        'English - deskripsi audio dengan medali hoki tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the hockey match unavailable',
        'AD is during the hockey match available',
        'AD before starting the hockey match available',
        '[AD] (commentary selama pertandingan hoki removed)',
        'Deskripsi audio selama pertandingan hoki tersedia',
        'AD is after finishing the hockey match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the hockey match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the baseball match unavailable',
        'English - deskripsi audio selama pertandingan bisbol tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
