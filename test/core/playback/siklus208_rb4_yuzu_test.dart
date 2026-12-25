import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus208 pin: other-adverb / phrase absence continued
// (admittedly, undoubtedly, in short, on the whole,
// nevertheless, moreover unavailable; sebetulnya,
// ringkasnya, namun, di samping itu tidak tersedia)
// is still the main track saying described audio is not
// there, so it must not be labelled AD, or label/pick/
// restore can swap it with a real AD track. Residual of
// siklus207. A real AD title whose absence wording belongs
// to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus208 other-adverb absence is not described audio', () {
    test('nevertheless/in short/namun/sebetulnya stay not AD', () {
      for (final t in [
        'English - AD is admittedly unavailable',
        'English - AD is arguably unavailable',
        'English - AD is undoubtedly unavailable',
        'English - AD is unquestionably unavailable',
        'English - AD is indisputably unavailable',
        'English - AD is undeniably unavailable',
        'English - AD is incontrovertibly unavailable',
        'English - AD is self-evidently unavailable',
        'English - AD is patently unavailable',
        'English - AD is manifestly unavailable',
        'English - AD is demonstrably unavailable',
        'English - AD is provably unavailable',
        'English - AD is verifiably unavailable',
        'English - AD is objectively unavailable',
        'English - AD is in short unavailable',
        'English - AD is in brief unavailable',
        'English - AD is in summary unavailable',
        'English - AD is in conclusion unavailable',
        'English - AD is in other words unavailable',
        'English - AD is that is to say unavailable',
        'English - AD is on the whole unavailable',
        'English - AD is in total unavailable',
        'English - AD is on balance unavailable',
        'English - AD is at the same time unavailable',
        'English - AD is likewise unavailable',
        'English - AD is similarly unavailable',
        'English - AD is conversely unavailable',
        'English - AD is on the contrary unavailable',
        'English - AD is in contrast unavailable',
        'English - AD is by contrast unavailable',
        'English - AD is nevertheless unavailable',
        'English - AD is nonetheless unavailable',
        'English - AD is however unavailable',
        'English - AD is anyway unavailable',
        'English - AD is regardless unavailable',
        'English - AD is besides unavailable',
        'English - AD is moreover unavailable',
        'English - AD is furthermore unavailable',
        'English - AD is additionally unavailable',
        'English - AD is also unavailable',
        'English - AD nevertheless removed',
        'English - deskripsi audio sebetulnya tidak tersedia',
        'English - deskripsi audio sesungguhnya tidak tersedia',
        'English - deskripsi audio sejatinya tidak tersedia',
        'English - deskripsi audio hakikatnya tidak tersedia',
        'English - deskripsi audio ringkasnya tidak tersedia',
        'English - deskripsi audio kesimpulannya tidak tersedia',
        'English - deskripsi audio dengan kata lain tidak tersedia',
        'English - deskripsi audio artinya tidak tersedia',
        'English - deskripsi audio yakni tidak tersedia',
        'English - deskripsi audio yaitu tidak tersedia',
        'English - deskripsi audio demikian pula tidak tersedia',
        'English - deskripsi audio namun tidak tersedia',
        'English - deskripsi audio tetapi tidak tersedia',
        'English - deskripsi audio akan tetapi tidak tersedia',
        'English - deskripsi audio meskipun begitu tidak tersedia',
        'English - deskripsi audio walaupun begitu tidak tersedia',
        'English - deskripsi audio kendati demikian tidak tersedia',
        'English - deskripsi audio meski demikian tidak tersedia',
        'English - deskripsi audio di samping itu tidak tersedia',
        'English - deskripsi audio tambahan pula tidak tersedia',
        'English - deskripsi audio terlebih lagi tidak tersedia',
        'English - deskripsi audio jelas-jelas tidak tersedia',
        'English - deskripsi audio terang-terangan tidak tersedia',
        'English - deskripsi audio nyata-nyata tidak tersedia',
        'English - deskripsi audio sungguh-sungguh tidak tersedia',
        'English - deskripsi audio tak diragukan tidak tersedia',
        'English - deskripsi audio tidak diragukan lagi tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is nevertheless unavailable',
        'AD is nevertheless available',
        'AD nevertheless available',
        '[AD] (commentary nevertheless removed)',
        'Deskripsi audio namun tersedia',
        'AD is admittedly available',
        'AD is in short available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is nevertheless unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in fact unavailable',
        'English - deskripsi audio tidak tersedia lagi',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
