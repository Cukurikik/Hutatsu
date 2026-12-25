import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus207 pin: other-adverb / phrase absence continued
// (interestingly, in fact, of course, so far, for the time
// being, going forward, soon unavailable; sejauh ini,
// faktanya, pada akhirnya, mulai sekarang tidak tersedia)
// is still the main track saying described audio is not
// there, so it must not be labelled AD, or label/pick/
// restore can swap it with a real AD track. Residual of
// siklus206. A real AD title whose absence wording belongs
// to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus207 other-adverb absence is not described audio', () {
    test('in fact/so far/faktanya/sejauh ini stay not AD', () {
      for (final t in [
        'English - AD is interestingly unavailable',
        'English - AD is curiously unavailable',
        'English - AD is strangely unavailable',
        'English - AD is oddly unavailable',
        'English - AD is remarkably unavailable',
        'English - AD is in fact unavailable',
        'English - AD is of course unavailable',
        'English - AD is in reality unavailable',
        'English - AD is in practice unavailable',
        'English - AD is in theory unavailable',
        'English - AD is on paper unavailable',
        'English - AD is so far unavailable',
        'English - AD is up to now unavailable',
        'English - AD is until now unavailable',
        'English - AD is by now unavailable',
        'English - AD is for the time being unavailable',
        'English - AD is in the meantime unavailable',
        'English - AD is in the end unavailable',
        'English - AD is at last unavailable',
        'English - AD is after all unavailable',
        'English - AD is all in all unavailable',
        'English - AD is by and large unavailable',
        'English - AD is in general unavailable',
        'English - AD is as a rule unavailable',
        'English - AD is for the most part unavailable',
        'English - AD is to date unavailable',
        'English - AD is these days unavailable',
        'English - AD is at this point unavailable',
        'English - AD is at this stage unavailable',
        'English - AD is going forward unavailable',
        'English - AD is in future unavailable',
        'English - AD is in the future unavailable',
        'English - AD is from today unavailable',
        'English - AD is starting today unavailable',
        'English - AD is effective immediately unavailable',
        'English - AD is immediately unavailable',
        'English - AD is instantly unavailable',
        'English - AD is promptly unavailable',
        'English - AD is shortly unavailable',
        'English - AD is soon unavailable',
        'English - AD is later unavailable',
        'English - AD is afterwards unavailable',
        'English - AD is subsequently unavailable',
        'English - AD is beforehand unavailable',
        'English - AD is in advance unavailable',
        'English - AD is ahead of time unavailable',
        'English - AD in fact unavailable',
        'English - AD soon removed',
        'English - deskripsi audio sejauh ini tidak tersedia',
        'English - deskripsi audio sampai sekarang tidak tersedia',
        'English - deskripsi audio hingga kini tidak tersedia',
        'English - deskripsi audio untuk saat ini tidak tersedia',
        'English - deskripsi audio pada akhirnya tidak tersedia',
        'English - deskripsi audio bagaimanapun tidak tersedia',
        'English - deskripsi audio toh tidak tersedia',
        'English - deskripsi audio lagipula tidak tersedia',
        'English - deskripsi audio apalagi tidak tersedia',
        'English - deskripsi audio selain itu tidak tersedia',
        'English - deskripsi audio di sisi lain tidak tersedia',
        'English - deskripsi audio sebaliknya tidak tersedia',
        'English - deskripsi audio justru tidak tersedia',
        'English - deskripsi audio malah tidak tersedia',
        'English - deskripsi audio bahkan tidak tersedia',
        'English - deskripsi audio padahal tidak tersedia',
        'English - deskripsi audio faktanya tidak tersedia',
        'English - deskripsi audio kenyataannya tidak tersedia',
        'English - deskripsi audio pada dasarnya tidak tersedia',
        'English - deskripsi audio pada prinsipnya tidak tersedia',
        'English - deskripsi audio secara umum tidak tersedia',
        'English - deskripsi audio secara resmi tidak tersedia',
        'English - deskripsi audio mulai sekarang tidak tersedia',
        'English - deskripsi audio mulai hari ini tidak tersedia',
        'English - deskripsi audio sejak sekarang tidak tersedia',
        'English - deskripsi audio sejak hari ini tidak tersedia',
        'English - deskripsi audio kedepannya tidak tersedia',
        'English - deskripsi audio selanjutnya tidak tersedia',
        'English - deskripsi audio berikutnya tidak tersedia',
        'English - deskripsi audio kemudian tidak tersedia',
        'English - deskripsi audio sesudahnya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in fact unavailable',
        'AD is in fact available',
        'AD in fact available',
        '[AD] (commentary in fact removed)',
        'Deskripsi audio faktanya tersedia',
        'AD is soon available',
        'AD is interestingly available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in fact unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is presumably unavailable',
        'English - deskripsi audio tidak tersedia lagi',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
