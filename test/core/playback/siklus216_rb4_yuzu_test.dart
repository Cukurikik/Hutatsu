import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus216 pin: speaking / normative phrase absence
// (strictly speaking, personally, in my experience,
// on average, truth be told unavailable; pada
// umumnya, dasarnya, pendek kata, seharusnya,
// biasanya-biasa tidak tersedia) is still the main
// track saying described audio is not there, so it
// must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of
// siklus215. A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus216 speaking phrase absence is not described audio', () {
    test('strictly speaking/on average/seharusnya stay not AD', () {
      for (final t in [
        'English - AD is to be precise unavailable',
        'English - AD is strictly speaking unavailable',
        'English - AD is generally speaking unavailable',
        'English - AD is broadly speaking unavailable',
        'English - AD is frankly speaking unavailable',
        'English - AD is honestly speaking unavailable',
        'English - AD is personally unavailable',
        'English - AD is personally speaking unavailable',
        'English - AD is in my experience unavailable',
        'English - AD is from experience unavailable',
        'English - AD is as a matter of course unavailable',
        'English - AD is in the main unavailable',
        'English - AD is on average unavailable',
        'English - AD is to tell the truth unavailable',
        'English - AD is truth be told unavailable',
        'English - deskripsi audio pada umumnya tidak tersedia',
        'English - deskripsi audio dasarnya tidak tersedia',
        'English - deskripsi audio pendek kata tidak tersedia',
        'English - deskripsi audio sebaiknya tidak tersedia',
        'English - deskripsi audio idealnya tidak tersedia',
        'English - deskripsi audio seharusnya tidak tersedia',
        'English - deskripsi audio sepatutnya tidak tersedia',
        'English - deskripsi audio selayaknya tidak tersedia',
        'English - deskripsi audio wajarnya tidak tersedia',
        'English - deskripsi audio lazimnya tidak tersedia',
        'English - deskripsi audio kebiasaannya tidak tersedia',
        'English - deskripsi audio biasa tidak tersedia',
        'English - deskripsi audio tipikalnya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is strictly speaking unavailable',
        'AD is strictly speaking available',
        'AD on average available',
        '[AD] (commentary truth be told removed)',
        'Deskripsi audio seharusnya tersedia',
        'AD is personally available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is strictly speaking unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is typically unavailable',
        'English - deskripsi audio biasanya tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
