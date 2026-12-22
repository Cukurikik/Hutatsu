import 'dart:convert';

import '../time/calendar_day.dart';
import 'schedule_models.dart';

/// Why a schedule calendar export is closed. Fail-closed: anything but
/// [ok] produces no ICS at all — no partial file, no profile data.
enum IcsExportGate { ok, identityNotLoaded, kids, incognito, empty }

/// Live gate inputs, resolved by the caller at tap time.
typedef IcsGateInputs = ({bool identityLoaded, bool isKids, bool incognito});

IcsExportGate icsExportGate(IcsGateInputs inputs) {
  if (!inputs.identityLoaded) return IcsExportGate.identityNotLoaded;
  if (inputs.isKids) return IcsExportGate.kids;
  if (inputs.incognito) return IcsExportGate.incognito;
  return IcsExportGate.ok;
}

class IcsExportResult {
  const IcsExportResult(this.gate, this.ics, this.eventCount);
  final IcsExportGate gate;

  /// The calendar text, or null when [gate] is not [IcsExportGate.ok].
  final String? ics;
  final int eventCount;
}

const int kIcsMaxEvents = 500;
const int kIcsMaxTitleChars = 200;

/// Builds an RFC 5545 calendar from schedule rows already loaded on
/// screen — no fetch, no profile/account fields, no synopsis. Airing
/// rows already exclude adult titles at the service; the Kids gate
/// above closes the whole export regardless. Titles are escaped and
/// capped; UIDs carry ids/times only, never title text.
IcsExportResult buildScheduleIcs({
  required IcsGateInputs gate,
  required List<AiringEntry> airing,
  required List<ComingSoonEntry> comingSoon,
  required DateTime now,
}) {
  final verdict = icsExportGate(gate);
  if (verdict != IcsExportGate.ok) return IcsExportResult(verdict, null, 0);

  final stamp = _utcStamp(now);
  final events = <({DateTime start, String uid, List<String> lines})>[];
  final seen = <String>{};

  final airingSorted = [...airing]
    ..sort((a, b) => a.airsAtLocal.compareTo(b.airsAtLocal));
  for (final e in airingSorted) {
    // Keep just-aired rows (30 min grace, same as the LIVE label).
    if (e.airsAtLocal.isBefore(now.subtract(const Duration(minutes: 30)))) {
      continue;
    }
    final title = _cleanTitle(e.title);
    if (title.isEmpty) continue;
    final uid = 'airing-${e.malId?.value ?? 'x${_titleHash(title)}'}-'
        '${e.episode}-${e.airsAtLocal.toUtc().millisecondsSinceEpoch}@hutatsu';
    if (!seen.add(uid)) continue;
    final summary = e.episode > 0 ? '$title — Episode ${e.episode}' : title;
    events.add((
      start: e.airsAtLocal,
      uid: uid,
      lines: [
        'BEGIN:VEVENT',
        'UID:$uid',
        'DTSTAMP:$stamp',
        'DTSTART:${_utcStamp(e.airsAtLocal)}',
        'DTEND:${_utcStamp(e.airsAtLocal.add(const Duration(minutes: 30)))}',
        'SUMMARY:${_escapeText(summary)}',
        'END:VEVENT',
      ],
    ));
  }

  // Siklus75 RB3 luna: now adalah instant; hari lokalnya
  // lewat localDayOf, bukan field y/m/d mentah (instant
  // UTC dekat tengah malam salah hari).
  final today = localDayOf(now);
  final soonSorted = [...comingSoon]
    ..sort((a, b) => (a.releaseDate ?? today).compareTo(b.releaseDate ?? today));
  for (final e in soonSorted) {
    final date = e.releaseDate;
    if (date == null) continue;
    final day = DateTime(date.year, date.month, date.day);
    if (day.isBefore(today)) continue;
    final title = _cleanTitle(e.title);
    if (title.isEmpty) continue;
    final rawLabel = e.episodeLabel?.trim();
    final label = (rawLabel == null || rawLabel.isEmpty)
        ? null
        : _cleanTitle(rawLabel);
    final timed = date.hour != 0 || date.minute != 0 || date.second != 0;
    final uid = 'soon-${e.isTv ? 'tv' : 'movie'}-${e.tmdbId.value}-'
        '${_dateStamp(day)}-${label ?? 'release'}@hutatsu';
    if (!seen.add(uid)) continue;
    final summary = label != null ? '$title — $label' : title;
    events.add((
      start: timed ? date : day,
      uid: uid,
      lines: [
        'BEGIN:VEVENT',
        'UID:$uid',
        'DTSTAMP:$stamp',
        if (timed) ...[
          'DTSTART:${_utcStamp(date)}',
          'DTEND:${_utcStamp(date.add(const Duration(hours: 1)))}',
        ] else ...[
          'DTSTART;VALUE=DATE:${_dateStamp(day)}',
          'DTEND;VALUE=DATE:${_dateStamp(addCalendarDays(day, 1))}',
        ],
        'SUMMARY:${_escapeText(summary)}',
        'END:VEVENT',
      ],
    ));
  }

  events.sort((a, b) {
    final d = a.start.compareTo(b.start);
    return d != 0 ? d : a.uid.compareTo(b.uid);
  });
  final kept = events.take(kIcsMaxEvents).toList();
  if (kept.isEmpty) {
    return const IcsExportResult(IcsExportGate.empty, null, 0);
  }

  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Hutatsu//Schedule//EN',
    'CALSCALE:GREGORIAN',
    for (final e in kept) ...e.lines,
    'END:VCALENDAR',
  ];
  final folded = lines.map(_foldLine).join('\r\n');
  return IcsExportResult(IcsExportGate.ok, '$folded\r\n', kept.length);
}

String _cleanTitle(String raw) {
  final noControls = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
  final collapsed = noControls.replaceAll(RegExp(r'\s+'), ' ');
  final runes = collapsed.runes;
  if (runes.length <= kIcsMaxTitleChars) return collapsed;
  return String.fromCharCodes(runes.take(kIcsMaxTitleChars)).trimRight();
}

/// RFC 5545 TEXT escaping: backslash, semicolon, comma, newline.
String _escapeText(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\r\n', '\\n')
    .replaceAll('\n', '\\n')
    .replaceAll('\r', '\\n');

String _utcStamp(DateTime t) {
  final u = t.toUtc();
  String p(int v, [int w = 2]) => v.toString().padLeft(w, '0');
  return '${p(u.year, 4)}${p(u.month)}${p(u.day)}'
      'T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}

String _dateStamp(DateTime t) {
  String p(int v, [int w = 2]) => v.toString().padLeft(w, '0');
  return '${p(t.year, 4)}${p(t.month)}${p(t.day)}';
}

/// RFC 5545 folding: physical lines at most 75 octets, continuation
/// lines start with one space. Folds on rune boundaries so multi-byte
/// titles never split a UTF-8 sequence.
String _foldLine(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = StringBuffer();
  var budget = 75;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final bytes = utf8.encode(ch).length;
    if (bytes > budget) {
      out.write('\r\n ');
      budget = 74;
    }
    out.write(ch);
    budget -= bytes;
  }
  return out.toString();
}

/// FNV-1a over the title: stable across runs, keeps raw title text out
/// of UIDs while separating same-slot rows that have no catalog id.
String _titleHash(String title) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(title)) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
