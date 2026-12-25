import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus244 pin: music/art phrase
// absence (at the opera, during the
// performance unavailable; di opera,
// selama pertunjukan tidak tersedia)
// is still the main track saying
// described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus243. A real AD title
// whose absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus244 music phrase absence is not described audio', () {
    test('at the opera/selama pertunjukan stay not AD', () {
      for (final t in [
        'English - AD is at the opera unavailable',
        'English - AD is during the performance unavailable',
        'English - AD is before the show unavailable',
        'English - AD is after the encore unavailable',
        'English - AD is with a guitar unavailable',
        'English - AD is behind the curtain unavailable',
        'English - AD is at the theater unavailable',
        'English - AD is during rehearsal unavailable',
        'English - AD is before the concert unavailable',
        'English - AD is after the concert unavailable',
        'English - AD is with a singer unavailable',
        'English - AD is under the spotlight unavailable',
        'English - AD is in the studio unavailable',
        'English - AD is at the gallery unavailable',
        'English - AD is during the exhibition unavailable',
        'English - AD is before the painting unavailable',
        'English - AD is after the painting unavailable',
        'English - AD is with a piano unavailable',
        'English - AD is at the museum unavailable',
        'English - AD is during the song unavailable',
        'English - AD is before the song unavailable',
        'English - AD is after the song unavailable',
        'English - AD is with an orchestra unavailable',
        'English - AD is on the dance floor unavailable',
        'English - deskripsi audio di opera tidak tersedia',
        'English - deskripsi audio selama pertunjukan tidak tersedia',
        'English - deskripsi audio sebelum pertunjukan tidak tersedia',
        'English - deskripsi audio setelah encore tidak tersedia',
        'English - deskripsi audio dengan gitar tidak tersedia',
        'English - deskripsi audio di belakang tirai tidak tersedia',
        'English - deskripsi audio di gedung pertunjukan tidak tersedia',
        'English - deskripsi audio selama latihan tidak tersedia',
        'English - deskripsi audio sebelum konser tidak tersedia',
        'English - deskripsi audio setelah konser tidak tersedia',
        'English - deskripsi audio dengan penyanyi tidak tersedia',
        'English - deskripsi audio di bawah sorotan tidak tersedia',
        'English - deskripsi audio di studio tidak tersedia',
        'English - deskripsi audio di galeri tidak tersedia',
        'English - deskripsi audio selama pameran tidak tersedia',
        'English - deskripsi audio sebelum lukisan tidak tersedia',
        'English - deskripsi audio setelah lukisan tidak tersedia',
        'English - deskripsi audio dengan piano tidak tersedia',
        'English - deskripsi audio di museum tidak tersedia',
        'English - deskripsi audio selama lagu tidak tersedia',
        'English - deskripsi audio sebelum lagu tidak tersedia',
        'English - deskripsi audio setelah lagu tidak tersedia',
        'English - deskripsi audio dengan orkestra tidak tersedia',
        'English - deskripsi audio di lantai dansa tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at the opera unavailable',
        'AD is at the opera available',
        'AD during the performance available',
        '[AD] (commentary at the museum removed)',
        'Deskripsi audio di opera tersedia',
        'AD is after the encore available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at the opera unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in orbit unavailable',
        'English - deskripsi audio selama eksperimen tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
