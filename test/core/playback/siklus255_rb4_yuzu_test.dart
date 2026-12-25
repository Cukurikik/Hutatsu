import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus255 pin: chess phrase
// absence (during chess,
// before playing chess
// unavailable; selama catur,
// sebelum bermain catur tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or label/
// pick/restore can swap it with
// a real AD track. Residual of
// siklus254. A real AD title
// whose absence wording belongs
// to commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus255 chess phrase absence is not described audio', () {
    test('during chess/selama catur stay not AD', () {
      for (final t in [
        'English - AD is during chess unavailable',
        'English - AD is before playing chess unavailable',
        'English - AD is after playing chess unavailable',
        'English - AD is with a chessboard unavailable',
        'English - AD is during a chess match unavailable',
        'English - AD is before moving the pawn unavailable',
        'English - AD is after moving the pawn unavailable',
        'English - AD is with a chess clock unavailable',
        'English - AD is during the endgame unavailable',
        'English - AD is before castling unavailable',
        'English - AD is after castling unavailable',
        'English - AD is with the white pieces unavailable',
        'English - AD is during a chess tournament unavailable',
        'English - AD is before opening the game unavailable',
        'English - AD is after opening the game unavailable',
        'English - AD is with the black pieces unavailable',
        'English - AD is during blitz chess unavailable',
        'English - AD is before checkmate unavailable',
        'English - AD is after checkmate unavailable',
        'English - AD is with a chess engine unavailable',
        'English - AD is during chess analysis unavailable',
        'English - AD is before studying openings unavailable',
        'English - AD is after studying openings unavailable',
        'English - AD is with a scoresheet unavailable',
        'English - deskripsi audio selama catur tidak tersedia',
        'English - deskripsi audio sebelum bermain catur tidak tersedia',
        'English - deskripsi audio setelah bermain catur tidak tersedia',
        'English - deskripsi audio dengan papan catur tidak tersedia',
        'English - deskripsi audio selama pertandingan catur tidak tersedia',
        'English - deskripsi audio sebelum memindahkan pion tidak tersedia',
        'English - deskripsi audio setelah memindahkan pion tidak tersedia',
        'English - deskripsi audio dengan jam catur tidak tersedia',
        'English - deskripsi audio selama babak akhir tidak tersedia',
        'English - deskripsi audio sebelum rokade tidak tersedia',
        'English - deskripsi audio setelah rokade tidak tersedia',
        'English - deskripsi audio dengan buah putih tidak tersedia',
        'English - deskripsi audio selama turnamen catur tidak tersedia',
        'English - deskripsi audio sebelum membuka permainan tidak tersedia',
        'English - deskripsi audio setelah membuka permainan tidak tersedia',
        'English - deskripsi audio dengan buah hitam tidak tersedia',
        'English - deskripsi audio selama catur kilat tidak tersedia',
        'English - deskripsi audio sebelum skakmat tidak tersedia',
        'English - deskripsi audio setelah skakmat tidak tersedia',
        'English - deskripsi audio dengan mesin catur tidak tersedia',
        'English - deskripsi audio selama analisis catur tidak tersedia',
        'English - deskripsi audio sebelum mempelajari pembukaan tidak tersedia',
        'English - deskripsi audio setelah mempelajari pembukaan tidak tersedia',
        'English - deskripsi audio dengan lembar skor tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during chess unavailable',
        'AD is during chess available',
        'AD before playing chess available',
        '[AD] (commentary selama catur removed)',
        'Deskripsi audio selama catur tersedia',
        'AD is after playing chess available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during chess unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during stargazing unavailable',
        'English - deskripsi audio selama mengamati bintang tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
