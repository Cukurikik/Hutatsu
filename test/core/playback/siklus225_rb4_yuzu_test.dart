import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus225 pin: exception/universality
// phrase absence (without exception, in
// every possible way, beyond any doubt,
// at every turn, without fail unavailable;
// tanpa kecuali, di mana-mana, di mana pun,
// untuk selama-lamanya, sampai akhir zaman
// tidak tersedia) is still the main track
// saying described audio is not there, so
// it must not be labelled AD, or
// label/pick/restore can swap it with a
// real AD track. Residual of siklus224.
// A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus225 exception phrase absence is not described audio', () {
    test('without exception/tanpa kecuali stay not AD', () {
      for (final t in [
        'English - AD is without exception unavailable',
        'English - AD is with no exceptions unavailable',
        'English - AD is in every possible way unavailable',
        'English - AD is in every conceivable way unavailable',
        'English - AD is beyond any doubt unavailable',
        'English - AD is beyond all doubt unavailable',
        'English - AD is beyond a shadow of a doubt unavailable',
        'English - AD is at every turn unavailable',
        'English - AD is on every occasion unavailable',
        'English - AD is without fail unavailable',
        'English - AD is for all time unavailable',
        'English - AD is in perpetuity unavailable',
        'English - AD is until the end of time unavailable',
        'English - AD is till the end of time unavailable',
        'English - AD is forever and ever unavailable',
        'English - AD is now and forever unavailable',
        'English - AD is in every corner unavailable',
        'English - AD is everywhere unavailable',
        'English - AD is anywhere unavailable',
        'English - AD is under all circumstances unavailable',
        'English - AD is in every possible sense unavailable',
        'English - AD is in every conceivable sense unavailable',
        'English - AD is without any exception unavailable',
        'English - AD is without a single exception unavailable',
        'English - deskripsi audio tanpa kecuali tidak tersedia',
        'English - deskripsi audio tanpa pengecualian tidak tersedia',
        'English - deskripsi audio dalam segala kemungkinan tidak tersedia',
        'English - deskripsi audio di segala tempat tidak tersedia',
        'English - deskripsi audio di mana-mana tidak tersedia',
        'English - deskripsi audio di mana pun tidak tersedia',
        'English - deskripsi audio ke mana pun tidak tersedia',
        'English - deskripsi audio untuk selama-lamanya tidak tersedia',
        'English - deskripsi audio sampai akhir zaman tidak tersedia',
        'English - deskripsi audio hingga akhir zaman tidak tersedia',
        'English - deskripsi audio sampai akhir waktu tidak tersedia',
        'English - deskripsi audio dalam setiap kesempatan tidak tersedia',
        'English - deskripsi audio pada setiap kesempatan tidak tersedia',
        'English - deskripsi audio di setiap tempat tidak tersedia',
        'English - deskripsi audio dalam setiap tempat tidak tersedia',
        'English - deskripsi audio tanpa gagal tidak tersedia',
        'English - deskripsi audio di segala penjuru tidak tersedia',
        'English - deskripsi audio dalam segala penjuru tidak tersedia',
        'English - deskripsi audio ke segala penjuru tidak tersedia',
        'English - deskripsi audio di seluruh tempat tidak tersedia',
        'English - deskripsi audio dalam seluruh keadaan tidak tersedia',
        'English - deskripsi audio pada seluruh keadaan tidak tersedia',
        'English - deskripsi audio tanpa kecuali satu pun tidak tersedia',
        'English - deskripsi audio tanpa satu pengecualian pun tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is without exception unavailable',
        'AD is without exception available',
        'AD beyond any doubt available',
        '[AD] (commentary everywhere removed)',
        'Deskripsi audio tanpa kecuali tersedia',
        'AD is forever and ever available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is without exception unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in no uncertain terms unavailable',
        'English - deskripsi audio sedikit pun tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
