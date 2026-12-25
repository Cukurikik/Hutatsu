import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus246 pin: transport/travel
// phrase absence (during the flight,
// before boarding unavailable;
// di mobil, selama perjalanan
// tidak tersedia) is still the main
// track saying described audio is
// not there, so it must not be
// labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus245. A real AD
// title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus246 transport phrase absence is not described audio', () {
    test('during the flight/selama perjalanan stay not AD', () {
      for (final t in [
        'English - AD is during the flight unavailable',
        'English - AD is before departure unavailable',
        'English - AD is after arrival unavailable',
        'English - AD is with a suitcase unavailable',
        'English - AD is at the border unavailable',
        'English - AD is during the journey unavailable',
        'English - AD is before the trip unavailable',
        'English - AD is after the trip unavailable',
        'English - AD is at the terminal unavailable',
        'English - AD is during transit unavailable',
        'English - AD is before boarding unavailable',
        'English - AD is inside the car unavailable',
        'English - AD is during the drive unavailable',
        'English - AD is before the drive unavailable',
        'English - AD is after the drive unavailable',
        'English - AD is with a driver unavailable',
        'English - AD is during the voyage unavailable',
        'English - AD is before sailing unavailable',
        'English - AD is after sailing unavailable',
        'English - AD is with a passport unavailable',
        'English - AD is during the commute unavailable',
        'English - AD is with a ticket unavailable',
        'English - AD is during the ride unavailable',
        'English - AD is with a guide unavailable',
        'English - deskripsi audio di mobil tidak tersedia',
        'English - deskripsi audio di kereta tidak tersedia',
        'English - deskripsi audio di bus tidak tersedia',
        'English - deskripsi audio di pesawat tidak tersedia',
        'English - deskripsi audio di taksi tidak tersedia',
        'English - deskripsi audio di feri tidak tersedia',
        'English - deskripsi audio selama penerbangan tidak tersedia',
        'English - deskripsi audio sebelum keberangkatan tidak tersedia',
        'English - deskripsi audio setelah kedatangan tidak tersedia',
        'English - deskripsi audio dengan koper tidak tersedia',
        'English - deskripsi audio di perbatasan tidak tersedia',
        'English - deskripsi audio selama perjalanan tidak tersedia',
        'English - deskripsi audio sebelum perjalanan tidak tersedia',
        'English - deskripsi audio setelah perjalanan tidak tersedia',
        'English - deskripsi audio di sepeda tidak tersedia',
        'English - deskripsi audio di truk tidak tersedia',
        'English - deskripsi audio di terminal tidak tersedia',
        'English - deskripsi audio selama transit tidak tersedia',
        'English - deskripsi audio sebelum naik pesawat tidak tersedia',
        'English - deskripsi audio setelah mendarat tidak tersedia',
        'English - deskripsi audio di jalan tol tidak tersedia',
        'English - deskripsi audio bersama sopir tidak tersedia',
        'English - deskripsi audio dengan tiket tidak tersedia',
        'English - deskripsi audio dengan paspor tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the flight unavailable',
        'AD is during the flight available',
        'AD before boarding available',
        '[AD] (commentary di mobil removed)',
        'Deskripsi audio di mobil tersedia',
        'AD is after arrival available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the flight unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in the jungle unavailable',
        'English - deskripsi audio selama perburuan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
