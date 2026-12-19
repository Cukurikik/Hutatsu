import 'package:flutter/material.dart';

import '../../core/playback/skip_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

// Chapter markers on the player timeline (UX14).
//
// The skip data the player already fetches (AniSkip opening/ending/recap,
// IntroDB intro/credits) used to show only as anonymous notches on the seek
// bar, and only while the manual skip button was enabled. These markers turn
// that same data into labelled chapters: a shaded segment on the track, a
// notch at each boundary, and a chip under the bar that jumps to the chapter
// in one tap. Markers are information, not automation — they stay visible
// regardless of the skip/auto-skip toggles, and tapping one only seeks to
// its start (the existing skip pill still handles jumping past it).

/// One labelled chapter on the timeline, clamped to the media duration.
class ChapterMarker {
  const ChapterMarker({
    required this.start,
    required this.end,
    required this.type,
    required this.duration,
  });

  final Duration start;
  final Duration end;

  /// Source type as fetched: 'op' | 'ed' | 'recap' (plus mixed variants).
  final String type;
  final Duration duration;

  String get label => isRecapSkip(type)
      ? 'Recap'
      : isEndingSkip(type)
      ? 'Ending'
      : 'Opening';

  double get startFraction => duration.inMilliseconds <= 0
      ? 0
      : (start.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  double get endFraction => duration.inMilliseconds <= 0
      ? 0
      : (end.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  bool contains(Duration pos) => pos >= start && pos < end;

  @override
  bool operator ==(Object other) =>
      other is ChapterMarker &&
      other.start == start &&
      other.end == end &&
      other.type == type &&
      other.duration == duration;

  @override
  int get hashCode => Object.hash(start, end, type, duration);
}

/// Build timeline chapters from fetched skip intervals.
///
/// Invalid rows are dropped rather than drawn: non-positive duration, empty
/// or inverted intervals, and chapters starting at/past the end of the media
/// (a stale AniSkip row for a longer cut). Ends clamp to [duration]. Rows
/// sort by start; a duplicate start+type keeps the longest span, and a
/// chapter fully contained in an earlier same-type chapter is dropped so the
/// chip row never shows the same opening twice.
List<ChapterMarker> buildChapterMarkers(
  List<SkipInterval> intervals,
  Duration duration,
) {
  if (duration <= Duration.zero) return const [];
  final byKey = <String, ChapterMarker>{};
  for (final iv in intervals) {
    if (iv.end <= iv.start) continue;
    if (iv.start >= duration) continue;
    final start = iv.start < Duration.zero ? Duration.zero : iv.start;
    final end = iv.end > duration ? duration : iv.end;
    if (end <= start) continue;
    final marker = ChapterMarker(
      start: start,
      end: end,
      type: iv.type,
      duration: duration,
    );
    final key = '${iv.type}@${start.inMilliseconds}';
    final prev = byKey[key];
    if (prev == null || marker.end > prev.end) byKey[key] = marker;
  }
  final sorted = byKey.values.toList()
    ..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : b.end.compareTo(a.end);
    });
  final out = <ChapterMarker>[];
  for (final m in sorted) {
    final contained = out.any(
      (kept) =>
          kept.type == m.type && kept.start <= m.start && m.end <= kept.end,
    );
    if (!contained) out.add(m);
  }
  return out;
}

/// The chapter [pos] is inside, or null between chapters.
ChapterMarker? chapterMarkerAt(List<ChapterMarker> markers, Duration pos) {
  for (final m in markers) {
    if (m.contains(pos)) return m;
  }
  return null;
}

String _fmt(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final h = d.inHours;
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// One-tap chapter chips under the seek bar. The chapter the playhead is
/// inside is highlighted; tapping any chip seeks to that chapter's start.
class ChapterMarkerChips extends StatelessWidget {
  const ChapterMarkerChips({
    super.key,
    required this.markers,
    required this.position,
    required this.onJump,
  });

  final List<ChapterMarker> markers;
  final Duration position;
  final ValueChanged<ChapterMarker> onJump;

  @override
  Widget build(BuildContext context) {
    if (markers.isEmpty) return const SizedBox.shrink();
    final active = chapterMarkerAt(markers, position);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final m in markers) ...[
            Semantics(
              container: true,
              button: true,
              selected: m == active,
              label: 'Jump to ${m.label} at ${_fmt(m.start)}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onJump(m),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: m == active
                        ? AppColors.accent
                        : Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.textPrimary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        '${m.label} ${_fmt(m.start)}',
                      style: AppText.caption.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}
