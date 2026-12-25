import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus230 pin: means/state phrase
// absence (by hand, on duty, in
// danger unavailable; secara manual,
// dalam bahaya, sedang bertugas tidak
// tersedia) is still the main track
// saying described audio is not
// there, so it must not be labelled
// AD, or label/pick/restore can swap
// it with a real AD track. Residual
// of siklus229. A real AD title whose
// absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus230 means/state phrase absence is not described audio', () {
    test('by hand/secara manual stay not AD', () {
      for (final t in [
        'English - AD is by hand unavailable',
        'English - AD is by heart unavailable',
        'English - AD is by memory unavailable',
        'English - AD is by rote unavailable',
        'English - AD is by mistake unavailable',
        'English - AD is by choice unavailable',
        'English - AD is by force unavailable',
        'English - AD is under pressure unavailable',
        'English - AD is at risk unavailable',
        'English - AD is in danger unavailable',
        'English - AD is in trouble unavailable',
        'English - AD is in debt unavailable',
        'English - AD is at war unavailable',
        'English - AD is at peace unavailable',
        'English - AD is in power unavailable',
        'English - AD is in office unavailable',
        'English - AD is on duty unavailable',
        'English - AD is on guard unavailable',
        'English - AD is at work unavailable',
        'English - AD is at home unavailable',
        'English - AD is by law unavailable',
        'English - AD is by name unavailable',
        'English - AD is by sight unavailable',
        'English - AD is by ear unavailable',
        'English - deskripsi audio secara manual tidak tersedia',
        'English - deskripsi audio dengan hafalan tidak tersedia',
        'English - deskripsi audio tanpa sengaja tidak tersedia',
        'English - deskripsi audio karena kekhilafan tidak tersedia',
        'English - deskripsi audio atas pilihan sendiri tidak tersedia',
        'English - deskripsi audio dengan paksaan tidak tersedia',
        'English - deskripsi audio di bawah tekanan tidak tersedia',
        'English - deskripsi audio dalam bahaya tidak tersedia',
        'English - deskripsi audio dalam kesulitan tidak tersedia',
        'English - deskripsi audio dalam utang tidak tersedia',
        'English - deskripsi audio sedang berperang tidak tersedia',
        'English - deskripsi audio dalam perdamaian tidak tersedia',
        'English - deskripsi audio sedang berkuasa tidak tersedia',
        'English - deskripsi audio sedang menjabat tidak tersedia',
        'English - deskripsi audio sedang bertugas tidak tersedia',
        'English - deskripsi audio di luar tugas tidak tersedia',
        'English - deskripsi audio di tempat kerja tidak tersedia',
        'English - deskripsi audio di rumah saja tidak tersedia',
        'English - deskripsi audio menurut hukum tidak tersedia',
        'English - deskripsi audio dengan nama tidak tersedia',
        'English - deskripsi audio dari penglihatan tidak tersedia',
        'English - deskripsi audio dari pendengaran tidak tersedia',
        'English - deskripsi audio dengan mata kepala sendiri tidak tersedia',
        'English - deskripsi audio dengan telinga sendiri tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is by hand unavailable',
        'AD is by hand available',
        'AD on duty available',
        '[AD] (commentary in danger removed)',
        'Deskripsi audio secara manual tersedia',
        'AD is at home available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is by hand unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is with great care unavailable',
        'English - deskripsi audio dengan penuh hormat tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
