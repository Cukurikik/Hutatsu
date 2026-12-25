import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus189 pin: CHARACTERISTICS is a comma-separated token list
// (RFC 8216); only the exact describes-video token declares AD. A
// look-alike token from an untrusted playlist must not relabel the
// main track as audio description.
void main() {
  group('siklus189 characteristics exact token', () {
    test('look-alike tokens are not AD', () {
      for (final c in [
        'xpublic.accessibility.describes-video',
        'public.accessibility.describes-videos',
        'public.accessibility.describes-video-foo',
        'public.accessibility.describes-video2,public.easy-to-read',
        'not-public.accessibility.describes-video',
      ]) {
        expect(
          isDescribedAudio(title: 'English', characteristics: c),
          isFalse,
          reason: c,
        );
      }
    });

    test('exact token in a real list stays AD (guard)', () {
      for (final c in [
        'public.accessibility.describes-video',
        'public.accessibility.transcribes-spoken-dialog,'
            'public.accessibility.describes-video',
        ' public.accessibility.describes-video , public.easy-to-read ',
        'PUBLIC.ACCESSIBILITY.DESCRIBES-VIDEO',
      ]) {
        expect(
          isDescribedAudio(title: 'English', characteristics: c),
          isTrue,
          reason: c,
        );
      }
      // Title wording still declares AD on its own.
      expect(isDescribedAudio(title: 'English [AD]'), isTrue);
      expect(isDescribedAudio(title: 'English'), isFalse);
    });
  });
}
