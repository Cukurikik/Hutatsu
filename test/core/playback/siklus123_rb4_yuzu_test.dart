import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus123 pin: AD wording/separators releases actually use must read as
// described audio, or pick/restore treats the AD track as the main one.
void main() {
  group('siklus123 isDescribedAudio wording', () {
    test('audio described phrasing is AD', () {
      for (final t in [
        'English (Audio Described)',
        'English Audio Described 5.1',
        'Described Audio',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
    });

    test('dot/colon/comma separated AD marker is AD', () {
      for (final t in ['English.AD.5.1', 'English: AD', 'English, AD']) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
    });

    test('main tracks stay not AD (guard, passes on base)', () {
      for (final t in [
        'English',
        'English TrueHD Atmos 7.1',
        'Director Commentary',
        'Adam Levine live',
        'Additional audio',
        'English [AD]',
        'English Audio Description',
      ]) {
        expect(
          isDescribedAudio(title: t),
          t.contains('AD]') || t.contains('Description'),
          reason: t,
        );
      }
    });
  });
}
