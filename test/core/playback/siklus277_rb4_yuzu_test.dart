import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus277 pin: golf phrase
// absence (during the golf
// tournament unavailable;
// selama turnamen golf tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or label/
// pick/restore can swap it
// with a real AD track.
// Residual of siklus276. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus277 golf phrase absence is not described audio', () {
    test('during the golf tournament/selama turnamen golf stay not AD', () {
      for (final t in [
        'English - AD is during the golf tournament unavailable',
        'English - AD is before starting the golf tournament unavailable',
        'English - AD is after finishing the golf tournament unavailable',
        'English - AD is with a golf club unavailable',
        'English - AD is during a golf swing unavailable',
        'English - AD is before the opening golf contest unavailable',
        'English - AD is after the opening golf contest unavailable',
        'English - AD is with a golf shoe bag unavailable',
        'English - AD is during golf training unavailable',
        'English - AD is before the golf warm-up unavailable',
        'English - AD is after the golf warm-up unavailable',
        'English - AD is with a golf kit bag unavailable',
        'English - AD is during the golf final contest unavailable',
        'English - AD is before the final golf contest unavailable',
        'English - AD is after the final golf contest unavailable',
        'English - AD is with a golf flag unavailable',
        'English - AD is during golf season unavailable',
        'English - AD is before checking the golf club unavailable',
        'English - AD is after checking the golf club unavailable',
        'English - AD is with a golf jacket unavailable',
        'English - AD is during a night golf tournament unavailable',
        'English - AD is before stepping onto the golf course unavailable',
        'English - AD is after stepping off the golf course unavailable',
        'English - AD is with a golf medal unavailable',
        'English - deskripsi audio selama turnamen golf tidak tersedia',
        'English - deskripsi audio sebelum memulai turnamen golf tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan turnamen golf tidak tersedia',
        'English - deskripsi audio dengan stik golf tidak tersedia',
        'English - deskripsi audio selama ayunan golf tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka golf tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka golf tidak tersedia',
        'English - deskripsi audio dengan tas sepatu golf tidak tersedia',
        'English - deskripsi audio selama latihan golf tidak tersedia',
        'English - deskripsi audio sebelum pemanasan golf tidak tersedia',
        'English - deskripsi audio setelah pemanasan golf tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan golf tidak tersedia',
        'English - deskripsi audio selama kontes final golf tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir golf tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir golf tidak tersedia',
        'English - deskripsi audio dengan bendera golf tidak tersedia',
        'English - deskripsi audio selama musim golf tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik golf tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik golf tidak tersedia',
        'English - deskripsi audio dengan jaket golf tidak tersedia',
        'English - deskripsi audio selama turnamen golf malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan golf tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan golf tidak tersedia',
        'English - deskripsi audio dengan medali golf tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the golf tournament unavailable',
        'AD is during the golf tournament available',
        'AD before starting the golf tournament available',
        '[AD] (commentary selama turnamen golf removed)',
        'Deskripsi audio selama turnamen golf tersedia',
        'AD is after finishing the golf tournament available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the golf tournament unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the basketball game unavailable',
        'English - deskripsi audio selama pertandingan basket tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}

