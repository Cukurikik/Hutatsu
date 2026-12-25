import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus267 pin: decathlon phrase
// absence (during the decathlon,
// before starting the decathlon
// unavailable; selama dekatlon,
// sebelum memulai dekatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus266. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus267 decathlon phrase absence is not described audio', () {
    test('during the decathlon/selama dekatlon stay not AD', () {
      for (final t in [
        'English - AD is during the decathlon unavailable',
        'English - AD is before starting the decathlon unavailable',
        'English - AD is after finishing the decathlon unavailable',
        'English - AD is with a decathlon hurdle unavailable',
        'English - AD is during a decathlon competition unavailable',
        'English - AD is before the decathlon hurdles round unavailable',
        'English - AD is after the decathlon high jump round unavailable',
        'English - AD is with decathlon spikes unavailable',
        'English - AD is during decathlon training unavailable',
        'English - AD is before the decathlon shot put round unavailable',
        'English - AD is after the decathlon shot put round unavailable',
        'English - AD is with a decathlon kit bag unavailable',
        'English - AD is during the decathlon long jump round unavailable',
        'English - AD is before the decathlon javelin round unavailable',
        'English - AD is after the decathlon javelin round unavailable',
        'English - AD is with a decathlon number bib unavailable',
        'English - AD is during decathlon season unavailable',
        'English - AD is before checking the decathlon hurdles unavailable',
        'English - AD is after checking the decathlon hurdles unavailable',
        'English - AD is with decathlon gloves unavailable',
        'English - AD is during a night decathlon unavailable',
        'English - AD is before taking the decathlon hurdles start unavailable',
        'English - AD is after taking the decathlon hurdles start unavailable',
        'English - AD is with a decathlon medal unavailable',
        'English - deskripsi audio selama dekatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai dekatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan dekatlon tidak tersedia',
        'English - deskripsi audio dengan gawang dekatlon tidak tersedia',
        'English - deskripsi audio selama lomba dekatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde lari gawang dekatlon tidak tersedia',
        'English - deskripsi audio setelah ronde lompat tinggi dekatlon tidak tersedia',
        'English - deskripsi audio dengan sepatu paku dekatlon tidak tersedia',
        'English - deskripsi audio selama latihan dekatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde tolak peluru dekatlon tidak tersedia',
        'English - deskripsi audio setelah ronde tolak peluru dekatlon tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan dekatlon tidak tersedia',
        'English - deskripsi audio selama ronde lompat jauh dekatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde lempar lembing dekatlon tidak tersedia',
        'English - deskripsi audio setelah ronde lempar lembing dekatlon tidak tersedia',
        'English - deskripsi audio dengan nomor dada dekatlon tidak tersedia',
        'English - deskripsi audio selama musim dekatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa gawang dekatlon tidak tersedia',
        'English - deskripsi audio setelah memeriksa gawang dekatlon tidak tersedia',
        'English - deskripsi audio dengan sarung tangan dekatlon tidak tersedia',
        'English - deskripsi audio selama dekatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start lari gawang dekatlon tidak tersedia',
        'English - deskripsi audio setelah mengambil start lari gawang dekatlon tidak tersedia',
        'English - deskripsi audio dengan medali dekatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the decathlon unavailable',
        'AD is during the decathlon available',
        'AD before starting the decathlon available',
        '[AD] (commentary selama dekatlon removed)',
        'Deskripsi audio selama dekatlon tersedia',
        'AD is after finishing the decathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the decathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the heptathlon unavailable',
        'English - deskripsi audio selama heptatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
