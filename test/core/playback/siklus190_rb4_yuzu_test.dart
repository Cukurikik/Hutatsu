import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus190 pin: a main track whose title explicitly negates audio
// description must not be labelled AD, or pick/restore avoids the
// legitimate default track.
void main() {
  group('siklus190 negated AD title is not described audio', () {
    test('negation adjacent to the AD marker wins', () {
      for (final t in [
        'English (No AD)',
        'English - Non-AD',
        'English without audio description',
        'English Audio Description: Off',
        'English (not DVS)',
        'English descriptive audio disabled',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD titles and unrelated negation stay AD', () {
      for (final t in [
        'English [AD]',
        'English Audio Description',
        'English [AD] (No commentary)',
        'English (DVS)',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      // The playlist declaration stays authoritative over the title.
      expect(
        isDescribedAudio(
          title: 'English (No AD)',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      expect(isDescribedAudio(title: 'English'), isFalse);
    });
  });
}
