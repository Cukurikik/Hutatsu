import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus278 pin: bowling phrase
// absence (during the bowling
// tournament unavailable;
// selama turnamen bowling tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or label/
// pick/restore can swap it
// with a real AD track.
// Residual of siklus277. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus278 bowling phrase absence is not described audio', () {
    test('during the bowling tournament/selama turnamen bowling stay not AD', () {
      for (final t in [
        'English - AD is during the bowling tournament unavailable',
        'English - AD is before starting the bowling tournament unavailable',
        'English - AD is after finishing the bowling tournament unavailable',
        'English - AD is with a bowling ball unavailable',
        'English - AD is during a bowling roll unavailable',
        'English - AD is before the opening bowling contest unavailable',
        'English - AD is after the opening bowling contest unavailable',
        'English - AD is with a bowling shoe bag unavailable',
        'English - AD is during bowling training unavailable',
        'English - AD is before the bowling warm-up unavailable',
        'English - AD is after the bowling warm-up unavailable',
        'English - AD is with a bowling kit bag unavailable',
        'English - AD is during the bowling final contest unavailable',
        'English - AD is before the final bowling contest unavailable',
        'English - AD is after the final bowling contest unavailable',
        'English - AD is with a bowling pin unavailable',
        'English - AD is during bowling season unavailable',
        'English - AD is before checking the bowling ball unavailable',
        'English - AD is after checking the bowling ball unavailable',
        'English - AD is with a bowling jacket unavailable',
        'English - AD is during a night bowling tournament unavailable',
        'English - AD is before stepping onto the bowling lane unavailable',
        'English - AD is after stepping off the bowling lane unavailable',
        'English - AD is with a bowling medal unavailable',
        'English - deskripsi audio selama turnamen bowling tidak tersedia',
        'English - deskripsi audio sebelum memulai turnamen bowling tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan turnamen bowling tidak tersedia',
        'English - deskripsi audio dengan bola bowling tidak tersedia',
        'English - deskripsi audio selama lemparan bowling tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka bowling tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka bowling tidak tersedia',
        'English - deskripsi audio dengan tas sepatu bowling tidak tersedia',
        'English - deskripsi audio selama latihan bowling tidak tersedia',
        'English - deskripsi audio sebelum pemanasan bowling tidak tersedia',
        'English - deskripsi audio setelah pemanasan bowling tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan bowling tidak tersedia',
        'English - deskripsi audio selama kontes final bowling tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir bowling tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir bowling tidak tersedia',
        'English - deskripsi audio dengan pin bowling tidak tersedia',
        'English - deskripsi audio selama musim bowling tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bola bowling tidak tersedia',
        'English - deskripsi audio setelah memeriksa bola bowling tidak tersedia',
        'English - deskripsi audio dengan jaket bowling tidak tersedia',
        'English - deskripsi audio selama turnamen bowling malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke jalur bowling tidak tersedia',
        'English - deskripsi audio setelah turun dari jalur bowling tidak tersedia',
        'English - deskripsi audio dengan medali bowling tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the bowling tournament unavailable',
        'AD is during the bowling tournament available',
        'AD before starting the bowling tournament available',
        '[AD] (commentary selama turnamen bowling removed)',
        'Deskripsi audio selama turnamen bowling tersedia',
        'AD is after finishing the bowling tournament available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the bowling tournament unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the golf tournament unavailable',
        'English - deskripsi audio selama turnamen golf tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
