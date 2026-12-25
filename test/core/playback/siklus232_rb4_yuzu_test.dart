import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus232 pin: place/location
// phrase absence (in the city, at
// the beach, by the sea unavailable;
// di kota, di pantai, di tepi laut
// tidak tersedia) is still the
// main track saying described audio
// is not there, so it must not be
// labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus231. A real AD
// title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus232 place phrase absence is not described audio', () {
    test('in the city/di kota stay not AD', () {
      for (final t in [
        'English - AD is in the city unavailable',
        'English - AD is in the village unavailable',
        'English - AD is in the mountains unavailable',
        'English - AD is at the beach unavailable',
        'English - AD is at the station unavailable',
        'English - AD is in the kitchen unavailable',
        'English - AD is at the office unavailable',
        'English - AD is in the street unavailable',
        'English - AD is in the house unavailable',
        'English - AD is in the room unavailable',
        'English - AD is in the garden unavailable',
        'English - AD is in the forest unavailable',
        'English - AD is by the river unavailable',
        'English - AD is by the sea unavailable',
        'English - AD is at the market unavailable',
        'English - AD is at school unavailable',
        'English - AD is in the country unavailable',
        'English - AD is at the airport unavailable',
        'English - AD is in the building unavailable',
        'English - AD is on the bridge unavailable',
        'English - AD is in the valley unavailable',
        'English - AD is at the harbor unavailable',
        'English - AD is in the desert unavailable',
        'English - AD is on the island unavailable',
        'English - deskripsi audio di kota tidak tersedia',
        'English - deskripsi audio di desa tidak tersedia',
        'English - deskripsi audio di pegunungan tidak tersedia',
        'English - deskripsi audio di pantai tidak tersedia',
        'English - deskripsi audio di stasiun tidak tersedia',
        'English - deskripsi audio di jalan raya tidak tersedia',
        'English - deskripsi audio dalam perjalanan pulang tidak tersedia',
        'English - deskripsi audio di jalanan tidak tersedia',
        'English - deskripsi audio di dalam rumah tidak tersedia',
        'English - deskripsi audio di dalam ruangan tidak tersedia',
        'English - deskripsi audio di taman tidak tersedia',
        'English - deskripsi audio di hutan tidak tersedia',
        'English - deskripsi audio di tepi sungai tidak tersedia',
        'English - deskripsi audio di tepi laut tidak tersedia',
        'English - deskripsi audio di pasar tidak tersedia',
        'English - deskripsi audio di sekolah tidak tersedia',
        'English - deskripsi audio di pedesaan tidak tersedia',
        'English - deskripsi audio di bandara tidak tersedia',
        'English - deskripsi audio di dalam gedung tidak tersedia',
        'English - deskripsi audio di atas jembatan tidak tersedia',
        'English - deskripsi audio di lembah tidak tersedia',
        'English - deskripsi audio di pelabuhan tidak tersedia',
        'English - deskripsi audio di gurun tidak tersedia',
        'English - deskripsi audio di pulau tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in the city unavailable',
        'AD is in the city available',
        'AD at the beach available',
        '[AD] (commentary by the sea removed)',
        'Deskripsi audio di kota tersedia',
        'AD is on the island available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in the city unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in the rain unavailable',
        'English - deskripsi audio di tengah hujan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
