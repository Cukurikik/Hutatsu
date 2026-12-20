import 'dart:convert';

/// Echo lyrics (Audit Skills B7): plain-lyrics fallback,
/// `.lrc` import parsing/sanitising, and per-word karaoke
/// timing with bilingual (dual-line) support.
///
/// Deliberately local-only: no network fetch is added here.
/// Lyrics come from a user-imported `.lrc` file or the
/// on-device sidecar cache (`echo_lyrics_cache.dart`), so
/// nothing about what is playing leaves the device.
/// Vocal separation is NOT part of this round (owner gate).
///
/// Format notes:
/// * Synced lines carry `[mm:ss.xx]` stamps; several stamps
///   on one line repeat the line at each stamp (chorus).
/// * `[offset:±ms]` shifts every stamp: a positive offset
///   makes lyrics appear sooner, so the effective start is
///   `stamp - offset` (clamped to ±30 s, never below zero).
/// * Enhanced word stamps `<mm:ss.xx>word` give real
///   per-word karaoke timing. Without them, word timing is
///   estimated by distributing the line's duration across
///   its words weighted by word length — and labelled
///   estimated, never presented as measured.
/// * Two different texts at the exact same stamp are the
///   bilingual convention: first is the primary line,
///   second its translation, shown under it and not
///   word-highlighted. A third text at the same stamp is
///   dropped rather than guessed at.
/// * Text with no stamps at all is the plain fallback: it
///   is shown as-is, never given invented timestamps.

/// Import size cap: a real `.lrc` is a few KiB; 256 KiB is
/// generous and bounds parse cost from a hostile file.
const int echoLyricsMaxBytes = 256 * 1024;
const int echoLyricsMaxLines = 2000;
const int echoLyricsMaxLineChars = 500;
const int echoLyricsMaxWordsPerLine = 64;

/// Stamps beyond this are treated as corrupt, not a song.
const Duration echoLyricsMaxStamp = Duration(hours: 4);

enum EchoLyricsKind { synced, plain, simple, timed, wordByWord }

class EchoLyricWord {
  const EchoLyricWord({
    required this.text,
    this.start,
    this.startMs = 0,
    this.endMs = 0,
  });

  final String text;

  /// Real enhanced-LRC word stamp, or null when the word's
  /// timing must be estimated from the line.
  final Duration? start;

  /// Bridge (extension) timing in milliseconds (wave10 unify).
  final int startMs;
  final int endMs;
}

class EchoLyricLine {
  const EchoLyricLine({
    required this.text,
    this.start,
    this.secondary,
    this.words = const [],
    this.startMs = 0,
    this.endMs = 0,
  });

  /// Null only for plain (unsynced) lines.
  final Duration? start;
  final String text;

  /// Bridge (extension) timing in milliseconds (wave10 unify).
  final int startMs;
  final int endMs;

  /// Bilingual second line at the same stamp, if any.
  final String? secondary;
  final List<EchoLyricWord> words;
}

class EchoLyrics {
  const EchoLyrics({
    required this.kind,
    this.lines = const [],
    this.title,
    this.artist,
    this.truncated = false,
    this.id = '',
    this.subtitle,
    this.text = '',
  });

  final EchoLyricsKind kind;
  final List<EchoLyricLine> lines;
  final String? title;
  final String? artist;

  /// Bridge (extension) identity/plain text (wave10 unify).
  final String id;
  final String? subtitle;
  final String text;

  bool get isEmpty =>
      (kind == EchoLyricsKind.simple || kind == EchoLyricsKind.plain)
          ? text.trim().isEmpty && lines.isEmpty
          : lines.isEmpty;

