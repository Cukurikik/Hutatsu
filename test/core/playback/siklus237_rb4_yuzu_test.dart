import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus237 pin: technology/device
// phrase absence (on the phone,
// on the internet unavailable;
// melalui telepon, di televisi
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus236. A real AD title
// whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus237 technology phrase absence is not described audio', () {
    test('on the phone/di televisi stay not AD', () {
      for (final t in [
        'English - AD is on the phone unavailable',
        'English - AD is on the computer unavailable',
        'English - AD is on the television unavailable',
        'English - AD is on the radio unavailable',
        'English - AD is on the internet unavailable',
        'English - AD is on the screen unavailable',
        'English - AD is in the app unavailable',
        'English - AD is on the website unavailable',
        'English - AD is in the settings unavailable',
        'English - AD is on the device unavailable',
        'English - AD is in the menu unavailable',
        'English - AD is on the channel unavailable',
        'English - AD is in the broadcast unavailable',
        'English - AD is on the air unavailable',
        'English - AD is over the air unavailable',
        'English - AD is in the stream unavailable',
        'English - AD is on the platform unavailable',
        'English - AD is in the player unavailable',
        'English - AD is on the tablet unavailable',
        'English - AD is on the laptop unavailable',
        'English - AD is in the browser unavailable',
        'English - AD is on the network unavailable',
        'English - AD is in the system unavailable',
        'English - AD is on the web unavailable',
        'English - deskripsi audio melalui telepon tidak tersedia',
        'English - deskripsi audio melalui komputer tidak tersedia',
        'English - deskripsi audio di televisi tidak tersedia',
        'English - deskripsi audio di radio tidak tersedia',
        'English - deskripsi audio di internet tidak tersedia',
        'English - deskripsi audio di layar tidak tersedia',
        'English - deskripsi audio di aplikasi tidak tersedia',
        'English - deskripsi audio di situs web tidak tersedia',
        'English - deskripsi audio di pengaturan tidak tersedia',
        'English - deskripsi audio di perangkat tidak tersedia',
        'English - deskripsi audio di menu tidak tersedia',
        'English - deskripsi audio di saluran tidak tersedia',
        'English - deskripsi audio saat siaran tidak tersedia',
        'English - deskripsi audio di udara tidak tersedia',
        'English - deskripsi audio di streaming tidak tersedia',
        'English - deskripsi audio di platform tidak tersedia',
        'English - deskripsi audio di pemutar tidak tersedia',
        'English - deskripsi audio di tablet tidak tersedia',
        'English - deskripsi audio di laptop tidak tersedia',
        'English - deskripsi audio di peramban tidak tersedia',
        'English - deskripsi audio di jaringan tidak tersedia',
        'English - deskripsi audio di sistem tidak tersedia',
        'English - deskripsi audio saat daring tidak tersedia',
        'English - deskripsi audio saat luring tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is on the phone unavailable',
        'AD is on the phone available',
        'AD on the internet available',
        '[AD] (commentary on the radio removed)',
        'Deskripsi audio di televisi tersedia',
        'AD is on the web available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is on the phone unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at the movies unavailable',
        'English - deskripsi audio di bioskop tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
