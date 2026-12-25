import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus200 pin: absence wording split from the marker by a time
// adverb (currently/presently/temporarily, saat ini/sementara)
// is still the main track saying described audio is not there
// right now, so it must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of siklus199
// (non-adjacent negation). A real AD title whose absence wording
// belongs to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative over the negated title.
void main() {
  group('siklus200 adverb-split absence is not described audio', () {
    test('currently/presently/temporarily/saat ini stay not AD', () {
      for (final t in [
        'English - AD is currently unavailable',
        'English - audio description is currently not available',
        'English - AD currently unavailable',
        'English - deskripsi audio saat ini tidak tersedia',
        'English - AD is not currently available',
        'English - audio description currently missing',
        'English - AD track is currently unavailable',
        'English - deskripsi audio saat ini belum tersedia',
        'English - AD is presently unavailable',
        'English - audio description is temporarily unavailable',
        'English - AD temporarily unavailable',
        'English - deskripsi audio sementara tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary currently unavailable',
        'AD currently available',
        'Audio description is currently available',
        '[AD] commentary temporarily unavailable',
        'Deskripsi audio tersedia saat ini',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is currently unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - audio description missing',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
