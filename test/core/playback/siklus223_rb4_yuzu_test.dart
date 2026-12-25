import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus223 pin: frequency/degree phrase
// absence (more often than not, on rare
// occasions, on a regular basis, to a large
// degree unavailable; singkat kata, secara
// singkat, secara jelas, secara mutlak
// tidak tersedia) is still the main track
// saying described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it with a
// real AD track. Residual of siklus222.
// A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus223 frequency phrase absence is not described audio', () {
    test('more often than not/singkat kata stay not AD', () {
      for (final t in [
        'English - AD is more often than not unavailable',
        'English - AD is in the vast majority of cases unavailable',
        'English - AD is in the majority of cases unavailable',
        'English - AD is in certain cases unavailable',
        'English - AD is in rare cases unavailable',
        'English - AD is on rare occasions unavailable',
        'English - AD is on several occasions unavailable',
        'English - AD is on numerous occasions unavailable',
        'English - AD is on multiple occasions unavailable',
        'English - AD is at regular intervals unavailable',
        'English - AD is on a regular basis unavailable',
        'English - AD is on a daily basis unavailable',
        'English - AD is on a permanent basis unavailable',
        'English - AD is on a temporary basis unavailable',
        'English - AD is as a rule of thumb unavailable',
        'English - AD is for the greater part unavailable',
        'English - AD is in large measure unavailable',
        'English - AD is in great measure unavailable',
        'English - AD is to a large degree unavailable',
        'English - AD is to a great degree unavailable',
        'English - AD is to a considerable extent unavailable',
        'English - AD is to a significant extent unavailable',
        'English - AD is to a notable extent unavailable',
        'English - AD is to a remarkable extent unavailable',
        'English - deskripsi audio singkat kata tidak tersedia',
        'English - deskripsi audio secara singkat tidak tersedia',
        'English - deskripsi audio secara ringkas tidak tersedia',
        'English - deskripsi audio secara jelas tidak tersedia',
        'English - deskripsi audio secara nyata tidak tersedia',
        'English - deskripsi audio secara tegas tidak tersedia',
        'English - deskripsi audio secara pasti tidak tersedia',
        'English - deskripsi audio secara mutlak tidak tersedia',
        'English - deskripsi audio secara penuh tidak tersedia',
        'English - deskripsi audio secara lengkap tidak tersedia',
        'English - deskripsi audio secara mendalam tidak tersedia',
        'English - deskripsi audio secara rinci tidak tersedia',
        'English - deskripsi audio secara spesifik tidak tersedia',
        'English - deskripsi audio secara khusus tidak tersedia',
        'English - deskripsi audio secara terbatas tidak tersedia',
        'English - deskripsi audio secara luas tidak tersedia',
        'English - deskripsi audio secara prinsip tidak tersedia',
        'English - deskripsi audio secara teoritis tidak tersedia',
        'English - deskripsi audio secara formal tidak tersedia',
        'English - deskripsi audio secara informal tidak tersedia',
        'English - deskripsi audio secara serius tidak tersedia',
        'English - deskripsi audio secara benar tidak tersedia',
        'English - deskripsi audio secara tepat tidak tersedia',
        'English - deskripsi audio secara akurat tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is more often than not unavailable',
        'AD is more often than not available',
        'AD on a regular basis available',
        '[AD] (commentary on rare occasions removed)',
        'Deskripsi audio singkat kata tersedia',
        'AD is to a large degree available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is more often than not unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is probably unavailable',
        'English - deskripsi audio kemungkinan besar tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
