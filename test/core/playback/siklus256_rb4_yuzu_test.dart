import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus256 pin: camping phrase
// absence (during camping,
// before pitching the tent
// unavailable; selama berkemah,
// sebelum mendirikan tenda
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus255. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus256 camping phrase absence is not described audio', () {
    test('during camping/selama berkemah stay not AD', () {
      for (final t in [
        'English - AD is during camping unavailable',
        'English - AD is before pitching the tent unavailable',
        'English - AD is after pitching the tent unavailable',
        'English - AD is with a tent unavailable',
        'English - AD is during a camping trip unavailable',
        'English - AD is before lighting the campfire unavailable',
        'English - AD is after lighting the campfire unavailable',
        'English - AD is with a campfire unavailable',
        'English - AD is during the night outdoors unavailable',
        'English - AD is before setting up camp unavailable',
        'English - AD is after setting up camp unavailable',
        'English - AD is with a sleeping bag unavailable',
        'English - AD is during a campsite stay unavailable',
        'English - AD is before hiking to the campsite unavailable',
        'English - AD is after hiking to the campsite unavailable',
        'English - AD is with a camping chair unavailable',
        'English - AD is during tent camping unavailable',
        'English - AD is before folding the tent unavailable',
        'English - AD is after folding the tent unavailable',
        'English - AD is with a lantern unavailable',
        'English - AD is during camping season unavailable',
        'English - AD is before packing the gear unavailable',
        'English - AD is after packing the gear unavailable',
        'English - AD is with a camp stove unavailable',
        'English - deskripsi audio selama berkemah tidak tersedia',
        'English - deskripsi audio sebelum mendirikan tenda tidak tersedia',
        'English - deskripsi audio setelah mendirikan tenda tidak tersedia',
        'English - deskripsi audio dengan tenda tidak tersedia',
        'English - deskripsi audio selama perjalanan berkemah tidak tersedia',
        'English - deskripsi audio sebelum menyalakan api unggun tidak tersedia',
        'English - deskripsi audio setelah menyalakan api unggun tidak tersedia',
        'English - deskripsi audio dengan api unggun tidak tersedia',
        'English - deskripsi audio selama malam di alam terbuka tidak tersedia',
        'English - deskripsi audio sebelum mendirikan perkemahan tidak tersedia',
        'English - deskripsi audio setelah mendirikan perkemahan tidak tersedia',
        'English - deskripsi audio dengan kantong tidur tidak tersedia',
        'English - deskripsi audio selama menginap di perkemahan tidak tersedia',
        'English - deskripsi audio sebelum berjalan ke perkemahan tidak tersedia',
        'English - deskripsi audio setelah berjalan ke perkemahan tidak tersedia',
        'English - deskripsi audio dengan kursi kemah tidak tersedia',
        'English - deskripsi audio selama berkemah dengan tenda tidak tersedia',
        'English - deskripsi audio sebelum melipat tenda tidak tersedia',
        'English - deskripsi audio setelah melipat tenda tidak tersedia',
        'English - deskripsi audio dengan lentera tidak tersedia',
        'English - deskripsi audio selama musim berkemah tidak tersedia',
        'English - deskripsi audio sebelum mengemas perlengkapan tidak tersedia',
        'English - deskripsi audio setelah mengemas perlengkapan tidak tersedia',
        'English - deskripsi audio dengan kompor kemah tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during camping unavailable',
        'AD is during camping available',
        'AD before pitching the tent available',
        '[AD] (commentary selama berkemah removed)',
        'Deskripsi audio selama berkemah tersedia',
        'AD is after pitching the tent available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during camping unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during chess unavailable',
        'English - deskripsi audio selama catur tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
