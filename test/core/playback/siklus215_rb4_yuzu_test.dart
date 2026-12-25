import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus215 pin: aside / retrospect / expectation
// phrase absence (by the way, incidentally, in
// hindsight, at the end of the day, as expected,
// as planned, as mentioned, as you know, in plain
// terms unavailable; omong-omong, sebagai catatan,
// sekadar info, sambil lalu, ujung-ujungnya,
// seperti yang diharapkan, yang jelas tidak
// tersedia) is still the main track saying
// described audio is not there, so it must not be
// labelled AD, or label/pick/restore can swap it
// with a real AD track. Residual of siklus214.
// A real AD title whose absence wording belongs
// to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus215 aside phrase absence is not described audio', () {
    test('by the way/as expected/omong-omong stay not AD', () {
      for (final t in [
        'English - AD is by the way unavailable',
        'English - AD is incidentally unavailable',
        'English - AD is in passing unavailable',
        'English - AD is as an aside unavailable',
        'English - AD is on a side note unavailable',
        'English - AD is as a side note unavailable',
        'English - AD is speaking of which unavailable',
        'English - AD is come to think of it unavailable',
        'English - AD is for what it is worth unavailable',
        'English - AD is suffice it to say unavailable',
        'English - AD is it goes without saying unavailable',
        'English - AD is in hindsight unavailable',
        'English - AD is looking back unavailable',
        'English - AD is on reflection unavailable',
        'English - AD is at the end of the day unavailable',
        'English - AD is when all is said and done unavailable',
        'English - AD is in the final analysis unavailable',
        'English - AD is as expected unavailable',
        'English - AD is as anticipated unavailable',
        'English - AD is as predicted unavailable',
        'English - AD is as feared unavailable',
        'English - AD is as hoped unavailable',
        'English - AD is as planned unavailable',
        'English - AD is as scheduled unavailable',
        'English - AD is as intended unavailable',
        'English - AD is as agreed unavailable',
        'English - AD is as decided unavailable',
        'English - AD is as confirmed unavailable',
        'English - AD is as mentioned unavailable',
        'English - AD is as noted unavailable',
        'English - AD is as stated unavailable',
        'English - AD is as discussed unavailable',
        'English - AD is as promised unavailable',
        'English - AD is as you know unavailable',
        'English - AD is as we all know unavailable',
        'English - AD is as everyone knows unavailable',
        'English - AD is as you can see unavailable',
        'English - AD is as can be seen unavailable',
        'English - AD is in plain terms unavailable',
        'English - AD is in simple terms unavailable',
        'English - AD is in layman terms unavailable',
        'English - AD is in everyday terms unavailable',
        'English - AD is in practical terms unavailable',
        'English - AD is in real terms unavailable',
        'English - AD is in concrete terms unavailable',
        'English - AD is in absolute terms unavailable',
        'English - AD is in relative terms unavailable',
        'English - AD is in general terms unavailable',
        'English - AD is in broad terms unavailable',
        'English - AD is in specific terms unavailable',
        'English - deskripsi audio omong-omong tidak tersedia',
        'English - deskripsi audio ngomong-ngomong tidak tersedia',
        'English - deskripsi audio sebagai catatan tidak tersedia',
        'English - deskripsi audio sekadar info tidak tersedia',
        'English - deskripsi audio sekadar informasi tidak tersedia',
        'English - deskripsi audio untuk diketahui tidak tersedia',
        'English - deskripsi audio perlu diketahui tidak tersedia',
        'English - deskripsi audio sebagai informasi tidak tersedia',
        'English - deskripsi audio catatan saja tidak tersedia',
        'English - deskripsi audio sambil lalu tidak tersedia',
        'English - deskripsi audio sekilas info tidak tersedia',
        'English - deskripsi audio menengok ke belakang tidak tersedia',
        'English - deskripsi audio setelah dipikir-pikir tidak tersedia',
        'English - deskripsi audio kalau dipikir-pikir tidak tersedia',
        'English - deskripsi audio ujung-ujungnya tidak tersedia',
        'English - deskripsi audio singkat cerita tidak tersedia',
        'English - deskripsi audio seperti yang diharapkan tidak tersedia',
        'English - deskripsi audio seperti yang diperkirakan tidak tersedia',
        'English - deskripsi audio seperti yang direncanakan tidak tersedia',
        'English - deskripsi audio seperti yang dijadwalkan tidak tersedia',
        'English - deskripsi audio seperti yang disepakati tidak tersedia',
        'English - deskripsi audio seperti yang disebutkan tidak tersedia',
        'English - deskripsi audio seperti yang dicatat tidak tersedia',
        'English - deskripsi audio seperti yang dinyatakan tidak tersedia',
        'English - deskripsi audio seperti yang dibahas tidak tersedia',
        'English - deskripsi audio seperti yang dijanjikan tidak tersedia',
        'English - deskripsi audio seperti yang diketahui tidak tersedia',
        'English - deskripsi audio dalam istilah sederhana tidak tersedia',
        'English - deskripsi audio secara sederhana tidak tersedia',
        'English - deskripsi audio dalam praktik nyata tidak tersedia',
        'English - deskripsi audio yang jelas tidak tersedia',
        'English - deskripsi audio jelasnya tidak tersedia',
        'English - deskripsi audio pada intinya tidak tersedia',
        'English - deskripsi audio inti ceritanya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is by the way unavailable',
        'AD is by the way available',
        'AD as expected available',
        '[AD] (commentary in hindsight removed)',
        'Deskripsi audio omong-omong tersedia',
        'AD is in plain terms available',
        'AD is as mentioned available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is by the way unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in my opinion unavailable',
        'English - deskripsi audio menurut saya tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
