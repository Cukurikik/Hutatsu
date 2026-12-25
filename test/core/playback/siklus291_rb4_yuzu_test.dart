import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus291 pin: softball
// phrase absence (during the
// softball match unavailable;
// selama pertandingan sofbol
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD.
// Residual of siklus290.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus291 softball phrase absence is not described audio', () {
    test('during the softball match/selama pertandingan sofbol stay not AD', () {
      for (final t in [
        'English - AD is during the softball match unavailable',
        'English - AD is before starting the softball match unavailable',
        'English - AD is after finishing the softball match unavailable',
        'English - AD is with a softball bat unavailable',
        'English - AD is during a softball game unavailable',
        'English - AD is before the opening softball contest unavailable',
        'English - AD is after the opening softball contest unavailable',
        'English - AD is with a softball shoe bag unavailable',
        'English - AD is during softball training unavailable',
        'English - AD is before the softball warm-up unavailable',
        'English - AD is after the softball warm-up unavailable',
        'English - AD is with a softball kit bag unavailable',
        'English - AD is during the softball final contest unavailable',
        'English - AD is before the final softball contest unavailable',
        'English - AD is after the final softball contest unavailable',
        'English - AD is with a softball ball unavailable',
        'English - AD is during softball season unavailable',
        'English - AD is before checking the softball bat unavailable',
        'English - AD is after checking the softball bat unavailable',
        'English - AD is with a softball jacket unavailable',
        'English - AD is during a night softball match unavailable',
        'English - AD is before stepping onto the softball field unavailable',
        'English - AD is after stepping off the softball field unavailable',
        'English - AD is with a softball medal unavailable',
        'English - deskripsi audio selama pertandingan sofbol tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan sofbol tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan sofbol tidak tersedia',
        'English - deskripsi audio dengan pemukul sofbol tidak tersedia',
        'English - deskripsi audio selama laga sofbol tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka sofbol tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka sofbol tidak tersedia',
        'English - deskripsi audio dengan tas sepatu sofbol tidak tersedia',
        'English - deskripsi audio selama latihan sofbol tidak tersedia',
        'English - deskripsi audio sebelum pemanasan sofbol tidak tersedia',
        'English - deskripsi audio setelah pemanasan sofbol tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan sofbol tidak tersedia',
        'English - deskripsi audio selama kontes final sofbol tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir sofbol tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir sofbol tidak tersedia',
        'English - deskripsi audio dengan bola sofbol tidak tersedia',
        'English - deskripsi audio selama musim sofbol tidak tersedia',
        'English - deskripsi audio sebelum memeriksa pemukul sofbol tidak tersedia',
        'English - deskripsi audio setelah memeriksa pemukul sofbol tidak tersedia',
        'English - deskripsi audio dengan jaket sofbol tidak tersedia',
        'English - deskripsi audio selama pertandingan sofbol malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan sofbol tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan sofbol tidak tersedia',
        'English - deskripsi audio dengan medali sofbol tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the softball match unavailable',
        'AD is during the softball match available',
        'AD before starting the softball match available',
        '[AD] (commentary selama pertandingan sofbol removed)',
        'Deskripsi audio selama pertandingan sofbol tersedia',
        'AD is after finishing the softball match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the softball match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the lacrosse match unavailable',
        'English - deskripsi audio selama pertandingan lakros tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
