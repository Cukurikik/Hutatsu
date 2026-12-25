import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus195 pin: a main track negating described audio with an article
// or "any" between the negation and the marker ("without any audio
// description", "not an audio description track") must not be labelled
// AD, or label/pick/restore can swap it with a real AD track. Residual
// of siklus194. A real AD title whose negation belongs to commentary,
// or "not only ...", stays AD, and the CHARACTERISTICS declaration
// stays authoritative over the negated title.
void main() {
  group('siklus195 article negation is not described audio', () {
    test('negation plus any/an/a before the marker stays not AD', () {
      for (final t in [
        'English without any audio description',
        'English (without any AD)',
        'This is not an audio description track',
        'English - not a described audio track',
        'English, never any audio description',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and adjacent negation are unchanged', () {
      for (final t in [
        'English [AD] without commentary',
        'English (Audio Description, not commentary)',
        'Not only audio description but also commentary',
        'Without any commentary, audio description',
        'English [AD]',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English without any audio description',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'Indonesia (Tanpa deskripsi audio)',
        'English (No AD)',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
