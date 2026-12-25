import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus285 pin: cricket phrase
// absence (during the cricket
// match unavailable; selama
// pertandingan kriket tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus284. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus285 cricket phrase absence is not described audio', () {
    test('during the cricket match/selama pertandingan kriket stay not AD', () {
      for (final t in [
        'English - AD is during the cricket match unavailable',
        'English - AD is before starting the cricket match unavailable',
        'English - AD is after finishing the cricket match unavailable',
        'English - AD is with a cricket ball unavailable',
        'English - AD is during a cricket game unavailable',
        'English - AD is before the opening cricket contest unavailable',
        'English - AD is after the opening cricket contest unavailable',
        'English - AD is with a cricket bag unavailable',
        'English - AD is during cricket training unavailable',
        'English - AD is before the cricket warm-up unavailable',
        'English - AD is after the cricket warm-up unavailable',
        'English - AD is with a cricket kit bag unavailable',
        'English - AD is during the cricket final contest unavailable',
        'English - AD is before the final cricket contest unavailable',
        'English - AD is after the final cricket contest unavailable',
        'English - AD is with a cricket trophy unavailable',
        'English - AD is during cricket season unavailable',
        'English - AD is before checking the cricket ball unavailable',
        'English - AD is after checking the cricket ball unavailable',
        'English - AD is with a cricket jacket unavailable',
        'English - AD is during a night cricket match unavailable',
        'English - AD is before stepping onto the cricket pitch unavailable',
        'English - AD is after stepping off the cricket pitch unavailable',
        'English - AD is with a cricket medal unavailable',
        'English - deskripsi audio selama pertandingan kriket tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan kriket tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan kriket tidak tersedia',
        'English - deskripsi audio dengan bola kriket tidak tersedia',
        'English - deskripsi audio selama laga kriket tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka kriket tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka kriket tidak tersedia',
        'English - deskripsi audio dengan tas bola kriket tidak tersedia',
        'English - deskripsi audio selama latihan kriket tidak tersedia',
        'English - deskripsi audio sebelum pemanasan kriket tidak tersedia',
        'English - deskripsi audio setelah pemanasan kriket tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan kriket tidak tersedia',
        'English - deskripsi audio selama kontes final kriket tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir kriket tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir kriket tidak tersedia',
        'English - deskripsi audio dengan trofi kriket tidak tersedia',
        'English - deskripsi audio selama musim kriket tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bola kriket tidak tersedia',
        'English - deskripsi audio setelah memeriksa bola kriket tidak tersedia',
        'English - deskripsi audio dengan jaket kriket tidak tersedia',
        'English - deskripsi audio selama pertandingan kriket malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan kriket tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan kriket tidak tersedia',
        'English - deskripsi audio dengan medali kriket tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the cricket match unavailable',
        'AD is during the cricket match available',
        'AD before starting the cricket match available',
        '[AD] (commentary selama pertandingan kriket removed)',
        'Deskripsi audio selama pertandingan kriket tersedia',
        'AD is after finishing the cricket match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the cricket match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the rugby match unavailable',
        'English - deskripsi audio selama pertandingan rugbi tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
