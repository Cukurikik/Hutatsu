import 'dart:math';

class VoiceSearchArtwork {
  VoiceSearchArtwork({Random? random}) : _random = random ?? Random();

  // Only published artwork belongs here: a URL on a host that can
  // never resolve would win the rotation half the time and show a
  // broken image. Add the second GIF here once it is actually
  // published (the hutatsu-assets Worker allowlist has no
  // voice-search/ prefix yet).
  static const urls = [
    'https://media.tenor.com/EjowFmPUajMAAAAj/death-note-l-lawliet.gif',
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
