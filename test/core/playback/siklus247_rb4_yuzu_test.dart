import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus247 pin: sports/match
// phrase absence (inside the
// stadium, during the match
// unavailable; di dalam stadion,
// selama pertandingan tidak
// tersedia) is still the main
// track saying described audio is
// not there, so it must not be
// labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus246. A real AD
// title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus247 sports phrase absence is not described audio', () {
    test('inside the stadium/selama pertandingan stay not AD', () {
      for (final t in [
        'English - AD is inside the stadium unavailable',
        'English - AD is during the match unavailable',
        'English - AD is before kickoff unavailable',
        'English - AD is after the goal unavailable',
        'English - AD is with a referee unavailable',
        'English - AD is across the pitch unavailable',
        'English - AD is in the locker room unavailable',
        'English - AD is during halftime unavailable',
        'English - AD is before the race unavailable',
        'English - AD is after the finish line unavailable',
        'English - AD is with a coach unavailable',
        'English - AD is inside the gym unavailable',
        'English - AD is during training unavailable',
        'English - AD is before the workout unavailable',
        'English - AD is after the workout unavailable',
        'English - AD is with a trophy unavailable',
        'English - AD is across the court unavailable',
        'English - AD is inside the pool unavailable',
        'English - AD is during the tournament unavailable',
        'English - AD is before the final unavailable',
        'English - AD is after the championship unavailable',
        'English - AD is with a medal unavailable',
        'English - AD is at the arena unavailable',
        'English - AD is during overtime unavailable',
        'English - deskripsi audio di dalam stadion tidak tersedia',
        'English - deskripsi audio selama pertandingan tidak tersedia',
        'English - deskripsi audio sebelum peluit awal tidak tersedia',
        'English - deskripsi audio setelah gol tidak tersedia',
        'English - deskripsi audio dengan wasit tidak tersedia',
        'English - deskripsi audio di tengah lapangan tidak tersedia',
        'English - deskripsi audio di ruang ganti tidak tersedia',
        'English - deskripsi audio selama jeda babak tidak tersedia',
        'English - deskripsi audio sebelum lomba tidak tersedia',
        'English - deskripsi audio setelah garis finis tidak tersedia',
        'English - deskripsi audio dengan pelatih tidak tersedia',
        'English - deskripsi audio di tempat kebugaran tidak tersedia',
        'English - deskripsi audio selama sesi latihan tidak tersedia',
        'English - deskripsi audio sebelum olahraga tidak tersedia',
        'English - deskripsi audio setelah olahraga tidak tersedia',
        'English - deskripsi audio dengan trofi tidak tersedia',
        'English - deskripsi audio di lapangan tenis tidak tersedia',
        'English - deskripsi audio di dalam kolam renang tidak tersedia',
        'English - deskripsi audio selama turnamen tidak tersedia',
        'English - deskripsi audio sebelum final tidak tersedia',
        'English - deskripsi audio setelah kejuaraan tidak tersedia',
        'English - deskripsi audio dengan medali tidak tersedia',
        'English - deskripsi audio di arena tidak tersedia',
        'English - deskripsi audio selama perpanjangan waktu tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is inside the stadium unavailable',
        'AD is inside the stadium available',
        'AD before kickoff available',
        '[AD] (commentary di dalam stadion removed)',
        'Deskripsi audio di dalam stadion tersedia',
        'AD is after the goal available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is inside the stadium unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the flight unavailable',
        'English - deskripsi audio selama perjalanan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
