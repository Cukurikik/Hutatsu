import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus242 pin: legal phrase
// absence (at court, during
// the trial unavailable; di
// pengadilan, selama
// persidangan tidak tersedia)
// is still the main track
// saying described audio is
// not there, so it must not
// be labelled AD, or label/
// pick/restore can swap it
// with a real AD track.
// Residual of siklus241. A
// real AD title whose absence
// wording belongs to
// commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus242 legal phrase absence is not described audio', () {
    test('at court/selama persidangan stay not AD', () {
      for (final t in [
        'English - AD is at court unavailable',
        'English - AD is in court unavailable',
        'English - AD is during the trial unavailable',
        'English - AD is before the hearing unavailable',
        'English - AD is after the verdict unavailable',
        'English - AD is with a lawyer unavailable',
        'English - AD is under oath unavailable',
        'English - AD is in prison unavailable',
        'English - AD is at the police station unavailable',
        'English - AD is during the investigation unavailable',
        'English - AD is before the judge unavailable',
        'English - AD is after sentencing unavailable',
        'English - AD is with a witness unavailable',
        'English - AD is on trial unavailable',
        'English - AD is in custody unavailable',
        'English - AD is at the courthouse unavailable',
        'English - AD is during the appeal unavailable',
        'English - AD is after the ruling unavailable',
        'English - AD is with evidence unavailable',
        'English - AD is under arrest unavailable',
        'English - AD is in jail unavailable',
        'English - AD is at the law office unavailable',
        'English - AD is during questioning unavailable',
        'English - AD is before the trial unavailable',
        'English - deskripsi audio di pengadilan tidak tersedia',
        'English - deskripsi audio di persidangan tidak tersedia',
        'English - deskripsi audio selama persidangan tidak tersedia',
        'English - deskripsi audio sebelum sidang tidak tersedia',
        'English - deskripsi audio setelah vonis tidak tersedia',
        'English - deskripsi audio dengan pengacara tidak tersedia',
        'English - deskripsi audio di bawah sumpah tidak tersedia',
        'English - deskripsi audio di penjara tidak tersedia',
        'English - deskripsi audio di kantor polisi tidak tersedia',
        'English - deskripsi audio selama penyelidikan tidak tersedia',
        'English - deskripsi audio di hadapan hakim tidak tersedia',
        'English - deskripsi audio setelah penjatuhan hukuman tidak tersedia',
        'English - deskripsi audio dengan saksi tidak tersedia',
        'English - deskripsi audio sedang diadili tidak tersedia',
        'English - deskripsi audio dalam tahanan tidak tersedia',
        'English - deskripsi audio di gedung pengadilan tidak tersedia',
        'English - deskripsi audio selama banding tidak tersedia',
        'English - deskripsi audio setelah putusan tidak tersedia',
        'English - deskripsi audio dengan bukti tidak tersedia',
        'English - deskripsi audio sedang ditangkap tidak tersedia',
        'English - deskripsi audio di tahanan tidak tersedia',
        'English - deskripsi audio di kantor hukum tidak tersedia',
        'English - deskripsi audio selama interogasi tidak tersedia',
        'English - deskripsi audio sebelum persidangan tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at court unavailable',
        'AD is at court available',
        'AD during the trial available',
        '[AD] (commentary at the courthouse removed)',
        'Deskripsi audio di pengadilan tersedia',
        'AD is after the verdict available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at court unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at the bank unavailable',
        'English - deskripsi audio selama pembayaran tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
