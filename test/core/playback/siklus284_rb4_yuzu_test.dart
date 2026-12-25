import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus284 pin: rugby phrase
// absence (during the rugby
// match unavailable; selama
// pertandingan rugbi tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus283. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus284 rugby phrase absence is not described audio', () {
    test('during the rugby match/selama pertandingan rugbi stay not AD', () {
      for (final t in [
        'English - AD is during the rugby match unavailable',
        'English - AD is before starting the rugby match unavailable',
        'English - AD is after finishing the rugby match unavailable',
        'English - AD is with a rugby ball unavailable',
        'English - AD is during a rugby game unavailable',
        'English - AD is before the opening rugby contest unavailable',
        'English - AD is after the opening rugby contest unavailable',
        'English - AD is with a rugby bag unavailable',
        'English - AD is during rugby training unavailable',
        'English - AD is before the rugby warm-up unavailable',
        'English - AD is after the rugby warm-up unavailable',
        'English - AD is with a rugby kit bag unavailable',
        'English - AD is during the rugby final contest unavailable',
        'English - AD is before the final rugby contest unavailable',
        'English - AD is after the final rugby contest unavailable',
        'English - AD is with a rugby trophy unavailable',
        'English - AD is during rugby season unavailable',
        'English - AD is before checking the rugby ball unavailable',
        'English - AD is after checking the rugby ball unavailable',
        'English - AD is with a rugby jacket unavailable',
        'English - AD is during a night rugby match unavailable',
        'English - AD is before stepping onto the rugby pitch unavailable',
        'English - AD is after stepping off the rugby pitch unavailable',
        'English - AD is with a rugby medal unavailable',
        'English - deskripsi audio selama pertandingan rugbi tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan rugbi tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan rugbi tidak tersedia',
        'English - deskripsi audio dengan bola rugbi tidak tersedia',
        'English - deskripsi audio selama laga rugbi tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka rugbi tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka rugbi tidak tersedia',
        'English - deskripsi audio dengan tas bola rugbi tidak tersedia',
        'English - deskripsi audio selama latihan rugbi tidak tersedia',
        'English - deskripsi audio sebelum pemanasan rugbi tidak tersedia',
        'English - deskripsi audio setelah pemanasan rugbi tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan rugbi tidak tersedia',
        'English - deskripsi audio selama kontes final rugbi tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir rugbi tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir rugbi tidak tersedia',
        'English - deskripsi audio dengan trofi rugbi tidak tersedia',
        'English - deskripsi audio selama musim rugbi tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bola rugbi tidak tersedia',
        'English - deskripsi audio setelah memeriksa bola rugbi tidak tersedia',
        'English - deskripsi audio dengan jaket rugbi tidak tersedia',
        'English - deskripsi audio selama pertandingan rugbi malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan rugbi tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan rugbi tidak tersedia',
        'English - deskripsi audio dengan medali rugbi tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the rugby match unavailable',
        'AD is during the rugby match available',
        'AD before starting the rugby match available',
        '[AD] (commentary selama pertandingan rugbi removed)',
        'Deskripsi audio selama pertandingan rugbi tersedia',
        'AD is after finishing the rugby match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the rugby match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the hockey match unavailable',
        'English - deskripsi audio selama pertandingan hoki tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
