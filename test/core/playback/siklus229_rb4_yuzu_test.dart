import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus229 pin: manner/attitude phrase
// absence (with great care, in good
// faith, in silence unavailable; dengan
// penuh hormat, dalam diam, secara
// diam-diam tidak tersedia) is still
// the main track saying described audio
// is not there, so it must not be
// labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus228. A real AD
// title whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus229 manner phrase absence is not described audio', () {
    test('with great care/dengan penuh hormat stay not AD', () {
      for (final t in [
        'English - AD is with great care unavailable',
        'English - AD is with due care unavailable',
        'English - AD is with extreme caution unavailable',
        'English - AD is with utmost care unavailable',
        'English - AD is with all due respect unavailable',
        'English - AD is in good faith unavailable',
        'English - AD is in bad faith unavailable',
        'English - AD is in earnest unavailable',
        'English - AD is in jest unavailable',
        'English - AD is in fun unavailable',
        'English - AD is for fun unavailable',
        'English - AD is for real unavailable',
        'English - AD is in anger unavailable',
        'English - AD is in sorrow unavailable',
        'English - AD is in joy unavailable',
        'English - AD is in silence unavailable',
        'English - AD is in secret unavailable',
        'English - AD is in private unavailable',
        'English - AD is in public unavailable',
        'English - AD is in person unavailable',
        'English - AD is in writing unavailable',
        'English - AD is with pleasure unavailable',
        'English - AD is with regret unavailable',
        'English - AD is with confidence unavailable',
        'English - deskripsi audio dengan penuh kehati-hatian tidak tersedia',
        'English - deskripsi audio dengan sangat hati-hati tidak tersedia',
        'English - deskripsi audio dengan penuh hormat tidak tersedia',
        'English - deskripsi audio dengan segala hormat tidak tersedia',
        'English - deskripsi audio dengan itikad baik tidak tersedia',
        'English - deskripsi audio dengan sungguh-sungguh tidak tersedia',
        'English - deskripsi audio dengan bercanda tidak tersedia',
        'English - deskripsi audio dalam diam tidak tersedia',
        'English - deskripsi audio dalam rahasia tidak tersedia',
        'English - deskripsi audio secara diam-diam tidak tersedia',
        'English - deskripsi audio secara terbuka tidak tersedia',
        'English - deskripsi audio secara tertulis tidak tersedia',
        'English - deskripsi audio secara lisan tidak tersedia',
        'English - deskripsi audio dengan marah tidak tersedia',
        'English - deskripsi audio dengan sedih tidak tersedia',
        'English - deskripsi audio dengan gembira tidak tersedia',
        'English - deskripsi audio dengan senang hati tidak tersedia',
        'English - deskripsi audio dengan berat hati tidak tersedia',
        'English - deskripsi audio dengan lapang dada tidak tersedia',
        'English - deskripsi audio dengan tulus hati tidak tersedia',
        'English - deskripsi audio dengan sepenuh hati tidak tersedia',
        'English - deskripsi audio dengan setulus hati tidak tersedia',
        'English - deskripsi audio dengan ikhlas tidak tersedia',
        'English - deskripsi audio dengan percaya diri tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is with great care unavailable',
        'AD is with great care available',
        'AD in good faith available',
        '[AD] (commentary in silence removed)',
        'Deskripsi audio dengan penuh hormat tersedia',
        'AD is in person available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is with great care unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is on the horizon unavailable',
        'English - deskripsi audio dalam proses tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