  int activeLineIndex(int positionMs) {
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      final startMs = lines[i].start?.inMilliseconds ?? lines[i].startMs;
      if (startMs <= positionMs) {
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
      final startMs = words[i].start?.inMilliseconds ?? words[i].startMs;
      if (startMs <= positionMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  /// True when a cap cut content: the UI can say so instead
  /// of silently presenting a partial lyric as complete.
  final bool truncated;

  bool get isSynced => kind == EchoLyricsKind.synced || kind == EchoLyricsKind.timed || kind == EchoLyricsKind.wordByWord;

  /// Index of the line active at [position], or -1 before
  /// the first stamp / for plain lyrics.
  int lineIndexAt(Duration position) {
    if (!isSynced) return -1;
    var lo = 0;
    var hi = lines.length - 1;
    var found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (lines[mid].start! <= position) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }

  /// Per-word karaoke progress inside line [index] at
  /// [position]. [trackDuration] bounds the last line when
  /// known. Returns the active word index (-1 before the
  /// line starts), the fraction through that word, and
  /// whether the timing is estimated rather than stamped.
  ({int wordIndex, double fraction, bool estimated}) wordProgressAt(
    int index,
    Duration position, {
    Duration? trackDuration,
  }) {
    const idle = (wordIndex: -1, fraction: 0.0, estimated: true);
    if (!isSynced || index < 0 || index >= lines.length) return idle;
    final line = lines[index];
    final words = line.words;
    if (words.isEmpty || position < line.start!) return idle;
    final lineEnd = index + 1 < lines.length
        ? lines[index + 1].start!
        : (trackDuration != null && trackDuration > line.start!
              ? trackDuration
              : line.start! + const Duration(seconds: 5));
    final starts = _wordStarts(line, lineEnd);
    final estimated = words.any((w) => w.start == null);
    var active = 0;
    for (var i = 0; i < starts.length; i++) {
      if (starts[i] <= position) active = i;
    }
    final wordEnd = active + 1 < starts.length ? starts[active + 1] : lineEnd;
    final span = (wordEnd - starts[active]).inMilliseconds;
    final fraction = span <= 0
        ? 1.0
        : ((position - starts[active]).inMilliseconds / span).clamp(0.0, 1.0);
    return (wordIndex: active, fraction: fraction, estimated: estimated);
  }

  List<Duration> _wordStarts(EchoLyricLine line, Duration lineEnd) {
    final words = line.words;
    if (words.every((w) => w.start != null)) {
      // Stamps were validated monotonic at parse time; clamp
      // into the line window so a stamp past the next line
      // cannot push the highlight backwards.
      return [
        for (final w in words)
          w.start! < line.start!
              ? line.start!
              : (w.start! > lineEnd ? lineEnd : w.start!),
      ];
    }
    final totalMs = (lineEnd - line.start!).inMilliseconds;
    final weights = [for (final w in words) w.text.runes.length + 1];
    final totalWeight = weights.fold<int>(0, (a, b) => a + b);
    final starts = <Duration>[];
    var acc = 0;
    for (final weight in weights) {
      starts.add(
        line.start! +
            Duration(milliseconds: totalMs * acc ~/ totalWeight),
      );
      acc += weight;
    }
    return starts;
  }

  /// Manual offset (EA4): positive [delta] makes every
  /// line appear sooner (the LRC `[offset:]` convention),
  /// negative delays it. Stamps clamp at zero and stay
  /// non-decreasing, so lookup/karaoke keep working.
  /// Plain lyrics are returned unchanged.
  EchoLyrics shiftedBy(Duration delta) {
    if (!isSynced || delta == Duration.zero) return this;
    Duration shift(Duration stamp) {
      final moved = stamp - delta;
      return moved.isNegative ? Duration.zero : moved;
    }

    return EchoLyrics(
      kind: kind,
      title: title,
      artist: artist,
      truncated: truncated,
      lines: [
        for (final line in lines)
          EchoLyricLine(
            start: shift(line.start!),
            text: line.text,
            secondary: line.secondary,
            words: [
              for (final w in line.words)
                EchoLyricWord(
                  text: w.text,
                  start: w.start == null ? null : shift(w.start!),
                ),
            ],
          ),
      ],
    );
  }

  /// Copy with per-line translation secondaries filled in
  /// (EA4). Existing bilingual secondaries are never
  /// overwritten; null/empty entries keep the line as-is.
  EchoLyrics withTranslations(List<String?> translations) {
    return EchoLyrics(
      kind: kind,
      title: title,
      artist: artist,
      truncated: truncated,
      lines: [
        for (var i = 0; i < lines.length; i++)
          EchoLyricLine(
            start: lines[i].start,
            text: lines[i].text,
            secondary:
                lines[i].secondary ??
                (i < translations.length &&
                        (translations[i]?.trim().isNotEmpty ?? false)
                    ? translations[i]!.trim()
                    : null),
            words: lines[i].words,
          ),
      ],
    );
  }

  /// Canonical `.lrc` serialisation for the sidecar cache:
  /// re-parsing this yields the same lines (round-trip is
  /// locked by tests). Plain lyrics serialise as plain text.
  String toLrc() {
    final out = StringBuffer();
    if (title != null) out.writeln('[ti:$title]');
    if (artist != null) out.writeln('[ar:$artist]');
    for (final line in lines) {
      if (!isSynced) {
        out.writeln(line.text);
        continue;
      }
      final stamp = _formatStamp(line.start!);
      out.writeln('[$stamp]${_lineTextWithWords(line)}');
      if (line.secondary != null) {
        out.writeln('[$stamp]${line.secondary}');
      }
    }
    return out.toString();
  }

  String _lineTextWithWords(EchoLyricLine line) {
    if (line.words.isEmpty || line.words.any((w) => w.start == null)) {
      return line.text;
    }
    return line.words
        .map((w) => '<${_formatStamp(w.start!)}>${w.text}')
        .join(' ');
  }

  static String _formatStamp(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    final centis = ((d.inMilliseconds % 1000) ~/ 10)
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds.$centis';
  }
}

/// Synced beats plain; either beats nothing. Used to merge
/// an import with the sidecar cache without ever replacing
/// timed lyrics with untimed ones.
EchoLyrics? resolveEchoLyrics({EchoLyrics? primary, EchoLyrics? fallback}) {
  if (primary != null && primary.isSynced) return primary;
  if (fallback != null && fallback.isSynced) return fallback;
  return primary ?? fallback;
}

/// Display gate, mirroring `EchoManager.isTrackPlayable`:
/// explicit/adult-signal lyrics need the 18+ gate open, and
/// unknown-explicit fails closed for Kids and before the
/// identity has loaded (it may still resolve to Kids).
bool echoLyricsDisplayAllowed({
  required bool isKids,
  required bool identityLoaded,
  required bool nsfwAllowed,
  required bool trackExplicit,
  required bool explicitUnknown,
  required bool hasAdultSignal,
}) {
  if ((trackExplicit || hasAdultSignal) && !nsfwAllowed) return false;
  if (explicitUnknown && (isKids || !identityLoaded)) return false;
  return true;
}

/// Sidecar cache gate: incognito never reads or writes the
/// cache (a stored lyric would record what played), and an
/// unloaded identity or guest bucket cannot scope a cache
/// entry to its owner, so both fail closed. An imported
/// lyric under incognito lives in memory only.
bool echoLyricsCacheAllowed({
  required bool incognito,
  required bool identityLoaded,
  required bool isGuest,
}) => !incognito && identityLoaded && !isGuest;

/// Parses imported bytes: size-capped before decoding,
/// strict UTF-8 (a BOM is tolerated), binary junk rejected
/// rather than rendered.
EchoLyrics? parseEchoLyricsBytes(List<int> bytes) {
  if (bytes.isEmpty || bytes.length > echoLyricsMaxBytes) return null;
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  final String text;
  try {
    text = utf8.decode(bytes.sublist(start));
  } on FormatException {
    return null;
  }
  return parseEchoLyrics(text);
}

final _stampRe = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
final _wordStampRe = RegExp(r'<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>');
final _metaRe = RegExp(r'^\[([A-Za-z#]+):(.*)\]$');

Duration? _stampValue(String minutes, String seconds, String? fraction) {
  final m = int.parse(minutes);
  final s = int.parse(seconds);
  if (s >= 60) return null;
  var ms = 0;
  if (fraction != null) {
    // .5 = 500ms, .05 = 50ms, .123 = 123ms.
    ms = int.parse(fraction.padRight(3, '0').substring(0, 3));
  }
  final value = Duration(minutes: m, seconds: s, milliseconds: ms);
  return value > echoLyricsMaxStamp ? null : value;
}

/// Strips control characters, bidi overrides and zero-width
/// marks that could disguise or reorder lyric text, and
/// collapses whitespace. Rendered via `Text`, so markup is
/// inert, but disguised text is still not shown as-is.
String _sanitise(String raw) {
  final out = StringBuffer();
  for (final rune in raw.runes) {
    if (rune < 0x20 || rune == 0x7F) {
      out.write(' ');
    } else if ((rune >= 0x202A && rune <= 0x202E) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        rune == 0x200B ||
        rune == 0x2060 ||
        rune == 0xFEFF) {
      // dropped
    } else {
      out.writeCharCode(rune);
    }
  }
  var text = out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length > echoLyricsMaxLineChars) {
    text = text.substring(0, echoLyricsMaxLineChars).trim();
  }
  return text;
}

bool _looksBinary(String text) {
  if (text.isEmpty) return true;
  var control = 0;
  for (final rune in text.runes) {
    if ((rune < 0x20 && rune != 0x0A && rune != 0x0D && rune != 0x09) ||
        rune == 0x7F) {
      control++;
    }
  }
  return control >= 4 && control * 50 > text.length;
}

List<EchoLyricWord> _wordsFor(String text, Duration lineStart) {
  final stamped = <EchoLyricWord>[];
  var cursor = 0;
  Duration? lastStamp;
  var valid = true;
  for (final match in _wordStampRe.allMatches(text)) {
    final before = _sanitise(text.substring(cursor, match.start));
    if (before.isNotEmpty && lastStamp == null) {
      // Unstamped lead-in before the first word stamp: the
      // enhanced timing cannot be trusted as complete.
      valid = false;
      break;
    }
    if (before.isNotEmpty) {
      stamped.add(EchoLyricWord(text: before, start: lastStamp));
    }
    final stamp = _stampValue(match[1]!, match[2]!, match[3]);
    if (stamp == null || (lastStamp != null && stamp < lastStamp)) {
      valid = false;
      break;
    }
    lastStamp = stamp;
    cursor = match.end;
  }
  if (valid && lastStamp != null) {
    final tail = _sanitise(text.substring(cursor));
    if (tail.isNotEmpty) {
      stamped.add(EchoLyricWord(text: tail, start: lastStamp));
    }
    // One stamp for the whole line is just the line stamp
    // repeated; keep words only when they add information.
    if (stamped.length > 1 &&
        stamped.length <= echoLyricsMaxWordsPerLine) {
      // Expand multi-word segments: each word in a segment
      // shares the segment stamp as its start bound; the
      // estimator would be finer, so only keep segments
      // that are single words as stamped.
      final expanded = <EchoLyricWord>[];
      for (final segment in stamped) {
        final parts = segment.text.split(' ');
        if (parts.length == 1) {
          expanded.add(segment);
        } else {
          expanded.add(EchoLyricWord(text: parts.first, start: segment.start));
          for (final part in parts.skip(1)) {
            expanded.add(EchoLyricWord(text: part));
          }
        }
      }
      if (expanded.length <= echoLyricsMaxWordsPerLine) return expanded;
    }
  }
  final plain = _sanitise(text.replaceAll(_wordStampRe, ' '));
  return [
    for (final word in plain.split(' ').take(echoLyricsMaxWordsPerLine))
      if (word.isNotEmpty) EchoLyricWord(text: word),
  ];
}

/// Parses `.lrc` or plain lyric text. Returns null when
/// there is nothing showable (empty, binary, oversize).
EchoLyrics? parseEchoLyrics(String raw) {
  if (raw.length > echoLyricsMaxBytes) return null;
  final text = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
  if (_looksBinary(text)) return null;

  String? title;
  String? artist;
  var offsetMs = 0;
  var truncated = false;
  final synced = <EchoLyricLine>[];
  final plain = <String>[];

  final rawLines = text.split(RegExp(r'\r\n|\r|\n'));
  for (final rawLine in rawLines) {
    if (synced.length + plain.length >= echoLyricsMaxLines) {
      truncated = true;
      break;
    }
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    final stamps = <Duration>[];
    var rest = line;
    while (true) {
      final match = _stampRe.matchAsPrefix(rest);
      if (match == null) break;
      final stamp = _stampValue(match[1]!, match[2]!, match[3]);
      if (stamp == null) break;
      stamps.add(stamp);
      rest = rest.substring(match.end).trimLeft();
    }
    if (stamps.isNotEmpty) {
      final clean = _sanitise(rest.replaceAll(_wordStampRe, ' '));
      if (clean.isEmpty) continue;
      for (final stamp in stamps) {
        if (synced.length >= echoLyricsMaxLines) {
          truncated = true;
          break;
        }
        synced.add(
          EchoLyricLine(
            start: stamp,
            text: clean,
            words: _wordsFor(rest, stamp),
          ),
        );
      }
      continue;
    }

    final meta = _metaRe.firstMatch(line);
    if (meta != null) {
      final key = meta[1]!.toLowerCase();
      final value = _sanitise(meta[2]!);
      switch (key) {
        case 'ti':
          title ??= value.isEmpty ? null : value;
        case 'ar':
          artist ??= value.isEmpty ? null : value;
        case 'offset':
          offsetMs = (int.tryParse(value) ?? 0).clamp(-30000, 30000);
        default:
          break; // al/by/length/... accepted, not shown
      }
      continue;
    }

    final clean = _sanitise(line.replaceAll(_wordStampRe, ' '));
    if (clean.isNotEmpty) plain.add(clean);
  }

  if (synced.isEmpty && plain.isEmpty) return null;

  if (synced.isEmpty) {
    return EchoLyrics(
      kind: EchoLyricsKind.plain,
      lines: [for (final line in plain) EchoLyricLine(text: line)],
      title: title,
      artist: artist,
      truncated: truncated,
    );
  }

  // Apply offset, sort stably, fold bilingual pairs and
  // exact duplicates at the same stamp.
  final shifted = <(int, EchoLyricLine)>[
    for (var i = 0; i < synced.length; i++)
      (
        i,
        EchoLyricLine(
          start: _shifted(synced[i].start!, offsetMs),
          text: synced[i].text,
          words: [
            for (final w in synced[i].words)
              EchoLyricWord(
                text: w.text,
                start: w.start == null ? null : _shifted(w.start!, offsetMs),
              ),
          ],
        ),
      ),
  ]..sort((a, b) {
      final byStart = a.$2.start!.compareTo(b.$2.start!);
      return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
    });

  final lines = <EchoLyricLine>[];
  for (final (_, line) in shifted) {
    if (lines.isNotEmpty && lines.last.start == line.start) {
      final last = lines.last;
      if (line.text == last.text || line.text == last.secondary) {
        continue; // exact duplicate
      }
      if (last.secondary == null) {
        lines[lines.length - 1] = EchoLyricLine(
          start: last.start,
          text: last.text,
          secondary: line.text,
          words: last.words,
        );
        continue;
      }
      continue; // third text at one stamp: dropped, not guessed
    }
    lines.add(line);
  }
  if (lines.isEmpty) return null;
  return EchoLyrics(
    kind: EchoLyricsKind.synced,
    lines: lines,
    title: title,
    artist: artist,
    truncated: truncated,
  );
}

Duration _shifted(Duration stamp, int offsetMs) {
  final shifted = stamp - Duration(milliseconds: offsetMs);
  return shifted.isNegative ? Duration.zero : shifted;
}

// ── Bridge payload mapping (extension lyrics, ronde 77) ──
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

/// Line translator seam (EA4): translates one line into
/// [targetLanguage]; throws or returns empty on failure.
typedef EchoLyricTranslator =
    Future<String> Function(String text, String targetLanguage);
/// Translates lines that have no bilingual secondary yet
/// (EA4), preserving stamps/words. Identical lines are
/// translated once (choruses), at most [maxLines] unique
/// lines are sent, concurrency is bounded, and a failed
/// line simply keeps no secondary — the original is never
/// replaced or hidden. Returns null when nothing was
/// translated, so the caller can say so honestly.
Future<EchoLyrics?> translateEchoLyrics(
  EchoLyrics lyrics, {
  required EchoLyricTranslator translator,
  required String targetLanguage,
  int maxLines = 200,
}) async {
  final wanted = <String>{};
  for (final line in lyrics.lines) {
    if (line.secondary == null && line.text.trim().isNotEmpty) {
      wanted.add(line.text);
      if (wanted.length >= maxLines) break;
    }
  }
  if (wanted.isEmpty) return null;
  final queue = wanted.toList();
  final results = <String, String>{};
  var cursor = 0;
  Future<void> worker() async {
    while (cursor < queue.length) {
      final text = queue[cursor++];
      try {
        final translated = (await translator(text, targetLanguage)).trim();
        // A translation identical to the source adds no
        // information (already in the target language).
        if (translated.isNotEmpty && translated != text) {
          results[text] = translated;
        }
      } catch (_) {
        // Best effort per line, like subtitle translation.
      }
    }
  }

  await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  if (results.isEmpty) return null;
  return lyrics.withTranslations([
    for (final line in lyrics.lines) results[line.text],
  ]);
}
