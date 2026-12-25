import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus240 pin: health phrase
// absence (at the doctor,
// during recovery unavailable;
// di dokter, selama pemulihan
// tidak tersedia) is still the
// main track saying described
// audio is not there, so it must
// not be labelled AD, or
// label/pick/restore can swap it
// with a real AD track. Residual
// of siklus239. A real AD title
// whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration
// stays authoritative.
void main() {
  group('siklus240 health phrase absence is not described audio', () {
    test('at the doctor/selama pemulihan stay not AD', () {
      for (final t in [
        'English - AD is at the doctor unavailable',
        'English - AD is at the dentist unavailable',
        'English - AD is at the pharmacy unavailable',
        'English - AD is at the health center unavailable',
        'English - AD is in the waiting room unavailable',
        'English - AD is during recovery unavailable',
        'English - AD is after surgery unavailable',
        'English - AD is before surgery unavailable',
        'English - AD is with a fever unavailable',
        'English - AD is with a headache unavailable',
        'English - AD is during treatment unavailable',
        'English - AD is after the checkup unavailable',
        'English - AD is before the appointment unavailable',
        'English - AD is at the optician unavailable',
        'English - AD is with a cold unavailable',
        'English - AD is with the flu unavailable',
        'English - AD is in pain unavailable',
        'English - AD is at therapy unavailable',
        'English - AD is during rehabilitation unavailable',
        'English - AD is after vaccination unavailable',
        'English - AD is before vaccination unavailable',
        'English - AD is at the emergency room unavailable',
        'English - AD is during the examination unavailable',
        'English - AD is after the diagnosis unavailable',
        'English - deskripsi audio di dokter tidak tersedia',
        'English - deskripsi audio di dokter gigi tidak tersedia',
        'English - deskripsi audio di apotek tidak tersedia',
        'English - deskripsi audio di puskesmas tidak tersedia',
        'English - deskripsi audio di ruang tunggu tidak tersedia',
        'English - deskripsi audio selama pemulihan tidak tersedia',
        'English - deskripsi audio setelah operasi tidak tersedia',
        'English - deskripsi audio sebelum operasi tidak tersedia',
        'English - deskripsi audio dengan demam tidak tersedia',
        'English - deskripsi audio dengan sakit kepala tidak tersedia',
        'English - deskripsi audio selama perawatan tidak tersedia',
        'English - deskripsi audio setelah pemeriksaan tidak tersedia',
        'English - deskripsi audio sebelum janji temu tidak tersedia',
        'English - deskripsi audio di optik tidak tersedia',
        'English - deskripsi audio dengan pilek tidak tersedia',
        'English - deskripsi audio dengan flu tidak tersedia',
        'English - deskripsi audio dalam kesakitan tidak tersedia',
        'English - deskripsi audio di terapi tidak tersedia',
        'English - deskripsi audio selama rehabilitasi tidak tersedia',
        'English - deskripsi audio setelah vaksinasi tidak tersedia',
        'English - deskripsi audio sebelum vaksinasi tidak tersedia',
        'English - deskripsi audio di unit gawat darurat tidak tersedia',
        'English - deskripsi audio selama pemeriksaan tidak tersedia',
        'English - deskripsi audio setelah diagnosis tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at the doctor unavailable',
        'AD is at the doctor available',
        'AD during recovery available',
        '[AD] (commentary at therapy removed)',
        'Deskripsi audio di dokter tersedia',
        'AD is after surgery available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at the doctor unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at the wedding unavailable',
        'English - deskripsi audio bersama keluarga tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
