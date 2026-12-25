import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus217 pin: speaking-qualifier phrase absence
// (so to speak, as it were, to be frank, to put it
// mildly, figuratively speaking, without a doubt,
// by far, if anything unavailable; bisa dibilang,
// jujur saja, blak-blakan, secara harfiah,
// sederhananya tidak tersedia) is still the main
// track saying described audio is not there, so it
// must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of
// siklus216. A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus217 qualifier phrase absence is not described audio', () {
    test('so to speak/without a doubt/bisa dibilang stay not AD', () {
      for (final t in [
        'English - AD is so to speak unavailable',
        'English - AD is as it were unavailable',
        'English - AD is to be frank unavailable',
        'English - AD is to be blunt unavailable',
        'English - AD is to be candid unavailable',
        'English - AD is to put it mildly unavailable',
        'English - AD is to put it bluntly unavailable',
        'English - AD is to say the least unavailable',
        'English - AD is figuratively speaking unavailable',
        'English - AD is metaphorically speaking unavailable',
        'English - AD is literally speaking unavailable',
        'English - AD is technically speaking unavailable',
        'English - AD is practically speaking unavailable',
        'English - AD is in a manner of speaking unavailable',
        'English - AD is for want of a better word unavailable',
        'English - AD is without a doubt unavailable',
        'English - AD is no doubt unavailable',
        'English - AD is doubtless unavailable',
        'English - AD is beyond question unavailable',
        'English - AD is by far unavailable',
        'English - AD is hands down unavailable',
        'English - AD is more or less unavailable',
        'English - AD is if anything unavailable',
        'English - AD is if at all unavailable',
        'English - deskripsi audio bisa dibilang tidak tersedia',
        'English - deskripsi audio boleh dibilang tidak tersedia',
        'English - deskripsi audio dapat dikatakan tidak tersedia',
        'English - deskripsi audio bisa dikatakan tidak tersedia',
        'English - deskripsi audio jujur saja tidak tersedia',
        'English - deskripsi audio blak-blakan tidak tersedia',
        'English - deskripsi audio apa adanya tidak tersedia',
        'English - deskripsi audio seadanya tidak tersedia',
        'English - deskripsi audio secara harfiah tidak tersedia',
        'English - deskripsi audio secara kiasan tidak tersedia',
        'English - deskripsi audio secara teknis tidak tersedia',
        'English - deskripsi audio secara praktis tidak tersedia',
        'English - deskripsi audio dengan jujur tidak tersedia',
        'English - deskripsi audio sejujur-jujurnya tidak tersedia',
        'English - deskripsi audio sederhananya tidak tersedia',
        'English - deskripsi audio gampangnya tidak tersedia',
        'English - deskripsi audio mudahnya tidak tersedia',
        'English - deskripsi audio sebenar-benarnya tidak tersedia',
        'English - deskripsi audio sebetul-betulnya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is so to speak unavailable',
        'AD is so to speak available',
        'AD by far available',
        '[AD] (commentary without a doubt removed)',
        'Deskripsi audio bisa dibilang tersedia',
        'AD is doubtless available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is so to speak unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is strictly speaking unavailable',
        'English - deskripsi audio pada umumnya tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
