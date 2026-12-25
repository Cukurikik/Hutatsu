import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus211 pin: repeated-frequency / intensifier /
// span phrase absence continued (constantly, again
// and again, very, for the record unavailable;
// terus-menerus, berulang kali, sangat, sama sekali
// tidak tersedia) is still the main track saying
// described audio is not there, so it must not be
// labelled AD, or label/pick/restore can swap it
// with a real AD track. Residual of siklus210.
// A real AD title whose absence wording belongs to
// commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus211 repeated-frequency absence is not described audio', () {
    test('constantly/again and again/terus-menerus/sangat stay not AD', () {
      for (final t in [
        'English - AD is constantly unavailable',
        'English - AD is continually unavailable',
        'English - AD is continuously unavailable',
        'English - AD is repeatedly unavailable',
        'English - AD is regularly unavailable',
        'English - AD is routinely unavailable',
        'English - AD is habitually unavailable',
        'English - AD is invariably unavailable',
        'English - AD is consistently unavailable',
        'English - AD is persistently unavailable',
        'English - AD is perpetually unavailable',
        'English - AD is eternally unavailable',
        'English - AD is endlessly unavailable',
        'English - AD is incessantly unavailable',
        'English - AD is day after day unavailable',
        'English - AD is time after time unavailable',
        'English - AD is again and again unavailable',
        'English - AD is over and over unavailable',
        'English - AD is now and then unavailable',
        'English - AD is now and again unavailable',
        'English - AD is every so often unavailable',
        'English - AD is once in a while unavailable',
        'English - AD is from time to time unavailable',
        'English - AD is at times unavailable',
        'English - AD is on occasion unavailable',
        'English - AD is in many cases unavailable',
        'English - AD is in most cases unavailable',
        'English - AD is in some cases unavailable',
        'English - AD is very unavailable',
        'English - AD is extremely unavailable',
        'English - AD is utterly unavailable',
        'English - AD is seriously unavailable',
        'English - AD is severely unavailable',
        'English - AD is greatly unavailable',
        'English - AD is terribly unavailable',
        'English - AD is incredibly unavailable',
        'English - AD is exceptionally unavailable',
        'English - AD is for the record unavailable',
        'English - AD is as a matter of fact unavailable',
        'English - AD is in the long run unavailable',
        'English - AD is until further notice unavailable',
        'English - AD is sooner or later unavailable',
        'English - deskripsi audio terus-menerus tidak tersedia',
        'English - deskripsi audio berulang kali tidak tersedia',
        'English - deskripsi audio berulang-ulang tidak tersedia',
        'English - deskripsi audio secara rutin tidak tersedia',
        'English - deskripsi audio secara teratur tidak tersedia',
        'English - deskripsi audio secara berkala tidak tersedia',
        'English - deskripsi audio berkala tidak tersedia',
        'English - deskripsi audio rutin tidak tersedia',
        'English - deskripsi audio tiap kali tidak tersedia',
        'English - deskripsi audio setiap kali tidak tersedia',
        'English - deskripsi audio sesekali tidak tersedia',
        'English - deskripsi audio sekali-sekali tidak tersedia',
        'English - deskripsi audio kadang kala tidak tersedia',
        'English - deskripsi audio adakalanya tidak tersedia',
        'English - deskripsi audio ada kalanya tidak tersedia',
        'English - deskripsi audio dalam banyak kasus tidak tersedia',
        'English - deskripsi audio dalam kebanyakan kasus tidak tersedia',
        'English - deskripsi audio sangat tidak tersedia',
        'English - deskripsi audio amat tidak tersedia',
        'English - deskripsi audio terlalu tidak tersedia',
        'English - deskripsi audio sama sekali tidak tersedia',
        'English - deskripsi audio betul-betul tidak tersedia',
        'English - deskripsi audio kurang lebih tidak tersedia',
        'English - deskripsi audio lebih kurang tidak tersedia',
        'English - deskripsi audio kira-kira tidak tersedia',
        'English - deskripsi audio dalam jangka panjang tidak tersedia',
        'English - deskripsi audio dalam jangka pendek tidak tersedia',
        'English - deskripsi audio sampai pemberitahuan lebih lanjut tidak tersedia',
        'English - deskripsi audio cepat atau lambat tidak tersedia',
        'English - deskripsi audio dengan cara apa pun tidak tersedia',
        'English - deskripsi audio dalam keadaan apa pun tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is constantly unavailable',
        'AD is constantly available',
        'AD constantly available',
        '[AD] (commentary repeatedly removed)',
        'Deskripsi audio sangat tersedia',
        'AD is very available',
        'AD is for the record available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is constantly unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is always unavailable',
        'English - deskripsi audio selalu tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
