import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus220 pin: first-glance/outset/surface
// phrase absence (at first glance, at the
// outset, on the surface unavailable; pada
// pandangan pertama, sejak awal, di permukaan
// tidak tersedia) is still the main track
// saying described audio is not there, so it
// must not be labelled AD, or label/pick/
// restore can swap it with a real AD track.
// Residual of siklus219. A real AD title whose
// absence wording belongs to commentary stays
// AD, and the CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus220 first-glance phrase absence is not described audio', () {
    test('at first glance/pada pandangan pertama stay not AD', () {
      for (final t in [
        'English - AD is on the face of it unavailable',
        'English - AD is at first glance unavailable',
        'English - AD is at first sight unavailable',
        'English - AD is on closer inspection unavailable',
        'English - AD is in the meanwhile unavailable',
        'English - AD is meantime unavailable',
        'English - AD is in the long haul unavailable',
        'English - AD is in the short haul unavailable',
        'English - AD is at the outset unavailable',
        'English - AD is from the outset unavailable',
        'English - AD is in the beginning unavailable',
        'English - AD is at the beginning unavailable',
        'English - AD is in the first place unavailable',
        'English - AD is for one thing unavailable',
        'English - AD is for another thing unavailable',
        'English - AD is in the first instance unavailable',
        'English - AD is at a glance unavailable',
        'English - AD is on the surface unavailable',
        'English - AD is beneath the surface unavailable',
        'English - AD is deep down unavailable',
        'English - AD is at heart unavailable',
        'English - AD is at bottom unavailable',
        'English - AD is when it comes down to it unavailable',
        'English - AD is as a whole unavailable',
        'English - AD is taken as a whole unavailable',
        'English - AD is in the aggregate unavailable',
        'English - AD is as a general rule unavailable',
        'English - AD is in most instances unavailable',
        'English - AD is in many instances unavailable',
        'English - AD is in some instances unavailable',
        'English - AD is in this instance unavailable',
        'English - AD is in that instance unavailable',
        'English - AD is in every instance unavailable',
        'English - AD is at the end unavailable',
        'English - AD is at the start unavailable',
        'English - AD is from the start unavailable',
        'English - AD is right from the start unavailable',
        'English - AD is from the very beginning unavailable',
        'English - AD is since the beginning unavailable',
        'English - AD is all along unavailable',
        'English - AD is the whole way unavailable',
        'English - AD is every step of the way unavailable',
        'English - deskripsi audio pada pandangan pertama tidak tersedia',
        'English - deskripsi audio sekilas pandang tidak tersedia',
        'English - deskripsi audio di permukaan tidak tersedia',
        'English - deskripsi audio jauh di lubuk hati tidak tersedia',
        'English - deskripsi audio sejak awal tidak tersedia',
        'English - deskripsi audio dari awal tidak tersedia',
        'English - deskripsi audio di awal tidak tersedia',
        'English - deskripsi audio untuk satu hal tidak tersedia',
        'English - deskripsi audio setelah diteliti tidak tersedia',
        'English - deskripsi audio jika dipikir lebih jauh tidak tersedia',
        'English - deskripsi audio di penghujung tidak tersedia',
        'English - deskripsi audio pada penghujungnya tidak tersedia',
        'English - deskripsi audio di ujung cerita tidak tersedia',
        'English - deskripsi audio secara menyeluruh tidak tersedia',
        'English - deskripsi audio secara utuh tidak tersedia',
        'English - deskripsi audio pada keseluruhan tidak tersedia',
        'English - deskripsi audio dalam keseluruhan tidak tersedia',
        'English - deskripsi audio sebagai aturan umum tidak tersedia',
        'English - deskripsi audio sejak semula tidak tersedia',
        'English - deskripsi audio dari semula tidak tersedia',
        'English - deskripsi audio sejak permulaan tidak tersedia',
        'English - deskripsi audio di permulaan tidak tersedia',
        'English - deskripsi audio pada permulaan tidak tersedia',
        'English - deskripsi audio sepanjang jalan tidak tersedia',
        'English - deskripsi audio di setiap langkah tidak tersedia',
        'English - deskripsi audio dari lubuk hati tidak tersedia',
        'English - deskripsi audio di lubuk hati tidak tersedia',
        'English - deskripsi audio secara kasat mata tidak tersedia',
        'English - deskripsi audio kasat mata tidak tersedia',
        'English - deskripsi audio tampak luarnya tidak tersedia',
        'English - deskripsi audio dari luarnya tidak tersedia',
        'English - deskripsi audio di awal cerita tidak tersedia',
        'English - deskripsi audio pada awal cerita tidak tersedia',
        'English - deskripsi audio sejak awal cerita tidak tersedia',
        'English - deskripsi audio akhir cerita tidak tersedia',
        'English - deskripsi audio di akhir cerita tidak tersedia',
        'English - deskripsi audio pada akhir cerita tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at first glance unavailable',
        'AD is at first glance available',
        'AD at the outset available',
        '[AD] (commentary on the surface removed)',
        'Deskripsi audio sejak awal tersedia',
        'AD is deep down available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at first glance unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is just the same unavailable',
        'English - deskripsi audio walau demikian tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
