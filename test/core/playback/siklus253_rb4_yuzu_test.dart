import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus253 pin: photography
// phrase absence (during
// photography, before shooting
// unavailable; selama
// memotret, sebelum memotret
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus252. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus253 photography phrase absence is not described audio', () {
    test('during photography/selama memotret stay not AD', () {
      for (final t in [
        'English - AD is during photography unavailable',
        'English - AD is before shooting unavailable',
        'English - AD is after shooting unavailable',
        'English - AD is with a camera unavailable',
        'English - AD is during a portrait session unavailable',
        'English - AD is before focusing unavailable',
        'English - AD is after focusing unavailable',
        'English - AD is with a tripod unavailable',
        'English - AD is during a photoshoot unavailable',
        'English - AD is before developing film unavailable',
        'English - AD is after developing film unavailable',
        'English - AD is with a lens unavailable',
        'English - AD is during night photography unavailable',
        'English - AD is before printing photos unavailable',
        'English - AD is after printing photos unavailable',
        'English - AD is with a flash unavailable',
        'English - AD is during street photography unavailable',
        'English - AD is before editing photos unavailable',
        'English - AD is after editing photos unavailable',
        'English - AD is with a reflector unavailable',
        'English - AD is during wildlife photography unavailable',
        'English - AD is before framing unavailable',
        'English - AD is after framing unavailable',
        'English - AD is with a shutter release unavailable',
        'English - deskripsi audio selama memotret tidak tersedia',
        'English - deskripsi audio sebelum memotret tidak tersedia',
        'English - deskripsi audio setelah memotret tidak tersedia',
        'English - deskripsi audio dengan kamera tidak tersedia',
        'English - deskripsi audio selama sesi potret tidak tersedia',
        'English - deskripsi audio sebelum memfokuskan tidak tersedia',
        'English - deskripsi audio setelah memfokuskan tidak tersedia',
        'English - deskripsi audio dengan tripod tidak tersedia',
        'English - deskripsi audio selama pemotretan tidak tersedia',
        'English - deskripsi audio sebelum mencuci film tidak tersedia',
        'English - deskripsi audio setelah mencuci film tidak tersedia',
        'English - deskripsi audio dengan lensa tidak tersedia',
        'English - deskripsi audio selama fotografi malam tidak tersedia',
        'English - deskripsi audio sebelum mencetak foto tidak tersedia',
        'English - deskripsi audio setelah mencetak foto tidak tersedia',
        'English - deskripsi audio dengan lampu kilat tidak tersedia',
        'English - deskripsi audio selama fotografi jalanan tidak tersedia',
        'English - deskripsi audio sebelum menyunting foto tidak tersedia',
        'English - deskripsi audio setelah menyunting foto tidak tersedia',
        'English - deskripsi audio dengan reflektor tidak tersedia',
        'English - deskripsi audio selama fotografi satwa tidak tersedia',
        'English - deskripsi audio sebelum membingkai tidak tersedia',
        'English - deskripsi audio setelah membingkai tidak tersedia',
        'English - deskripsi audio dengan pelepas rana tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during photography unavailable',
        'AD is during photography available',
        'AD before shooting available',
        '[AD] (commentary selama memotret removed)',
        'Deskripsi audio selama memotret tersedia',
        'AD is after shooting available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during photography unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during fishing unavailable',
        'English - deskripsi audio selama memancing tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
