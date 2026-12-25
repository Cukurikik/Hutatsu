import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus233 pin: transport/vehicle
// phrase absence (on the bus, on
// the train, by plane unavailable;
// di dalam bus, naik kereta,
// berjalan kaki tidak tersedia) is
// still the main track saying
// described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus232. A real AD title
// whose absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus233 transport phrase absence is not described audio', () {
    test('on the bus/di dalam bus stay not AD', () {
      for (final t in [
        'English - AD is on the bus unavailable',
        'English - AD is on the train unavailable',
        'English - AD is on the plane unavailable',
        'English - AD is on the boat unavailable',
        'English - AD is on the ship unavailable',
        'English - AD is in the car unavailable',
        'English - AD is in the taxi unavailable',
        'English - AD is on the bicycle unavailable',
        'English - AD is on the motorcycle unavailable',
        'English - AD is on foot unavailable',
        'English - AD is by bus unavailable',
        'English - AD is by train unavailable',
        'English - AD is by plane unavailable',
        'English - AD is by boat unavailable',
        'English - AD is by car unavailable',
        'English - AD is on the ferry unavailable',
        'English - AD is on the subway unavailable',
        'English - AD is on the tram unavailable',
        'English - AD is in the truck unavailable',
        'English - AD is on the horse unavailable',
        'English - AD is in the helicopter unavailable',
        'English - AD is on the scooter unavailable',
        'English - AD is in the van unavailable',
        'English - AD is on the road trip unavailable',
        'English - deskripsi audio di dalam bus tidak tersedia',
        'English - deskripsi audio di dalam kereta tidak tersedia',
        'English - deskripsi audio di dalam pesawat tidak tersedia',
        'English - deskripsi audio di dalam kapal tidak tersedia',
        'English - deskripsi audio di dalam mobil tidak tersedia',
        'English - deskripsi audio di dalam taksi tidak tersedia',
        'English - deskripsi audio naik bus tidak tersedia',
        'English - deskripsi audio naik kereta tidak tersedia',
        'English - deskripsi audio naik pesawat tidak tersedia',
        'English - deskripsi audio naik kapal tidak tersedia',
        'English - deskripsi audio berjalan kaki tidak tersedia',
        'English - deskripsi audio dengan bus tidak tersedia',
        'English - deskripsi audio dengan kereta tidak tersedia',
        'English - deskripsi audio dengan pesawat tidak tersedia',
        'English - deskripsi audio dengan kapal tidak tersedia',
        'English - deskripsi audio di atas feri tidak tersedia',
        'English - deskripsi audio di dalam truk tidak tersedia',
        'English - deskripsi audio naik sepeda tidak tersedia',
        'English - deskripsi audio naik motor tidak tersedia',
        'English - deskripsi audio di dalam helikopter tidak tersedia',
        'English - deskripsi audio naik skuter tidak tersedia',
        'English - deskripsi audio di dalam van tidak tersedia',
        'English - deskripsi audio dalam perjalanan darat tidak tersedia',
        'English - deskripsi audio dalam perjalanan udara tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is on the bus unavailable',
        'AD is on the bus available',
        'AD on the train available',
        '[AD] (commentary by plane removed)',
        'Deskripsi audio di dalam bus tersedia',
        'AD is on foot available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is on the bus unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in the city unavailable',
        'English - deskripsi audio di kota tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
