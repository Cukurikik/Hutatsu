import 'dart:convert';

/// One airing instant offered for calendar export.
///
/// Deliberately minimal by construction: title, episode, instant, and
/// the adult flag are all an exported calendar event may carry. There
/// is no field for an account, profile, token, cover, synopsis, or
/// stream/source URL, so none of those can leak into the .ics file.
class IcsAiringEvent {
  const IcsAiringEvent({
    required this.title,
    required this.episode,
    required this.airsAt,
    this.isAdult = false,
  });

  final String title;

  /// 0 when the episode number is unknown.
  final int episode;

  /// Airing instant; any zone, converted to UTC on export.
  final DateTime airsAt;

  /// Adult titles are excluded unless the 18+ catalogue toggle is on.
  final bool isAdult;
}

/// Why an export produced nothing. Every gate fails closed.
enum AiringIcsBlock { identityNotLoaded, kids, incognito, empty }

class AiringIcsOutcome {
  const AiringIcsOutcome._({
    this.ics,
    this.block,
    this.eventCount = 0,
    this.truncated = false,
  });

  /// RFC 5545 calendar text (CRLF line endings), or null when blocked.
  final String? ics;
  final AiringIcsBlock? block;
  final int eventCount;

  /// True when more events qualified than the cap allowed.
  final bool truncated;

  bool get isBlocked => ics == null;
}

/// Hard cap so a runaway feed cannot produce an unbounded file.
const int kAiringIcsMaxEvents = 200;

/// Builds a privacy-safe .ics (RFC 5545) of followed airing episodes.
///
/// Fail-closed, in order: identity not loaded, Kids profile, then
/// incognito each block the whole export (nothing is written). Adult
/// events are dropped unless [allowAdult] (the 18+ catalogue toggle)
/// is on; Kids blocks regardless. Events are deduplicated, sorted by
/// instant, and capped at [maxEvents]. UIDs are a stable hash of
/// title+episode+instant only — no user identity enters them, and
/// re-exporting the same schedule yields the same UIDs so calendar
/// apps update instead of duplicating.
AiringIcsOutcome buildAiringIcs({
  required List<IcsAiringEvent> events,
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
  required bool allowAdult,
  required DateTime nowUtc,
  int maxEvents = kAiringIcsMaxEvents,
}) {
  if (!identityLoaded) {
    return const AiringIcsOutcome._(block: AiringIcsBlock.identityNotLoaded);
  }
  if (isKids) {
    return const AiringIcsOutcome._(block: AiringIcsBlock.kids);
  }
  if (incognito) {
    return const AiringIcsOutcome._(block: AiringIcsBlock.incognito);
  }

  final seen = <String>{};
  final kept = <({IcsAiringEvent event, String title, String uid})>[];
  for (final event in events) {
    if (event.isAdult && !allowAdult) continue;
    if (event.episode < 0) continue;
    final title = _cleanTitle(event.title);
    if (title.isEmpty) continue;
    final uid = _uid(title, event.episode, event.airsAt.toUtc());
    if (!seen.add(uid)) continue;
    kept.add((event: event, title: title, uid: uid));
  }
  kept.sort((a, b) {
    final byTime = a.event.airsAt.compareTo(b.event.airsAt);
    if (byTime != 0) return byTime;
    final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    if (byTitle != 0) return byTitle;
    return a.event.episode.compareTo(b.event.episode);
  });
  if (kept.isEmpty) {
    return const AiringIcsOutcome._(block: AiringIcsBlock.empty);
  }
  final cap = maxEvents < 1 ? 1 : maxEvents;
  final truncated = kept.length > cap;
  final exported = truncated ? kept.sublist(0, cap) : kept;

  final stamp = _utcStamp(nowUtc.toUtc());
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Hutatsu//Airing Export//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:Hutatsu',
    for (final item in exported) ...[
      'BEGIN:VEVENT',
      'UID:${item.uid}',
      'DTSTAMP:$stamp',
      'DTSTART:${_utcStamp(item.event.airsAt.toUtc())}',
      'SUMMARY:${_escapeText(_summary(item.title, item.event.episode))}',
      'STATUS:CONFIRMED',
      'TRANSP:TRANSPARENT',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ];
  return AiringIcsOutcome._(
    ics: '${lines.map(_foldLine).join('\r\n')}\r\n',
    eventCount: exported.length,
    truncated: truncated,
  );
}

String _summary(String title, int episode) =>
    episode > 0 ? '$title — Episode $episode' : title;

/// Control characters (including stray CR/LF) never reach the file;
/// whitespace runs collapse so a hostile title cannot forge lines.
String _cleanTitle(String raw) => raw
    .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// RFC 5545 TEXT escaping: backslash, semicolon, comma, newline.
String _escapeText(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\r\n', '\\n')
    .replaceAll('\n', '\\n')
    .replaceAll('\r', '\\n');

String _utcStamp(DateTime utc) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}'
      '${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

/// Stable UID from public schedule facts only (title, episode,
/// instant). Two 32-bit FNV-1a hashes with different seeds give a
/// 64-bit hex id that is identical on every platform.
String _uid(String title, int episode, DateTime airsAtUtc) {
  final key =
      '${title.toLowerCase()}|$episode|'
      '${airsAtUtc.millisecondsSinceEpoch ~/ 1000}';
  final bytes = utf8.encode(key);
  int fnv(int seed) {
    var hash = seed;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  final hi = fnv(0x811C9DC5).toRadixString(16).padLeft(8, '0');
  final lo = fnv(0x01000193).toRadixString(16).padLeft(8, '0');
  return 'hutatsu-airing-$hi$lo@hutatsu.app';
}

/// RFC 5545 folding: physical lines at most 75 octets, continuations
/// start with one space, and a multi-byte UTF-8 sequence is never
/// split across lines.
String _foldLine(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = StringBuffer();
  var budget = 75;
  var used = 0;
  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (used + size > budget) {
      out.write('\r\n ');
      budget = 74;
      used = 0;
    }
    out.write(char);
    used += size;
  }
  return out.toString();
}
