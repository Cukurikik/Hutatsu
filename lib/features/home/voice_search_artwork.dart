import 'dart:math';

class VoiceSearchArtwork {
  VoiceSearchArtwork({Random? random}) : _random = random ?? Random();

  static const urls = [
    'https://media.tenor.com/EjowFmPUajMAAAAj/death-note-l-lawliet.gif',
    'https://hutatsu-avatars.invalid/voice-search/zoro-hearing-bf88c2298404.gif',
  ];

  final Random _random;
  String? _previous;

  String next() {
    // Only one Hutatsu artwork is published; rotation resumes when a
    // second URL lands. Never repeat while a choice exists.
    final choices = urls
        .where((url) => url != _previous)
        .toList(growable: false);
    final pool = choices.isEmpty ? urls : choices;
    final chosen = pool[_random.nextInt(pool.length)];
    _previous = chosen;
    return chosen;
  }
}
