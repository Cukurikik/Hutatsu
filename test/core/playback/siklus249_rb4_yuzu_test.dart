import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus249 pin: education
// phrase absence (during the
// lesson, before the exam
// unavailable; selama
// pelajaran, sebelum ujian
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it
// must not be labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus248. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus249 education phrase absence is not described audio', () {
    test('during the lesson/selama pelajaran stay not AD', () {
      for (final t in [
        'English - AD is during the lesson unavailable',
        'English - AD is before the exam unavailable',
        'English - AD is after the exam unavailable',
        'English - AD is with a teacher unavailable',
        'English - AD is during the lecture unavailable',
        'English - AD is before the homework unavailable',
        'English - AD is after the homework unavailable',
        'English - AD is with a textbook unavailable',
        'English - AD is during the class unavailable',
        'English - AD is before graduation unavailable',
        'English - AD is after graduation unavailable',
        'English - AD is with a diploma unavailable',
        'English - AD is during the seminar unavailable',
        'English - AD is before the quiz unavailable',
        'English - AD is after the quiz unavailable',
        'English - AD is with a notebook unavailable',
        'English - AD is during the workshop unavailable',
        'English - AD is before the presentation unavailable',
        'English - AD is after the presentation unavailable',
        'English - AD is with a pencil unavailable',
        'English - AD is during the tutorial unavailable',
        'English - AD is before the assignment unavailable',
        'English - AD is after the assignment unavailable',
        'English - AD is with a backpack unavailable',
        'English - deskripsi audio selama pelajaran tidak tersedia',
        'English - deskripsi audio sebelum ujian tidak tersedia',
        'English - deskripsi audio setelah ujian tidak tersedia',
        'English - deskripsi audio dengan guru tidak tersedia',
        'English - deskripsi audio selama kuliah tidak tersedia',
        'English - deskripsi audio sebelum pekerjaan rumah tidak tersedia',
        'English - deskripsi audio setelah pekerjaan rumah tidak tersedia',
        'English - deskripsi audio dengan buku pelajaran tidak tersedia',
        'English - deskripsi audio selama kelas tidak tersedia',
        'English - deskripsi audio sebelum wisuda tidak tersedia',
        'English - deskripsi audio setelah wisuda tidak tersedia',
        'English - deskripsi audio dengan ijazah tidak tersedia',
        'English - deskripsi audio selama seminar tidak tersedia',
        'English - deskripsi audio sebelum kuis tidak tersedia',
        'English - deskripsi audio setelah kuis tidak tersedia',
        'English - deskripsi audio dengan buku catatan tidak tersedia',
        'English - deskripsi audio selama lokakarya tidak tersedia',
        'English - deskripsi audio sebelum presentasi tidak tersedia',
        'English - deskripsi audio setelah presentasi tidak tersedia',
        'English - deskripsi audio dengan pensil tidak tersedia',
        'English - deskripsi audio selama tutorial tidak tersedia',
        'English - deskripsi audio sebelum tugas tidak tersedia',
        'English - deskripsi audio setelah tugas tidak tersedia',
        'English - deskripsi audio dengan ransel tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during the lesson unavailable',
        'AD is during the lesson available',
        'AD before the exam available',
        '[AD] (commentary selama pelajaran removed)',
        'Deskripsi audio selama pelajaran tersedia',
        'AD is after the exam available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the lesson unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the wedding unavailable',
        'English - deskripsi audio selama pernikahan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
