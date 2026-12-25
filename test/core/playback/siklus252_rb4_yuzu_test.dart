import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus252 pin: fishing
// phrase absence (during
// fishing, before casting
// unavailable; selama
// memancing, sebelum melempar
// kail tidak tersedia) is
// still the main track saying
// described audio is not
// there, so it must not be
// labelled AD, or
// label/pick/restore can swap
// it with a real AD track.
// Residual of siklus251. A real
// AD title whose absence wording
// belongs to commentary stays AD,
// and the CHARACTERISTICS
// declaration stays authoritative.
void main() {
  group('siklus252 fishing phrase absence is not described audio', () {
    test('during fishing/selama memancing stay not AD', () {
      for (final t in [
        'English - AD is during fishing unavailable',
        'English - AD is before casting unavailable',
        'English - AD is after casting unavailable',
        'English - AD is with a fishing rod unavailable',
        'English - AD is during reeling unavailable',
        'English - AD is before baiting unavailable',
        'English - AD is after baiting unavailable',
        'English - AD is with a hook unavailable',
        'English - AD is during trolling unavailable',
        'English - AD is before netting unavailable',
        'English - AD is after netting unavailable',
        'English - AD is with a net unavailable',
        'English - AD is during fly fishing unavailable',
        'English - AD is before wading unavailable',
        'English - AD is after wading unavailable',
        'English - AD is with waders unavailable',
        'English - AD is during ice fishing unavailable',
        'English - AD is before drilling unavailable',
        'English - AD is after drilling unavailable',
        'English - AD is with an auger unavailable',
        'English - AD is during spearfishing unavailable',
        'English - AD is before diving unavailable',
        'English - AD is after diving unavailable',
        'English - AD is with a spear unavailable',
        'English - deskripsi audio selama memancing tidak tersedia',
        'English - deskripsi audio sebelum melempar kail tidak tersedia',
        'English - deskripsi audio setelah melempar kail tidak tersedia',
        'English - deskripsi audio dengan joran tidak tersedia',
        'English - deskripsi audio selama menggulung senar tidak tersedia',
        'English - deskripsi audio sebelum memasang umpan tidak tersedia',
        'English - deskripsi audio setelah memasang umpan tidak tersedia',
        'English - deskripsi audio dengan mata kail tidak tersedia',
        'English - deskripsi audio selama menarik umpan tidak tersedia',
        'English - deskripsi audio sebelum menjaring tidak tersedia',
        'English - deskripsi audio setelah menjaring tidak tersedia',
        'English - deskripsi audio dengan jaring tidak tersedia',
        'English - deskripsi audio selama memancing lalat tidak tersedia',
        'English - deskripsi audio sebelum mengarungi sungai tidak tersedia',
        'English - deskripsi audio setelah mengarungi sungai tidak tersedia',
        'English - deskripsi audio dengan sepatu bot air tidak tersedia',
        'English - deskripsi audio selama memancing es tidak tersedia',
        'English - deskripsi audio sebelum mengebor es tidak tersedia',
        'English - deskripsi audio setelah mengebor es tidak tersedia',
        'English - deskripsi audio dengan bor es tidak tersedia',
        'English - deskripsi audio selama menombak ikan tidak tersedia',
        'English - deskripsi audio sebelum menyelam tidak tersedia',
        'English - deskripsi audio setelah menyelam tidak tersedia',
        'English - deskripsi audio dengan tombak tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is during fishing unavailable',
        'AD is during fishing available',
        'AD before casting available',
        '[AD] (commentary selama memancing removed)',
        'Deskripsi audio selama memancing tersedia',
        'AD is after casting available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during fishing unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during gardening unavailable',
        'English - deskripsi audio selama berkebun tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
