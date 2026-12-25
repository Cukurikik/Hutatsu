import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus222 pin: probability/modal phrase
// absence (probably, most likely, chances
// are unavailable; kemungkinan besar,
// barangkali, mungkin saja tidak tersedia)
// is still the main track saying described
// audio is not there, so it must not be
// labelled AD, or label/pick/restore can
// swap it with a real AD track. Residual
// of siklus221. A real AD title whose
// absence wording belongs to commentary
// stays AD, and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus222 probability phrase absence is not described audio', () {
    test('probably/kemungkinan besar stay not AD', () {
      for (final t in [
        'English - AD is more likely than not unavailable',
        'English - AD is nine times out of ten unavailable',
        'English - AD is in nine cases out of ten unavailable',
        'English - AD is almost certainly unavailable',
        'English - AD is nearly certainly unavailable',
        'English - AD is almost surely unavailable',
        'English - AD is highly likely unavailable',
        'English - AD is extremely likely unavailable',
        'English - AD is most likely unavailable',
        'English - AD is very likely unavailable',
        'English - AD is quite likely unavailable',
        'English - AD is rather likely unavailable',
        'English - AD is pretty likely unavailable',
        'English - AD is most probably unavailable',
        'English - AD is very probably unavailable',
        'English - AD is quite probably unavailable',
        'English - AD is chances are unavailable',
        'English - AD is odds are unavailable',
        'English - AD is ten to one unavailable',
        'English - AD is with any luck unavailable',
        'English - AD is if all goes well unavailable',
        'English - AD is all being well unavailable',
        'English - AD is by all appearances unavailable',
        'English - AD is to all appearances unavailable',
        'English - AD is on the evidence unavailable',
        'English - AD is as far as one can tell unavailable',
        'English - AD is as far as anyone can tell unavailable',
        'English - AD is judging by appearances unavailable',
        'English - AD is from what i can tell unavailable',
        'English - AD is from what we can tell unavailable',
        'English - AD is by the look of it unavailable',
        'English - AD is by the looks of it unavailable',
        'English - AD is from the look of it unavailable',
        'English - AD is conceivably unavailable',
        'English - AD is plausibly unavailable',
        'English - AD is probably unavailable',
        'English - AD is possibly unavailable',
        'English - AD is perhaps unavailable',
        'English - AD is maybe unavailable',
        'English - AD is likely unavailable',
        'English - AD is perchance unavailable',
        'English - AD is mayhap unavailable',
        'English - AD is with luck unavailable',
        'English - AD is in prospect unavailable',
        'English - AD is as likely as not unavailable',
        'English - deskripsi audio kemungkinan besar tidak tersedia',
        'English - deskripsi audio besar kemungkinan tidak tersedia',
        'English - deskripsi audio sangat mungkin tidak tersedia',
        'English - deskripsi audio hampir pasti tidak tersedia',
        'English - deskripsi audio nyaris pasti tidak tersedia',
        'English - deskripsi audio hampir tentu tidak tersedia',
        'English - deskripsi audio boleh jadi tidak tersedia',
        'English - deskripsi audio bisa jadi tidak tersedia',
        'English - deskripsi audio mungkin saja tidak tersedia',
        'English - deskripsi audio mungkin sekali tidak tersedia',
        'English - deskripsi audio mungkin benar tidak tersedia',
        'English - deskripsi audio barangkali saja tidak tersedia',
        'English - deskripsi audio barangkali tidak tersedia',
        'English - deskripsi audio kiranya tidak tersedia',
        'English - deskripsi audio agaknya tidak tersedia',
        'English - deskripsi audio rasanya tidak tersedia',
        'English - deskripsi audio dugaan saya tidak tersedia',
        'English - deskripsi audio menurut dugaan tidak tersedia',
        'English - deskripsi audio sepanjang dugaan tidak tersedia',
        'English - deskripsi audio kalau tidak salah tidak tersedia',
        'English - deskripsi audio jika tidak salah tidak tersedia',
        'English - deskripsi audio kalau tak salah tidak tersedia',
        'English - deskripsi audio bila tidak salah tidak tersedia',
        'English - deskripsi audio seingat saya tidak tersedia',
        'English - deskripsi audio sepanjang ingatan saya tidak tersedia',
        'English - deskripsi audio menurut perkiraan saya tidak tersedia',
        'English - deskripsi audio sejauh perkiraan saya tidak tersedia',
        'English - deskripsi audio yang saya tahu tidak tersedia',
        'English - deskripsi audio yang kami tahu tidak tersedia',
        'English - deskripsi audio dari yang terlihat tidak tersedia',
        'English - deskripsi audio dari kelihatannya tidak tersedia',
        'English - deskripsi audio kelihatannya tidak tersedia',
        'English - deskripsi audio nampaknya tidak tersedia',
        'English - deskripsi audio rasa-rasanya tidak tersedia',
        'English - deskripsi audio mudah-mudahan tidak tersedia',
        'English - deskripsi audio semoga saja tidak tersedia',
        'English - deskripsi audio harap-harap tidak tersedia',
        'English - deskripsi audio kalau beruntung tidak tersedia',
        'English - deskripsi audio jika beruntung tidak tersedia',
        'English - deskripsi audio bila beruntung tidak tersedia',
        'English - deskripsi audio dengan sedikit keberuntungan tidak tersedia',
        'English - deskripsi audio untung-untungan tidak tersedia',
        'English - deskripsi audio siapa tahu tidak tersedia',
        'English - deskripsi audio boleh percaya boleh tidak tidak tersedia',
        'English - deskripsi audio sejauh dugaan saya tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is probably unavailable',
        'AD is probably available',
        'AD most likely available',
        '[AD] (commentary chances are removed)',
        'Deskripsi audio kemungkinan besar tersedia',
        'AD is maybe available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is probably unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is suddenly unavailable',
        'English - deskripsi audio tiba-tiba tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
