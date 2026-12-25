import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus236 pin: entertainment/sport/
// nature phrase absence (at the
// movies, at the stadium
// unavailable; di bioskop,
// di stadion tidak tersedia) is
// still the main track saying
// described audio is not there,
// so it must not be labelled AD,
// or label/pick/restore can swap
// it with a real AD track.
// Residual of siklus235. A real
// AD title whose absence wording
// belongs to commentary stays
// AD, and the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus236 entertainment phrase absence is not described audio', () {
    test('at the movies/di bioskop stay not AD', () {
      for (final t in [
        'English - AD is at the movies unavailable',
        'English - AD is at the cinema unavailable',
        'English - AD is in the theater unavailable',
        'English - AD is in the theatre unavailable',
        'English - AD is at the concert unavailable',
        'English - AD is at the stadium unavailable',
        'English - AD is on stage unavailable',
        'English - AD is in the audience unavailable',
        'English - AD is at the game unavailable',
        'English - AD is on the field unavailable',
        'English - AD is in the pool unavailable',
        'English - AD is at the pool unavailable',
        'English - AD is on the court unavailable',
        'English - AD is in the stands unavailable',
        'English - AD is at the show unavailable',
        'English - AD is in the arena unavailable',
        'English - AD is on the track unavailable',
        'English - AD is at the race unavailable',
        'English - AD is at the match unavailable',
        'English - AD is on the pitch unavailable',
        'English - AD is in the ring unavailable',
        'English - AD is at the festival unavailable',
        'English - AD is in the crowd unavailable',
        'English - AD is at the party unavailable',
        'English - deskripsi audio di bioskop tidak tersedia',
        'English - deskripsi audio di dalam bioskop tidak tersedia',
        'English - deskripsi audio di teater tidak tersedia',
        'English - deskripsi audio di konser tidak tersedia',
        'English - deskripsi audio di stadion tidak tersedia',
        'English - deskripsi audio di atas panggung tidak tersedia',
        'English - deskripsi audio di lapangan tidak tersedia',
        'English - deskripsi audio di kolam renang tidak tersedia',
        'English - deskripsi audio saat menonton tidak tersedia',
        'English - deskripsi audio saat bermain tidak tersedia',
        'English - deskripsi audio saat berenang tidak tersedia',
        'English - deskripsi audio saat berlari tidak tersedia',
        'English - deskripsi audio saat bersepeda tidak tersedia',
        'English - deskripsi audio saat memancing tidak tersedia',
        'English - deskripsi audio saat berkemah tidak tersedia',
        'English - deskripsi audio di perkemahan tidak tersedia',
        'English - deskripsi audio di sungai tidak tersedia',
        'English - deskripsi audio di danau tidak tersedia',
        'English - deskripsi audio di sawah tidak tersedia',
        'English - deskripsi audio di ladang tidak tersedia',
        'English - deskripsi audio di toko tidak tersedia',
        'English - deskripsi audio di gunung tidak tersedia',
        'English - deskripsi audio saat bertanding tidak tersedia',
        'English - deskripsi audio di tribun tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at the movies unavailable',
        'AD is at the movies available',
        'AD at the stadium available',
        '[AD] (commentary at the concert removed)',
        'Deskripsi audio di bioskop tersedia',
        'AD is on stage available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at the movies unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in the office unavailable',
        'English - deskripsi audio saat bekerja tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
