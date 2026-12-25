import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus196 pin: a main track stating described audio is not included,
// excluded, omitted or not present, or negating it with "the" between
// the negation and the marker ("without the audio description"), must
// not be labelled AD, or label/pick/restore can swap it with a real AD
// track. Residual of siklus195. A real AD title whose absence wording
// belongs to commentary stays AD, and the CHARACTERISTICS declaration
// stays authoritative over the negated title.
void main() {
  group('siklus196 absence wording is not described audio', () {
    test('not included/excluded/omitted/not present stays not AD', () {
      for (final t in [
        'English - audio description not included',
        'English (AD not included)',
        'Audio Description: not included',
        'English - audio description excluded',
        'English (audio description omitted)',
        'English - AD not present',
        'English without the audio description',
        'This is not the audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary not included',
        'Audio description, commentary excluded',
        'AD included',
        'English [AD]',
        'Audio Description (not commentary)',
        'Without any commentary, audio description',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - audio description not included',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English without any audio description',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
