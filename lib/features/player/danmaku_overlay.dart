import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';

/// Danmaku (bullet-comment) overlay seam for the player, backed by
/// canvas_danmaku 0.3.4 (exact pin, MIT, pure Dart/Flutter — no native
/// code, so no ABI split).
///
/// Binding rules for this seam:
/// * Default OFF: nothing renders unless the host passes an explicit
///   opt-in AND the fail-closed [DanmakuGateContext] is open.
/// * Kids profile, incognito, an unloaded identity, or unproven-safe
///   content without the 18+ toggle keeps the overlay hidden and
///   rejects new items.
/// * Active items are capped ([kDanmakuMaxActiveItems]); item text is
///   sanitised and length-capped, and is never logged anywhere here.
/// * The overlay pauses with the player and drops items offered while
///   paused (danmaku is timed to playback; a stale queue surfacing on
///   resume would be wrong).
/// * Only scroll/top/bottom items are exposed. The package's "special"
///   positioned/rotated items are deliberately not part of this seam.
///
/// Provider wiring lives in danmaku_provider.dart: the player mounts
/// this overlay with the real gate/opt-in/playing state and a feed
/// controller that providers reach only through
/// [DanmakuOverlayController.add].
const int kDanmakuMaxActiveItems = 120;
const int kDanmakuMaxTextLength = 100;

/// Item kinds this seam accepts (mapped onto the package's types).
enum HutatsuDanmakuType { scroll, top, bottom }

/// One danmaku item offered by a host feed.
class HutatsuDanmakuItem {
  const HutatsuDanmakuItem(
    this.text, {
    this.type = HutatsuDanmakuType.scroll,
    this.color = Colors.white,
  });

  final String text;
  final HutatsuDanmakuType type;
  final Color color;
}

/// Sanitises danmaku text for display: control characters (including
/// newlines/tabs) become spaces, bidi-override and zero-width controls
/// are removed (unmoderated text must not spoof its own rendering),
/// runs of whitespace collapse, and the result is capped at
/// [kDanmakuMaxTextLength] runes. Returns null when nothing
/// displayable remains. The text is never logged.
String? sanitizeDanmakuText(String raw) {
  final cleaned = raw
      .replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'), '')
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return null;
  final runes = cleaned.runes;
  if (runes.length <= kDanmakuMaxTextLength) return cleaned;
  return String.fromCharCodes(runes.take(kDanmakuMaxTextLength)).trimRight();
}

/// Whether the danmaku opt-in may be turned ON from settings.
///
/// This is the identity half of [DanmakuGateContext.canShow]: a loaded
/// identity, a non-Kids profile, and incognito off. The content half
/// (proven-safe title or the 18+ toggle) is per-title and stays a
/// playback-time check, so enabling the opt-in here never by itself
/// shows danmaku on an unproven-safe title. Turning the opt-in OFF is
/// always allowed and does not consult this gate.
bool danmakuOptInCanEnable({
  required bool identityLoaded,
  required bool isKidsProfile,
  required bool incognito,
}) => identityLoaded && !isKidsProfile && !incognito;

/// Fail-closed gate for showing danmaku. Every default is the closed
/// value, mirroring the managed-extension and backup plugin gates: a
/// host that cannot prove identity/profile/content state gets no
/// danmaku, never a guess.
class DanmakuGateContext {
  const DanmakuGateContext({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.provenSafeContent = false,
    this.adultToggleOn = false,
  });

  /// The profile store has loaded for the current user.
  final bool identityLoaded;

  /// The active profile is a Kids profile.
  final bool isKidsProfile;

  /// Incognito mode is on.
  final bool incognito;

  /// Positive evidence the playing title is non-adult (the Live
  /// Activity proven-safe rule). Unknown is false.
  final bool provenSafeContent;

  /// The user's 18+ (NSFW) toggle is on. Required whenever the
  /// content is not proven safe, because danmaku text itself is
  /// unmoderated user content.
  final bool adultToggleOn;

  /// Whether danmaku may show in this state (the opt-in is separate;
  /// see [DanmakuOverlay.optIn]).
  bool get canShow =>
      identityLoaded &&
      !isKidsProfile &&
      !incognito &&
      (provenSafeContent || adultToggleOn);

  @override
  bool operator ==(Object other) =>
      other is DanmakuGateContext &&
      other.identityLoaded == identityLoaded &&
      other.isKidsProfile == isKidsProfile &&
      other.incognito == incognito &&
      other.provenSafeContent == provenSafeContent &&
      other.adultToggleOn == adultToggleOn;

  @override
  int get hashCode => Object.hash(
    identityLoaded,
    isKidsProfile,
    incognito,
    provenSafeContent,
    adultToggleOn,
  );
}

