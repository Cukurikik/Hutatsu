import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus221 pin: sudden/immediate phrase
// absence (suddenly, out of the blue, right
// away unavailable; tiba-tiba, mendadak,
// seketika tidak tersedia) is still the main
// track saying described audio is not there,
// so it must not be labelled AD, or label/
// pick/restore can swap it with a real AD
// track. Residual of siklus220. A real AD
// title whose absence wording belongs to
// commentary stays AD, and the
// CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus221 sudden phrase absence is not described audio', () {
    test('suddenly/tiba-tiba stay not AD', () {
      for (final t in [
        'English - AD is suddenly unavailable',
        'English - AD is unexpectedly unavailable',
        'English - AD is all of a sudden unavailable',
        'English - AD is out of the blue unavailable',
        'English - AD is out of nowhere unavailable',
        'English - AD is from nowhere unavailable',
        'English - AD is by chance unavailable',
        'English - AD is by accident unavailable',
        'English - AD is as luck would have it unavailable',
        'English - AD is as fate would have it unavailable',
        'English - AD is at the last minute unavailable',
        'English - AD is at the eleventh hour unavailable',
        'English - AD is in the nick of time unavailable',
        'English - AD is at short notice unavailable',
        'English - AD is on short notice unavailable',
        'English - AD is without warning unavailable',
        'English - AD is without notice unavailable',
        'English - AD is in a flash unavailable',
        'English - AD is in no time unavailable',
        'English - AD is right away unavailable',
        'English - AD is straight away unavailable',
        'English - AD is at once unavailable',
        'English - AD is once and for all unavailable',
        'English - AD is once in a blue moon unavailable',
        'English - AD is in a heartbeat unavailable',
        'English - AD is in the blink of an eye unavailable',
        'English - AD is before long unavailable',
        'English - AD is any moment now unavailable',
        'English - AD is any day now unavailable',
        'English - AD is one of these days unavailable',
        'English - AD is in due season unavailable',
        'English - AD is at a moment notice unavailable',
        'English - AD is with little warning unavailable',
        'English - AD is with no warning unavailable',
        'English - AD is for no reason unavailable',
        'English - AD is for some reason unavailable',
        'English - AD is for whatever reason unavailable',
        'English - AD is in a hurry unavailable',
        'English - AD is in haste unavailable',
        'English - AD is in a rush unavailable',
        'English - AD is on the spur of the moment unavailable',
        'English - AD is at a stroke unavailable',
        'English - AD is in one go unavailable',
        'English - AD is at one go unavailable',
        'English - AD is in a single stroke unavailable',
        'English - deskripsi audio tiba-tiba tidak tersedia',
        'English - deskripsi audio mendadak tidak tersedia',
        'English - deskripsi audio sekonyong-konyong tidak tersedia',
        'English - deskripsi audio tanpa diduga tidak tersedia',
        'English - deskripsi audio di luar dugaan tidak tersedia',
        'English - deskripsi audio tak terduga tidak tersedia',
        'English - deskripsi audio tidak terduga tidak tersedia',
        'English - deskripsi audio di saat terakhir tidak tersedia',
        'English - deskripsi audio pada menit terakhir tidak tersedia',
        'English - deskripsi audio tanpa peringatan tidak tersedia',
        'English - deskripsi audio tanpa pemberitahuan tidak tersedia',
        'English - deskripsi audio seketika tidak tersedia',
        'English - deskripsi audio segera tidak tersedia',
        'English - deskripsi audio langsung saja tidak tersedia',
        'English - deskripsi audio tanpa alasan tidak tersedia',
        'English - deskripsi audio entah mengapa tidak tersedia',
        'English - deskripsi audio entah kenapa tidak tersedia',
        'English - deskripsi audio tahu-tahu tidak tersedia',
        'English - deskripsi audio ujug-ujug tidak tersedia',
        'English - deskripsi audio mendadak sekali tidak tersedia',
        'English - deskripsi audio dalam sekejap mata tidak tersedia',
        'English - deskripsi audio secepat kilat tidak tersedia',
        'English - deskripsi audio secepatnya tidak tersedia',
        'English - deskripsi audio sesegera mungkin tidak tersedia',
        'English - deskripsi audio tanpa aba-aba tidak tersedia',
        'English - deskripsi audio tanpa tanda-tanda tidak tersedia',
        'English - deskripsi audio tanpa angin tanpa hujan tidak tersedia',
        'English - deskripsi audio di luar rencana tidak tersedia',
        'English - deskripsi audio tanpa rencana tidak tersedia',
        'English - deskripsi audio tidak direncanakan tidak tersedia',
        'English - deskripsi audio di luar perkiraan tidak tersedia',
        'English - deskripsi audio tidak disangka tidak tersedia',
        'English - deskripsi audio tak disangka tidak tersedia',
        'English - deskripsi audio di luar sangkaan tidak tersedia',
        'English - deskripsi audio sekali jadi tidak tersedia',
        'English - deskripsi audio sekali jalan tidak tersedia',
        'English - deskripsi audio dalam sekali jalan tidak tersedia',
        'English - deskripsi audio pada akhirnya nanti tidak tersedia',
        'English - deskripsi audio sebentar lagi tidak tersedia',
        'English - deskripsi audio tidak lama lagi tidak tersedia',
        'English - deskripsi audio dalam waktu yang tidak lama tidak tersedia',
        'English - deskripsi audio suatu hari nanti tidak tersedia',
        'English - deskripsi audio kelak tidak tersedia',
        'English - deskripsi audio nanti-nanti tidak tersedia',
        'English - deskripsi audio pada waktunya nanti tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is suddenly unavailable',
        'AD is suddenly available',
        'AD right away available',
        '[AD] (commentary out of the blue removed)',
        'Deskripsi audio tiba-tiba tersedia',
        'AD is by chance available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is suddenly unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is at first glance unavailable',
        'English - deskripsi audio sejak awal tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
