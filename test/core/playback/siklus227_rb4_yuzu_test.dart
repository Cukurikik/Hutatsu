import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus227 pin: manner/gradual phrase
// absence (step by step, little by
// little, one by one, side by side,
// in plain english unavailable;
// sedikit demi sedikit, selangkah demi
// selangkah, satu per satu,
// berdampingan tidak tersedia) is
// still the main track saying described
// audio is not there, so it must not
// be labelled AD, or label/pick/restore
// can swap it with a real AD track.
// Residual of siklus226. A real AD
// title whose absence wording belongs
// to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus227 manner phrase absence is not described audio', () {
    test('step by step/sedikit demi sedikit stay not AD', () {
      for (final t in [
        'English - AD is in plain english unavailable',
        'English - AD is in plain language unavailable',
        'English - AD is in ordinary language unavailable',
        'English - AD is in everyday language unavailable',
        'English - AD is word for word unavailable',
        'English - AD is step by step unavailable',
        'English - AD is little by little unavailable',
        'English - AD is bit by bit unavailable',
        'English - AD is one by one unavailable',
        'English - AD is side by side unavailable',
        'English - AD is face to face unavailable',
        'English - AD is hand in hand unavailable',
        'English - AD is back to back unavailable',
        'English - AD is day by day unavailable',
        'English - AD is year by year unavailable',
        'English - AD is piece by piece unavailable',
        'English - AD is inch by inch unavailable',
        'English - AD is line by line unavailable',
        'English - AD is page by page unavailable',
        'English - AD is brick by brick unavailable',
        'English - AD is layer by layer unavailable',
        'English - AD is drop by drop unavailable',
        'English - AD is grain by grain unavailable',
        'English - AD is hour by hour unavailable',
        'English - deskripsi audio sedikit demi sedikit tidak tersedia',
        'English - deskripsi audio selangkah demi selangkah tidak tersedia',
        'English - deskripsi audio satu per satu tidak tersedia',
        'English - deskripsi audio berdampingan tidak tersedia',
        'English - deskripsi audio bertatap muka tidak tersedia',
        'English - deskripsi audio bergandengan tangan tidak tersedia',
        'English - deskripsi audio punggung-punggungan tidak tersedia',
        'English - deskripsi audio hari demi hari tidak tersedia',
        'English - deskripsi audio tahun demi tahun tidak tersedia',
        'English - deskripsi audio sepotong demi sepotong tidak tersedia',
        'English - deskripsi audio setahap demi setahap tidak tersedia',
        'English - deskripsi audio berangsur-angsur tidak tersedia',
        'English - deskripsi audio perlahan-lahan tidak tersedia',
        'English - deskripsi audio perlahan tapi pasti tidak tersedia',
        'English - deskripsi audio kata demi kata tidak tersedia',
        'English - deskripsi audio baris demi baris tidak tersedia',
        'English - deskripsi audio halaman demi halaman tidak tersedia',
        'English - deskripsi audio bata demi bata tidak tersedia',
        'English - deskripsi audio lapis demi lapis tidak tersedia',
        'English - deskripsi audio tetes demi tetes tidak tersedia',
        'English - deskripsi audio butir demi butir tidak tersedia',
        'English - deskripsi audio jam demi jam tidak tersedia',
        'English - deskripsi audio menit demi menit tidak tersedia',
        'English - deskripsi audio dalam bahasa sederhana tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is step by step unavailable',
        'AD is step by step available',
        'AD little by little available',
        '[AD] (commentary one by one removed)',
        'Deskripsi audio sedikit demi sedikit tersedia',
        'AD is side by side available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is step by step unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is no matter what unavailable',
        'English - deskripsi audio dengan segala cara tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
