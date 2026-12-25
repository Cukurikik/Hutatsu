import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus260 pin: archery phrase
// absence (during archery, before
// shooting an arrow unavailable;
// selama memanah, sebelum
// menembakkan anak panah tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus259. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus260 archery phrase absence is not described audio', () {
    test('during archery/selama memanah stay not AD', () {
      for (final t in [
        'English - AD is during archery unavailable',
        'English - AD is before shooting an arrow unavailable',
        'English - AD is after shooting an arrow unavailable',
        'English - AD is with a bow unavailable',
        'English - AD is during an archery session unavailable',
        'English - AD is before drawing the bow unavailable',
        'English - AD is after drawing the bow unavailable',
        'English - AD is with a quiver unavailable',
        'English - AD is during target practice unavailable',
        'English - AD is before aiming at the target unavailable',
        'English - AD is after aiming at the target unavailable',
        'English - AD is with an arm guard unavailable',
        'English - AD is during a bow hunt unavailable',
        'English - AD is before nocking an arrow unavailable',
        'English - AD is after nocking an arrow unavailable',
        'English - AD is with a range pass unavailable',
        'English - AD is during archery season unavailable',
        'English - AD is before checking the string unavailable',
        'English - AD is after checking the string unavailable',
        'English - AD is with archery gloves unavailable',
        'English - AD is during night archery unavailable',
        'English - AD is before taking the stance unavailable',
        'English - AD is after taking the stance unavailable',
        'English - AD is with a score card unavailable',
        'English - deskripsi audio selama memanah tidak tersedia',
        'English - deskripsi audio sebelum menembakkan anak panah tidak tersedia',
        'English - deskripsi audio setelah menembakkan anak panah tidak tersedia',
        'English - deskripsi audio dengan busur tidak tersedia',
        'English - deskripsi audio selama sesi memanah tidak tersedia',
        'English - deskripsi audio sebelum menarik busur tidak tersedia',
        'English - deskripsi audio setelah menarik busur tidak tersedia',
        'English - deskripsi audio dengan tabung panah tidak tersedia',
        'English - deskripsi audio selama latihan sasaran tidak tersedia',
        'English - deskripsi audio sebelum membidik sasaran tidak tersedia',
        'English - deskripsi audio setelah membidik sasaran tidak tersedia',
        'English - deskripsi audio dengan pelindung lengan tidak tersedia',
        'English - deskripsi audio selama berburu dengan busur tidak tersedia',
        'English - deskripsi audio sebelum memasang anak panah tidak tersedia',
        'English - deskripsi audio setelah memasang anak panah tidak tersedia',
        'English - deskripsi audio dengan kartu lapangan panahan tidak tersedia',
        'English - deskripsi audio selama musim memanah tidak tersedia',
        'English - deskripsi audio sebelum memeriksa tali busur tidak tersedia',
        'English - deskripsi audio setelah memeriksa tali busur tidak tersedia',
        'English - deskripsi audio dengan sarung tangan memanah tidak tersedia',
        'English - deskripsi audio selama memanah malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil sikap tidak tersedia',
        'English - deskripsi audio setelah mengambil sikap tidak tersedia',
        'English - deskripsi audio dengan kartu skor tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during archery unavailable',
        'AD is during archery available',
        'AD before shooting an arrow available',
        '[AD] (commentary selama memanah removed)',
        'Deskripsi audio selama memanah tersedia',
        'AD is after shooting an arrow available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during archery unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during surfing unavailable',
        'English - deskripsi audio selama berselancar tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
