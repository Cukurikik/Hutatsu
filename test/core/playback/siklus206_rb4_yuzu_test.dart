import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus206 pin: other-adverb / phrase absence (presumably,
// supposedly, allegedly, reportedly, seemingly, hopefully,
// thankfully, regrettably, surprisingly, importantly, notably,
// particularly, specifically, generally, normally, usually,
// typically, officially, formally, primarily, mainly, largely,
// mostly, partly, partially, entirely, wholly, altogether,
// absolutely, relatively, increasingly, gradually, eventually,
// initially, originally, previously, formerly, earlier, lately,
// nowadays, today, tonight, henceforth, therefore, thus, hence,
// consequently, meanwhile, for now, at present, at the moment,
// right now, as of now, from now on unavailable; rupanya,
// tampaknya, sepertinya, konon, kabarnya, katanya, untungnya,
// malangnya, anehnya, ironisnya, singkatnya, intinya, pokoknya,
// umumnya, biasanya, normalnya, resmi, untuk sementara,
// sementara ini, akhir-akhir ini, belakangan, tadinya, awalnya,
// sebelumnya, dulunya, hari ini, malam ini tidak tersedia) is
// still the main track saying described audio is not there, so
// it must not be labelled AD, or label/pick/restore can swap it
// with a real AD track. Residual of siklus205. A real AD title
// whose absence wording belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus206 other-adverb absence is not described audio', () {
    test('presumably/eventually/rupanya/for now stay not AD', () {
      for (final t in [
        'English - AD is presumably unavailable',
        'English - AD presumably unavailable',
        'English - AD presumably removed',
        'English - AD is supposedly unavailable',
        'English - AD is allegedly unavailable',
        'English - AD is reportedly unavailable',
        'English - AD is seemingly unavailable',
        'English - AD is hopefully unavailable',
        'English - AD is thankfully unavailable',
        'English - AD is regrettably unavailable',
        'English - AD is surprisingly unavailable',
        'English - AD is importantly unavailable',
        'English - AD is notably unavailable',
        'English - AD is particularly unavailable',
        'English - AD is specifically unavailable',
        'English - AD is generally unavailable',
        'English - AD is normally unavailable',
        'English - AD is usually unavailable',
        'English - AD is typically unavailable',
        'English - AD is officially unavailable',
        'English - AD is formally unavailable',
        'English - AD is primarily unavailable',
        'English - AD is mainly unavailable',
        'English - AD is largely unavailable',
        'English - AD is mostly unavailable',
        'English - AD is partly unavailable',
        'English - AD is partially unavailable',
        'English - AD is entirely unavailable',
        'English - AD is wholly unavailable',
        'English - AD is altogether unavailable',
        'English - AD is absolutely unavailable',
        'English - AD is relatively unavailable',
        'English - AD is increasingly unavailable',
        'English - AD is gradually unavailable',
        'English - AD is eventually unavailable',
        'English - AD eventually removed',
        'English - AD is initially unavailable',
        'English - AD is originally unavailable',
        'English - AD is previously unavailable',
        'English - AD is formerly unavailable',
        'English - AD is earlier unavailable',
        'English - AD is lately unavailable',
        'English - AD is nowadays unavailable',
        'English - AD is today unavailable',
        'English - AD is tonight unavailable',
        'English - AD is henceforth unavailable',
        'English - AD is therefore unavailable',
        'English - AD is thus unavailable',
        'English - AD is hence unavailable',
        'English - AD is consequently unavailable',
        'English - AD is meanwhile unavailable',
        'English - AD is for now unavailable',
        'English - AD is at present unavailable',
        'English - AD is at the moment unavailable',
        'English - AD is right now unavailable',
        'English - AD is as of now unavailable',
        'English - AD is from now on unavailable',
        'English - deskripsi audio rupanya tidak tersedia',
        'English - deskripsi audio tampaknya tidak tersedia',
        'English - deskripsi audio sepertinya tidak tersedia',
        'English - deskripsi audio konon tidak tersedia',
        'English - deskripsi audio kabarnya tidak tersedia',
        'English - deskripsi audio katanya tidak tersedia',
        'English - deskripsi audio untungnya tidak tersedia',
        'English - deskripsi audio malangnya tidak tersedia',
        'English - deskripsi audio anehnya tidak tersedia',
        'English - deskripsi audio ironisnya tidak tersedia',
        'English - deskripsi audio singkatnya tidak tersedia',
        'English - deskripsi audio intinya tidak tersedia',
        'English - deskripsi audio pokoknya tidak tersedia',
        'English - deskripsi audio umumnya tidak tersedia',
        'English - deskripsi audio biasanya tidak tersedia',
        'English - deskripsi audio normalnya tidak tersedia',
        'English - deskripsi audio resmi tidak tersedia',
        'English - deskripsi audio untuk sementara tidak tersedia',
        'English - deskripsi audio sementara ini tidak tersedia',
        'English - deskripsi audio akhir-akhir ini tidak tersedia',
        'English - deskripsi audio belakangan tidak tersedia',
        'English - deskripsi audio tadinya tidak tersedia',
        'English - deskripsi audio awalnya tidak tersedia',
        'English - deskripsi audio sebelumnya tidak tersedia',
        'English - deskripsi audio dulunya tidak tersedia',
        'English - deskripsi audio hari ini tidak tersedia',
        'English - deskripsi audio malam ini tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is presumably unavailable',
        'AD is presumably available',
        'AD presumably available',
        '[AD] (commentary presumably removed)',
        'Deskripsi audio rupanya tersedia',
        'AD is eventually available',
        'AD is officially available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is presumably unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is already unavailable',
        'English - deskripsi audio tidak tersedia lagi',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
