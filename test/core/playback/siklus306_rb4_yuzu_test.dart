import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus306 pin: weightlifting
// phrase absence (during the
// weightlifting contest
// unavailable; selama kontes
// angkat besi tidak tersedia)
// is still the main track saying
// described audio is not there,
// so it must not be labelled AD.
// Residual of siklus305.
// Commentary absence stays AD,
// CHARACTERISTICS stays
// authoritative.
void main() {
  group('siklus306 weightlifting phrase absence is not described audio', () {
    test('during the weightlifting contest/selama kontes angkat besi stay not AD',
        () {
      for (final t in [
        'English - AD is during the weightlifting contest unavailable',
        'English - AD is before starting the weightlifting contest unavailable',
        'English - AD is after finishing the weightlifting contest unavailable',
        'English - AD is with a weightlifting barbell unavailable',
        'English - AD is during a weightlifting competition unavailable',
        'English - AD is before the opening weightlifting contest unavailable',
        'English - AD is after the opening weightlifting contest unavailable',
        'English - AD is with a weightlifting barbell bag unavailable',
        'English - AD is during weightlifting training unavailable',
        'English - AD is before the weightlifting warm-up unavailable',
        'English - AD is after the weightlifting warm-up unavailable',
        'English - AD is with a weightlifting kit bag unavailable',
        'English - AD is during the weightlifting final contest unavailable',
        'English - AD is before the final weightlifting contest unavailable',
        'English - AD is after the final weightlifting contest unavailable',
        'English - AD is with a weightlifting jersey unavailable',
        'English - AD is during weightlifting season unavailable',
        'English - AD is before checking the weightlifting platform unavailable',
        'English - AD is after checking the weightlifting platform unavailable',
        'English - AD is with a weightlifting jacket unavailable',
        'English - AD is during a night weightlifting contest unavailable',
        'English - AD is before stepping onto the weightlifting platform unavailable',
        'English - AD is after stepping off the weightlifting platform unavailable',
        'English - AD is with a weightlifting medal unavailable',
        'English - deskripsi audio selama kontes angkat besi tidak tersedia',
        'English - deskripsi audio sebelum memulai kontes angkat besi tidak tersedia',
        'English - deskripsi audio setelah menyelesaikan kontes angkat besi tidak tersedia',
        'English - deskripsi audio dengan barbel angkat besi tidak tersedia',
        'English - deskripsi audio selama kompetisi angkat besi tidak tersedia',
        'English - deskripsi audio sebelum kontes pembuka angkat besi tidak tersedia',
        'English - deskripsi audio setelah kontes pembuka angkat besi tidak tersedia',
        'English - deskripsi audio dengan tas barbel angkat besi tidak tersedia',
        'English - deskripsi audio selama latihan angkat besi tidak tersedia',
        'English - deskripsi audio sebelum pemanasan angkat besi tidak tersedia',
        'English - deskripsi audio setelah pemanasan angkat besi tidak tersedia',
        'English - deskripsi audio dengan tas perlengkapan angkat besi tidak tersedia',
        'English - deskripsi audio selama kontes final angkat besi tidak tersedia',
        'English - deskripsi audio sebelum kontes terakhir angkat besi tidak tersedia',
        'English - deskripsi audio setelah kontes terakhir angkat besi tidak tersedia',
        'English - deskripsi audio dengan seragam angkat besi tidak tersedia',
        'English - deskripsi audio selama musim angkat besi tidak tersedia',
        'English - deskripsi audio sebelum memeriksa platform angkat besi tidak tersedia',
        'English - deskripsi audio setelah memeriksa platform angkat besi tidak tersedia',
        'English - deskripsi audio dengan jaket angkat besi tidak tersedia',
        'English - deskripsi audio selama kontes angkat besi malam tidak tersedia',
        'English - deskripsi audio sebelum melangkah ke platform angkat besi tidak tersedia',
        'English - deskripsi audio setelah turun dari platform angkat besi tidak tersedia',
        'English - deskripsi audio dengan medali angkat besi tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary during the weightlifting contest removed',
        'Audio Description during the weightlifting contest available',
        'Deskripsi audio selama kontes angkat besi tersedia',
        '[AD] (commentary selama kontes angkat besi removed)',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is during the weightlifting contest unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is during the equestrian contest unavailable',
        'English - deskripsi audio selama kontes berkuda tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
