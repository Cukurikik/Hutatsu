import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus258 pin: skiing phrase
// absence (during skiing, before
// skiing down the slope
// unavailable; selama bermain
// ski, sebelum meluncur di
// lereng tidak tersedia) is
// still the main track saying
// described audio is not there,
// so it must not be labelled AD,
// or label/pick/restore can swap
// it with a real AD track.
// Residual of siklus257. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus258 skiing phrase absence is not described audio', () {
    test('during skiing/selama bermain ski stay not AD', () {
      for (final t in [
        'English - AD is during skiing unavailable',
        'English - AD is before skiing down the slope unavailable',
        'English - AD is after skiing down the slope unavailable',
        'English - AD is with ski poles unavailable',
        'English - AD is during a skiing trip unavailable',
        'English - AD is before riding the chairlift unavailable',
        'English - AD is after riding the chairlift unavailable',
        'English - AD is with ski boots unavailable',
        'English - AD is during the descent unavailable',
        'English - AD is before reaching the lodge unavailable',
        'English - AD is after reaching the lodge unavailable',
        'English - AD is with goggles unavailable',
        'English - AD is during a powder session unavailable',
        'English - AD is before waxing the skis unavailable',
        'English - AD is after waxing the skis unavailable',
        'English - AD is with a ski pass unavailable',
        'English - AD is during ski season unavailable',
        'English - AD is before checking the bindings unavailable',
        'English - AD is after checking the bindings unavailable',
        'English - AD is with ski gloves unavailable',
        'English - AD is during night skiing unavailable',
        'English - AD is before taking the gondola unavailable',
        'English - AD is after taking the gondola unavailable',
        'English - AD is with a lift ticket unavailable',
        'English - deskripsi audio selama bermain ski tidak tersedia',
        'English - deskripsi audio sebelum meluncur di lereng tidak tersedia',
        'English - deskripsi audio setelah meluncur di lereng tidak tersedia',
        'English - deskripsi audio dengan tongkat ski tidak tersedia',
        'English - deskripsi audio selama perjalanan ski tidak tersedia',
        'English - deskripsi audio sebelum menaiki lift ski tidak tersedia',
        'English - deskripsi audio setelah menaiki lift ski tidak tersedia',
        'English - deskripsi audio dengan sepatu ski tidak tersedia',
        'English - deskripsi audio selama penurunan lereng tidak tersedia',
        'English - deskripsi audio sebelum mencapai pondok ski tidak tersedia',
        'English - deskripsi audio setelah mencapai pondok ski tidak tersedia',
        'English - deskripsi audio dengan kacamata ski tidak tersedia',
        'English - deskripsi audio selama sesi salju bubuk tidak tersedia',
        'English - deskripsi audio sebelum melilin ski tidak tersedia',
        'English - deskripsi audio setelah melilin ski tidak tersedia',
        'English - deskripsi audio dengan kartu ski tidak tersedia',
        'English - deskripsi audio selama musim ski tidak tersedia',
        'English - deskripsi audio sebelum memeriksa pengikat ski tidak tersedia',
        'English - deskripsi audio setelah memeriksa pengikat ski tidak tersedia',
        'English - deskripsi audio dengan sarung tangan ski tidak tersedia',
        'English - deskripsi audio selama ski malam tidak tersedia',
        'English - deskripsi audio sebelum menaiki gondola tidak tersedia',
        'English - deskripsi audio setelah menaiki gondola tidak tersedia',
        'English - deskripsi audio dengan tiket lift tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during skiing unavailable',
        'AD is during skiing available',
        'AD before skiing down the slope available',
        '[AD] (commentary selama bermain ski removed)',
        'Deskripsi audio selama bermain ski tersedia',
        'AD is after skiing down the slope available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during skiing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during rock climbing unavailable',
        'English - deskripsi audio selama memanjat tebing tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
