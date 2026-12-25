import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus268 pin: biathlon phrase
// absence (during the biathlon,
// before starting the biathlon
// unavailable; selama biatlon,
// sebelum memulai biatlon tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus267. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus268 biathlon phrase absence is not described audio', () {
    test('during the biathlon/selama biatlon stay not AD', () {
      for (final t in [
        'English - AD is during the biathlon unavailable',
        'English - AD is before starting the biathlon unavailable',
        'English - AD is after finishing the biathlon unavailable',
        'English - AD is with a biathlon rifle unavailable',
        'English - AD is during a biathlon competition unavailable',
        'English - AD is before the biathlon ski round unavailable',
        'English - AD is after the biathlon shooting round unavailable',
        'English - AD is with biathlon skis unavailable',
        'English - AD is during biathlon training unavailable',
        'English - AD is before the biathlon prone round unavailable',
        'English - AD is after the biathlon prone round unavailable',
        'English - AD is with a biathlon kit bag unavailable',
        'English - AD is during the biathlon relay round unavailable',
        'English - AD is before the biathlon standing round unavailable',
        'English - AD is after the biathlon standing round unavailable',
        'English - AD is with a biathlon number bib unavailable',
        'English - AD is during biathlon season unavailable',
        'English - AD is before checking the biathlon rifle unavailable',
        'English - AD is after checking the biathlon rifle unavailable',
        'English - AD is with biathlon gloves unavailable',
        'English - AD is during a night biathlon unavailable',
        'English - AD is before taking the biathlon ski start unavailable',
        'English - AD is after taking the biathlon ski start unavailable',
        'English - AD is with a biathlon medal unavailable',
        'English - deskripsi audio selama biatlon tidak tersedia',
        'English - deskripsi audio sebelum memulai biatlon tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan biatlon tidak tersedia',
        'English - deskripsi audio dengan senapan biatlon tidak tersedia',
        'English - deskripsi audio selama lomba biatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde ski biatlon tidak tersedia',
        'English - deskripsi audio setelah ronde menembak biatlon tidak tersedia',
        'English - deskripsi audio dengan ski biatlon tidak tersedia',
        'English - deskripsi audio selama latihan biatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde tiarap biatlon tidak tersedia',
        'English - deskripsi audio setelah ronde tiarap biatlon tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan biatlon tidak tersedia',
        'English - deskripsi audio selama ronde estafet biatlon tidak tersedia',
        'English - deskripsi audio sebelum ronde berdiri biatlon tidak tersedia',
        'English - deskripsi audio setelah ronde berdiri biatlon tidak tersedia',
        'English - deskripsi audio dengan nomor dada biatlon tidak tersedia',
        'English - deskripsi audio selama musim biatlon tidak tersedia',
        'English - deskripsi audio sebelum memeriksa senapan biatlon tidak tersedia',
        'English - deskripsi audio setelah memeriksa senapan biatlon tidak tersedia',
        'English - deskripsi audio dengan sarung tangan biatlon tidak tersedia',
        'English - deskripsi audio selama biatlon malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil start ski biatlon tidak tersedia',
        'English - deskripsi audio setelah mengambil start ski biatlon tidak tersedia',
        'English - deskripsi audio dengan medali biatlon tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the biathlon unavailable',
        'AD is during the biathlon available',
        'AD before starting the biathlon available',
        '[AD] (commentary selama biatlon removed)',
        'Deskripsi audio selama biatlon tersedia',
        'AD is after finishing the biathlon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the biathlon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the decathlon unavailable',
        'English - deskripsi audio selama dekatlon tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
