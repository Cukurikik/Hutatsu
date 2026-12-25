import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus241 pin: finance phrase
// absence (at the bank, during
// payment unavailable; di bank,
// selama pembayaran tidak
// tersedia) is still the main
// track saying described audio
// is not there, so it must not
// be labelled AD, or label/pick/
// restore can swap it with a
// real AD track. Residual of
// siklus240. A real AD title
// whose absence wording belongs
// to commentary stays AD, and
// the CHARACTERISTICS
// declaration stays
// authoritative.
void main() {
  group('siklus241 finance phrase absence is not described audio', () {
    test('at the bank/selama pembayaran stay not AD', () {
      for (final t in [
        'English - AD is at the bank unavailable',
        'English - AD is at the atm unavailable',
        'English - AD is with cash unavailable',
        'English - AD is by credit card unavailable',
        'English - AD is by debit card unavailable',
        'English - AD is during payment unavailable',
        'English - AD is after checkout unavailable',
        'English - AD is before payday unavailable',
        'English - AD is after payday unavailable',
        'English - AD is with a mortgage unavailable',
        'English - AD is on a budget unavailable',
        'English - AD is at the cashier unavailable',
        'English - AD is with a loan unavailable',
        'English - AD is during the sale unavailable',
        'English - AD is after the refund unavailable',
        'English - AD is before the purchase unavailable',
        'English - AD is in the wallet unavailable',
        'English - AD is with a discount unavailable',
        'English - AD is during billing unavailable',
        'English - AD is after the invoice unavailable',
        'English - AD is with savings unavailable',
        'English - AD is during the auction unavailable',
        'English - AD is at the auction unavailable',
        'English - AD is before the payment unavailable',
        'English - deskripsi audio di bank tidak tersedia',
        'English - deskripsi audio di atm tidak tersedia',
        'English - deskripsi audio dengan uang tunai tidak tersedia',
        'English - deskripsi audio dengan kartu kredit tidak tersedia',
        'English - deskripsi audio dengan kartu debit tidak tersedia',
        'English - deskripsi audio selama pembayaran tidak tersedia',
        'English - deskripsi audio setelah pembayaran tidak tersedia',
        'English - deskripsi audio sebelum gajian tidak tersedia',
        'English - deskripsi audio setelah gajian tidak tersedia',
        'English - deskripsi audio dengan hipotek tidak tersedia',
        'English - deskripsi audio dengan anggaran tidak tersedia',
        'English - deskripsi audio di kasir tidak tersedia',
        'English - deskripsi audio dengan pinjaman tidak tersedia',
        'English - deskripsi audio selama obral tidak tersedia',
        'English - deskripsi audio setelah pengembalian dana tidak tersedia',
        'English - deskripsi audio sebelum pembelian tidak tersedia',
        'English - deskripsi audio di dompet tidak tersedia',
        'English - deskripsi audio dengan diskon tidak tersedia',
        'English - deskripsi audio selama penagihan tidak tersedia',
        'English - deskripsi audio setelah faktur tidak tersedia',
        'English - deskripsi audio dengan tabungan tidak tersedia',
        'English - deskripsi audio selama lelang tidak tersedia',
        'English - deskripsi audio di pelelangan tidak tersedia',
        'English - deskripsi audio sebelum pembayaran tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is at the bank unavailable',
        'AD is at the bank available',
        'AD during payment available',
        '[AD] (commentary at the cashier removed)',
        'Deskripsi audio di bank tersedia',
        'AD is after checkout available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is at the bank unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at the doctor unavailable',
        'English - deskripsi audio selama pemulihan tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
