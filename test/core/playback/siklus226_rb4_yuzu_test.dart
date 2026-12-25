import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus226 pin: resolve/whatever-happens
// phrase absence (come hell or high
// water, rain or shine, through thick
// and thin, no matter what, do or die
// unavailable; dengan segala cara,
// lambat laun, suka tidak suka, hidup
// atau mati, demi apa pun tidak
// tersedia) is still the main track
// saying described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it with a
// real AD track. Residual of siklus225.
// A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus226 resolve phrase absence is not described audio', () {
    test('no matter what/dengan segala cara stay not AD', () {
      for (final t in [
        'English - AD is come hell or high water unavailable',
        'English - AD is hell or high water unavailable',
        'English - AD is come rain or shine unavailable',
        'English - AD is rain or shine unavailable',
        'English - AD is come rain come shine unavailable',
        'English - AD is in fair weather or foul unavailable',
        'English - AD is through thick and thin unavailable',
        'English - AD is by hook or by crook unavailable',
        'English - AD is in one way or another unavailable',
        'English - AD is one way or another unavailable',
        'English - AD is somehow or other unavailable',
        'English - AD is at whatever cost unavailable',
        'English - AD is at any price unavailable',
        'English - AD is at whatever price unavailable',
        'English - AD is regardless of the cost unavailable',
        'English - AD is no matter what unavailable',
        'English - AD is no matter how unavailable',
        'English - AD is no matter where unavailable',
        'English - AD is no matter when unavailable',
        'English - AD is willy-nilly unavailable',
        'English - AD is sink or swim unavailable',
        'English - AD is do or die unavailable',
        'English - AD is now or never unavailable',
        'English - AD is for better or worse unavailable',
        'English - deskripsi audio dengan segala cara tidak tersedia',
        'English - deskripsi audio apa pun risikonya tidak tersedia',
        'English - deskripsi audio berapa pun biayanya tidak tersedia',
        'English - deskripsi audio apa pun biayanya tidak tersedia',
        'English - deskripsi audio bagaimanapun hasilnya tidak tersedia',
        'English - deskripsi audio lambat laun tidak tersedia',
        'English - deskripsi audio suka atau tidak suka tidak tersedia',
        'English - deskripsi audio suka tidak suka tidak tersedia',
        'English - deskripsi audio mau atau tidak mau tidak tersedia',
        'English - deskripsi audio mau tidak mau tidak tersedia',
        'English - deskripsi audio hidup atau mati tidak tersedia',
        'English - deskripsi audio sekarang atau tidak sama sekali tidak tersedia',
        'English - deskripsi audio demi apa pun tidak tersedia',
        'English - deskripsi audio dengan cara bagaimanapun tidak tersedia',
        'English - deskripsi audio entah bagaimana caranya tidak tersedia',
        'English - deskripsi audio dalam keadaan bagaimanapun tidak tersedia',
        'English - deskripsi audio hujan atau panas tidak tersedia',
        'English - deskripsi audio dalam susah dan senang tidak tersedia',
        'English - deskripsi audio susah senang tidak tersedia',
        'English - deskripsi audio dalam suka dan duka tidak tersedia',
        'English - deskripsi audio baik buruknya tidak tersedia',
        'English - deskripsi audio dengan harga berapa pun tidak tersedia',
        'English - deskripsi audio tanpa memandang biaya tidak tersedia',
        'English - deskripsi audio tanpa memandang risiko tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is no matter what unavailable',
        'AD is no matter what available',
        'AD come hell or high water available',
        '[AD] (commentary rain or shine removed)',
        'Deskripsi audio dengan segala cara tersedia',
        'AD is do or die available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is no matter what unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is without exception unavailable',
        'English - deskripsi audio tanpa kecuali tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
