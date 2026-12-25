import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus194 pin: a main track stating described audio is absent with a
// copula ("Audio Description is not available", "AD is unavailable")
// must not be labelled AD, or label/pick/restore can swap it with a
// real AD track. Residual of siklus193 (non-adjacent negation, copula
// leg). Adjacent absence and Indonesian absence stay fail-closed, and
// a real AD title with unrelated absence stays AD.
void main() {
  group('siklus194 copula absence is not described audio', () {
    test('copula absence after the marker stays not AD', () {
      for (final t in [
        'English (Audio Description is not available)',
        'English (AD is unavailable)',
        'English (Audio Description is unavailable)',
        'English (AD are not available)',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and adjacent absence are unchanged', () {
      for (final t in [
        'English [AD] (commentary is unavailable)',
        'English (Audio Description is available)',
        'English (AD is on)',
        'English (Audio Description)',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      for (final t in [
        'English (AD unavailable)',
        'Indonesia (Deskripsi Audio tidak tersedia)',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
