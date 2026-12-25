import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus269 pin: boxing phrase
// absence (during the boxing
// match unavailable; selama
// pertandingan tinju tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus268. A real
// AD title whose absence
// wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus269 boxing phrase absence is not described audio', () {
    test('during the boxing match/selama pertandingan tinju stay not AD', () {
      for (final t in [
        'English - AD is during the boxing match unavailable',
        'English - AD is before starting the boxing match unavailable',
        'English - AD is after finishing the boxing match unavailable',
        'English - AD is with boxing gloves unavailable',
        'English - AD is during a boxing bout unavailable',
        'English - AD is before the opening boxing round unavailable',
        'English - AD is after the opening boxing round unavailable',
        'English - AD is with a boxing mouthguard unavailable',
        'English - AD is during boxing training unavailable',
        'English - AD is before the boxing weigh-in unavailable',
        'English - AD is after the boxing weigh-in unavailable',
        'English - AD is with a boxing kit bag unavailable',
        'English - AD is during the boxing title round unavailable',
        'English - AD is before the final boxing round unavailable',
        'English - AD is after the final boxing round unavailable',
        'English - AD is with boxing hand wraps unavailable',
        'English - AD is during boxing season unavailable',
        'English - AD is before checking the boxing gloves unavailable',
        'English - AD is after checking the boxing gloves unavailable',
        'English - AD is with a boxing robe unavailable',
        'English - AD is during a night boxing match unavailable',
        'English - AD is before taking the boxing ring walk unavailable',
        'English - AD is after taking the boxing ring walk unavailable',
        'English - AD is with a boxing medal unavailable',
        'English - deskripsi audio selama pertandingan tinju tidak tersedia',
        'English - deskripsi audio sebelum memulai pertandingan tinju tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan pertandingan tinju tidak tersedia',
        'English - deskripsi audio dengan sarung tangan tinju tidak tersedia',
        'English - deskripsi audio selama laga tinju tidak tersedia',
        'English - deskripsi audio sebelum ronde pembuka tinju tidak tersedia',
        'English - deskripsi audio setelah ronde pembuka tinju tidak tersedia',
        'English - deskripsi audio dengan pelindung mulut tinju tidak tersedia',
        'English - deskripsi audio selama latihan tinju tidak tersedia',
        'English - deskripsi audio sebelum timbang badan tinju tidak tersedia',
        'English - deskripsi audio setelah timbang badan tinju tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan tinju tidak tersedia',
        'English - deskripsi audio selama ronde gelar tinju tidak tersedia',
        'English - deskripsi audio sebelum ronde terakhir tinju tidak tersedia',
        'English - deskripsi audio setelah ronde terakhir tinju tidak tersedia',
        'English - deskripsi audio dengan balutan tangan tinju tidak tersedia',
        'English - deskripsi audio selama musim tinju tidak tersedia',
        'English - deskripsi audio sebelum memeriksa sarung tangan tinju tidak tersedia',
        'English - deskripsi audio setelah memeriksa sarung tangan tinju tidak tersedia',
        'English - deskripsi audio dengan jubah tinju tidak tersedia',
        'English - deskripsi audio selama pertandingan tinju malam tidak tersedia',
        'English - deskripsi audio sebelum berjalan ke ring tinju tidak tersedia',
        'English - deskripsi audio setelah berjalan ke ring tinju tidak tersedia',
        'English - deskripsi audio dengan medali tinju tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the boxing match unavailable',
        'AD is during the boxing match available',
        'AD before starting the boxing match available',
        '[AD] (commentary selama pertandingan tinju removed)',
        'Deskripsi audio selama pertandingan tinju tersedia',
        'AD is after finishing the boxing match available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the boxing match unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the biathlon unavailable',
        'English - deskripsi audio selama biatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
