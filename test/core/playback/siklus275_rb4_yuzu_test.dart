import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus275 pin: volleyball/voli
// phrase absence (during the
// volleyball match unavailable;
// selama pertandingan voli
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus274. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus275 volleyball phrase absence is not described audio', () {
    test('during the volleyball match/selama pertandingan voli stay not AD',
        () {
      for (final t in [
        'English - AD is during the volleyball match unavailable',
        'English - AD is before starting the volleyball match unavailable',
        'English - AD is after finishing the volleyball match unavailable',
        'English - AD is with a volleyball jersey unavailable',
        'English - AD is during a volleyball rally unavailable',
        'English - AD is before the opening volleyball contest unavailable',
        'English - AD is after the opening volleyball contest unavailable',
        'English - AD is with a volleyball shoe bag unavailable',
        'English - AD is during volleyball training unavailable',
        'English - AD is before the volleyball warm-up unavailable',
        'English - AD is after the volleyball warm-up unavailable',
        'English - AD is with a volleyball kit bag unavailable',
        'English - AD is during the volleyball final contest unavailable',
        'English - AD is before the final volleyball contest unavailable',
        'English - AD is after the final volleyball contest unavailable',
        'English - AD is with a volleyball net unavailable',
        'English - AD is during volleyball season unavailable',
        'English - AD is before checking the volleyball jersey unavailable',
        'English - AD is after checking the volleyball jersey unavailable',
        'English - AD is with a volleyball jacket unavailable',
        'English - AD is during a night volleyball match unavailable',
        'English - AD is before stepping onto the volleyball court unavailable',
        'English - AD is after stepping off the volleyball court unavailable',
        'English - AD is with a volleyball medal unavailable',
        'English - deskripsi audio selama pertandingan voli tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan voli tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan voli tidak tersedia',
        'English - deskripsi audio dengan jersey voli tidak tersedia',
        'English - deskripsi audio selama reli voli tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka voli tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka voli tidak tersedia',
        'English - deskripsi audio dengan tas sepatu voli tidak tersedia',
        'English - deskripsi audio selama latihan voli tidak tersedia',
        'English - deskripsi audio sebelum pemanasan voli tidak tersedia',
        'English - deskripsi audio setelah pemanasan voli tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan voli tidak tersedia',
        'English - deskripsi audio selama kontes final voli tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir voli tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir voli tidak tersedia',
        'English - deskripsi audio dengan net voli tidak tersedia',
        'English - deskripsi audio selama musim voli tidak tersedia',
        'English - deskripsi audio sebelum memeriksa jersey voli tidak tersedia',
        'English - deskripsi audio setelah memeriksa jersey voli tidak tersedia',
        'English - deskripsi audio dengan jaket voli tidak tersedia',
        'English - deskripsi audio selama pertandingan voli malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan voli tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan voli tidak tersedia',
        'English - deskripsi audio dengan medali voli tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the volleyball match unavailable',
        'AD is during the volleyball match available',
        'AD before starting the volleyball match available',
        '[AD] (commentary selama pertandingan voli removed)',
        'Deskripsi audio selama pertandingan voli tersedia',
        'AD is after finishing the volleyball match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the volleyball match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the gymnastics meet unavailable',
        'English - deskripsi audio selama pertandingan senam tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
