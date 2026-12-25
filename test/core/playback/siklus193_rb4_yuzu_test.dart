import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';

// Siklus193 pin: an Indonesian audio-description track titled with the
// Indonesian phrase "Deskripsi Audio" is a real AD track and must be
// recognised, or label/pick/restore can swap it with the main track.
// Residual of siklus192, which added Indonesian absence wording but no
// Indonesian positive marker. Indonesian absence next to the new phrase
// must stay fail-closed, and unrelated absence must not hide a real AD
// title.
void main() {
  group('siklus193 Indonesian deskripsi audio title is described audio', () {
    test('Indonesian positive marker is recognised', () {
      for (final t in [
        'Indonesia (Deskripsi Audio)',
        'Indonesia - Deskripsi Audio 5.1',
        'Bahasa Indonesia: deskripsi audio',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
    });

    test('Indonesian absence next to the phrase stays not AD', () {
      for (final t in [
        'Indonesia (Tanpa Deskripsi Audio)',
        'Indonesia (Bukan Deskripsi Audio)',
        'Indonesia Deskripsi Audio tidak tersedia',
        'Indonesia Deskripsi Audio tidak ada',
        'Indonesia (Deskripsi Audio mati)',
        'Indonesia (Deskripsi Audio nonaktif)',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
      // Unrelated absence does not hide a real AD title.
      expect(
        isDescribedAudio(title: 'Indonesia (Deskripsi Audio) (komentar tidak tersedia)'),
        isTrue,
      );
      // English markers and main tracks are unchanged.
      expect(isDescribedAudio(title: 'English (Audio Description)'), isTrue);
      expect(isDescribedAudio(title: 'Indonesia'), isFalse);
    });
  });
}
