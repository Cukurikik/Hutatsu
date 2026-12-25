import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus239 pin: family/social
// phrase absence (at the wedding,
// with the family unavailable;
// di pernikahan, bersama keluarga
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus238. A real AD title
// whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus239 family social phrase absence is not described audio', () {
    test('at the wedding/bersama keluarga stay not AD', () {
      for (final t in [
        'English - AD is at the wedding unavailable',
        'English - AD is at the funeral unavailable',
        'English - AD is at the birthday unavailable',
        'English - AD is at the reunion unavailable',
        'English - AD is with the family unavailable',
        'English - AD is with friends unavailable',
        'English - AD is with my parents unavailable',
        'English - AD is with the kids unavailable',
        'English - AD is at the family gathering unavailable',
        'English - AD is at the dinner party unavailable',
        'English - AD is at the house party unavailable',
        'English - AD is at the baby shower unavailable',
        'English - AD is at the anniversary unavailable',
        'English - AD is at the graduation unavailable',
        'English - AD is at the ceremony unavailable',
        'English - AD is at the celebration unavailable',
        'English - AD is with the children unavailable',
        'English - AD is with my mother unavailable',
        'English - AD is with my father unavailable',
        'English - AD is with my sister unavailable',
        'English - AD is with my brother unavailable',
        'English - AD is at the picnic unavailable',
        'English - AD is at the barbecue unavailable',
        'English - AD is at the get-together unavailable',
        'English - deskripsi audio di pernikahan tidak tersedia',
        'English - deskripsi audio di pemakaman tidak tersedia',
        'English - deskripsi audio di ulang tahun tidak tersedia',
        'English - deskripsi audio di reuni tidak tersedia',
        'English - deskripsi audio bersama keluarga tidak tersedia',
        'English - deskripsi audio bersama teman tidak tersedia',
        'English - deskripsi audio bersama orang tua tidak tersedia',
        'English - deskripsi audio bersama anak-anak tidak tersedia',
        'English - deskripsi audio di acara keluarga tidak tersedia',
        'English - deskripsi audio di pesta makan malam tidak tersedia',
        'English - deskripsi audio di pesta rumah tidak tersedia',
        'English - deskripsi audio di syukuran bayi tidak tersedia',
        'English - deskripsi audio di peringatan tahunan tidak tersedia',
        'English - deskripsi audio di wisuda tidak tersedia',
        'English - deskripsi audio di upacara tidak tersedia',
        'English - deskripsi audio di perayaan tidak tersedia',
        'English - deskripsi audio bersama anak tidak tersedia',
        'English - deskripsi audio bersama ibu tidak tersedia',
        'English - deskripsi audio bersama ayah tidak tersedia',
        'English - deskripsi audio bersama saudara perempuan tidak tersedia',
        'English - deskripsi audio bersama saudara laki-laki tidak tersedia',
        'English - deskripsi audio di piknik tidak tersedia',
        'English - deskripsi audio di acara bakar-bakaran tidak tersedia',
        'English - deskripsi audio di acara kumpul-kumpul tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at the wedding unavailable',
        'AD is at the wedding available',
        'AD with the family available',
        '[AD] (commentary at the picnic removed)',
        'Deskripsi audio bersama keluarga tersedia',
        'AD is at the graduation available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at the wedding unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is on monday unavailable',
        'English - deskripsi audio minggu ini tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
