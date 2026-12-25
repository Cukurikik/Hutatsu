import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus300 pin: bandy phrase
// absence (during the bandy
// match unavailable; selama
// pertandingan bandy tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus299. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus300 bandy phrase absence is not described audio', () {
    test('during the bandy match/selama pertandingan bandy stay not AD',
        () {
      for (final t in [
        'English - AD is during the bandy match unavailable',
        'English - AD is before starting the bandy match unavailable',
        'English - AD is after finishing the bandy match unavailable',
        'English - AD is with a bandy stick unavailable',
        'English - AD is during a bandy game unavailable',
        'English - AD is before the opening bandy contest unavailable',
        'English - AD is after the opening bandy contest unavailable',
        'English - AD is with a bandy stick bag unavailable',
        'English - AD is during bandy training unavailable',
        'English - AD is before the bandy warm-up unavailable',
        'English - AD is after the bandy warm-up unavailable',
        'English - AD is with a bandy kit bag unavailable',
        'English - AD is during the bandy final contest unavailable',
        'English - AD is before the final bandy contest unavailable',
        'English - AD is after the final bandy contest unavailable',
        'English - AD is with a bandy jersey unavailable',
        'English - AD is during bandy season unavailable',
        'English - AD is before checking the bandy stick unavailable',
        'English - AD is after checking the bandy stick unavailable',
        'English - AD is with a bandy jacket unavailable',
        'English - AD is during a night bandy match unavailable',
        'English - AD is before stepping onto the bandy rink unavailable',
        'English - AD is after stepping off the bandy rink unavailable',
        'English - AD is with a bandy medal unavailable',
        'English - deskripsi audio selama pertandingan bandy tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan bandy tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan bandy tidak tersedia',
        'English - deskripsi audio dengan stik bandy tidak tersedia',
        'English - deskripsi audio selama laga bandy tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bandy tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bandy tidak tersedia',
        'English - deskripsi audio dengan tas stik bandy tidak tersedia',
        'English - deskripsi audio selama latihan bandy tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bandy tidak tersedia',
        'English - deskripsi audio setelah pemanasan bandy tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bandy tidak tersedia',
        'English - deskripsi audio selama kontes final bandy tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bandy tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bandy tidak tersedia',
        'English - deskripsi audio dengan seragam bandy tidak tersedia',
        'English - deskripsi audio selama musim bandy tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik bandy tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik bandy tidak tersedia',
        'English - deskripsi audio dengan jaket bandy tidak tersedia',
        'English - deskripsi audio selama pertandingan bandy malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke gelanggang bandy tidak tersedia',
        'English - deskripsi audio setelah turun dari gelanggang bandy tidak tersedia',
        'English - deskripsi audio dengan medali bandy tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the bandy match removed',
        'Audio Description during the bandy match available',
        'Deskripsi audio selama pertandingan bandy tersedia',
        '[AD] (commentary selama pertandingan bandy removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the bandy match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the floorball match unavailable',
        'English - deskripsi audio selama pertandingan floorball tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
