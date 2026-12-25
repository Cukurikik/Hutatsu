import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus203 pin: other-adverb / long-phrase absence (now,
// sekarang, kini, permanently, completely, totally, fully,
// simply, just, forever, recently, baru saja, got removed,
// has now/just been removed, will not be / won't be available,
// not yet available, no longer any AD) is still the main track
// saying described audio is not there, so it must not be
// labelled AD, or label/pick/restore can swap it with a real
// AD track. Residual of siklus202. A real AD title whose
// absence wording belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus203 other-adverb absence is not described audio', () {
    test('now/permanently/not yet/got/no longer any stay not AD', () {
      for (final t in [
        'English - AD is now unavailable',
        'English - audio description is now unavailable',
        'English - AD now unavailable',
        'English - deskripsi audio sekarang tidak tersedia',
        'English - deskripsi audio kini tidak tersedia',
        'English - AD is permanently unavailable',
        'English - AD permanently disabled',
        'English - audio description permanently removed',
        'English - AD is completely unavailable',
        'English - AD completely disabled',
        'English - AD is totally unavailable',
        'English - AD fully disabled',
        'English - AD will not be available',
        "English - AD won't be available",
        'English - audio description will be unavailable',
        'English - AD will be removed',
        'English - AD is not yet available',
        'English - AD not yet available',
        'English - audio description is not yet included',
        'English - AD got removed',
        'English - AD got disabled',
        'English - audio description got turned off',
        'English - AD has now been removed',
        'English - audio description has just been removed',
        'English - AD was recently removed',
        'English - AD recently removed',
        'English - deskripsi audio baru saja dihapus',
        'English - deskripsi audio baru dihapus',
        'English - there is no longer any audio description',
        'English - no longer any AD',
        'English - AD is simply unavailable',
        'English - AD is just unavailable',
        'English - AD is forever unavailable',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is now unavailable',
        'AD is now available',
        'AD will be available',
        'AD is completely restored',
        'Deskripsi audio sekarang tersedia',
        'AD got restored',
        '[AD] (commentary removed)',
        'AD is not yet commentary',
        'Audio Description (not commentary)',
        'AD has now been restored',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is now unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD has been removed',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
