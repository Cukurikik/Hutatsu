import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus250 pin: cooking/kitchen
// phrase absence (during
// cooking, before supper
// unavailable; selama
// memasak, sebelum makan
// petang tidak tersedia) is
// still the main track saying
// described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus249. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus250 cooking phrase absence is not described audio', () {
    test('during cooking/selama memasak stay not AD', () {
      for (final t in [
        'English - AD is during cooking unavailable',
        'English - AD is before supper unavailable',
        'English - AD is after supper unavailable',
        'English - AD is with a chef unavailable',
        'English - AD is during baking unavailable',
        'English - AD is before brunch unavailable',
        'English - AD is after brunch unavailable',
        'English - AD is with a recipe unavailable',
        'English - AD is during the feast unavailable',
        'English - AD is before the meal unavailable',
        'English - AD is after the meal unavailable',
        'English - AD is with a spoon unavailable',
        'English - AD is during frying unavailable',
        'English - AD is before boiling unavailable',
        'English - AD is after boiling unavailable',
        'English - AD is with a knife unavailable',
        'English - AD is during chopping unavailable',
        'English - AD is before serving unavailable',
        'English - AD is after serving unavailable',
        'English - AD is with a plate unavailable',
        'English - AD is during tasting unavailable',
        'English - AD is before dessert unavailable',
        'English - AD is after dessert unavailable',
        'English - AD is with a cookbook unavailable',
        'English - deskripsi audio selama memasak tidak tersedia',
        'English - deskripsi audio sebelum makan petang tidak tersedia',
        'English - deskripsi audio setelah makan malam tidak tersedia',
        'English - deskripsi audio dengan koki tidak tersedia',
        'English - deskripsi audio selama memanggang tidak tersedia',
        'English - deskripsi audio sebelum brunch tidak tersedia',
        'English - deskripsi audio setelah makan siang tidak tersedia',
        'English - deskripsi audio dengan resep tidak tersedia',
        'English - deskripsi audio selama perjamuan tidak tersedia',
        'English - deskripsi audio sebelum makan tidak tersedia',
        'English - deskripsi audio setelah makan tidak tersedia',
        'English - deskripsi audio dengan sendok tidak tersedia',
        'English - deskripsi audio selama menggoreng tidak tersedia',
        'English - deskripsi audio sebelum merebus tidak tersedia',
        'English - deskripsi audio setelah merebus tidak tersedia',
        'English - deskripsi audio dengan pisau tidak tersedia',
        'English - deskripsi audio selama memotong tidak tersedia',
        'English - deskripsi audio sebelum penyajian tidak tersedia',
        'English - deskripsi audio setelah penyajian tidak tersedia',
        'English - deskripsi audio dengan piring tidak tersedia',
        'English - deskripsi audio selama mencicipi tidak tersedia',
        'English - deskripsi audio sebelum hidangan penutup tidak tersedia',
        'English - deskripsi audio setelah hidangan penutup tidak tersedia',
        'English - deskripsi audio dengan buku resep tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during cooking unavailable',
        'AD is during cooking available',
        'AD before supper available',
        '[AD] (commentary selama memasak removed)',
        'Deskripsi audio selama memasak tersedia',
        'AD is after supper available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during cooking unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the lesson unavailable',
        'English - deskripsi audio selama pelajaran tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
