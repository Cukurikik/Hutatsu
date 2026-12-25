import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus192 pin: a main track whose title states audio description is
// absent in Indonesian ("AD tidak tersedia", "Tanpa AD") must not be
// labelled AD, or pick/restore avoids the legitimate default track.
// Residual of the siklus191 absence guard, which only covered English
// absence wording.
void main() {
  group('siklus192 Indonesian absent-AD title is not described audio', () {
    test('Indonesian absence adjacent to the AD marker wins', () {
      for (final t in [
        'English (AD tidak tersedia)',
        'Indonesia - Tanpa AD',
        'Indonesia (Bukan AD)',
        'English AD tidak ada',
        'English Audio Description tidak tersedia',
        'English (AD mati)',
        'English (DVS nonaktif)',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD titles and unrelated absence stay AD', () {
      for (final t in [
        'English [AD]',
        'English Audio Description',
        'English [AD] (komentar tidak tersedia)',
        'Indonesia (DVS)',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      // The playlist declaration stays authoritative over the title.
      expect(
        isDescribedAudio(
          title: 'English (AD tidak tersedia)',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      expect(isDescribedAudio(title: 'Indonesia'), isFalse);
    });
  });
}
