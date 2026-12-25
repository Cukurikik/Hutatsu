import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus245 pin: nature/animal/farm
// phrase absence (in the jungle,
// during the hunt unavailable;
// di kebun binatang, selama
// perburuan tidak tersedia) is
// still the main track saying
// described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus244. A real AD title
// whose absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus245 nature phrase absence is not described audio', () {
    test('in the jungle/selama perburuan stay not AD', () {
      for (final t in [
        'English - AD is in the jungle unavailable',
        'English - AD is at the farm unavailable',
        'English - AD is on the farm unavailable',
        'English - AD is with a dog unavailable',
        'English - AD is with a cat unavailable',
        'English - AD is in the zoo unavailable',
        'English - AD is during the hunt unavailable',
        'English - AD is before the harvest unavailable',
        'English - AD is after the harvest unavailable',
        'English - AD is with a horse unavailable',
        'English - AD is in the meadow unavailable',
        'English - AD is by the lake unavailable',
        'English - AD is in the cave unavailable',
        'English - AD is on the mountain unavailable',
        'English - AD is during the storm unavailable',
        'English - AD is before the rain unavailable',
        'English - AD is after the rain unavailable',
        'English - AD is with a bird unavailable',
        'English - AD is in the nest unavailable',
        'English - AD is at the waterfall unavailable',
        'English - AD is during the flood unavailable',
        'English - AD is before the drought unavailable',
        'English - AD is after the earthquake unavailable',
        'English - AD is under the tree unavailable',
        'English - deskripsi audio di kebun binatang tidak tersedia',
        'English - deskripsi audio di peternakan tidak tersedia',
        'English - deskripsi audio di tepi hutan tidak tersedia',
        'English - deskripsi audio dengan anjing tidak tersedia',
        'English - deskripsi audio dengan kucing tidak tersedia',
        'English - deskripsi audio selama perburuan tidak tersedia',
        'English - deskripsi audio sebelum panen tidak tersedia',
        'English - deskripsi audio setelah panen tidak tersedia',
        'English - deskripsi audio dengan kuda tidak tersedia',
        'English - deskripsi audio di padang rumput tidak tersedia',
        'English - deskripsi audio di tepi danau tidak tersedia',
        'English - deskripsi audio di gua tidak tersedia',
        'English - deskripsi audio bersama petani tidak tersedia',
        'English - deskripsi audio selama badai tidak tersedia',
        'English - deskripsi audio sebelum hujan tidak tersedia',
        'English - deskripsi audio setelah hujan tidak tersedia',
        'English - deskripsi audio dengan burung tidak tersedia',
        'English - deskripsi audio di sarang tidak tersedia',
        'English - deskripsi audio di air terjun tidak tersedia',
        'English - deskripsi audio selama banjir tidak tersedia',
        'English - deskripsi audio sebelum kekeringan tidak tersedia',
        'English - deskripsi audio setelah gempa bumi tidak tersedia',
        'English - deskripsi audio di bawah pohon tidak tersedia',
        'English - deskripsi audio di kandang tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in the jungle unavailable',
        'AD is in the jungle available',
        'AD during the hunt available',
        '[AD] (commentary at the farm removed)',
        'Deskripsi audio di kebun binatang tersedia',
        'AD is after the harvest available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in the jungle unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at the opera unavailable',
        'English - deskripsi audio selama pertunjukan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
