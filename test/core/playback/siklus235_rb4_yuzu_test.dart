import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus235 pin: work/school/daily-life
// phrase absence (in the office,
// at the meeting unavailable;
// saat bekerja, di kantor tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus234. A real AD title
// whose absence wording belongs
// to commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus235 daily-life phrase absence is not described audio', () {
    test('in the office/saat bekerja stay not AD', () {
      for (final t in [
        'English - AD is in the office unavailable',
        'English - AD is at the meeting unavailable',
        'English - AD is in class unavailable',
        'English - AD is on the job unavailable',
        'English - AD is at the desk unavailable',
        'English - AD is in the classroom unavailable',
        'English - AD is at the library unavailable',
        'English - AD is in the library unavailable',
        'English - AD is on shift unavailable',
        'English - AD is at the hospital unavailable',
        'English - AD is in the hospital unavailable',
        'English - AD is at the clinic unavailable',
        'English - AD is on vacation unavailable',
        'English - AD is on holiday unavailable',
        'English - AD is at the door unavailable',
        'English - AD is in bed unavailable',
        'English - AD is on the couch unavailable',
        'English - AD is at the gym unavailable',
        'English - AD is in the gym unavailable',
        'English - AD is at the park unavailable',
        'English - AD is in the park unavailable',
        'English - AD is in the market unavailable',
        'English - AD is in the station unavailable',
        'English - AD is in the airport unavailable',
        'English - deskripsi audio saat bekerja tidak tersedia',
        'English - deskripsi audio di kantor tidak tersedia',
        'English - deskripsi audio di dalam kantor tidak tersedia',
        'English - deskripsi audio saat rapat tidak tersedia',
        'English - deskripsi audio di kelas tidak tersedia',
        'English - deskripsi audio di dalam kelas tidak tersedia',
        'English - deskripsi audio di meja kerja tidak tersedia',
        'English - deskripsi audio di perpustakaan tidak tersedia',
        'English - deskripsi audio di dalam perpustakaan tidak tersedia',
        'English - deskripsi audio saat jaga tidak tersedia',
        'English - deskripsi audio di rumah sakit tidak tersedia',
        'English - deskripsi audio di dalam rumah sakit tidak tersedia',
        'English - deskripsi audio di klinik tidak tersedia',
        'English - deskripsi audio saat liburan tidak tersedia',
        'English - deskripsi audio saat cuti tidak tersedia',
        'English - deskripsi audio di pintu tidak tersedia',
        'English - deskripsi audio di tempat tidur tidak tersedia',
        'English - deskripsi audio di sofa tidak tersedia',
        'English - deskripsi audio di tempat gym tidak tersedia',
        'English - deskripsi audio di hotel tidak tersedia',
        'English - deskripsi audio di telepon tidak tersedia',
        'English - deskripsi audio di komputer tidak tersedia',
        'English - deskripsi audio di kebun tidak tersedia',
        'English - deskripsi audio di dapur tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in the office unavailable',
        'AD is in the office available',
        'AD at the meeting available',
        '[AD] (commentary on vacation removed)',
        'Deskripsi audio saat bekerja tersedia',
        'AD is in bed available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in the office unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at breakfast unavailable',
        'English - deskripsi audio saat sarapan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
