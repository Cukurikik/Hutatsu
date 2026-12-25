import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus262 pin: marathon phrase
// absence (during the marathon,
// before starting the marathon
// unavailable; selama maraton,
// sebelum memulai maraton tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus261. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus262 marathon phrase absence is not described audio', () {
    test('during the marathon/selama maraton stay not AD', () {
      for (final t in [
        'English - AD is during the marathon unavailable',
        'English - AD is before starting the marathon unavailable',
        'English - AD is after finishing the marathon unavailable',
        'English - AD is with a race bib unavailable',
        'English - AD is during a marathon race unavailable',
        'English - AD is before crossing the start line unavailable',
        'English - AD is after crossing the finish line unavailable',
        'English - AD is with a hydration belt unavailable',
        'English - AD is during marathon training unavailable',
        'English - AD is before tying the running shoes unavailable',
        'English - AD is after tying the running shoes unavailable',
        'English - AD is with a pace chart unavailable',
        'English - AD is during a long run unavailable',
        'English - AD is before pinning the bib number unavailable',
        'English - AD is after pinning the bib number unavailable',
        'English - AD is with a timing chip unavailable',
        'English - AD is during marathon season unavailable',
        'English - AD is before checking the course map unavailable',
        'English - AD is after checking the course map unavailable',
        'English - AD is with running gloves unavailable',
        'English - AD is during a night marathon unavailable',
        'English - AD is before taking the start position unavailable',
        'English - AD is after taking the start position unavailable',
        'English - AD is with a finisher medal unavailable',
        'English - deskripsi audio selama maraton tidak tersedia',
        'English - deskripsi audio sebelum memulai maraton tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan maraton tidak tersedia',
        'English - deskripsi audio dengan nomor dada tidak tersedia',
        'English - deskripsi audio selama lomba maraton tidak tersedia',
        'English - deskripsi audio sebelum melewati garis start tidak tersedia',
        'English - deskripsi audio setelah melewati garis finis tidak tersedia',
        'English - deskripsi audio dengan sabuk hidrasi tidak tersedia',
        'English - deskripsi audio selama latihan maraton tidak tersedia',
        'English - deskripsi audio sebelum mengikat sepatu lari tidak tersedia',
        'English - deskripsi audio setelah mengikat sepatu lari tidak tersedia',
        'English - deskripsi audio dengan tabel pace tidak tersedia',
        'English - deskripsi audio selama lari jarak jauh tidak tersedia',
        'English - deskripsi audio sebelum memasang nomor dada tidak tersedia',
        'English - deskripsi audio setelah memasang nomor dada tidak tersedia',
        'English - deskripsi audio dengan chip waktu tidak tersedia',
        'English - deskripsi audio selama musim maraton tidak tersedia',
        'English - deskripsi audio sebelum memeriksa peta rute tidak tersedia',
        'English - deskripsi audio setelah memeriksa peta rute tidak tersedia',
        'English - deskripsi audio dengan sarung tangan lari tidak tersedia',
        'English - deskripsi audio selama maraton malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil posisi start tidak tersedia',
        'English - deskripsi audio setelah mengambil posisi start tidak tersedia',
        'English - deskripsi audio dengan medali finisher tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the marathon unavailable',
        'AD is during the marathon available',
        'AD before starting the marathon available',
        '[AD] (commentary selama maraton removed)',
        'Deskripsi audio selama maraton tersedia',
        'AD is after finishing the marathon available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the marathon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during fencing unavailable',
        'English - deskripsi audio selama anggar tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
