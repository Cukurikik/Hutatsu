import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus204 pin: stance-adverb / long-phrase absence (not
// anymore, actually/really/basically/essentially/literally/
// unfortunately/sadly/apparently/definitely/clearly unavailable,
// memang/sebenarnya/sayangnya/ternyata/nyatanya tidak tersedia,
// will no longer be available, will not be / won't be included,
// never available, tidak akan (pernah) tersedia) is still the
// main track saying described audio is not there, so it must
// not be labelled AD, or label/pick/restore can swap it with a
// real AD track. Residual of siklus203. A real AD title whose
// absence wording belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus204 stance-adverb absence is not described audio', () {
    test('not anymore/actually/never/will no longer stay not AD', () {
      for (final t in [
        'English - audio description not anymore',
        'English - AD not anymore',
        'English - AD is actually unavailable',
        'English - AD actually unavailable',
        'English - AD is really unavailable',
        'English - AD is basically unavailable',
        'English - AD is essentially unavailable',
        'English - AD is literally unavailable',
        'English - AD is unfortunately unavailable',
        'English - AD is sadly unavailable',
        'English - AD is apparently unavailable',
        'English - AD is definitely unavailable',
        'English - AD is clearly unavailable',
        'English - deskripsi audio memang tidak tersedia',
        'English - deskripsi audio sebenarnya tidak tersedia',
        'English - deskripsi audio sayangnya tidak tersedia',
        'English - deskripsi audio ternyata tidak tersedia',
        'English - deskripsi audio nyatanya tidak tersedia',
        'English - AD will no longer be available',
        'English - AD will not be included',
        'English - AD will not be provided',
        "English - AD won't be included",
        'English - AD never available',
        'English - AD is never included',
        'English - AD is never available',
        'English - deskripsi audio tidak akan tersedia',
        'English - deskripsi audio tidak akan pernah tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is actually unavailable',
        'AD is actually available',
        '[AD] (commentary not anymore)',
        'AD never commentary',
        'Deskripsi audio memang tersedia',
        'AD will be included',
        'AD is really good',
        'AD has been permanently restored',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is actually unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is unavailable anymore',
        'English - deskripsi audio tidak tersedia lagi',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
