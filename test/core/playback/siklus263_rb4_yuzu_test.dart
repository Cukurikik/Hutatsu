import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus263 pin: triathlon phrase
// absence (during the triathlon,
// before starting the triathlon
// unavailable; selama triatlon,
// sebelum memulai triatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus262. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus263 triathlon phrase absence is not described audio', () {
    test('during the triathlon/selama triatlon stay not AD', () {
      for (final t in [
        'English - AD is during the triathlon unavailable',
        'English - AD is before starting the triathlon unavailable',
        'English - AD is after finishing the triathlon unavailable',
        'English - AD is with a transition towel unavailable',
        'English - AD is during a triathlon race unavailable',
        'English - AD is before entering the water unavailable',
        'English - AD is after leaving the water unavailable',
        'English - AD is with a swim cap unavailable',
        'English - AD is during triathlon training unavailable',
        'English - AD is before mounting the bicycle unavailable',
        'English - AD is after dismounting the bicycle unavailable',
        'English - AD is with a transition bag unavailable',
        'English - AD is during the swim leg unavailable',
        'English - AD is before the bike leg unavailable',
        'English - AD is after the run leg unavailable',
        'English - AD is with a race belt unavailable',
        'English - AD is during triathlon season unavailable',
        'English - AD is before checking the transition area unavailable',
        'English - AD is after checking the transition area unavailable',
        'English - AD is with triathlon shoes unavailable',
        'English - AD is during a night triathlon unavailable',
        'English - AD is before taking the swim start unavailable',
        'English - AD is after taking the swim start unavailable',
        'English - AD is with a triathlon medal unavailable',
        'English - deskripsi audio selama triatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai triatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan triatlon tidak tersedia',
        'English - deskripsi audio dengan handuk transisi tidak tersedia',
        'English - deskripsi audio selama lomba triatlon tidak tersedia',
        'English - deskripsi audio sebelum masuk air tidak tersedia',
        'English - deskripsi audio setelah keluar air tidak tersedia',
        'English - deskripsi audio dengan topi renang tidak tersedia',
        'English - deskripsi audio selama latihan triatlon tidak tersedia',
        'English - deskripsi audio sebelum naik sepeda tidak tersedia',
        'English - deskripsi audio setelah turun sepeda tidak tersedia',
        'English - deskripsi audio dengan tas transisi tidak tersedia',
        'English - deskripsi audio selama etape renang tidak tersedia',
        'English - deskripsi audio sebelum etape sepeda tidak tersedia',
        'English - deskripsi audio setelah etape lari tidak tersedia',
        'English - deskripsi audio dengan sabuk lomba tidak tersedia',
        'English - deskripsi audio selama musim triatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa area transisi tidak tersedia',
        'English - deskripsi audio setelah memeriksa area transisi tidak tersedia',
        'English - deskripsi audio dengan sepatu triatlon tidak tersedia',
        'English - deskripsi audio selama triatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start renang tidak tersedia',
        'English - deskripsi audio setelah mengambil start renang tidak tersedia',
        'English - deskripsi audio dengan medali triatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the triathlon unavailable',
        'AD is during the triathlon available',
        'AD before starting the triathlon available',
        '[AD] (commentary selama triatlon removed)',
        'Deskripsi audio selama triatlon tersedia',
        'AD is after finishing the triathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the triathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the marathon unavailable',
        'English - deskripsi audio selama maraton tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
