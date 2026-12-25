import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus231 pin: weather/time/season
// phrase absence (in the rain, at
// dawn, by night unavailable; di
// tengah hujan, saat fajar, di malam
// hari tidak tersedia) is still the
// main track saying described audio
// is not there, so it must not be
// labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus230. A real AD
// title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus231 weather/time phrase absence is not described audio', () {
    test('in the rain/di tengah hujan stay not AD', () {
      for (final t in [
        'English - AD is in the rain unavailable',
        'English - AD is under the sun unavailable',
        'English - AD is in the dark unavailable',
        'English - AD is in the cold unavailable',
        'English - AD is in the heat unavailable',
        'English - AD is in the wind unavailable',
        'English - AD is in the snow unavailable',
        'English - AD is in the fog unavailable',
        'English - AD is in the shade unavailable',
        'English - AD is in the sun unavailable',
        'English - AD is in the light unavailable',
        'English - AD is at dawn unavailable',
        'English - AD is at dusk unavailable',
        'English - AD is at noon unavailable',
        'English - AD is at midnight unavailable',
        'English - AD is by day unavailable',
        'English - AD is by night unavailable',
        'English - AD is in the morning unavailable',
        'English - AD is in the evening unavailable',
        'English - AD is in the afternoon unavailable',
        'English - AD is in the winter unavailable',
        'English - AD is in the summer unavailable',
        'English - AD is in the spring unavailable',
        'English - AD is in the autumn unavailable',
        'English - deskripsi audio di tengah hujan tidak tersedia',
        'English - deskripsi audio di bawah matahari tidak tersedia',
        'English - deskripsi audio dalam gelap tidak tersedia',
        'English - deskripsi audio dalam dingin tidak tersedia',
        'English - deskripsi audio dalam panas tidak tersedia',
        'English - deskripsi audio diterpa angin tidak tersedia',
        'English - deskripsi audio di tengah salju tidak tersedia',
        'English - deskripsi audio dalam kabut tidak tersedia',
        'English - deskripsi audio di tempat teduh tidak tersedia',
        'English - deskripsi audio di bawah sinar tidak tersedia',
        'English - deskripsi audio dalam terang tidak tersedia',
        'English - deskripsi audio saat fajar tidak tersedia',
        'English - deskripsi audio saat senja tidak tersedia',
        'English - deskripsi audio saat tengah hari tidak tersedia',
        'English - deskripsi audio saat tengah malam tidak tersedia',
        'English - deskripsi audio di siang hari tidak tersedia',
        'English - deskripsi audio di malam hari tidak tersedia',
        'English - deskripsi audio di pagi hari tidak tersedia',
        'English - deskripsi audio di sore hari tidak tersedia',
        'English - deskripsi audio di musim dingin tidak tersedia',
        'English - deskripsi audio di musim panas tidak tersedia',
        'English - deskripsi audio di musim semi tidak tersedia',
        'English - deskripsi audio di musim gugur tidak tersedia',
        'English - deskripsi audio menjelang malam tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in the rain unavailable',
        'AD is in the rain available',
        'AD at dawn available',
        '[AD] (commentary by night removed)',
        'Deskripsi audio di tengah hujan tersedia',
        'AD is in the winter available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in the rain unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is by hand unavailable',
        'English - deskripsi audio secara manual tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
