import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus213 pin: time-span / extent phrase absence
// (for the foreseeable future, in the long term,
// over time, at this time, to a great extent,
// all the time unavailable; sepanjang waktu,
// dalam waktu dekat, pada saat ini, selamanya
// tidak tersedia) is still the main track saying
// described audio is not there, so it must not be
// labelled AD, or label/pick/restore can swap it
// with a real AD track. Residual of siklus212.
// A real AD title whose absence wording belongs
// to commentary stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus213 time-span phrase absence is not described audio', () {
    test('foreseeable future/long term/sepanjang waktu stay not AD', () {
      for (final t in [
        'English - AD is for the foreseeable future unavailable',
        'English - AD is in the near future unavailable',
        'English - AD is in the long term unavailable',
        'English - AD is in the short term unavailable',
        'English - AD is over time unavailable',
        'English - AD is in due course unavailable',
        'English - AD is in due time unavailable',
        'English - AD is at this time unavailable',
        'English - AD is at that time unavailable',
        'English - AD is at the time unavailable',
        'English - AD is at one time unavailable',
        'English - AD is at some point unavailable',
        'English - AD is at this juncture unavailable',
        'English - AD is in the interim unavailable',
        'English - AD is for the moment unavailable',
        'English - AD is for the present unavailable',
        'English - AD is for a while unavailable',
        'English - AD is for some time unavailable',
        'English - AD is for a long time unavailable',
        'English - AD is for a short time unavailable',
        'English - AD is to a great extent unavailable',
        'English - AD is to a large extent unavailable',
        'English - AD is to some extent unavailable',
        'English - AD is to a certain extent unavailable',
        'English - AD is to a degree unavailable',
        'English - AD is to a point unavailable',
        'English - AD is in large part unavailable',
        'English - AD is in great part unavailable',
        'English - AD is in small part unavailable',
        'English - AD is at length unavailable',
        'English - AD is in depth unavailable',
        'English - AD is in detail unavailable',
        'English - AD is for a period unavailable',
        'English - AD is for a spell unavailable',
        'English - AD is for the duration unavailable',
        'English - AD is throughout the day unavailable',
        'English - AD is all day unavailable',
        'English - AD is all night unavailable',
        'English - AD is all the time unavailable',
        'English - AD is the whole time unavailable',
        'English - AD is the entire time unavailable',
        'English - AD is day and night unavailable',
        'English - AD is night and day unavailable',
        'English - AD is around the clock unavailable',
        'English - AD is round the clock unavailable',
        'English - deskripsi audio untuk waktu yang lama tidak tersedia',
        'English - deskripsi audio dalam waktu dekat tidak tersedia',
        'English - deskripsi audio seiring waktu tidak tersedia',
        'English - deskripsi audio dari waktu ke waktu tidak tersedia',
        'English - deskripsi audio pada saat ini tidak tersedia',
        'English - deskripsi audio pada waktu itu tidak tersedia',
        'English - deskripsi audio pada masanya tidak tersedia',
        'English - deskripsi audio untuk sementara waktu tidak tersedia',
        'English - deskripsi audio dalam waktu singkat tidak tersedia',
        'English - deskripsi audio dalam sekejap tidak tersedia',
        'English - deskripsi audio sepanjang waktu tidak tersedia',
        'English - deskripsi audio sepanjang hari tidak tersedia',
        'English - deskripsi audio sepanjang masa tidak tersedia',
        'English - deskripsi audio selama-lamanya tidak tersedia',
        'English - deskripsi audio untuk selamanya tidak tersedia',
        'English - deskripsi audio selamanya tidak tersedia',
        'English - deskripsi audio seumur hidup tidak tersedia',
        'English - deskripsi audio sampai kapan pun tidak tersedia',
        'English - deskripsi audio hingga kapan pun tidak tersedia',
        'English - deskripsi audio sampai saat ini tidak tersedia',
        'English - deskripsi audio dalam jangka waktu lama tidak tersedia',
        'English - deskripsi audio dalam jangka waktu singkat tidak tersedia',
        'English - deskripsi audio untuk jangka panjang tidak tersedia',
        'English - deskripsi audio untuk jangka pendek tidak tersedia',
        'English - deskripsi audio dalam waktu lama tidak tersedia',
        'English - deskripsi audio dalam waktu yang lama tidak tersedia',
        'English - deskripsi audio sepanjang malam tidak tersedia',
        'English - deskripsi audio sepanjang tahun tidak tersedia',
        'English - deskripsi audio sepanjang hidup tidak tersedia',
        'English - deskripsi audio tiap hari tidak tersedia',
        'English - deskripsi audio setiap hari tidak tersedia',
        'English - deskripsi audio tiap malam tidak tersedia',
        'English - deskripsi audio setiap malam tidak tersedia',
        'English - deskripsi audio sehari penuh tidak tersedia',
        'English - deskripsi audio semalaman tidak tersedia',
        'English - deskripsi audio sepanjang musim tidak tersedia',
        'English - deskripsi audio pada kesempatan ini tidak tersedia',
        'English - deskripsi audio pada kesempatan itu tidak tersedia',
        'English - deskripsi audio dalam kesempatan ini tidak tersedia',
        'English - deskripsi audio di masa mendatang tidak tersedia',
        'English - deskripsi audio di masa depan tidak tersedia',
        'English - deskripsi audio di masa lalu tidak tersedia',
        'English - deskripsi audio pada masa kini tidak tersedia',
        'English - deskripsi audio pada masa mendatang tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is for the foreseeable future unavailable',
        'AD is for the foreseeable future available',
        'AD in the long term available',
        '[AD] (commentary all the time removed)',
        'Deskripsi audio sepanjang waktu tersedia',
        'AD is over time available',
        'AD is at this time available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is for the foreseeable future unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is in all likelihood unavailable',
        'English - deskripsi audio dalam segala hal tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
