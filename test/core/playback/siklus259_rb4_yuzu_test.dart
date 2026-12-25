import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus259 pin: surfing phrase
// absence (during surfing, before
// surfing the wave unavailable;
// selama berselancar, sebelum
// menaiki ombak tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD,
// or label/pick/restore can swap
// it with a real AD track.
// Residual of siklus258. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus259 surfing phrase absence is not described audio', () {
    test('during surfing/selama berselancar stay not AD', () {
      for (final t in [
        'English - AD is during surfing unavailable',
        'English - AD is before surfing the wave unavailable',
        'English - AD is after surfing the wave unavailable',
        'English - AD is with a surfboard unavailable',
        'English - AD is during a surfing trip unavailable',
        'English - AD is before paddling out unavailable',
        'English - AD is after paddling out unavailable',
        'English - AD is with a wetsuit unavailable',
        'English - AD is during the swell unavailable',
        'English - AD is before reaching the break unavailable',
        'English - AD is after reaching the break unavailable',
        'English - AD is with a leash unavailable',
        'English - AD is during a barrel session unavailable',
        'English - AD is before waxing the board unavailable',
        'English - AD is after waxing the board unavailable',
        'English - AD is with a surf pass unavailable',
        'English - AD is during surf season unavailable',
        'English - AD is before checking the fins unavailable',
        'English - AD is after checking the fins unavailable',
        'English - AD is with surf gloves unavailable',
        'English - AD is during night surfing unavailable',
        'English - AD is before taking the boat unavailable',
        'English - AD is after taking the boat unavailable',
        'English - AD is with a tide chart unavailable',
        'English - deskripsi audio selama berselancar tidak tersedia',
        'English - deskripsi audio sebelum menaiki ombak tidak tersedia',
        'English - deskripsi audio setelah menaiki ombak tidak tersedia',
        'English - deskripsi audio dengan papan selancar tidak tersedia',
        'English - deskripsi audio selama perjalanan selancar tidak tersedia',
        'English - deskripsi audio sebelum mendayung keluar tidak tersedia',
        'English - deskripsi audio setelah mendayung keluar tidak tersedia',
        'English - deskripsi audio dengan pakaian selam tidak tersedia',
        'English - deskripsi audio selama ombak besar tidak tersedia',
        'English - deskripsi audio sebelum mencapai titik pecah tidak tersedia',
        'English - deskripsi audio setelah mencapai titik pecah tidak tersedia',
        'English - deskripsi audio dengan tali papan tidak tersedia',
        'English - deskripsi audio selama sesi tabung ombak tidak tersedia',
        'English - deskripsi audio sebelum melilin papan tidak tersedia',
        'English - deskripsi audio setelah melilin papan tidak tersedia',
        'English - deskripsi audio dengan kartu selancar tidak tersedia',
        'English - deskripsi audio selama musim selancar tidak tersedia',
        'English - deskripsi audio sebelum memeriksa sirip papan tidak tersedia',
        'English - deskripsi audio setelah memeriksa sirip papan tidak tersedia',
        'English - deskripsi audio dengan sarung tangan selancar tidak tersedia',
        'English - deskripsi audio selama selancar malam tidak tersedia',
        'English - deskripsi audio sebelum menaiki perahu tidak tersedia',
        'English - deskripsi audio setelah menaiki perahu tidak tersedia',
        'English - deskripsi audio dengan peta pasang surut tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during surfing unavailable',
        'AD is during surfing available',
        'AD before surfing the wave available',
        '[AD] (commentary selama berselancar removed)',
        'Deskripsi audio selama berselancar tersedia',
        'AD is after surfing the wave available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during surfing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during skiing unavailable',
        'English - deskripsi audio selama bermain ski tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
