/// Local subtitle re-synchronisation: constant offset and/or a linear
/// time scale (the frame-rate conversion case, e.g. cues timed for a
/// 25 fps encode played against 23.976 fps video drift further out the
/// longer the episode runs — no constant offset can fix that).
///
/// Handles SRT and WebVTT (`00:01:02,500 --> …` / `00:01:02.500 --> …`)
/// and ASS/SSA (`Dialogue:`/`Comment:` events, field order taken from
/// the file's own `[Events] Format:` line). Anything that is not a timing
/// line is left alone, times pushed before zero stop at zero, and a cue
/// never ends before it starts. No network, no format conversion: the
/// file keeps its own syntax, separators and text.
library;

/// Move every cue of a subtitle file by [deltaMs] (positive = later).
String shiftSubtitle(String content, int deltaMs) =>
    resyncSubtitle(content, offsetMs: deltaMs);

/// Re-time every cue as `t' = t * scale + offsetMs`.
///
/// [scale] must be finite and within a sane frame-rate-conversion band
/// (0.8–1.25 covers 23.976↔25, 23.976↔29.97 pull-down neighbours and
/// 24↔25); anything else is rejected and the content is returned
/// untouched rather than silently mangling every cue. A scale of exactly
/// 1 with a zero offset is also a no-op returning [content] as-is.
String resyncSubtitle(
  String content, {
  int offsetMs = 0,
  double scale = 1.0,
}) {
  if (!scale.isFinite || scale < 0.8 || scale > 1.25) return content;
  if (scale == 1.0 && offsetMs == 0) return content;
  int map(int ms) {
    final mapped = (ms * scale).round() + offsetMs;
    return mapped < 0 ? 0 : mapped;
  }

  return _looksLikeAss(content)
      ? _resyncAss(content, map)
      : _resyncTimed(content, map);
}

/// The scale that re-times cues authored for [sourceFps] video onto
/// [targetFps] video: a cue at time `t` in the source sits at
/// `t * sourceFps / targetFps` in the target. Null when either rate is
/// implausible or the ratio leaves the band [resyncSubtitle] accepts.
double? subtitleFpsScale({
  required double sourceFps,
  required double targetFps,
}) {
  bool plausible(double fps) => fps.isFinite && fps >= 1 && fps <= 240;
  if (!plausible(sourceFps) || !plausible(targetFps)) return null;
  final scale = sourceFps / targetFps;
  if (scale < 0.8 || scale > 1.25) return null;
  return scale;
}

/// ASS detection needs a real section header plus an event line, so an
/// SRT whose dialogue merely mentions `[Events]` is not misrouted.
bool _looksLikeAss(String content) {
  var section = false;
  var event = false;
  for (final raw in content.split('\n')) {
    final line = raw.replaceFirst('\uFEFF', '').trim().toLowerCase();
    if (line == '[events]' || line == '[script info]') section = true;
    if (line.startsWith('dialogue:') || line.startsWith('comment:')) {
      event = true;
    }
    if (section && event) return true;
  }
  return false;
}

final _stamp = RegExp(
  r'(?:(\d{1,2}):)?(\d{1,2}):(\d{2})([.,])(\d{1,3})\s*-->\s*'
  r'(?:(\d{1,2}):)?(\d{1,2}):(\d{2})([.,])(\d{1,3})',
);

int _ms(String? h, String m, String s, String ms) =>
    ((int.parse(h ?? '0') * 60 + int.parse(m)) * 60 + int.parse(s)) * 1000 +
    // Fractions may be written short (".5" = 500 ms); pad on the right.
    int.parse(ms.padRight(3, '0'));

String _fmt(int total, String sep) {
  final t = total < 0 ? 0 : total;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t ~/ 3600000)}:${two(t ~/ 60000 % 60)}:${two(t ~/ 1000 % 60)}'
      '$sep${(t % 1000).toString().padLeft(3, '0')}';
}

String _resyncTimed(String content, int Function(int) map) =>
    content.replaceAllMapped(_stamp, (m) {
      final start = map(_ms(m[1], m[2]!, m[3]!, m[5]!));
      var end = map(_ms(m[6], m[7]!, m[8]!, m[10]!));
      if (end < start) end = start;
      return '${_fmt(start, m[4]!)} --> ${_fmt(end, m[9]!)}';
    });

final _assTime = RegExp(r'^(\d+):(\d{2}):(\d{2})\.(\d{2})$');

int? _assMs(String raw) {
  final m = _assTime.firstMatch(raw.trim());
  if (m == null) return null;
  return _ms(m[1], m[2]!, m[3]!, '${m[4]}0');
}

String _fmtAss(int totalMs) {
  // ASS stores centiseconds; round to the nearest one instead of
  // truncating, so a +1235 ms shift lands on .24, not .23.
  final cs = (totalMs / 10).round();
  final t = cs * 10;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t ~/ 3600000}:${two(t ~/ 60000 % 60)}:${two(t ~/ 1000 % 60)}'
      '.${two(cs % 100)}';
}

String _resyncAss(String content, int Function(int) map) {
  final lines = content.split('\n');
  var inEvents = false;
  var startIndex = 1;
  var endIndex = 2;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    final lower = trimmed.toLowerCase();
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
      inEvents = lower == '[events]';
      continue;
    }
    if (!inEvents) continue;
    if (lower.startsWith('format:')) {
      final fields = [
        for (final f in trimmed.substring(7).split(','))
          f.trim().toLowerCase(),
      ];
      final s = fields.indexOf('start');
      final e = fields.indexOf('end');
      if (s >= 0 && e >= 0) {
        startIndex = s;
        endIndex = e;
      }
      continue;
    }
    final isDialogue = lower.startsWith('dialogue:');
    final isComment = lower.startsWith('comment:');
    if (!isDialogue && !isComment) continue;
    final colon = line.indexOf(':');
    // Keep the conventional space after "Dialogue:" even when Start is
    // the first Format field and gets rewritten.
    final head = line.substring(0, colon + 1) +
        (colon + 1 < line.length && line[colon + 1] == ' ' ? ' ' : '');
    // Text is the last Format field and may contain commas; split only
    // far enough to reach Start/End, then keep the remainder verbatim.
    final needed = (startIndex > endIndex ? startIndex : endIndex) + 1;
    final parts = _splitFirst(line.substring(head.length), needed + 1);
    if (parts.length <= startIndex || parts.length <= endIndex) continue;
    final start = _assMs(parts[startIndex]);
    final end = _assMs(parts[endIndex]);
    if (start == null || end == null) continue;
    final newStart = map(start);
    var newEnd = map(end);
    if (newEnd < newStart) newEnd = newStart;
    parts[startIndex] = _fmtAss(newStart);
    parts[endIndex] = _fmtAss(newEnd);
    lines[i] = '$head${parts.join(',')}';
  }
  return lines.join('\n');
}

/// Split [value] on commas into at most [count] pieces; the last piece
/// keeps any remaining commas untouched.
List<String> _splitFirst(String value, int count) {
  final out = <String>[];
  var rest = value;
  while (out.length < count - 1) {
    final comma = rest.indexOf(',');
    if (comma < 0) break;
    out.add(rest.substring(0, comma));
    rest = rest.substring(comma + 1);
  }
  out.add(rest);
  return out;
}
