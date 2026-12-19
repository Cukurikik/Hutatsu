import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/home/voice_search_artwork.dart';

void main() {
  test('chooses a supported GIF; repeats only when one is published', () {
    final picker = VoiceSearchArtwork(random: Random(7));
    String? previous;
    for (var i = 0; i < 30; i++) {
      final chosen = picker.next();
      expect(VoiceSearchArtwork.urls, contains(chosen));
      if (VoiceSearchArtwork.urls.length > 1) {
        expect(chosen, isNot(previous));
      }
      previous = chosen;
    }
  });

  test('every published character can be selected first', () {
    final firstChoices = {
      for (var seed = 0; seed < 20; seed++)
        VoiceSearchArtwork(random: Random(seed)).next(),
    };
    expect(firstChoices, containsAll(VoiceSearchArtwork.urls));
  });
}
