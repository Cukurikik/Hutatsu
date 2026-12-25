import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus299 pin: floorball phrase
// absence (during the floorball
// match unavailable; selama
// pertandingan floorball tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD. Residual of
// siklus298. Commentary absence
// stays AD, CHARACTERISTICS
// stays authoritative.
void main() {
  group('siklus299 floorball phrase absence is not described audio', () {
    test('during the floorball match/selama pertandingan floorball stay not AD',
        () {
      for (final t in [
        'English - AD is during the floorball match unavailable',
        'English - AD is before starting the floorball match unavailable',
        'English - AD is after finishing the floorball match unavailable',
        'English - AD is with a floorball stick unavailable',
        'English - AD is during a floorball game unavailable',
        'English - AD is before the opening floorball contest unavailable',
        'English - AD is after the opening floorball contest unavailable',
        'English - AD is with a floorball stick bag unavailable',
        'English - AD is during floorball training unavailable',
        'English - AD is before the floorball warm-up unavailable',
        'English - AD is after the floorball warm-up unavailable',
        'English - AD is with a floorball kit bag unavailable',
        'English - AD is during the floorball final contest unavailable',
        'English - AD is before the final floorball contest unavailable',
        'English - AD is after the final floorball contest unavailable',
        'English - AD is with a floorball jersey unavailable',
        'English - AD is during floorball season unavailable',
        'English - AD is before checking the floorball stick unavailable',
        'English - AD is after checking the floorball stick unavailable',
        'English - AD is with a floorball jacket unavailable',
        'English - AD is during a night floorball match unavailable',
        'English - AD is before stepping onto the floorball court unavailable',
        'English - AD is after stepping off the floorball court unavailable',
        'English - AD is with a floorball medal unavailable',
        'English - deskripsi audio selama pertandingan floorball tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan floorball tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan floorball tidak tersedia',
        'English - deskripsi audio dengan stik floorball tidak tersedia',
        'English - deskripsi audio selama laga floorball tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka floorball tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka floorball tidak tersedia',
        'English - deskripsi audio dengan tas stik floorball tidak tersedia',
        'English - deskripsi audio selama latihan floorball tidak tersedia',
        'English - deskripsi audio sebelum pemanasan floorball tidak tersedia',
        'English - deskripsi audio setelah pemanasan floorball tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan floorball tidak tersedia',
        'English - deskripsi audio selama kontes final floorball tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir floorball tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir floorball tidak tersedia',
        'English - deskripsi audio dengan seragam floorball tidak tersedia',
        'English - deskripsi audio selama musim floorball tidak tersedia',
        'English - deskripsi audio sebelum memeriksa stik floorball tidak tersedia',
        'English - deskripsi audio setelah memeriksa stik floorball tidak tersedia',
        'English - deskripsi audio dengan jaket floorball tidak tersedia',
        'English - deskripsi audio selama pertandingan floorball malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke lapangan floorball tidak tersedia',
        'English - deskripsi audio setelah turun dari lapangan floorball tidak tersedia',
        'English - deskripsi audio dengan medali floorball tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the floorball match removed',
        'Audio Description during the floorball match available',
        'Deskripsi audio selama pertandingan floorball tersedia',
        '[AD] (commentary selama pertandingan floorball removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the floorball match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the inline hockey match unavailable',
        'English - deskripsi audio selama pertandingan hoki inline tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
