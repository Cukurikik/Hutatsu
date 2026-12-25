import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus224 pin: emphasis/extent phrase
// absence (in no uncertain terms, by any
// stretch, in any shape or form, in the
// slightest, by a long shot unavailable;
// dalam bentuk apa pun, sedikit pun,
// seujung kuku pun, berlimpah ruah,
// sepenuh-penuhnya tidak tersedia) is
// still the main track saying described
// audio is not there, so it must not be
// labelled AD, or label/pick/restore can
// swap it with a real AD track. Residual
// of siklus223. A real AD title whose
// absence wording belongs to commentary
// stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus224 emphasis phrase absence is not described audio', () {
    test('in no uncertain terms/sedikit pun stay not AD', () {
      for (final t in [
        'English - AD is in no uncertain terms unavailable',
        'English - AD is by any stretch of the imagination unavailable',
        'English - AD is by any stretch unavailable',
        'English - AD is by any means unavailable',
        'English - AD is in any shape or form unavailable',
        'English - AD is in any way shape or form unavailable',
        'English - AD is in the slightest unavailable',
        'English - AD is in the least unavailable',
        'English - AD is in the slightest degree unavailable',
        'English - AD is to the slightest degree unavailable',
        'English - AD is in any degree unavailable',
        'English - AD is to any degree unavailable',
        'English - AD is in the smallest degree unavailable',
        'English - AD is by a long shot unavailable',
        'English - AD is by a long way unavailable',
        'English - AD is by far and away unavailable',
        'English - AD is far and away unavailable',
        'English - AD is head and shoulders unavailable',
        'English - AD is in spades unavailable',
        'English - AD is in buckets unavailable',
        'English - AD is in droves unavailable',
        'English - AD is in abundance unavailable',
        'English - AD is in plenty unavailable',
        'English - AD is in profusion unavailable',
        'English - deskripsi audio dalam bentuk apa pun tidak tersedia',
        'English - deskripsi audio dengan cara apa saja tidak tersedia',
        'English - deskripsi audio dalam hal apa saja tidak tersedia',
        'English - deskripsi audio sedikit pun tidak tersedia',
        'English - deskripsi audio seujung kuku pun tidak tersedia',
        'English - deskripsi audio sehelai rambut pun tidak tersedia',
        'English - deskripsi audio dalam kadar apa pun tidak tersedia',
        'English - deskripsi audio dalam tingkatan apa pun tidak tersedia',
        'English - deskripsi audio dalam ukuran apa pun tidak tersedia',
        'English - deskripsi audio dalam jumlah apa pun tidak tersedia',
        'English - deskripsi audio berlimpah ruah tidak tersedia',
        'English - deskripsi audio melimpah ruah tidak tersedia',
        'English - deskripsi audio sebanyak-banyaknya tidak tersedia',
        'English - deskripsi audio sepenuh-penuhnya tidak tersedia',
        'English - deskripsi audio sekuat-kuatnya tidak tersedia',
        'English - deskripsi audio sekeras-kerasnya tidak tersedia',
        'English - deskripsi audio setegas-tegasnya tidak tersedia',
        'English - deskripsi audio sejelas-jelasnya tidak tersedia',
        'English - deskripsi audio seterang-terangnya tidak tersedia',
        'English - deskripsi audio senyata-nyatanya tidak tersedia',
        'English - deskripsi audio sebaik-baiknya tidak tersedia',
        'English - deskripsi audio seindah-indahnya tidak tersedia',
        'English - deskripsi audio secepat-cepatnya tidak tersedia',
        'English - deskripsi audio setulus-tulusnya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in no uncertain terms unavailable',
        'AD is in no uncertain terms available',
        'AD by a long shot available',
        '[AD] (commentary in the slightest removed)',
        'Deskripsi audio sedikit pun tersedia',
        'AD is far and away available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in no uncertain terms unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is more often than not unavailable',
        'English - deskripsi audio singkat kata tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
