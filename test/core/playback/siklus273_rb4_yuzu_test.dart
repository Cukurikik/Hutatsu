import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus273 pin: wrestling/gulat
// phrase absence (during the
// wrestling match unavailable;
// selama pertandingan gulat
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus272. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus273 wrestling phrase absence is not described audio', () {
    test('during the wrestling match/selama pertandingan gulat stay not AD', () {
      for (final t in [
        'English - AD is during the wrestling match unavailable',
        'English - AD is before starting the wrestling match unavailable',
        'English - AD is after finishing the wrestling match unavailable',
        'English - AD is with a wrestling singlet unavailable',
        'English - AD is during a wrestling bout unavailable',
        'English - AD is before the opening wrestling contest unavailable',
        'English - AD is after the opening wrestling contest unavailable',
        'English - AD is with a wrestling headgear unavailable',
        'English - AD is during wrestling training unavailable',
        'English - AD is before the wrestling weigh-in unavailable',
        'English - AD is after the wrestling weigh-in unavailable',
        'English - AD is with a wrestling kit bag unavailable',
        'English - AD is during the wrestling final contest unavailable',
        'English - AD is before the final wrestling contest unavailable',
        'English - AD is after the final wrestling contest unavailable',
        'English - AD is with a wrestling mat unavailable',
        'English - AD is during wrestling season unavailable',
        'English - AD is before checking the wrestling singlet unavailable',
        'English - AD is after checking the wrestling singlet unavailable',
        'English - AD is with a wrestling jacket unavailable',
        'English - AD is during a night wrestling match unavailable',
        'English - AD is before stepping onto the wrestling mat unavailable',
        'English - AD is after stepping off the wrestling mat unavailable',
        'English - AD is with a wrestling medal unavailable',
        'English - deskripsi audio selama pertandingan gulat tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan gulat tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan gulat tidak tersedia',
        'English - deskripsi audio dengan singlet gulat tidak tersedia',
        'English - deskripsi audio selama laga gulat tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka gulat tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka gulat tidak tersedia',
        'English - deskripsi audio dengan pelindung kepala gulat tidak tersedia',
        'English - deskripsi audio selama latihan gulat tidak tersedia',
        'English - deskripsi audio sebelum timbang badan gulat tidak tersedia',
        'English - deskripsi audio setelah timbang badan gulat tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan gulat tidak tersedia',
        'English - deskripsi audio selama kontes final gulat tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir gulat tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir gulat tidak tersedia',
        'English - deskripsi audio dengan matras gulat tidak tersedia',
        'English - deskripsi audio selama musim gulat tidak tersedia',
        'English - deskripsi audio sebelum memeriksa singlet gulat tidak tersedia',
        'English - deskripsi audio setelah memeriksa singlet gulat tidak tersedia',
        'English - deskripsi audio dengan jaket gulat tidak tersedia',
        'English - deskripsi audio selama pertandingan gulat malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke matras gulat tidak tersedia',
        'English - deskripsi audio setelah turun dari matras gulat tidak tersedia',
        'English - deskripsi audio dengan medali gulat tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the wrestling match unavailable',
        'AD is during the wrestling match available',
        'AD before starting the wrestling match available',
        '[AD] (commentary selama pertandingan gulat removed)',
        'Deskripsi audio selama pertandingan gulat tersedia',
        'AD is after finishing the wrestling match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the wrestling match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the taekwondo match unavailable',
        'English - deskripsi audio selama pertandingan taekwondo tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
