import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus198 pin: a main track stating described audio is not
// provided/offered or was removed/lost in Indonesian (tidak
// disediakan / tidak ditawarkan / dihapus / hilang), that there is
// no described audio (tidak ada ...), or that the AD track/version
// itself is missing/unavailable/removed/not included, must not be
// labelled AD, or label/pick/restore can swap it with a real AD
// track. Residual of siklus197. A real AD title whose absence
// wording belongs to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative over the negated title.
void main() {
  group('siklus198 long absence wording is not described audio', () {
    test('Indonesian absence and track/version absence stay not AD', () {
      for (final t in [
        'English - deskripsi audio tidak disediakan',
        'English (AD tidak disediakan)',
        'Deskripsi audio dihapus',
        'English (AD dihapus)',
        'English - deskripsi audio hilang',
        'English (AD hilang)',
        'Deskripsi audio tidak ditawarkan',
        'Tidak ada deskripsi audio',
        'English (tidak ada AD)',
        'English - audio description track missing',
        'English - AD track unavailable',
        'Audio description track is missing',
        'English - AD version removed',
        'English - audio description track not included',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary tidak disediakan',
        'Audio description, commentary dihapus',
        'AD provided',
        'English [AD]',
        'Deskripsi audio tersedia',
        'Audio description track',
        'English - AD track',
        'Tidak ada commentary [AD]',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - deskripsi audio hilang',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - audio description missing',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
