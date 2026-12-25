import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus243 pin: science/space phrase
// absence (in orbit, during the
// experiment unavailable; di orbit,
// selama eksperimen tidak tersedia)
// is still the main track saying
// described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus242. A real AD title
// whose absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus243 science phrase absence is not described audio', () {
    test('in orbit/selama eksperimen stay not AD', () {
      for (final t in [
        'English - AD is in orbit unavailable',
        'English - AD is at the laboratory unavailable',
        'English - AD is during the experiment unavailable',
        'English - AD is before launch unavailable',
        'English - AD is after landing unavailable',
        'English - AD is with a telescope unavailable',
        'English - AD is in outer space unavailable',
        'English - AD is on the moon unavailable',
        'English - AD is at the observatory unavailable',
        'English - AD is during research unavailable',
        'English - AD is before the mission unavailable',
        'English - AD is after the mission unavailable',
        'English - AD is with a scientist unavailable',
        'English - AD is under the microscope unavailable',
        'English - AD is in the capsule unavailable',
        'English - AD is at the space station unavailable',
        'English - AD is during liftoff unavailable',
        'English - AD is before takeoff unavailable',
        'English - AD is after splashdown unavailable',
        'English - AD is with gravity unavailable',
        'English - AD is in zero gravity unavailable',
        'English - AD is at mission control unavailable',
        'English - AD is during the countdown unavailable',
        'English - AD is on mars unavailable',
        'English - deskripsi audio di orbit tidak tersedia',
        'English - deskripsi audio di laboratorium tidak tersedia',
        'English - deskripsi audio selama eksperimen tidak tersedia',
        'English - deskripsi audio sebelum peluncuran tidak tersedia',
        'English - deskripsi audio setelah pendaratan tidak tersedia',
        'English - deskripsi audio dengan teleskop tidak tersedia',
        'English - deskripsi audio di luar angkasa tidak tersedia',
        'English - deskripsi audio di bulan tidak tersedia',
        'English - deskripsi audio di observatorium tidak tersedia',
        'English - deskripsi audio selama penelitian tidak tersedia',
        'English - deskripsi audio sebelum misi tidak tersedia',
        'English - deskripsi audio setelah misi tidak tersedia',
        'English - deskripsi audio dengan ilmuwan tidak tersedia',
        'English - deskripsi audio di bawah mikroskop tidak tersedia',
        'English - deskripsi audio di kapsul tidak tersedia',
        'English - deskripsi audio di stasiun luar angkasa tidak tersedia',
        'English - deskripsi audio selama lepas landas tidak tersedia',
        'English - deskripsi audio sebelum lepas landas tidak tersedia',
        'English - deskripsi audio setelah pendaratan air tidak tersedia',
        'English - deskripsi audio dengan gravitasi tidak tersedia',
        'English - deskripsi audio tanpa gravitasi tidak tersedia',
        'English - deskripsi audio di landasan peluncuran tidak tersedia',
        'English - deskripsi audio selama hitung mundur tidak tersedia',
        'English - deskripsi audio di mars tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in orbit unavailable',
        'AD is in orbit available',
        'AD during the experiment available',
        '[AD] (commentary at the observatory removed)',
        'Deskripsi audio di orbit tersedia',
        'AD is after landing available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in orbit unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at court unavailable',
        'English - deskripsi audio selama persidangan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
