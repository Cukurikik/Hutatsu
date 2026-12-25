import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus264 pin: duathlon phrase
// absence (during the duathlon,
// before starting the duathlon
// unavailable; selama duatlon,
// sebelum memulai duatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus263. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus264 duathlon phrase absence is not described audio', () {
    test('during the duathlon/selama duatlon stay not AD', () {
      for (final t in [
        'English - AD is during the duathlon unavailable',
        'English - AD is before starting the duathlon unavailable',
        'English - AD is after finishing the duathlon unavailable',
        'English - AD is with a duathlon helmet unavailable',
        'English - AD is during a duathlon race unavailable',
        'English - AD is before the first run leg unavailable',
        'English - AD is after the second run leg unavailable',
        'English - AD is with duathlon shoes unavailable',
        'English - AD is during duathlon training unavailable',
        'English - AD is before racking the bicycle unavailable',
        'English - AD is after unracking the bicycle unavailable',
        'English - AD is with a duathlon kit bag unavailable',
        'English - AD is during the opening run unavailable',
        'English - AD is before the cycling leg unavailable',
        'English - AD is after the closing run unavailable',
        'English - AD is with a duathlon number belt unavailable',
        'English - AD is during duathlon season unavailable',
        'English - AD is before checking the rack position unavailable',
        'English - AD is after checking the rack position unavailable',
        'English - AD is with duathlon gloves unavailable',
        'English - AD is during a night duathlon unavailable',
        'English - AD is before taking the run start unavailable',
        'English - AD is after taking the run start unavailable',
        'English - AD is with a duathlon medal unavailable',
        'English - deskripsi audio selama duatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai duatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan duatlon tidak tersedia',
        'English - deskripsi audio dengan helm duatlon tidak tersedia',
        'English - deskripsi audio selama lomba duatlon tidak tersedia',
        'English - deskripsi audio sebelum etape lari pertama tidak tersedia',
        'English - deskripsi audio setelah etape lari kedua tidak tersedia',
        'English - deskripsi audio dengan sepatu duatlon tidak tersedia',
        'English - deskripsi audio selama latihan duatlon tidak tersedia',
        'English - deskripsi audio sebelum menaruh sepeda di rak tidak tersedia',
        'English - deskripsi audio setelah mengambil sepeda dari rak tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan duatlon tidak tersedia',
        'English - deskripsi audio selama lari pembuka tidak tersedia',
        'English - deskripsi audio sebelum etape bersepeda tidak tersedia',
        'English - deskripsi audio setelah lari penutup tidak tersedia',
        'English - deskripsi audio dengan sabuk nomor duatlon tidak tersedia',
        'English - deskripsi audio selama musim duatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa posisi rak tidak tersedia',
        'English - deskripsi audio setelah memeriksa posisi rak tidak tersedia',
        'English - deskripsi audio dengan sarung tangan duatlon tidak tersedia',
        'English - deskripsi audio selama duatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start lari tidak tersedia',
        'English - deskripsi audio setelah mengambil start lari tidak tersedia',
        'English - deskripsi audio dengan medali duatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the duathlon unavailable',
        'AD is during the duathlon available',
        'AD before starting the duathlon available',
        '[AD] (commentary selama duatlon removed)',
        'Deskripsi audio selama duatlon tersedia',
        'AD is after finishing the duathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the duathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the triathlon unavailable',
        'English - deskripsi audio selama triatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
