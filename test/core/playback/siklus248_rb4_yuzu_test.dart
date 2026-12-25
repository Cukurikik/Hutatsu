import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus248 pin: celebration/
// ceremony phrase absence
// (during the wedding, before
// the ceremony unavailable;
// selama pernikahan, sebelum
// upacara tidak tersedia) is
// still the main track saying
// described audio is not there,
// so it must not be labelled AD,
// or label/pick/restore can swap
// it with a real AD track.
// Residual of siklus247. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus248 celebration phrase absence is not described audio', () {
    test('during the wedding/selama pernikahan stay not AD', () {
      for (final t in [
        'English - AD is during the wedding unavailable',
        'English - AD is before the ceremony unavailable',
        'English - AD is after the ceremony unavailable',
        'English - AD is with a cake unavailable',
        'English - AD is during the festival unavailable',
        'English - AD is before the parade unavailable',
        'English - AD is after the parade unavailable',
        'English - AD is with fireworks unavailable',
        'English - AD is during the celebration unavailable',
        'English - AD is before the birthday unavailable',
        'English - AD is after the birthday unavailable',
        'English - AD is with a gift unavailable',
        'English - AD is during the holiday unavailable',
        'English - AD is before the feast unavailable',
        'English - AD is after the feast unavailable',
        'English - AD is with a toast unavailable',
        'English - AD is during the anniversary unavailable',
        'English - AD is before the reception unavailable',
        'English - AD is after the reception unavailable',
        'English - AD is with confetti unavailable',
        'English - AD is during the carnival unavailable',
        'English - AD is before the fireworks unavailable',
        'English - AD is after the fireworks unavailable',
        'English - AD is with a balloon unavailable',
        'English - deskripsi audio selama pernikahan tidak tersedia',
        'English - deskripsi audio sebelum upacara tidak tersedia',
        'English - deskripsi audio setelah upacara tidak tersedia',
        'English - deskripsi audio dengan kue tidak tersedia',
        'English - deskripsi audio selama festival tidak tersedia',
        'English - deskripsi audio sebelum pawai tidak tersedia',
        'English - deskripsi audio setelah pawai tidak tersedia',
        'English - deskripsi audio dengan kembang api tidak tersedia',
        'English - deskripsi audio selama perayaan tidak tersedia',
        'English - deskripsi audio sebelum ulang tahun tidak tersedia',
        'English - deskripsi audio setelah ulang tahun tidak tersedia',
        'English - deskripsi audio dengan hadiah tidak tersedia',
        'English - deskripsi audio selama liburan tidak tersedia',
        'English - deskripsi audio sebelum jamuan tidak tersedia',
        'English - deskripsi audio setelah jamuan tidak tersedia',
        'English - deskripsi audio dengan bersulang tidak tersedia',
        'English - deskripsi audio selama hari jadi tidak tersedia',
        'English - deskripsi audio sebelum resepsi tidak tersedia',
        'English - deskripsi audio setelah resepsi tidak tersedia',
        'English - deskripsi audio dengan konfeti tidak tersedia',
        'English - deskripsi audio selama karnaval tidak tersedia',
        'English - deskripsi audio sebelum kembang api tidak tersedia',
        'English - deskripsi audio setelah kembang api tidak tersedia',
        'English - deskripsi audio dengan balon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the wedding unavailable',
        'AD is during the wedding available',
        'AD before the ceremony available',
        '[AD] (commentary selama pernikahan removed)',
        'Deskripsi audio selama pernikahan tersedia',
        'AD is after the ceremony available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the wedding unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is inside the stadium unavailable',
        'English - deskripsi audio selama pertandingan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
