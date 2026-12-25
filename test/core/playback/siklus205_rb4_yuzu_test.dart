import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus205 pin: other-adverb / long-phrase absence (already,
// finally, ultimately, obviously, certainly, truly, indeed,
// naturally, surely, evidently, technically, practically,
// virtually, effectively, frankly, honestly, plainly, genuinely
// unavailable; akhirnya, jelas, pasti, sungguh, benar-benar,
// tentunya, pastinya tidak tersedia; has already been removed,
// will never be available, shall not be included, long gone)
// is still the main track saying described audio is not there,
// so it must not be labelled AD, or label/pick/restore can swap
// it with a real AD track. Residual of siklus204. A real AD
// title whose absence wording belongs to commentary stays AD,
// and the CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus205 other-adverb absence is not described audio', () {
    test('already/finally/obviously/will never/long gone stay not AD', () {
      for (final t in [
        'English - AD is already unavailable',
        'English - AD already unavailable',
        'English - AD already removed',
        'English - AD has already been removed',
        'English - AD was already removed',
        'English - audio description already unavailable',
        'English - AD is finally unavailable',
        'English - AD finally removed',
        'English - AD is ultimately unavailable',
        'English - AD ultimately removed',
        'English - AD is obviously unavailable',
        'English - AD is certainly unavailable',
        'English - AD is truly unavailable',
        'English - AD is indeed unavailable',
        'English - AD is naturally unavailable',
        'English - AD is surely unavailable',
        'English - AD is evidently unavailable',
        'English - AD is technically unavailable',
        'English - AD is practically unavailable',
        'English - AD is virtually unavailable',
        'English - AD is effectively unavailable',
        'English - AD is frankly unavailable',
        'English - AD is honestly unavailable',
        'English - AD is plainly unavailable',
        'English - AD is genuinely unavailable',
        'English - deskripsi audio akhirnya tidak tersedia',
        'English - deskripsi audio jelas tidak tersedia',
        'English - deskripsi audio pasti tidak tersedia',
        'English - deskripsi audio sungguh tidak tersedia',
        'English - deskripsi audio benar-benar tidak tersedia',
        'English - deskripsi audio tentunya tidak tersedia',
        'English - deskripsi audio pastinya tidak tersedia',
        'English - AD will never be available',
        'English - AD will never be included',
        'English - AD will never be provided',
        'English - AD shall not be included',
        'English - AD is long gone',
        'English - AD long gone',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is already unavailable',
        'AD is already available',
        'AD finally available',
        '[AD] (commentary finally removed)',
        'Deskripsi audio akhirnya tersedia',
        'AD will never commentary',
        'AD is obviously available',
        'AD has already been restored',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is already unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is actually unavailable',
        'English - deskripsi audio tidak tersedia lagi',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
