import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus286 pin: futsal phrase
// absence (during the futsal
// match unavailable; selama
// pertandingan futsal tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus285. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus286 futsal phrase absence is not described audio', () {
    test('during the futsal match/selama pertandingan futsal stay not AD', () {
      for (final t in [
        'English - AD is during the futsal match unavailable',
        'English - AD is before starting the futsal match unavailable',
        'English - AD is after finishing the futsal match unavailable',
        'English - AD is with a futsal ball unavailable',
        'English - AD is during a futsal game unavailable',
        'English - AD is before the opening futsal contest unavailable',
        'English - AD is after the opening futsal contest unavailable',
        'English - AD is with a futsal bag unavailable',
        'English - AD is during futsal training unavailable',
        'English - AD is before the futsal warm-up unavailable',
        'English - AD is after the futsal warm-up unavailable',
        'English - AD is with a futsal kit bag unavailable',
        'English - AD is during the futsal final contest unavailable',
        'English - AD is before the final futsal contest unavailable',
        'English - AD is after the final futsal contest unavailable',
        'English - AD is with a futsal trophy unavailable',
        'English - AD is during futsal season unavailable',
        'English - AD is before checking the futsal ball unavailable',
        'English - AD is after checking the futsal ball unavailable',
        'English - AD is with a futsal jacket unavailable',
        'English - AD is during a night futsal match unavailable',
        'English - AD is before stepping onto the futsal court unavailable',
        'English - AD is after stepping off the futsal court unavailable',
        'English - AD is with a futsal medal unavailable',
        'English - deskripsi audio selama pertandingan futsal tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan futsal tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan futsal tidak tersedia',
        'English - deskripsi audio dengan bola futsal tidak tersedia',
        'English - deskripsi audio selama laga futsal tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka futsal tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka futsal tidak tersedia',
        'English - deskripsi audio dengan tas bola futsal tidak tersedia',
        'English - deskripsi audio selama latihan futsal tidak tersedia',
        'English - deskripsi audio sebelum pemanasan futsal tidak tersedia',
        'English - deskripsi audio setelah pemanasan futsal tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan futsal tidak tersedia',
        'English - deskripsi audio selama kontes final futsal tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir futsal tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir futsal tidak tersedia',
        'English - deskripsi audio dengan trofi futsal tidak tersedia',
        'English - deskripsi audio selama musim futsal tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bola futsal tidak tersedia',
        'English - deskripsi audio setelah memeriksa bola futsal tidak tersedia',
        'English - deskripsi audio dengan jaket futsal tidak tersedia',
        'English - deskripsi audio selama pertandingan futsal malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan futsal tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan futsal tidak tersedia',
        'English - deskripsi audio dengan medali futsal tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the futsal match unavailable',
        'AD is during the futsal match available',
        'AD before starting the futsal match available',
        '[AD] (commentary selama pertandingan futsal removed)',
        'Deskripsi audio selama pertandingan futsal tersedia',
        'AD is after finishing the futsal match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the futsal match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the cricket match unavailable',
        'English - deskripsi audio selama pertandingan kriket tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
