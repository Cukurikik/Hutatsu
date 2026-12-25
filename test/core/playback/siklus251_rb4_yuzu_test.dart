import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus251 pin: gardening
// phrase absence (during
// gardening, before planting
// unavailable; selama
// berkebun, sebelum menanam
// tidak tersedia) is still
// the main track saying
// described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus250. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus251 gardening phrase absence is not described audio', () {
    test('during gardening/selama berkebun stay not AD', () {
      for (final t in [
        'English - AD is during gardening unavailable',
        'English - AD is before planting unavailable',
        'English - AD is after planting unavailable',
        'English - AD is with a shovel unavailable',
        'English - AD is during watering unavailable',
        'English - AD is before harvest unavailable',
        'English - AD is after harvest unavailable',
        'English - AD is with a hose unavailable',
        'English - AD is during pruning unavailable',
        'English - AD is before mowing unavailable',
        'English - AD is after mowing unavailable',
        'English - AD is with a rake unavailable',
        'English - AD is during digging unavailable',
        'English - AD is before seeding unavailable',
        'English - AD is after seeding unavailable',
        'English - AD is with a wheelbarrow unavailable',
        'English - AD is during weeding unavailable',
        'English - AD is before fertilizing unavailable',
        'English - AD is after fertilizing unavailable',
        'English - AD is with a trowel unavailable',
        'English - AD is during composting unavailable',
        'English - AD is before transplanting unavailable',
        'English - AD is after transplanting unavailable',
        'English - AD is with a watering can unavailable',
        'English - deskripsi audio selama berkebun tidak tersedia',
        'English - deskripsi audio sebelum menanam tidak tersedia',
        'English - deskripsi audio setelah menanam tidak tersedia',
        'English - deskripsi audio dengan sekop tidak tersedia',
        'English - deskripsi audio selama menyiram tidak tersedia',
        'English - deskripsi audio sebelum memanen tidak tersedia',
        'English - deskripsi audio setelah memanen tidak tersedia',
        'English - deskripsi audio dengan selang tidak tersedia',
        'English - deskripsi audio selama memangkas tidak tersedia',
        'English - deskripsi audio sebelum memotong rumput tidak tersedia',
        'English - deskripsi audio setelah memotong rumput tidak tersedia',
        'English - deskripsi audio dengan garu tidak tersedia',
        'English - deskripsi audio selama menggali tidak tersedia',
        'English - deskripsi audio sebelum menyemai tidak tersedia',
        'English - deskripsi audio setelah menyemai tidak tersedia',
        'English - deskripsi audio dengan gerobak dorong tidak tersedia',
        'English - deskripsi audio selama menyiangi tidak tersedia',
        'English - deskripsi audio sebelum memupuk tidak tersedia',
        'English - deskripsi audio setelah memupuk tidak tersedia',
        'English - deskripsi audio dengan cetok tidak tersedia',
        'English - deskripsi audio selama mengompos tidak tersedia',
        'English - deskripsi audio sebelum memindahkan bibit tidak tersedia',
        'English - deskripsi audio setelah memindahkan bibit tidak tersedia',
        'English - deskripsi audio dengan penyiram tanaman tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during gardening unavailable',
        'AD is during gardening available',
        'AD before planting available',
        '[AD] (commentary selama berkebun removed)',
        'Deskripsi audio selama berkebun tersedia',
        'AD is after planting available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during gardening unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during cooking unavailable',
        'English - deskripsi audio selama memasak tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
