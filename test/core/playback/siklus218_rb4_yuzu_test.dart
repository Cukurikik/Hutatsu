import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus218 pin: sense/intents phrase absence
// (in every sense, in the true sense, to all
// intents and purposes, in point of fact
// unavailable; dalam arti sebenarnya, dalam
// pengertian luas, dalam makna sempit tidak
// tersedia) is still the main track saying
// described audio is not there, so it must not
// be labelled AD, or label/pick/restore can
// swap it with a real AD track. Residual of
// siklus217. A real AD title whose absence
// wording belongs to commentary stays AD, and
// the CHARACTERISTICS declaration stays
// authoritative.
void main() {
  group('siklus218 sense phrase absence is not described audio', () {
    test('in every sense/dalam arti sebenarnya stay not AD', () {
      for (final t in [
        'English - AD is in every sense unavailable',
        'English - AD is in a real sense unavailable',
        'English - AD is in the true sense unavailable',
        'English - AD is in the strict sense unavailable',
        'English - AD is in the broad sense unavailable',
        'English - AD is in the narrow sense unavailable',
        'English - AD is in the literal sense unavailable',
        'English - AD is in the figurative sense unavailable',
        'English - AD is in the full sense unavailable',
        'English - AD is in the proper sense unavailable',
        'English - AD is in the usual sense unavailable',
        'English - AD is in the technical sense unavailable',
        'English - AD is in the practical sense unavailable',
        'English - AD is in the ordinary sense unavailable',
        'English - AD is in the everyday sense unavailable',
        'English - AD is in the best sense unavailable',
        'English - AD is in the worst sense unavailable',
        'English - AD is to all intents and purposes unavailable',
        'English - AD is for all intents and purposes unavailable',
        'English - AD is for all practical purposes unavailable',
        'English - AD is in point of fact unavailable',
        'English - AD is for that matter unavailable',
        'English - AD is come to that unavailable',
        'English - AD is in the event unavailable',
        'English - deskripsi audio dalam arti sebenarnya tidak tersedia',
        'English - deskripsi audio dalam arti sesungguhnya tidak tersedia',
        'English - deskripsi audio dalam arti yang sebenarnya tidak tersedia',
        'English - deskripsi audio dalam arti yang sesungguhnya tidak tersedia',
        'English - deskripsi audio dalam pengertian sebenarnya tidak tersedia',
        'English - deskripsi audio dalam pengertian sesungguhnya tidak tersedia',
        'English - deskripsi audio dalam makna sebenarnya tidak tersedia',
        'English - deskripsi audio dalam makna sesungguhnya tidak tersedia',
        'English - deskripsi audio dalam arti luas tidak tersedia',
        'English - deskripsi audio dalam arti sempit tidak tersedia',
        'English - deskripsi audio dalam arti harfiah tidak tersedia',
        'English - deskripsi audio dalam arti kiasan tidak tersedia',
        'English - deskripsi audio dalam arti teknis tidak tersedia',
        'English - deskripsi audio dalam arti praktis tidak tersedia',
        'English - deskripsi audio dalam arti umum tidak tersedia',
        'English - deskripsi audio dalam arti khusus tidak tersedia',
        'English - deskripsi audio dalam arti penuh tidak tersedia',
        'English - deskripsi audio dalam pengertian luas tidak tersedia',
        'English - deskripsi audio dalam pengertian sempit tidak tersedia',
        'English - deskripsi audio dalam pengertian umum tidak tersedia',
        'English - deskripsi audio dalam pengertian khusus tidak tersedia',
        'English - deskripsi audio dalam makna luas tidak tersedia',
        'English - deskripsi audio dalam makna sempit tidak tersedia',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });

    test('real AD and commentary absence are unchanged', () {
      for (final t in [
        '[AD] commentary is in every sense unavailable',
        'AD is in every sense available',
        'AD to all intents and purposes available',
        '[AD] (commentary in point of fact removed)',
        'Deskripsi audio dalam arti sebenarnya tersedia',
        'AD is in the true sense available',
        'Audio Description (not commentary)',
        'English [AD]',
        'Audio description track',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
      expect(
        isDescribedAudio(
          title: 'English - AD is in every sense unavailable',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
      for (final t in [
        'English (No AD)',
        'English - AD is so to speak unavailable',
        'English - deskripsi audio bisa dibilang tidak tersedia',
        'English',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
    });
  });
}
