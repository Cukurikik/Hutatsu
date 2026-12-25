import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus191 pin: a main track whose title states audio description is
// absent after the marker ("AD unavailable", "Audio Description:
// None", "AD-free") must not be labelled AD, or pick/restore avoids
// the legitimate default track. Residual of the siklus190 negation
// guard, which only covered negation before the marker and
// off/disabled after it.
void main() {
  group('siklus191 absent-AD title is not described audio', () {
    test('absence state adjacent after the AD marker wins', () {
      for (final t in [
        'English (AD unavailable)',
        'English Audio Description: None',
        'English - AD not available',
        'English AD-free',
        'English (DVS absent)',
        'English descriptive audio unavailable',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD titles and unrelated absence stay AD', () {
      for (final t in [
        'English [AD]',
        'English Audio Description',
        'English [AD] (commentary unavailable)',
        'English (DVS)',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      // The playlist declaration stays authoritative over the title.
      expect(
        isDescribedAudio(
          title: 'English (AD unavailable)',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      expect(isDescribedAudio(title: 'English'), isFalse);
    });
  });
}
