import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus261 pin: fencing phrase
// absence (during fencing, before
// lunging at the opponent
// unavailable; selama anggar,
// sebelum menusuk lawan tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap it
// with a real AD track.
// Residual of siklus260. A real
// AD title whose absence
// wording belongs to commentary
// stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus261 fencing phrase absence is not described audio', () {
    test('during fencing/selama anggar stay not AD', () {
      for (final t in [
        'English - AD is during fencing unavailable',
        'English - AD is before lunging at the opponent unavailable',
        'English - AD is after lunging at the opponent unavailable',
        'English - AD is with a foil unavailable',
        'English - AD is during a fencing bout unavailable',
        'English - AD is before raising the epee unavailable',
        'English - AD is after raising the epee unavailable',
        'English - AD is with a fencing mask unavailable',
        'English - AD is during footwork practice unavailable',
        'English - AD is before parrying the blade unavailable',
        'English - AD is after parrying the blade unavailable',
        'English - AD is with a fencing glove unavailable',
        'English - AD is during a sabre match unavailable',
        'English - AD is before saluting the referee unavailable',
        'English - AD is after saluting the referee unavailable',
        'English - AD is with a bout card unavailable',
        'English - AD is during fencing season unavailable',
        'English - AD is before checking the blade unavailable',
        'English - AD is after checking the blade unavailable',
        'English - AD is with fencing shoes unavailable',
        'English - AD is during night fencing unavailable',
        'English - AD is before taking the en garde stance unavailable',
        'English - AD is after taking the en garde stance unavailable',
        'English - AD is with a score sheet unavailable',
        'English - deskripsi audio selama anggar tidak tersedia',
        'English - deskripsi audio sebelum menusuk lawan tidak tersedia',
        'English - deskripsi audio setelah menusuk lawan tidak tersedia',
        'English - deskripsi audio dengan floret tidak tersedia',
        'English - deskripsi audio selama pertandingan anggar tidak tersedia',
        'English - deskripsi audio sebelum mengangkat epee tidak tersedia',
        'English - deskripsi audio setelah mengangkat epee tidak tersedia',
        'English - deskripsi audio dengan topeng anggar tidak tersedia',
        'English - deskripsi audio selama latihan gerak kaki tidak tersedia',
        'English - deskripsi audio sebelum menangkis bilah tidak tersedia',
        'English - deskripsi audio setelah menangkis bilah tidak tersedia',
        'English - deskripsi audio dengan sarung tangan anggar tidak tersedia',
        'English - deskripsi audio selama laga sabel tidak tersedia',
        'English - deskripsi audio sebelum memberi hormat kepada wasit tidak tersedia',
        'English - deskripsi audio setelah memberi hormat kepada wasit tidak tersedia',
        'English - deskripsi audio dengan kartu pertandingan tidak tersedia',
        'English - deskripsi audio selama musim anggar tidak tersedia',
        'English - deskripsi audio sebelum memeriksa bilah tidak tersedia',
        'English - deskripsi audio setelah memeriksa bilah tidak tersedia',
        'English - deskripsi audio dengan sepatu anggar tidak tersedia',
        'English - deskripsi audio selama anggar malam tidak tersedia',
        'English - deskripsi audio sebelum mengambil sikap en garde tidak tersedia',
        'English - deskripsi audio setelah mengambil sikap en garde tidak tersedia',
        'English - deskripsi audio dengan papan skor anggar tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during fencing unavailable',
        'AD is during fencing available',
        'AD before lunging at the opponent available',
        '[AD] (commentary selama anggar removed)',
        'Deskripsi audio selama anggar tersedia',
        'AD is after lunging at the opponent available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during fencing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during archery unavailable',
        'English - deskripsi audio selama memanah tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
