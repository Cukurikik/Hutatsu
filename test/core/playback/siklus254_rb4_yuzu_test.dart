import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus254 pin: astronomy
// phrase absence (during
// stargazing, before observing
// stars unavailable; selama
// mengamati bintang, sebelum
// mengamati bintang tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or label/
// pick/restore can swap it with
// a real AD track. Residual of
// siklus253. A real AD title
// whose absence wording belongs
// to commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus254 astronomy phrase absence is not described audio', () {
    test('during stargazing/selama mengamati bintang stay not AD', () {
      for (final t in [
        'English - AD is during stargazing unavailable',
        'English - AD is before observing stars unavailable',
        'English - AD is after observing stars unavailable',
        'English - AD is with a dobsonian telescope unavailable',
        'English - AD is during an eclipse unavailable',
        'English - AD is before tracking planets unavailable',
        'English - AD is after tracking planets unavailable',
        'English - AD is with binoculars unavailable',
        'English - AD is during meteor watching unavailable',
        'English - AD is before charting constellations unavailable',
        'English - AD is after charting constellations unavailable',
        'English - AD is with a star chart unavailable',
        'English - AD is during astronomy unavailable',
        'English - AD is before aligning the telescope unavailable',
        'English - AD is after aligning the telescope unavailable',
        'English - AD is with an eyepiece unavailable',
        'English - AD is during a lunar eclipse unavailable',
        'English - AD is before watching the moon unavailable',
        'English - AD is after watching the moon unavailable',
        'English - AD is with a telescope mount unavailable',
        'English - AD is during comet watching unavailable',
        'English - AD is before locating galaxies unavailable',
        'English - AD is after locating galaxies unavailable',
        'English - AD is with a finder scope unavailable',
        'English - deskripsi audio selama mengamati bintang tidak tersedia',
        'English - deskripsi audio sebelum mengamati bintang tidak tersedia',
        'English - deskripsi audio setelah mengamati bintang tidak tersedia',
        'English - deskripsi audio dengan teleskop dobsonian tidak tersedia',
        'English - deskripsi audio selama gerhana tidak tersedia',
        'English - deskripsi audio sebelum melacak planet tidak tersedia',
        'English - deskripsi audio setelah melacak planet tidak tersedia',
        'English - deskripsi audio dengan teropong tidak tersedia',
        'English - deskripsi audio selama mengamati meteor tidak tersedia',
        'English - deskripsi audio sebelum memetakan rasi bintang tidak tersedia',
        'English - deskripsi audio setelah memetakan rasi bintang tidak tersedia',
        'English - deskripsi audio dengan peta bintang tidak tersedia',
        'English - deskripsi audio selama astronomi tidak tersedia',
        'English - deskripsi audio sebelum menyelaraskan teleskop tidak tersedia',
        'English - deskripsi audio setelah menyelaraskan teleskop tidak tersedia',
        'English - deskripsi audio dengan lensa mata tidak tersedia',
        'English - deskripsi audio selama gerhana bulan tidak tersedia',
        'English - deskripsi audio sebelum mengamati bulan tidak tersedia',
        'English - deskripsi audio setelah mengamati bulan tidak tersedia',
        'English - deskripsi audio dengan dudukan teleskop tidak tersedia',
        'English - deskripsi audio selama mengamati komet tidak tersedia',
        'English - deskripsi audio sebelum mencari galaksi tidak tersedia',
        'English - deskripsi audio setelah mencari galaksi tidak tersedia',
        'English - deskripsi audio dengan teropong pencari tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during stargazing unavailable',
        'AD is during stargazing available',
        'AD before observing stars available',
        '[AD] (commentary selama mengamati bintang removed)',
        'Deskripsi audio selama mengamati bintang tersedia',
        'AD is after observing stars available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during stargazing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during photography unavailable',
        'English - deskripsi audio selama memotret tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
