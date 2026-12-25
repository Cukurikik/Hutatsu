import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus279 pin: badminton phrase
// absence (during the badminton
// tournament unavailable;
// selama turnamen bulutangkis
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus278. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus279 badminton phrase absence is not described audio', () {
    test('during the badminton tournament/selama turnamen bulutangkis stay not AD', () {
      for (final t in [
        'English - AD is during the badminton tournament unavailable',
        'English - AD is before starting the badminton tournament unavailable',
        'English - AD is after finishing the badminton tournament unavailable',
        'English - AD is with a badminton racket unavailable',
        'English - AD is during a badminton rally unavailable',
        'English - AD is before the opening badminton contest unavailable',
        'English - AD is after the opening badminton contest unavailable',
        'English - AD is with a badminton shoe bag unavailable',
        'English - AD is during badminton training unavailable',
        'English - AD is before the badminton warm-up unavailable',
        'English - AD is after the badminton warm-up unavailable',
        'English - AD is with a badminton kit bag unavailable',
        'English - AD is during the badminton final contest unavailable',
        'English - AD is before the final badminton contest unavailable',
        'English - AD is after the final badminton contest unavailable',
        'English - AD is with a badminton shuttlecock unavailable',
        'English - AD is during badminton season unavailable',
        'English - AD is before checking the badminton racket unavailable',
        'English - AD is after checking the badminton racket unavailable',
        'English - AD is with a badminton jacket unavailable',
        'English - AD is during a night badminton tournament unavailable',
        'English - AD is before stepping onto the badminton court unavailable',
        'English - AD is after stepping off the badminton court unavailable',
        'English - AD is with a badminton medal unavailable',
        'English - deskripsi audio selama turnamen bulutangkis tidak tersedia',
        'English - deskripsi audio sebelum memulai turnamen bulutangkis tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan turnamen bulutangkis tidak tersedia',
        'English - deskripsi audio dengan raket bulutangkis tidak tersedia',
        'English - deskripsi audio selama reli bulutangkis tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bulutangkis tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bulutangkis tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bulutangkis tidak tersedia',
        'English - deskripsi audio selama latihan bulutangkis tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bulutangkis tidak tersedia',
        'English - deskripsi audio setelah pemanasan bulutangkis tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bulutangkis tidak tersedia',
        'English - deskripsi audio selama kontes final bulutangkis tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bulutangkis tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bulutangkis tidak tersedia',
        'English - deskripsi audio dengan kok bulutangkis tidak tersedia',
        'English - deskripsi audio selama musim bulutangkis tidak tersedia',
        'English - deskripsi audio sebelum memeriksa raket bulutangkis tidak tersedia',
        'English - deskripsi audio setelah memeriksa raket bulutangkis tidak tersedia',
        'English - deskripsi audio dengan jaket bulutangkis tidak tersedia',
        'English - deskripsi audio selama turnamen bulutangkis malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan bulutangkis tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan bulutangkis tidak tersedia',
        'English - deskripsi audio dengan medali bulutangkis tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the badminton tournament unavailable',
        'AD is during the badminton tournament available',
        'AD before starting the badminton tournament available',
        '[AD] (commentary selama turnamen bulutangkis removed)',
        'Deskripsi audio selama turnamen bulutangkis tersedia',
        'AD is after finishing the badminton tournament available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the badminton tournament unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the bowling tournament unavailable',
        'English - deskripsi audio selama turnamen bowling tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
