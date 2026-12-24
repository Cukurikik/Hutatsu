/// One fetched WebVTT segment of an HLS subtitle rendition.
class VttSegment {
  const VttSegment({required this.text, required this.startSeconds});

  final String text;

  /// Where this segment begins on the media timeline, summed from the
  /// playlist's `#EXTINF` durations.
  final double startSeconds;
}

final RegExp _cueLine = RegExp(
  r'^((?:\d+:)?\d{1,2}:\d{2}[.,]\d{1,3})\s*-->\s*((?:\d+:)?\d{1,2}:\d{2}[.,]\d{1,3})(.*)$',
);

final _vttLineBreak = RegExp(r'\r?\n');

/// Seconds for a `HH:MM:SS.mmm` / `MM:SS.mmm` timestamp, or null if unparseable.
double? parseVttTimestamp(String s) {
  final parts = s.trim().replaceAll(',', '.').split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final secs = double.tryParse(parts.last);
  // A segment is untrusted text: NaN/Infinity/negative seconds and a
  // seconds field of 60+ are malformed, not a cue to place at 0.
  if (secs == null || !secs.isFinite || secs < 0 || secs >= 60) return null;
  final mins = int.tryParse(parts[parts.length - 2]);
  if (mins == null || mins < 0) return null;
  // Minutes may exceed 59 only in the short MM:SS form; with an hours
  // field present, 00:90:00 is malformed rather than 90 minutes.
  if (parts.length == 3 && mins >= 60) return null;
  final hours = parts.length == 3 ? int.tryParse(parts[0]) : 0;
  if (hours == null || hours < 0) return null;
  // Double math on purpose: hours * 3600 in int wraps negative for a
  // huge hours field, which would fabricate a cue before the start.
  final total = hours * 3600.0 + mins * 60.0 + secs;
  return total.isFinite ? total : null;
}

String _fmt(double t) {
  final clamped = t < 0 ? 0.0 : t;
  final h = clamped ~/ 3600;
  final m = (clamped % 3600) ~/ 60;
  final s = clamped % 60;
  final ss = s.toStringAsFixed(3).padLeft(6, '0');
  return '${h.toString().padLeft(2, '0')}:'
      '${m.toString().padLeft(2, '0')}:$ss';
}

/// Joins HLS WebVTT segments into one playable file.
///
/// Not a concatenation. Every segment carries its own `WEBVTT` header and an
/// `X-TIMESTAMP-MAP`, and a player stops at the second header it meets — glue
/// them together and you get the first few seconds of subtitles and nothing
/// after, which looks exactly like "subtitles are broken".
///
/// Segment cue times come in two flavours and the playlist does not say which:
///   * ALREADY on the media timeline (the common VOD case) — kept as they are;
///   * relative to the segment's own start — shifted by [VttSegment.startSeconds].
///
/// Told apart by looking: a segment whose cues start a full second before the
/// segment itself does cannot be on the media timeline, so it must be relative.
/// Judged per segment, because a stream can be inconsistent.
///
/// Cue payloads, positioning settings and `NOTE` blocks pass through untouched.
String mergeWebVtt(List<VttSegment> segments) {
  final out = StringBuffer('WEBVTT\n');
  for (final seg in segments) {
    final lines = seg.text.split(_vttLineBreak);

    // Does this segment speak in its own time, or the media's?
    var earliest = double.infinity;
    for (final line in lines) {
      final m = _cueLine.firstMatch(line.trim());
      if (m == null) continue;
      final t = parseVttTimestamp(m.group(1)!);
      if (t != null && t < earliest) earliest = t;
    }
    // startSeconds is summed from the playlist's EXTINF durations,
    // which are untrusted: Infinity/NaN/negative must not become an
    // offset (formatting Infinity throws and loses the whole track,
    // a negative offset fabricates cues before the segment). Keep
    // such cues where they are instead of shifting them.
    final segStart =
        seg.startSeconds.isFinite && seg.startSeconds >= 0
            ? seg.startSeconds
            : 0.0;
    final relative = earliest.isFinite && earliest + 1.0 < segStart;
    final offset = relative ? segStart : 0.0;

    var wroteAnything = false;
    var droppingCuePayload = false;
    for (final raw in lines) {
      final line = raw.trimRight();
      final t = line.trim();
      // Each segment's own header and timing map belong to that segment only.
      if (t.startsWith('WEBVTT')) continue;
      if (t.startsWith('X-TIMESTAMP-MAP')) continue;
      final m = _cueLine.firstMatch(t);
      if (m != null) {
        final start = parseVttTimestamp(m.group(1)!);
        final end = parseVttTimestamp(m.group(2)!);
        // Malformed cue — drop it and its payload. An end at or before
        // the start is malformed too, and a shifted time that is no
        // longer finite cannot be formatted without throwing.
        if (start == null ||
            end == null ||
            end <= start ||
            !(start + offset).isFinite ||
            !(end + offset).isFinite) {
          droppingCuePayload = true;
          continue;
        }
        droppingCuePayload = false;
        if (!wroteAnything) out.write('\n');
        wroteAnything = true;
        out.writeln(
          '${_fmt(start + offset)} --> ${_fmt(end + offset)}${m.group(3)}',
        );
        continue;
      }
      if (t.isEmpty) droppingCuePayload = false;
      if (droppingCuePayload) continue;
      if (t.isEmpty && !wroteAnything) continue; // eat the header's blank lines
      if (wroteAnything) out.writeln(line);
    }
  }
  return out.toString();
}
