import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus214 pin: viewpoint / situation phrase absence
// (in my opinion, in our view, from our perspective,
// to our knowledge, as far as we know, by all accounts,
// as things stand, in the current situation, given
// the circumstances, in this regard, on this point
// unavailable; menurut saya, setahu kami, sejauh yang
// saya tahu, dari sudut pandang kami, dalam situasi
// ini, mengingat keadaan ini tidak tersedia) is still
// the main track saying described audio is not there,
// so it must not be labelled AD, or label/pick/restore
// can swap it with a real AD track. Residual of
// siklus213. A real AD title whose absence wording
// belongs to commentary stays AD, and the
// CHARACTERISTICS declaration stays authoritative.
void main() {
  group('siklus214 viewpoint phrase absence is not described audio', () {
    test('in my opinion/as things stand/menurut saya stay not AD', () {
      for (final t in [
        'English - AD is in my opinion unavailable',
        'English - AD is in our opinion unavailable',
        'English - AD is in my view unavailable',
        'English - AD is in our view unavailable',
        'English - AD is from my perspective unavailable',
        'English - AD is from our perspective unavailable',
        'English - AD is to my knowledge unavailable',
        'English - AD is to our knowledge unavailable',
        'English - AD is as far as i know unavailable',
        'English - AD is as far as we know unavailable',
        'English - AD is as far as i can tell unavailable',
        'English - AD is as far as we can tell unavailable',
        'English - AD is by all accounts unavailable',
        'English - AD is by all indications unavailable',
        'English - AD is from what we know unavailable',
        'English - AD is from what i know unavailable',
        'English - AD is as things stand unavailable',
        'English - AD is as it stands unavailable',
        'English - AD is as matters stand unavailable',
        'English - AD is as things are unavailable',
        'English - AD is in the current situation unavailable',
        'English - AD is in the present situation unavailable',
        'English - AD is under current conditions unavailable',
        'English - AD is under present conditions unavailable',
        'English - AD is given the circumstances unavailable',
        'English - AD is given the situation unavailable',
        'English - AD is in this situation unavailable',
        'English - AD is in that situation unavailable',
        'English - AD is at this rate unavailable',
        'English - AD is at that rate unavailable',
        'English - AD is in this regard unavailable',
        'English - AD is in that regard unavailable',
        'English - AD is with regard to this unavailable',
        'English - AD is in this connection unavailable',
        'English - AD is in that connection unavailable',
        'English - AD is on this point unavailable',
        'English - AD is on that point unavailable',
        'English - AD is in this matter unavailable',
        'English - AD is in that matter unavailable',
        'English - AD is on this score unavailable',
        'English - AD is on that score unavailable',
        'English - AD is for all we know unavailable',
        'English - AD is for all i know unavailable',
        'English - AD is to the best of my knowledge unavailable',
        'English - AD is to the best of our knowledge unavailable',
        'English - AD is in light of this unavailable',
        'English - AD is in view of this unavailable',
        'English - AD is with this in mind unavailable',
        'English - AD is bearing this in mind unavailable',
        'English - AD is all things considered unavailable',
        'English - AD is in the grand scheme of things unavailable',
        'English - deskripsi audio menurut saya tidak tersedia',
        'English - deskripsi audio menurut kami tidak tersedia',
        'English - deskripsi audio sepengetahuan saya tidak tersedia',
        'English - deskripsi audio sepengetahuan kami tidak tersedia',
        'English - deskripsi audio setahu saya tidak tersedia',
        'English - deskripsi audio setahu kami tidak tersedia',
        'English - deskripsi audio sejauh yang saya tahu tidak tersedia',
        'English - deskripsi audio sejauh yang kami tahu tidak tersedia',
        'English - deskripsi audio dari sudut pandang saya tidak tersedia',
        'English - deskripsi audio dari sudut pandang kami tidak tersedia',
        'English - deskripsi audio sehubungan dengan ini tidak tersedia',
        'English - deskripsi audio berkaitan dengan ini tidak tersedia',
        'English - deskripsi audio terkait hal ini tidak tersedia',
        'English - deskripsi audio dalam situasi ini tidak tersedia',
        'English - deskripsi audio pada kondisi saat ini tidak tersedia',
        'English - deskripsi audio dalam kondisi saat ini tidak tersedia',
        'English - deskripsi audio mengingat keadaan ini tidak tersedia',
        'English - deskripsi audio mengingat situasi ini tidak tersedia',
        'English - deskripsi audio sebagaimana adanya tidak tersedia',
        'English - deskripsi audio dalam pandangan saya tidak tersedia',
        'English - deskripsi audio dalam pandangan kami tidak tersedia',
        'English - deskripsi audio berdasarkan pengetahuan saya tidak tersedia',
        'English - deskripsi audio berdasarkan pengetahuan kami tidak tersedia',
        'English - deskripsi audio sejauh pengamatan saya tidak tersedia',
        'English - deskripsi audio sejauh pengamatan kami tidak tersedia',
        'English - deskripsi audio dengan mempertimbangkan hal ini tidak tersedia',
        'English - deskripsi audio mengingat hal ini tidak tersedia',
        'English - deskripsi audio dalam keadaan seperti ini tidak tersedia',
        'English - deskripsi audio pada keadaan saat ini tidak tersedia',
        'English - deskripsi audio di situasi saat ini tidak tersedia',
        'English - deskripsi audio dalam situasi saat ini tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in my opinion unavailable',
        'AD is in my opinion available',
        'AD as things stand available',
        '[AD] (commentary in this regard removed)',
        'Deskripsi audio menurut saya tersedia',
        'AD is by all accounts available',
        'AD is in this regard available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in my opinion unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is for the foreseeable future unavailable',
        'English - deskripsi audio sepanjang waktu tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