/// Host-facing handle for feeding a mounted [DanmakuOverlay].
///
/// [add] returns false — dropping the item silently, without logging
/// its text — when the overlay is unmounted, gated off, paused, over
/// the active-item cap, or the text sanitises to nothing.
class DanmakuOverlayController {
  DanmakuOverlayController({this.maxActiveItems = kDanmakuMaxActiveItems});

  /// Hard cap on simultaneously active items.
  final int maxActiveItems;

  DanmakuController<void>? _inner;
  bool _accepting = false;
  bool _playing = false;

  /// Whether a [DanmakuOverlay] is currently mounted and gated open.
  bool get attached => _inner != null && _accepting;

  /// Whether the underlying danmaku ticker is running.
  bool get running => _inner?.running ?? false;

  /// Items currently on screen across all kinds.
  int get activeCount {
    final inner = _inner;
    if (inner == null) return 0;
    return inner.scrollDanmaku.length +
        inner.staticDanmaku.length +
        inner.specialDanmaku.length;
  }

  /// Offers one item. See the class doc for every drop condition.
  bool add(HutatsuDanmakuItem item) {
    final inner = _inner;
    if (inner == null || !_accepting || !_playing) return false;
    if (activeCount >= maxActiveItems) return false;
    final text = sanitizeDanmakuText(item.text);
    if (text == null) return false;
    inner.addDanmaku(
      DanmakuContentItem<void>(
        text,
        color: item.color,
        type: switch (item.type) {
          HutatsuDanmakuType.scroll => DanmakuItemType.scroll,
          HutatsuDanmakuType.top => DanmakuItemType.top,
          HutatsuDanmakuType.bottom => DanmakuItemType.bottom,
        },
      ),
    );
    return true;
  }

  /// Removes every on-screen item.
  void clear() => _inner?.clear();

  void _attach(DanmakuController<void> inner, {required bool playing}) {
    _inner = inner;
    _accepting = true;
    _playing = playing;
    if (!playing) inner.pause();
  }

  void _detach(DanmakuController<void> inner) {
    if (!identical(_inner, inner)) return;
    _inner = null;
    _accepting = false;
    _playing = false;
  }

  void _setPlaying(bool playing) {
    _playing = playing;
    final inner = _inner;
    if (inner == null || !_accepting) return;
    if (playing) {
      inner.resume();
    } else {
      inner.pause();
    }
  }
}

/// The danmaku layer itself. Renders nothing at all unless [optIn] is
/// true and [gate] is open; while hidden it also rejects and clears
/// items, so a gate closing mid-playback (Kids switch, incognito on,
/// 18+ toggle off) takes the layer down immediately.
class DanmakuOverlay extends StatefulWidget {
  const DanmakuOverlay({
    super.key,
    required this.gate,
    this.optIn = false,
    this.playing = false,
    this.controller,
    this.option = const DanmakuOption(area: 0.5, duration: 8, opacity: 0.85),
  });

  final DanmakuGateContext gate;

  /// Explicit user opt-in. Default OFF.
  final bool optIn;

  /// Whether the player is currently playing; the danmaku ticker
  /// pauses and resumes with it.
  final bool playing;

  /// Optional feed handle for the host/provider.
  final DanmakuOverlayController? controller;

  /// Rendering options, fixed at mount (the package screen does not
  /// apply option changes to a live layer). The default keeps danmaku
  /// in the top half of the frame so subtitles stay readable.
  final DanmakuOption option;

  bool get _visible => optIn && gate.canShow;

  @override
  State<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

class _DanmakuOverlayState extends State<DanmakuOverlay> {
  DanmakuController<void>? _inner;

  @override
  void didUpdateWidget(DanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final inner = _inner;
      if (inner != null) {
        oldWidget.controller?._detach(inner);
        if (widget._visible) {
          widget.controller?._attach(inner, playing: widget.playing);
        }
      }
    }
    if (oldWidget._visible && !widget._visible) {
      // Gate/opt-in closed: clear before the screen unmounts so no
      // item can linger, and stop accepting new ones.
      _inner?.clear();
      _inner?.pause();
      final inner = _inner;
      if (inner != null) widget.controller?._detach(inner);
      _inner = null;
    } else if (widget._visible && oldWidget.playing != widget.playing) {
      widget.controller?._setPlaying(widget.playing);
      if (widget.controller == null) {
        if (widget.playing) {
          _inner?.resume();
        } else {
          _inner?.pause();
        }
      }
    }
  }

  @override
  void dispose() {
    final inner = _inner;
    if (inner != null) widget.controller?._detach(inner);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget._visible) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: DanmakuScreen<void>(
          option: widget.option,
          createdController: (inner) {
            _inner = inner;
            widget.controller?._attach(inner, playing: widget.playing);
            if (widget.controller == null && !widget.playing) {
              inner.pause();
            }
          },
        ),
      ),
    );
  }
}
