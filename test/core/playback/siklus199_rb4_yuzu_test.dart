import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus199 pin: a main track stating described audio is not yet
// available (belum tersedia/belum ada), empty (kosong/empty),
// switched off (dimatikan/dinonaktifkan/turned off/switched off),
// unsupported (not supported/unsupported/tidak didukung), not
// found (not found/tidak ditemukan) or not working (tidak
// berfungsi/not working) must not be labelled AD, or
// label/pick/restore can swap it with a real AD track. Residual
// of siklus198. A real AD title whose absence wording belongs to
// commentary stays AD, and the CHARACTERISTICS declaration stays
// authoritative over the negated title.
void main() {
  group('siklus199 more absence wording is not described audio', () {
    test('not-yet/empty/off/unsupported/not-found stay not AD', () {
      for (final t in [
        'English - deskripsi audio belum tersedia',
        'English (AD belum tersedia)',
        'English - AD belum ada',
        'English - deskripsi audio kosong',
        'English (AD kosong)',
        'English - audio description empty',
        'English - deskripsi audio dimatikan',
        'English (AD dimatikan)',
        'English - deskripsi audio dinonaktifkan',
        'English - audio description turned off',
        'English - AD switched off',
        'English - AD turned off',
        'English - audio description not supported',
        'English - AD unsupported',
        'English - deskripsi audio tidak didukung',
        'English - audio description not found',
        'English - AD not found',
        'English - deskripsi audio tidak ditemukan',
        'English - deskripsi audio tidak berfungsi',
        'English - AD not working',
        'English - audio description track belum tersedia',
        'English - AD version dimatikan',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary belum tersedia',
        'Audio description, commentary dimatikan',
        'AD provided',
        'English [AD]',
        'Deskripsi audio tersedia',
        'Audio description track',
        'English - AD track',
        'Belum ada commentary [AD]',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - deskripsi audio belum tersedia',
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
