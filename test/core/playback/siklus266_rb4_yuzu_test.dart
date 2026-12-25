import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus266 pin: heptathlon phrase
// absence (during the heptathlon,
// before starting the heptathlon
// unavailable; selama heptatlon,
// sebelum memulai heptatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus265. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus266 heptathlon phrase absence is not described audio', () {
    test('during the heptathlon/selama heptatlon stay not AD', () {
      for (final t in [
        'English - AD is during the heptathlon unavailable',
        'English - AD is before starting the heptathlon unavailable',
        'English - AD is after finishing the heptathlon unavailable',
        'English - AD is with a heptathlon hurdle unavailable',
        'English - AD is during a heptathlon competition unavailable',
        'English - AD is before the hurdles round unavailable',
        'English - AD is after the high jump round unavailable',
        'English - AD is with heptathlon spikes unavailable',
        'English - AD is during heptathlon training unavailable',
        'English - AD is before the shot put round unavailable',
        'English - AD is after the shot put round unavailable',
        'English - AD is with a heptathlon kit bag unavailable',
        'English - AD is during the long jump round unavailable',
        'English - AD is before the javelin round unavailable',
        'English - AD is after the javelin round unavailable',
        'English - AD is with a heptathlon number bib unavailable',
        'English - AD is during heptathlon season unavailable',
        'English - AD is before checking the hurdles unavailable',
        'English - AD is after checking the hurdles unavailable',
        'English - AD is with heptathlon gloves unavailable',
        'English - AD is during a night heptathlon unavailable',
        'English - AD is before taking the hurdles start unavailable',
        'English - AD is after taking the hurdles start unavailable',
        'English - AD is with a heptathlon medal unavailable',
        'English - deskripsi audio selama heptatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai heptatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan heptatlon tidak tersedia',
        'English - deskripsi audio dengan gawang heptatlon tidak tersedia',
        'English - deskripsi audio selama lomba heptatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde lari gawang tidak tersedia',
        'English - deskripsi audio setelah ronde lompat tinggi tidak tersedia',
        'English - deskripsi audio dengan sepatu paku heptatlon tidak tersedia',
        'English - deskripsi audio selama latihan heptatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde tolak peluru tidak tersedia',
        'English - deskripsi audio setelah ronde tolak peluru tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan heptatlon tidak tersedia',
        'English - deskripsi audio selama ronde lompat jauh tidak tersedia',
        'English - deskripsi audio sebelum ronde lempar lembing tidak tersedia',
        'English - deskripsi audio setelah ronde lempar lembing tidak tersedia',
        'English - deskripsi audio dengan nomor dada heptatlon tidak tersedia',
        'English - deskripsi audio selama musim heptatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa gawang tidak tersedia',
        'English - deskripsi audio setelah memeriksa gawang tidak tersedia',
        'English - deskripsi audio dengan sarung tangan heptatlon tidak tersedia',
        'English - deskripsi audio selama heptatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start lari gawang tidak tersedia',
        'English - deskripsi audio setelah mengambil start lari gawang tidak tersedia',
        'English - deskripsi audio dengan medali heptatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the heptathlon unavailable',
        'AD is during the heptathlon available',
        'AD before starting the heptathlon available',
        '[AD] (commentary selama heptatlon removed)',
        'Deskripsi audio selama heptatlon tersedia',
        'AD is after finishing the heptathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the heptathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the pentathlon unavailable',
        'English - deskripsi audio selama pentatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
