import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus234 pin: meal/drink phrase
// absence (at breakfast, over
// coffee unavailable; saat
// sarapan, sambil minum kopi
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus233. A real AD title
// whose absence wording belongs
// to commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus234 meal phrase absence is not described audio', () {
    test('at breakfast/saat sarapan stay not AD', () {
      for (final t in [
        'English - AD is at breakfast unavailable',
        'English - AD is at lunch unavailable',
        'English - AD is at dinner unavailable',
        'English - AD is over breakfast unavailable',
        'English - AD is over lunch unavailable',
        'English - AD is over dinner unavailable',
        'English - AD is over coffee unavailable',
        'English - AD is over tea unavailable',
        'English - AD is during breakfast unavailable',
        'English - AD is during lunch unavailable',
        'English - AD is during dinner unavailable',
        'English - AD is before breakfast unavailable',
        'English - AD is after breakfast unavailable',
        'English - AD is before lunch unavailable',
        'English - AD is after lunch unavailable',
        'English - AD is before dinner unavailable',
        'English - AD is after dinner unavailable',
        'English - AD is at the table unavailable',
        'English - AD is at the restaurant unavailable',
        'English - AD is at the cafe unavailable',
        'English - AD is in the restaurant unavailable',
        'English - AD is in the cafe unavailable',
        'English - AD is on an empty stomach unavailable',
        'English - AD is with a full stomach unavailable',
        'English - deskripsi audio saat sarapan tidak tersedia',
        'English - deskripsi audio saat makan siang tidak tersedia',
        'English - deskripsi audio saat makan malam tidak tersedia',
        'English - deskripsi audio sambil sarapan tidak tersedia',
        'English - deskripsi audio sambil makan siang tidak tersedia',
        'English - deskripsi audio sambil makan malam tidak tersedia',
        'English - deskripsi audio sambil minum kopi tidak tersedia',
        'English - deskripsi audio sambil minum teh tidak tersedia',
        'English - deskripsi audio selama sarapan tidak tersedia',
        'English - deskripsi audio selama makan siang tidak tersedia',
        'English - deskripsi audio selama makan malam tidak tersedia',
        'English - deskripsi audio sebelum sarapan tidak tersedia',
        'English - deskripsi audio sesudah sarapan tidak tersedia',
        'English - deskripsi audio sebelum makan siang tidak tersedia',
        'English - deskripsi audio sesudah makan siang tidak tersedia',
        'English - deskripsi audio sebelum makan malam tidak tersedia',
        'English - deskripsi audio sesudah makan malam tidak tersedia',
        'English - deskripsi audio di meja makan tidak tersedia',
        'English - deskripsi audio di restoran tidak tersedia',
        'English - deskripsi audio di kafe tidak tersedia',
        'English - deskripsi audio di dalam restoran tidak tersedia',
        'English - deskripsi audio di dalam kafe tidak tersedia',
        'English - deskripsi audio dengan perut kosong tidak tersedia',
        'English - deskripsi audio dengan perut kenyang tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at breakfast unavailable',
        'AD is at breakfast available',
        'AD over coffee available',
        '[AD] (commentary over tea removed)',
        'Deskripsi audio saat sarapan tersedia',
        'AD is at the table available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at breakfast unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is on the bus unavailable',
        'English - deskripsi audio di dalam bus tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
