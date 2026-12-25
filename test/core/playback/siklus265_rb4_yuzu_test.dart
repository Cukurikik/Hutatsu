import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus265 pin: pentathlon phrase
// absence (during the pentathlon,
// before starting the pentathlon
// unavailable; selama pentatlon,
// sebelum memulai pentatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus264. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus265 pentathlon phrase absence is not described audio', () {
    test('during the pentathlon/selama pentatlon stay not AD', () {
      for (final t in [
        'English - AD is during the pentathlon unavailable',
        'English - AD is before starting the pentathlon unavailable',
        'English - AD is after finishing the pentathlon unavailable',
        'English - AD is with a pentathlon epee unavailable',
        'English - AD is during a pentathlon competition unavailable',
        'English - AD is before the fencing round unavailable',
        'English - AD is after the swimming round unavailable',
        'English - AD is with pentathlon riding boots unavailable',
        'English - AD is during pentathlon training unavailable',
        'English - AD is before the laser run unavailable',
        'English - AD is after the laser run unavailable',
        'English - AD is with a pentathlon kit bag unavailable',
        'English - AD is during the obstacle round unavailable',
        'English - AD is before the riding round unavailable',
        'English - AD is after the obstacle round unavailable',
        'English - AD is with a pentathlon number bib unavailable',
        'English - AD is during pentathlon season unavailable',
        'English - AD is before checking the fencing piste unavailable',
        'English - AD is after checking the fencing piste unavailable',
        'English - AD is with pentathlon gloves unavailable',
        'English - AD is during a night pentathlon unavailable',
        'English - AD is before taking the laser run start unavailable',
        'English - AD is after taking the laser run start unavailable',
        'English - AD is with a pentathlon medal unavailable',
        'English - deskripsi audio selama pentatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai pentatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pentatlon tidak tersedia',
        'English - deskripsi audio dengan epee pentatlon tidak tersedia',
        'English - deskripsi audio selama lomba pentatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde anggar tidak tersedia',
        'English - deskripsi audio setelah ronde renang tidak tersedia',
        'English - deskripsi audio dengan sepatu berkuda pentatlon tidak tersedia',
        'English - deskripsi audio selama latihan pentatlon tidak tersedia',
        'English - deskripsi audio sebelum laser run tidak tersedia',
        'English - deskripsi audio setelah laser run tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan pentatlon tidak tersedia',
        'English - deskripsi audio selama ronde rintangan tidak tersedia',
        'English - deskripsi audio sebelum ronde berkuda tidak tersedia',
        'English - deskripsi audio setelah ronde rintangan tidak tersedia',
        'English - deskripsi audio dengan nomor dada pentatlon tidak tersedia',
        'English - deskripsi audio selama musim pentatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa piste anggar tidak tersedia',
        'English - deskripsi audio setelah memeriksa piste anggar tidak tersedia',
        'English - deskripsi audio dengan sarung tangan pentatlon tidak tersedia',
        'English - deskripsi audio selama pentatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start laser run tidak tersedia',
        'English - deskripsi audio setelah mengambil start laser run tidak tersedia',
        'English - deskripsi audio dengan medali pentatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the pentathlon unavailable',
        'AD is during the pentathlon available',
        'AD before starting the pentathlon available',
        '[AD] (commentary selama pentatlon removed)',
        'Deskripsi audio selama pentatlon tersedia',
        'AD is after finishing the pentathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the pentathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the duathlon unavailable',
        'English - deskripsi audio selama duatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
