import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus201 pin: long-phrase temporal absence (no longer,
// sudah tidak, tidak lagi, still, remains, masih) is still the
// main track saying described audio is not there, so it must
// not be labelled AD, or label/pick/restore can swap it with a
// real AD track. Residual of siklus200. A real AD title whose
// absence wording belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus201 long-phrase absence is not described audio', () {
    test('no longer/sudah tidak/tidak lagi/still/remains stay not AD', () {
      for (final t in [
        'English - AD is no longer available',
        'English - audio description no longer available',
        'English - AD no longer available',
        'English - audio description is no longer included',
        'English - AD track no longer provided',
        'English - audio description no longer offered',
        'English - deskripsi audio sudah tidak tersedia',
        'English - deskripsi audio tidak lagi tersedia',
        'English - deskripsi audio sudah tidak disertakan',
        'English - deskripsi audio sudah tidak ada',
        'English - AD is still unavailable',
        'English - AD remains unavailable',
        'English - deskripsi audio masih tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary no longer available',
        'AD is no longer commentary only',
        'Audio description available',
        'Deskripsi audio sudah tersedia',
        'AD still available',
        'AD remains available',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is no longer available',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD currently unavailable',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
