import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus197 pin: a main track stating described audio is missing, not
// provided, not offered or removed, or in Indonesian not included
// (tidak disertakan / tidak termasuk), must not be labelled AD, or
// label/pick/restore can swap it with a real AD track. Residual of
// siklus196. A real AD title whose absence wording belongs to
// commentary stays AD, and the CHARACTERISTICS declaration stays
// authoritative over the negated title.
void main() {
  group('siklus197 absence wording is not described audio', () {
    test('missing/not provided/not offered/removed stays not AD', () {
      for (final t in [
        'English - audio description missing',
        'English (AD missing)',
        'Audio Description: missing',
        'English - audio description not provided',
        'English (AD not provided)',
        'Audio Description not offered',
        'English - audio description removed',
        'English (AD removed)',
        'English - deskripsi audio tidak disertakan',
        'English (AD tidak disertakan)',
        'Deskripsi audio tidak termasuk',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary missing',
        'Audio description, commentary removed',
        'AD provided',
        'English [AD]',
        'Audio Description (not commentary)',
        'Without any commentary, audio description',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - audio description missing',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - audio description not included',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
