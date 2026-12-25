import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus289 pin: table tennis
// phrase absence (during the
// table tennis match
// unavailable; selama
// pertandingan tenis meja tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus288. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus289 table tennis phrase absence is not described audio', () {
    test('during the table tennis match/selama pertandingan tenis meja stay not AD', () {
      for (final t in [
        'English - AD is during the table tennis match unavailable',
        'English - AD is before starting the table tennis match unavailable',
        'English - AD is after finishing the table tennis match unavailable',
        'English - AD is with a table tennis bat unavailable',
        'English - AD is during a table tennis game unavailable',
        'English - AD is before the opening table tennis contest unavailable',
        'English - AD is after the opening table tennis contest unavailable',
        'English - AD is with a table tennis shoe bag unavailable',
        'English - AD is during table tennis training unavailable',
        'English - AD is before the table tennis warm-up unavailable',
        'English - AD is after the table tennis warm-up unavailable',
        'English - AD is with a table tennis kit bag unavailable',
        'English - AD is during the table tennis final contest unavailable',
        'English - AD is before the final table tennis contest unavailable',
        'English - AD is after the final table tennis contest unavailable',
        'English - AD is with a table tennis ball unavailable',
        'English - AD is during table tennis season unavailable',
        'English - AD is before checking the table tennis bat unavailable',
        'English - AD is after checking the table tennis bat unavailable',
        'English - AD is with a table tennis jacket unavailable',
        'English - AD is during a night table tennis match unavailable',
        'English - AD is before stepping up to the table tennis table unavailable',
        'English - AD is after stepping away from the table tennis table unavailable',
        'English - AD is with a table tennis medal unavailable',
        'English - deskripsi audio selama pertandingan tenis meja tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan tenis meja tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan tenis meja tidak tersedia',
        'English - deskripsi audio dengan bet tenis meja tidak tersedia',
        'English - deskripsi audio selama laga tenis meja tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka tenis meja tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka tenis meja tidak tersedia',
        'English - deskripsi audio dengan tas sepatu tenis meja tidak tersedia',
        'English - deskripsi audio selama latihan tenis meja tidak tersedia',
        'English - deskripsi audio sebelum pemanasan tenis meja tidak tersedia',
        'English - deskripsi audio setelah pemanasan tenis meja tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan tenis meja tidak tersedia',
        'English - deskripsi audio selama kontes final tenis meja tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir tenis meja tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir tenis meja tidak tersedia',
        'English - deskripsi audio dengan bola tenis meja tidak tersedia',
        'English - deskripsi audio selama musim tenis meja tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bet tenis meja tidak tersedia',
        'English - deskripsi audio setelah memeriksa bet tenis meja tidak tersedia',
        'English - deskripsi audio dengan jaket tenis meja tidak tersedia',
        'English - deskripsi audio selama pertandingan tenis meja malam tidak tersedia',
        'English - deskripsi audio sebelum mendekati meja tenis meja tidak tersedia',
        'English - deskripsi audio setelah menjauhi meja tenis meja tidak tersedia',
        'English - deskripsi audio dengan medali tenis meja tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the table tennis match unavailable',
        'AD is during the table tennis match available',
        'AD before starting the table tennis match available',
        '[AD] (commentary selama pertandingan tenis meja removed)',
        'Deskripsi audio selama pertandingan tenis meja tersedia',
        'AD is after finishing the table tennis match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the table tennis match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the handball match unavailable',
        'English - deskripsi audio selama pertandingan bola tangan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
