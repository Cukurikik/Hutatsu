import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus228 pin: position/status phrase
// absence (on the horizon, in the
// pipeline, in the works, in store
// unavailable; dalam perjalanan,
// dalam proses, dalam pengerjaan,
// dalam jangkauan tidak tersedia) is
// still the main track saying described
// audio is not there, so it must not
// be labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus227. A real AD
// title whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus228 position phrase absence is not described audio', () {
    test('on the horizon/dalam proses stay not AD', () {
      for (final t in [
        'English - AD is on the horizon unavailable',
        'English - AD is in the pipeline unavailable',
        'English - AD is in the works unavailable',
        'English - AD is in store unavailable',
        'English - AD is at hand unavailable',
        'English - AD is on hand unavailable',
        'English - AD is in sight unavailable',
        'English - AD is out of sight unavailable',
        'English - AD is within reach unavailable',
        'English - AD is out of reach unavailable',
        'English - AD is in place unavailable',
        'English - AD is out of place unavailable',
        'English - AD is out of order unavailable',
        'English - AD is in line unavailable',
        'English - AD is out of line unavailable',
        'English - AD is at large unavailable',
        'English - AD is in force unavailable',
        'English - AD is on hold unavailable',
        'English - AD is on standby unavailable',
        'English - AD is at ease unavailable',
        'English - AD is in the air unavailable',
        'English - AD is on the way unavailable',
        'English - AD is in transit unavailable',
        'English - AD is under way unavailable',
        'English - deskripsi audio dalam perjalanan tidak tersedia',
        'English - deskripsi audio dalam proses tidak tersedia',
        'English - deskripsi audio dalam pengerjaan tidak tersedia',
        'English - deskripsi audio dalam jangkauan tidak tersedia',
        'English - deskripsi audio di luar jangkauan tidak tersedia',
        'English - deskripsi audio di depan mata tidak tersedia',
        'English - deskripsi audio dalam genggaman tidak tersedia',
        'English - deskripsi audio di tangan tidak tersedia',
        'English - deskripsi audio dalam antrian tidak tersedia',
        'English - deskripsi audio dalam daftar tidak tersedia',
        'English - deskripsi audio pada tempatnya tidak tersedia',
        'English - deskripsi audio dalam barisan tidak tersedia',
        'English - deskripsi audio di luar barisan tidak tersedia',
        'English - deskripsi audio dalam kendali tidak tersedia',
        'English - deskripsi audio di luar kendali tidak tersedia',
        'English - deskripsi audio dalam pengawasan tidak tersedia',
        'English - deskripsi audio di bawah pengawasan tidak tersedia',
        'English - deskripsi audio dalam perawatan tidak tersedia',
        'English - deskripsi audio dalam perbaikan tidak tersedia',
        'English - deskripsi audio dalam peninjauan tidak tersedia',
        'English - deskripsi audio dalam pertimbangan tidak tersedia',
        'English - deskripsi audio dalam persiapan tidak tersedia',
        'English - deskripsi audio dalam perencanaan tidak tersedia',
        'English - deskripsi audio dalam pengembangan tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is on the horizon unavailable',
        'AD is on the horizon available',
        'AD in the pipeline available',
        '[AD] (commentary in the works removed)',
        'Deskripsi audio dalam proses tersedia',
        'AD is within reach available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is on the horizon unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is step by step unavailable',
        'English - deskripsi audio sedikit demi sedikit tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
