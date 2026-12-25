import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus287 pin: squash phrase
// absence (during the squash
// match unavailable; selama
// pertandingan skuasy tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus286. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus287 squash phrase absence is not described audio', () {
    test('during the squash match/selama pertandingan skuasy stay not AD', () {
      for (final t in [
        'English - AD is during the squash match unavailable',
        'English - AD is before starting the squash match unavailable',
        'English - AD is after finishing the squash match unavailable',
        'English - AD is with a squash racket unavailable',
        'English - AD is during a squash rally unavailable',
        'English - AD is before the opening squash contest unavailable',
        'English - AD is after the opening squash contest unavailable',
        'English - AD is with a squash shoe bag unavailable',
        'English - AD is during squash training unavailable',
        'English - AD is before the squash warm-up unavailable',
        'English - AD is after the squash warm-up unavailable',
        'English - AD is with a squash kit bag unavailable',
        'English - AD is during the squash final contest unavailable',
        'English - AD is before the final squash contest unavailable',
        'English - AD is after the final squash contest unavailable',
        'English - AD is with a squash ball unavailable',
        'English - AD is during squash season unavailable',
        'English - AD is before checking the squash racket unavailable',
        'English - AD is after checking the squash racket unavailable',
        'English - AD is with a squash jacket unavailable',
        'English - AD is during a night squash match unavailable',
        'English - AD is before stepping onto the squash court unavailable',
        'English - AD is after stepping off the squash court unavailable',
        'English - AD is with a squash medal unavailable',
        'English - deskripsi audio selama pertandingan skuasy tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan skuasy tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan skuasy tidak tersedia',
        'English - deskripsi audio dengan raket skuasy tidak tersedia',
        'English - deskripsi audio selama reli skuasy tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka skuasy tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka skuasy tidak tersedia',
        'English - deskripsi audio dengan tas sepatu skuasy tidak tersedia',
        'English - deskripsi audio selama latihan skuasy tidak tersedia',
        'English - deskripsi audio sebelum pemanasan skuasy tidak tersedia',
        'English - deskripsi audio setelah pemanasan skuasy tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan skuasy tidak tersedia',
        'English - deskripsi audio selama kontes final skuasy tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir skuasy tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir skuasy tidak tersedia',
        'English - deskripsi audio dengan bola skuasy tidak tersedia',
        'English - deskripsi audio selama musim skuasy tidak tersedia',
        'English - deskripsi audio sebelum memeriksa raket skuasy tidak tersedia',
        'English - deskripsi audio setelah memeriksa raket skuasy tidak tersedia',
        'English - deskripsi audio dengan jaket skuasy tidak tersedia',
        'English - deskripsi audio selama pertandingan skuasy malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan skuasy tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan skuasy tidak tersedia',
        'English - deskripsi audio dengan medali skuasy tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the squash match unavailable',
        'AD is during the squash match available',
        'AD before starting the squash match available',
        '[AD] (commentary selama pertandingan skuasy removed)',
        'Deskripsi audio selama pertandingan skuasy tersedia',
        'AD is after finishing the squash match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the squash match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the futsal match unavailable',
        'English - deskripsi audio selama pertandingan futsal tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
