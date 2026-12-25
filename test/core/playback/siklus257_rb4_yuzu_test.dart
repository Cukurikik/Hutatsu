import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus257 pin: rock climbing
// phrase absence (during rock
// climbing, before climbing the
// cliff unavailable; selama
// memanjat tebing, sebelum
// memanjat tebing tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus256. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus257 rock climbing phrase absence is not described audio', () {
    test('during rock climbing/selama memanjat tebing stay not AD', () {
      for (final t in [
        'English - AD is during rock climbing unavailable',
        'English - AD is before climbing the cliff unavailable',
        'English - AD is after climbing the cliff unavailable',
        'English - AD is with a climbing rope unavailable',
        'English - AD is during a climbing trip unavailable',
        'English - AD is before tying the knot unavailable',
        'English - AD is after tying the knot unavailable',
        'English - AD is with a harness unavailable',
        'English - AD is during the ascent unavailable',
        'English - AD is before reaching the summit unavailable',
        'English - AD is after reaching the summit unavailable',
        'English - AD is with a carabiner unavailable',
        'English - AD is during a bouldering session unavailable',
        'English - AD is before chalking the hands unavailable',
        'English - AD is after chalking the hands unavailable',
        'English - AD is with climbing shoes unavailable',
        'English - AD is during wall climbing unavailable',
        'English - AD is before belaying the partner unavailable',
        'English - AD is after belaying the partner unavailable',
        'English - AD is with a helmet unavailable',
        'English - AD is during climbing season unavailable',
        'English - AD is before checking the anchor unavailable',
        'English - AD is after checking the anchor unavailable',
        'English - AD is with a belay device unavailable',
        'English - deskripsi audio selama memanjat tebing tidak tersedia',
        'English - deskripsi audio sebelum memanjat tebing tidak tersedia',
        'English - deskripsi audio setelah memanjat tebing tidak tersedia',
        'English - deskripsi audio dengan tali panjat tidak tersedia',
        'English - deskripsi audio selama perjalanan memanjat tidak tersedia',
        'English - deskripsi audio sebelum mengikat simpul tidak tersedia',
        'English - deskripsi audio setelah mengikat simpul tidak tersedia',
        'English - deskripsi audio dengan tali pengaman tidak tersedia',
        'English - deskripsi audio selama pendakian tebing tidak tersedia',
        'English - deskripsi audio sebelum mencapai puncak tidak tersedia',
        'English - deskripsi audio setelah mencapai puncak tidak tersedia',
        'English - deskripsi audio dengan karabiner tidak tersedia',
        'English - deskripsi audio selama memanjat batu tidak tersedia',
        'English - deskripsi audio sebelum mengapur tangan tidak tersedia',
        'English - deskripsi audio setelah mengapur tangan tidak tersedia',
        'English - deskripsi audio dengan sepatu panjat tidak tersedia',
        'English - deskripsi audio selama memanjat dinding tidak tersedia',
        'English - deskripsi audio sebelum mengamankan pasangan tidak tersedia',
        'English - deskripsi audio setelah mengamankan pasangan tidak tersedia',
        'English - deskripsi audio dengan helm panjat tidak tersedia',
        'English - deskripsi audio selama musim memanjat tidak tersedia',
        'English - deskripsi audio sebelum memeriksa jangkar tidak tersedia',
        'English - deskripsi audio setelah memeriksa jangkar tidak tersedia',
        'English - deskripsi audio dengan perangkat pengaman tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during rock climbing unavailable',
        'AD is during rock climbing available',
        'AD before climbing the cliff available',
        '[AD] (commentary selama memanjat tebing removed)',
        'Deskripsi audio selama memanjat tebing tersedia',
        'AD is after climbing the cliff available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during rock climbing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during camping unavailable',
        'English - deskripsi audio selama berkemah tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
