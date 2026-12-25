import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus202 pin: auxiliary long-phrase absence (has been/was
// removed, stays/tetap/telah unavailable, gone, deleted, no
// longer exists, does not exist, no more, tiada, tidak ada
// lagi) is still the main track saying described audio is not
// there, so it must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of siklus201. A
// real AD title whose absence wording belongs to commentary
// stays AD, and the CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus202 auxiliary absence is not described audio', () {
    test('has been/was/stays/tetap/telah/gone/no more stay not AD', () {
      for (final t in [
        'English - AD has been removed',
        'English - audio description has been removed',
        'English - AD has been disabled',
        'English - audio description has been turned off',
        'English - AD was removed',
        'English - audio description was disabled',
        'English - AD was turned off',
        'English - AD stays unavailable',
        'English - audio description stays unavailable',
        'English - deskripsi audio tetap tidak tersedia',
        'English - deskripsi audio telah dihapus',
        'English - deskripsi audio telah tidak tersedia',
        'English - AD is gone',
        'English - audio description is gone',
        'English - AD deleted',
        'English - audio description deleted',
        'English - AD no longer exists',
        'English - audio description no longer exists',
        'English - AD does not exist',
        "English - audio description doesn't exist",
        'English - no more AD',
        'English - no more audio description',
        'English - deskripsi audio sudah tiada',
        'English - tiada deskripsi audio',
        'English - tidak ada lagi deskripsi audio',
        'English - AD is no more',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary has been removed',
        'AD has been restored',
        'AD was added',
        'Deskripsi audio telah tersedia',
        'AD stays available',
        'AD is not commentary only',
        'Deskripsi audio tetap tersedia',
        'AD is available',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD has been removed',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is no longer available',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
