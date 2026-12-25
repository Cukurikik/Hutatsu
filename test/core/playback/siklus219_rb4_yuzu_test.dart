import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus219 pin: concessive/sameness/per-se phrase
// absence (just the same, with that said, despite
// everything, per se unavailable; walau demikian,
// apa pun yang terjadi, dengan sendirinya tidak
// tersedia) is still the main track saying
// described audio is not there, so it must not
// be labelled AD, or label/pick/restore can
// swap it with a real AD track. Residual of
// siklus218. A real AD title whose absence
// wording belongs to commentary stays AD, and
// the CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus219 concessive phrase absence is not described audio', () {
    test('just the same/walau demikian stay not AD', () {
      for (final t in [
        'English - AD is just the same unavailable',
        'English - AD is with that said unavailable',
        'English - AD is that being said unavailable',
        'English - AD is whatever happens unavailable',
        'English - AD is come what may unavailable',
        'English - AD is at all events unavailable',
        'English - AD is in all events unavailable',
        'English - AD is despite everything unavailable',
        'English - AD is in spite of everything unavailable',
        'English - AD is irrespective unavailable',
        'English - AD is notwithstanding unavailable',
        'English - AD is for all that unavailable',
        'English - AD is with all that unavailable',
        'English - AD is even then unavailable',
        'English - AD is still and all unavailable',
        'English - AD is taking everything into account unavailable',
        'English - AD is in the balance unavailable',
        'English - AD is in the same vein unavailable',
        'English - AD is along the same lines unavailable',
        'English - AD is in like manner unavailable',
        'English - AD is in a similar vein unavailable',
        'English - AD is after a fashion unavailable',
        'English - AD is per se unavailable',
        'English - AD is in itself unavailable',
        'English - AD is of itself unavailable',
        'English - AD is in and of itself unavailable',
        'English - AD is by itself unavailable',
        'English - AD is on its own unavailable',
        'English - AD is in its own right unavailable',
        'English - deskripsi audio walau demikian tidak tersedia',
        'English - deskripsi audio apa pun yang terjadi tidak tersedia',
        'English - deskripsi audio pendeknya tidak tersedia',
        'English - deskripsi audio secara garis besar tidak tersedia',
        'English - deskripsi audio garis besarnya tidak tersedia',
        'English - deskripsi audio intinya saja tidak tersedia',
        'English - deskripsi audio sejujurnya saja tidak tersedia',
        'English - deskripsi audio terus terang saja tidak tersedia',
        'English - deskripsi audio begitu saja tidak tersedia',
        'English - deskripsi audio demikian adanya tidak tersedia',
        'English - deskripsi audio dengan sendirinya tidak tersedia',
        'English - deskripsi audio pada dirinya sendiri tidak tersedia',
        'English - deskripsi audio secara tersendiri tidak tersedia',
        'English - deskripsi audio tersendiri tidak tersedia',
        'English - deskripsi audio sendiri saja tidak tersedia',
        'English - deskripsi audio begitu pula tidak tersedia',
        'English - deskripsi audio sama halnya tidak tersedia',
        'English - deskripsi audio hal yang sama tidak tersedia',
        'English - deskripsi audio sejalan dengan itu tidak tersedia',
        'English - deskripsi audio selaras dengan itu tidak tersedia',
        'English - deskripsi audio berkaitan dengan itu tidak tersedia',
        'English - deskripsi audio terkait hal itu tidak tersedia',
        'English - deskripsi audio soal itu tidak tersedia',
        'English - deskripsi audio mengenai hal itu tidak tersedia',
        'English - deskripsi audio tentang hal itu tidak tersedia',
        'English - deskripsi audio perihal itu tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is just the same unavailable',
        'AD is just the same available',
        'AD despite everything available',
        '[AD] (commentary per se removed)',
        'Deskripsi audio walau demikian tersedia',
        'AD is per se available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is just the same unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in every sense unavailable',
        'English - deskripsi audio dalam arti sebenarnya tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
