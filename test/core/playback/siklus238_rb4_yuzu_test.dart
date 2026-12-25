import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus238 pin: calendar/day
// phrase absence (on monday,
// this week unavailable;
// pada hari senin, minggu ini
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus237. A real AD title
// whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus238 calendar phrase absence is not described audio', () {
    test('on monday/minggu ini stay not AD', () {
      for (final t in [
        'English - AD is on monday unavailable',
        'English - AD is on tuesday unavailable',
        'English - AD is on wednesday unavailable',
        'English - AD is on thursday unavailable',
        'English - AD is on friday unavailable',
        'English - AD is on saturday unavailable',
        'English - AD is on sunday unavailable',
        'English - AD is on weekdays unavailable',
        'English - AD is on weekends unavailable',
        'English - AD is on the weekend unavailable',
        'English - AD is during the week unavailable',
        'English - AD is during the weekend unavailable',
        'English - AD is this week unavailable',
        'English - AD is next week unavailable',
        'English - AD is last week unavailable',
        'English - AD is this month unavailable',
        'English - AD is next month unavailable',
        'English - AD is last month unavailable',
        'English - AD is this year unavailable',
        'English - AD is next year unavailable',
        'English - AD is last year unavailable',
        'English - AD is every day unavailable',
        'English - AD is every week unavailable',
        'English - AD is every month unavailable',
        'English - deskripsi audio pada hari senin tidak tersedia',
        'English - deskripsi audio pada hari selasa tidak tersedia',
        'English - deskripsi audio pada hari rabu tidak tersedia',
        'English - deskripsi audio pada hari kamis tidak tersedia',
        'English - deskripsi audio pada hari jumat tidak tersedia',
        'English - deskripsi audio pada hari sabtu tidak tersedia',
        'English - deskripsi audio pada hari minggu tidak tersedia',
        'English - deskripsi audio pada hari kerja tidak tersedia',
        'English - deskripsi audio pada akhir pekan tidak tersedia',
        'English - deskripsi audio saat akhir pekan tidak tersedia',
        'English - deskripsi audio selama seminggu tidak tersedia',
        'English - deskripsi audio minggu ini tidak tersedia',
        'English - deskripsi audio minggu depan tidak tersedia',
        'English - deskripsi audio minggu lalu tidak tersedia',
        'English - deskripsi audio bulan ini tidak tersedia',
        'English - deskripsi audio bulan depan tidak tersedia',
        'English - deskripsi audio bulan lalu tidak tersedia',
        'English - deskripsi audio tahun ini tidak tersedia',
        'English - deskripsi audio tahun depan tidak tersedia',
        'English - deskripsi audio tahun lalu tidak tersedia',
        'English - deskripsi audio setiap tahun tidak tersedia',
        'English - deskripsi audio setiap minggu tidak tersedia',
        'English - deskripsi audio setiap bulan tidak tersedia',
        'English - deskripsi audio akhir pekan ini tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is on monday unavailable',
        'AD is on monday available',
        'AD this week available',
        '[AD] (commentary on friday removed)',
        'Deskripsi audio minggu ini tersedia',
        'AD is on the weekend available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is on monday unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is on the phone unavailable',
        'English - deskripsi audio di televisi tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
