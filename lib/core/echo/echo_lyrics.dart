/// Synchronised lyrics mapped from a lyrics extension
/// (ronde 77). Timed and WordByWord lines follow the player
/// position; Simple lyrics are plain text. Everything from
/// the extension is capped and validated per entry — a
/// hostile or broken extension cannot flood the UI.
class EchoLyricWord {
  const EchoLyricWord({
    required this.text,
    required this.startMs,
    required this.endMs,
  });
  final String text;
  final int startMs;
  final int endMs;
}

class EchoLyricLine {
  const EchoLyricLine({
    required this.text,
    required this.startMs,
    required this.endMs,
    this.words = const [],
  });
  final String text;
  final int startMs;
  final int endMs;
  final List<EchoLyricWord> words;
}

enum EchoLyricsKind { simple, timed, wordByWord }

class EchoLyrics {
  const EchoLyrics({
    required this.id,
    required this.title,
    required this.kind,
    this.subtitle,
    this.lines = const [],
    this.text = '',
  });
  final String id;
  final String title;
  final String? subtitle;
  final EchoLyricsKind kind;
  final List<EchoLyricLine> lines;
  final String text;

  bool get isEmpty => kind == EchoLyricsKind.simple
      ? text.trim().isEmpty
      : lines.isEmpty;

  /// Index of the line active at [positionMs]: the last line
  /// that has started, or -1 before the first line.
  int activeLineIndex(int positionMs) {
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].startMs <= positionMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  int activeWordIndex(int lineIndex, int positionMs) {
    if (lineIndex < 0 || lineIndex >= lines.length) return -1;
    final words = lines[lineIndex].words;
    var active = -1;
    for (var i = 0; i < words.length; i++) {
      if (words[i].startMs <= positionMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }
}

const int echoMaxLyricLines = 2000;
const int echoMaxLyricWordsPerLine = 64;
const int _maxTimeMs = 7 * 24 * 60 * 60 * 1000;

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

int? _time(Object? raw) {
  if (raw is! num || !raw.isFinite) return null;
  final v = raw.toInt();
  return v >= 0 && v <= _maxTimeMs ? v : null;
}

EchoLyricWord? _word(Object? raw) {
  if (raw is! Map) return null;
  final text = _cap(raw['text'], 200);
  final start = _time(raw['startMs']);
  final end = _time(raw['endMs']);
  if (text.isEmpty || start == null || end == null || end < start) {
    return null;
  }
  return EchoLyricWord(text: text, startMs: start, endMs: end);
}

/// Maps the bridge lyrics payload. Returns null when nothing
/// usable came back; invalid lines drop per entry and the
/// rest are sorted by start time (stable for equal starts).
EchoLyrics? mapEchoLyrics(Object? raw) {
  if (raw is! Map) return null;
  final id = _cap(raw['id'], 512);
  final title = _cap(raw['title'], 300);
  final kindRaw = _cap(raw['kind'], 32);
  final kind = switch (kindRaw) {
    'Timed' => EchoLyricsKind.timed,
    'WordByWord' => EchoLyricsKind.wordByWord,
    _ => EchoLyricsKind.simple,
  };
  final subtitle = _cap(raw['subtitle'], 300);
  if (kind == EchoLyricsKind.simple) {
    final text = _cap(raw['text'], 100000);
    if (text.isEmpty) return null;
    return EchoLyrics(
      id: id,
      title: title,
      subtitle: subtitle.isEmpty ? null : subtitle,
      kind: kind,
      text: text,
    );
  }
  final rawLines = raw['lines'];
  if (rawLines is! List) return null;
  final indexed = <(int, EchoLyricLine)>[];
  for (final entry in rawLines) {
    if (indexed.length >= echoMaxLyricLines) break;
    if (entry is! Map) continue;
    final start = _time(entry['startMs']);
    final end = _time(entry['endMs']);
    if (start == null || end == null || end < start) continue;
    final words = <EchoLyricWord>[];
    final rawWords = entry['words'];
    if (rawWords is List) {
      for (final w in rawWords) {
        if (words.length >= echoMaxLyricWordsPerLine) break;
        final word = _word(w);
        if (word != null) words.add(word);
      }
      words.sort((a, b) => a.startMs.compareTo(b.startMs));
    }
    var text = _cap(entry['text'], 500);
    if (text.isEmpty && words.isNotEmpty) {
      text = words.map((w) => w.text).join(' ');
    }
    if (text.isEmpty) continue;
    indexed.add((
      indexed.length,
      EchoLyricLine(text: text, startMs: start, endMs: end, words: words),
    ));
  }
  if (indexed.isEmpty) return null;
  indexed.sort((a, b) {
    final byStart = a.$2.startMs.compareTo(b.$2.startMs);
    return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
  });
  return EchoLyrics(
    id: id,
    title: title,
    subtitle: subtitle.isEmpty ? null : subtitle,
    kind: kind,
    lines: [for (final e in indexed) e.$2],
  );
}
