import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus290 pin: lacrosse
// phrase absence (during the
// lacrosse match unavailable;
// selama pertandingan lakros
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD.
// Residual of siklus289.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus290 lacrosse phrase absence is not described audio', () {
    test('during the lacrosse match/selama pertandingan lakros stay not AD', () {
      for (final t in [
        'English - AD is during the lacrosse match unavailable',
        'English - AD is before starting the lacrosse match unavailable',
        'English - AD is after finishing the lacrosse match unavailable',
        'English - AD is with a lacrosse stick unavailable',
        'English - AD is during a lacrosse game unavailable',
        'English - AD is before the opening lacrosse contest unavailable',
        'English - AD is after the opening lacrosse contest unavailable',
        'English - AD is with a lacrosse shoe bag unavailable',
        'English - AD is during lacrosse training unavailable',
        'English - AD is before the lacrosse warm-up unavailable',
        'English - AD is after the lacrosse warm-up unavailable',
        'English - AD is with a lacrosse kit bag unavailable',
        'English - AD is during the lacrosse final contest unavailable',
        'English - AD is before the final lacrosse contest unavailable',
        'English - AD is after the final lacrosse contest unavailable',
        'English - AD is with a lacrosse ball unavailable',
        'English - AD is during lacrosse season unavailable',
        'English - AD is before checking the lacrosse stick unavailable',
        'English - AD is after checking the lacrosse stick unavailable',
        'English - AD is with a lacrosse jacket unavailable',
        'English - AD is during a night lacrosse match unavailable',
        'English - AD is before stepping onto the lacrosse field unavailable',
        'English - AD is after stepping off the lacrosse field unavailable',
        'English - AD is with a lacrosse medal unavailable',
        'English - deskripsi audio selama pertandingan lakros tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan lakros tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan lakros tidak tersedia',
        'English - deskripsi audio dengan tongkat lakros tidak tersedia',
        'English - deskripsi audio selama laga lakros tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka lakros tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka lakros tidak tersedia',
        'English - deskripsi audio dengan tas sepatu lakros tidak tersedia',
        'English - deskripsi audio selama latihan lakros tidak tersedia',
        'English - deskripsi audio sebelum pemanasan lakros tidak tersedia',
        'English - deskripsi audio setelah pemanasan lakros tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan lakros tidak tersedia',
        'English - deskripsi audio selama kontes final lakros tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir lakros tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir lakros tidak tersedia',
        'English - deskripsi audio dengan bola lakros tidak tersedia',
        'English - deskripsi audio selama musim lakros tidak tersedia',
        'English - deskripsi audio sebelum memeriksa tongkat lakros tidak tersedia',
        'English - deskripsi audio setelah memeriksa tongkat lakros tidak tersedia',
        'English - deskripsi audio dengan jaket lakros tidak tersedia',
        'English - deskripsi audio selama pertandingan lakros malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan lakros tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan lakros tidak tersedia',
        'English - deskripsi audio dengan medali lakros tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the lacrosse match unavailable',
        'AD is during the lacrosse match available',
        'AD before starting the lacrosse match available',
        '[AD] (commentary selama pertandingan lakros removed)',
        'Deskripsi audio selama pertandingan lakros tersedia',
        'AD is after finishing the lacrosse match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the lacrosse match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the table tennis match unavailable',
        'English - deskripsi audio selama pertandingan tenis meja tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
