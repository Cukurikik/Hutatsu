/// Rendering seam for Echo synced lyrics via `flutter_lyric`.
///
/// This adapter is deliberately downstream of
/// [resolveEchoLyrics]: it never parses raw LRC itself (the
/// package parser would accept metadata tags, URLs and other
/// shapes the declarative seam refuses), never fetches anything,
/// and re-checks the profile/privacy gate immediately before a
/// document is handed to the renderer. A blocked gate therefore
/// produces no document and no mounted lyric view at all, and a
/// gate that closes while lyrics are on screen purges the
/// controller instead of merely hiding the widget.
///
/// No track title, artist, album, plugin id or language tag is
/// copied into the rendered document, and nothing here logs
/// lyric text.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

import 'echo_declarative_lyrics.dart';

/// Builds the renderable document for an already-resolved
/// [resolution], or null when lyrics must not be shown.
///
/// Fail-closed on every axis, independently of how the
/// resolution was produced: identity not loaded, Kids profile,
/// incognito, a blocked resolution, no candidate, an explicit
/// candidate under a closed 18+ gate, and a track whose explicit
/// status is explicit *or unknown* ([trackExplicit] null) under
/// a closed 18+ gate all return null.
LyricDocument? echoLyricDocumentFor({
  required EchoLyricsGateContext gate,
  required bool? trackExplicit,
  required EchoLyricsResolution resolution,
}) {
  if (!gate.identityLoaded || gate.isKids || gate.incognito) {
    return null;
  }
  if (resolution.blockReason != null) return null;
  if ((trackExplicit ?? true) && !gate.adultContentEnabled) {
    return null;
  }
  final candidate = resolution.candidate;
  if (candidate == null) return null;
  if (candidate.isExplicit && !gate.adultContentEnabled) {
    return null;
  }
  if (candidate.lines.isEmpty) return null;
  final declaredMs = candidate.declaredDurationMs;
  final lines = <LyricLine>[
    for (var i = 0; i < candidate.lines.length; i++)
      LyricLine(
        start: Duration(milliseconds: candidate.lines[i].startMs),
        // A line ends where the next begins. The last line
        // ends at the candidate's declared duration when that
        // is present and after its start (so a karaoke sweep
        // can run across it); otherwise it stays open-ended
        // rather than inventing a duration. Empty-text lines
        // stay as instrumental breaks, exactly as the seam
        // validated them.
        end: i + 1 < candidate.lines.length
            ? Duration(milliseconds: candidate.lines[i + 1].startMs)
            : (declaredMs != null &&
                    declaredMs > candidate.lines[i].startMs
                ? Duration(milliseconds: declaredMs)
                : null),
        text: candidate.lines[i].text,
      ),
  ];
  // Tags stay empty on purpose: no title/artist/album/plugin
  // metadata crosses into the renderer.
  return LyricDocument(lines: lines, offset: Duration.zero);
}

/// Karaoke preset: a progressive highlight sweep across the
/// active line, proportional to that line's duration.
///
/// Honest scope: Echo lyric data carries timing per line
/// only, never per word, so the sweep is line-proportional,
/// not word-accurate. `simulateTiming` is what makes the
/// renderer derive per-grapheme segments from the line's
/// start/end; without it (and without word timings) the
/// highlight has no segments to sweep and stays invisible.
/// Every other field of [base] is preserved; only the
/// highlight and the simulated timing change.
LyricPreset echoKaraokePreset({
  required Color highlightColor,
  LyricPreset? base,
  double tailFadeWidth = 24,
}) {
  final preset = base ?? const LyricPreset();
  final effects = preset.wordEffects;
  return preset.copyWith(
    highlight: LyricHighlight.solid(
      highlightColor,
      tailFadeWidth: tailFadeWidth,
    ),
    wordEffects: LyricWordEffects(
      lift: effects.lift,
      liftDuration: effects.liftDuration,
      floatAmplitude: effects.floatAmplitude,
      floatPeriod: effects.floatPeriod,
      floatStagger: effects.floatStagger,
      floatMode: effects.floatMode,
      simulateTiming: true,
    ),
  );
}

/// Synced-lyrics view for Echo, backed by `flutter_lyric`.
///
/// The host keeps owning playback: it passes the current
/// [position] (or a [positionListenable] for a live player
/// position) and this widget only mirrors it into the lyric
/// controller. When the gate blocks lyrics the widget renders
/// nothing and the controller is cleared, so no lyric text
/// remains reachable through the view or its semantics.
class EchoSyncedLyricsView extends StatefulWidget {
  const EchoSyncedLyricsView({
    super.key,
    required this.gate,
    required this.trackExplicit,
    required this.resolution,
    this.position = Duration.zero,
    this.positionListenable,
    this.preset,
  });

  final EchoLyricsGateContext gate;

  /// Explicit status of the track; null means unknown and is
  /// treated as explicit (fail-closed) unless the 18+ gate is
  /// open.
  final bool? trackExplicit;
  final EchoLyricsResolution resolution;
  final Duration position;
  final ValueListenable<Duration>? positionListenable;
  final LyricPreset? preset;

  @override
  State<EchoSyncedLyricsView> createState() =>
      _EchoSyncedLyricsViewState();
}

class _EchoSyncedLyricsViewState extends State<EchoSyncedLyricsView> {
  final LyricController _controller = LyricController();
  int? _loadedFingerprint;
  bool _hasDocument = false;

  Duration get _effectivePosition =>
      widget.positionListenable?.value ?? widget.position;

  static int _fingerprint(EchoLyricsCandidate candidate) =>
      Object.hash(
        candidate.pluginId,
        candidate.declaredDurationMs,
        Object.hashAll(
          candidate.lines.map((l) => Object.hash(l.startMs, l.text)),
        ),
      );

  void _sync() {
    final document = echoLyricDocumentFor(
      gate: widget.gate,
      trackExplicit: widget.trackExplicit,
      resolution: widget.resolution,
    );
    if (document == null) {
      if (_hasDocument) {
        // Gate closed (or lyrics withdrawn): purge the text from
        // the controller, do not just unmount the view.
        _controller.clear();
        _hasDocument = false;
        _loadedFingerprint = null;
      }
      return;
    }
    final fingerprint = _fingerprint(widget.resolution.candidate!);
    if (!_hasDocument || fingerprint != _loadedFingerprint) {
      _controller.loadDocument(document);
      _hasDocument = true;
      _loadedFingerprint = fingerprint;
    }
    if (_controller.position != _effectivePosition) {
      _controller.setPosition(_effectivePosition);
    }
  }

  void _onPositionChanged() {
    if (!mounted || !_hasDocument) return;
    final position = _effectivePosition;
    if (_controller.position != position) {
      _controller.setPosition(position);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.positionListenable?.addListener(_onPositionChanged);
    _sync();
  }

  @override
  void didUpdateWidget(EchoSyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      oldWidget.positionListenable?.removeListener(_onPositionChanged);
      widget.positionListenable?.addListener(_onPositionChanged);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.positionListenable?.removeListener(_onPositionChanged);
    _controller.clear();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasDocument) return const SizedBox.shrink();
    // The renderer's viewport already exposes the active line
    // as a semantics label; that only exists while a document
    // is loaded, i.e. while the gate is open.
    return LyricView(controller: _controller, preset: widget.preset);
  }
}
