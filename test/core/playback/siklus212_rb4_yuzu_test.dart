import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus212 pin: in-all / at-any / under-circumstances
// phrase absence (in all likelihood, at all times,
// in any way, under no circumstances unavailable;
// dalam segala hal, dalam kondisi apa pun,
// bagaimanapun caranya tidak tersedia) is still the
// main track saying described audio is not there, so
// it must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of
// siklus211. A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus212 in-all phrase absence is not described audio', () {
    test('in all likelihood/at all times/dalam segala hal stay not AD', () {
      for (final t in [
        'English - AD is in all likelihood unavailable',
        'English - AD is in all probability unavailable',
        'English - AD is in all honesty unavailable',
        'English - AD is in all fairness unavailable',
        'English - AD is in all seriousness unavailable',
        'English - AD is in all sincerity unavailable',
        'English - AD is in all candor unavailable',
        'English - AD is in all respects unavailable',
        'English - AD is in all aspects unavailable',
        'English - AD is in all cases unavailable',
        'English - AD is in all circumstances unavailable',
        'English - AD is at all times unavailable',
        'English - AD is at any time unavailable',
        'English - AD is at any point unavailable',
        'English - AD is at any cost unavailable',
        'English - AD is at all costs unavailable',
        'English - AD is in any way unavailable',
        'English - AD is in any sense unavailable',
        'English - AD is in any respect unavailable',
        'English - AD is in no way unavailable',
        'English - AD is in no sense unavailable',
        'English - AD is in no case unavailable',
        'English - AD is under no circumstances unavailable',
        'English - AD is under any circumstances unavailable',
        'English - AD is under the circumstances unavailable',
        'English - AD is under normal circumstances unavailable',
        'English - AD is in such cases unavailable',
        'English - AD is in that event unavailable',
        'English - AD is in either case unavailable',
        'English - AD is in neither case unavailable',
        'English - AD is in both cases unavailable',
        'English - AD is in each case unavailable',
        'English - AD is in every case unavailable',
        'English - AD is in this respect unavailable',
        'English - AD is in that respect unavailable',
        'English - AD is in some respects unavailable',
        'English - AD is in many respects unavailable',
        'English - AD is in most respects unavailable',
        'English - AD is in other respects unavailable',
        'English - AD is in a sense unavailable',
        'English - AD is in a way unavailable',
        'English - AD is in some way unavailable',
        'English - AD is in some sense unavailable',
        'English - AD is in a similar way unavailable',
        'English - AD is in a different way unavailable',
        'English - AD is in another way unavailable',
        'English - AD is in every way unavailable',
        'English - AD is in many ways unavailable',
        'English - AD is in most ways unavailable',
        'English - AD is in some ways unavailable',
        'English - AD is in other ways unavailable',
        'English - deskripsi audio dalam segala hal tidak tersedia',
        'English - deskripsi audio dalam segala keadaan tidak tersedia',
        'English - deskripsi audio dalam kondisi apa pun tidak tersedia',
        'English - deskripsi audio dalam situasi apa pun tidak tersedia',
        'English - deskripsi audio dalam hal apa pun tidak tersedia',
        'English - deskripsi audio bagaimanapun caranya tidak tersedia',
        'English - deskripsi audio dalam pengertian tertentu tidak tersedia',
        'English - deskripsi audio dalam beberapa hal tidak tersedia',
        'English - deskripsi audio dalam banyak hal tidak tersedia',
        'English - deskripsi audio dalam sebagian hal tidak tersedia',
        'English - deskripsi audio dalam hal lain tidak tersedia',
        'English - deskripsi audio dalam setiap kasus tidak tersedia',
        'English - deskripsi audio dalam semua kasus tidak tersedia',
        'English - deskripsi audio dalam keadaan apa pun juga tidak tersedia',
        'English - deskripsi audio pada kondisi apa pun tidak tersedia',
        'English - deskripsi audio dalam situasi tersebut tidak tersedia',
        'English - deskripsi audio dalam kondisi tersebut tidak tersedia',
        'English - deskripsi audio dalam hal tersebut tidak tersedia',
        'English - deskripsi audio dalam beberapa segi tidak tersedia',
        'English - deskripsi audio dalam banyak segi tidak tersedia',
        'English - deskripsi audio dalam segi lain tidak tersedia',
        'English - deskripsi audio dalam arti tertentu tidak tersedia',
        'English - deskripsi audio dengan cara lain tidak tersedia',
        'English - deskripsi audio dengan cara yang sama tidak tersedia',
        'English - deskripsi audio dengan cara yang berbeda tidak tersedia',
        'English - deskripsi audio dalam segala segi tidak tersedia',
        'English - deskripsi audio dalam segala cara tidak tersedia',
        'English - deskripsi audio pada segala waktu tidak tersedia',
        'English - deskripsi audio setiap saat tidak tersedia',
        'English - deskripsi audio kapan pun tidak tersedia',
        'English - deskripsi audio kapan saja tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in all likelihood unavailable',
        'AD is in all likelihood available',
        'AD in all likelihood available',
        '[AD] (commentary under no circumstances removed)',
        'Deskripsi audio dalam segala hal tersedia',
        'AD is at all times available',
        'AD is in any way available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in all likelihood unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is constantly unavailable',
        'English - deskripsi audio terus-menerus tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
