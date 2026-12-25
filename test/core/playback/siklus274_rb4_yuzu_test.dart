import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus274 pin: gymnastics/senam
// phrase absence (during the
// gymnastics meet unavailable;
// selama pertandingan senam
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus273. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus274 gymnastics phrase absence is not described audio', () {
    test('during the gymnastics meet/selama pertandingan senam stay not AD', () {
      for (final t in [
        'English - AD is during the gymnastics meet unavailable',
        'English - AD is before starting the gymnastics meet unavailable',
        'English - AD is after finishing the gymnastics meet unavailable',
        'English - AD is with a gymnastics leotard unavailable',
        'English - AD is during a gymnastics routine unavailable',
        'English - AD is before the opening gymnastics contest unavailable',
        'English - AD is after the opening gymnastics contest unavailable',
        'English - AD is with a gymnastics chalk bag unavailable',
        'English - AD is during gymnastics training unavailable',
        'English - AD is before the gymnastics warm-up unavailable',
        'English - AD is after the gymnastics warm-up unavailable',
        'English - AD is with a gymnastics kit bag unavailable',
        'English - AD is during the gymnastics final contest unavailable',
        'English - AD is before the final gymnastics contest unavailable',
        'English - AD is after the final gymnastics contest unavailable',
        'English - AD is with a gymnastics mat unavailable',
        'English - AD is during gymnastics season unavailable',
        'English - AD is before checking the gymnastics leotard unavailable',
        'English - AD is after checking the gymnastics leotard unavailable',
        'English - AD is with a gymnastics jacket unavailable',
        'English - AD is during a night gymnastics meet unavailable',
        'English - AD is before stepping onto the gymnastics mat unavailable',
        'English - AD is after stepping off the gymnastics mat unavailable',
        'English - AD is with a gymnastics medal unavailable',
        'English - deskripsi audio selama pertandingan senam tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan senam tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan senam tidak tersedia',
        'English - deskripsi audio dengan leotard senam tidak tersedia',
        'English - deskripsi audio selama rutinitas senam tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka senam tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka senam tidak tersedia',
        'English - deskripsi audio dengan tas kapur senam tidak tersedia',
        'English - deskripsi audio selama latihan senam tidak tersedia',
        'English - deskripsi audio sebelum pemanasan senam tidak tersedia',
        'English - deskripsi audio setelah pemanasan senam tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan senam tidak tersedia',
        'English - deskripsi audio selama kontes final senam tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir senam tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir senam tidak tersedia',
        'English - deskripsi audio dengan matras senam tidak tersedia',
        'English - deskripsi audio selama musim senam tidak tersedia',
        'English - deskripsi audio sebelum memeriksa leotard senam tidak tersedia',
        'English - deskripsi audio setelah memeriksa leotard senam tidak tersedia',
        'English - deskripsi audio dengan jaket senam tidak tersedia',
        'English - deskripsi audio selama pertandingan senam malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke matras senam tidak tersedia',
        'English - deskripsi audio setelah turun dari matras senam tidak tersedia',
        'English - deskripsi audio dengan medali senam tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the gymnastics meet unavailable',
        'AD is during the gymnastics meet available',
        'AD before starting the gymnastics meet available',
        '[AD] (commentary selama pertandingan senam removed)',
        'Deskripsi audio selama pertandingan senam tersedia',
        'AD is after finishing the gymnastics meet available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the gymnastics meet unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the wrestling match unavailable',
        'English - deskripsi audio selama pertandingan gulat tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
