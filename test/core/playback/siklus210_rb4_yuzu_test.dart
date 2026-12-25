import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus210 pin: degree / frequency / certainty phrase
// absence continued (always, at least, by default,
// without doubt unavailable; selalu, setidaknya,
// secara bawaan, tanpa ragu tidak tersedia) is still
// the main track saying described audio is not there,
// so it must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of
// siklus209. A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus210 degree-phrase absence is not described audio', () {
    test('always/at least/selalu/setidaknya stay not AD', () {
      for (final t in [
        'English - AD is always unavailable',
        'English - AD is often unavailable',
        'English - AD is frequently unavailable',
        'English - AD is sometimes unavailable',
        'English - AD is occasionally unavailable',
        'English - AD is rarely unavailable',
        'English - AD is seldom unavailable',
        'English - AD is hardly unavailable',
        'English - AD is barely unavailable',
        'English - AD is scarcely unavailable',
        'English - AD is almost unavailable',
        'English - AD is nearly unavailable',
        'English - AD is quite unavailable',
        'English - AD is pretty unavailable',
        'English - AD is fairly unavailable',
        'English - AD is somewhat unavailable',
        'English - AD is somehow unavailable',
        'English - AD is anyhow unavailable',
        'English - AD is at least unavailable',
        'English - AD is at most unavailable',
        'English - AD is in part unavailable',
        'English - AD is in full unavailable',
        'English - AD is by default unavailable',
        'English - AD is by design unavailable',
        'English - AD is on purpose unavailable',
        'English - AD is in effect unavailable',
        'English - AD is in essence unavailable',
        'English - AD is in principle unavailable',
        'English - AD is in name only unavailable',
        'English - AD is for good unavailable',
        'English - AD is for certain unavailable',
        'English - AD is for sure unavailable',
        'English - AD is without doubt unavailable',
        'English - AD is without question unavailable',
        'English - AD is beyond doubt unavailable',
        'English - AD is in truth unavailable',
        'English - deskripsi audio selalu tidak tersedia',
        'English - deskripsi audio sering tidak tersedia',
        'English - deskripsi audio seringkali tidak tersedia',
        'English - deskripsi audio kadang-kadang tidak tersedia',
        'English - deskripsi audio kadang tidak tersedia',
        'English - deskripsi audio jarang tidak tersedia',
        'English - deskripsi audio hampir tidak tersedia',
        'English - deskripsi audio nyaris tidak tersedia',
        'English - deskripsi audio cukup tidak tersedia',
        'English - deskripsi audio agak tidak tersedia',
        'English - deskripsi audio sedikit tidak tersedia',
        'English - deskripsi audio setidaknya tidak tersedia',
        'English - deskripsi audio paling tidak tidak tersedia',
        'English - deskripsi audio sebagian tidak tersedia',
        'English - deskripsi audio sepenuhnya tidak tersedia',
        'English - deskripsi audio secara bawaan tidak tersedia',
        'English - deskripsi audio sengaja tidak tersedia',
        'English - deskripsi audio dalam praktiknya tidak tersedia',
        'English - deskripsi audio dalam teorinya tidak tersedia',
        'English - deskripsi audio tanpa ragu tidak tersedia',
        'English - deskripsi audio tanpa keraguan tidak tersedia',
        'English - deskripsi audio sudah pasti tidak tersedia',
        'English - deskripsi audio benar adanya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is always unavailable',
        'AD is always available',
        'AD always available',
        '[AD] (commentary always removed)',
        'Deskripsi audio selalu tersedia',
        'AD is at least available',
        'AD is by default available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is always unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in any case unavailable',
        'English - deskripsi audio pada dasarnya tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
