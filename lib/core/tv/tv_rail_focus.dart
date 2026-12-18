import 'package:flutter/widgets.dart';

import 'tv_keys.dart';

/// Focus memory for one horizontal TV rail: the last card that held focus
/// in the row, plus a stable [FocusNode] per card index so the row can be
/// re-entered exactly where the viewer left it.
///
/// Owned by the rail's State; call [dispose] from the State's dispose.
class TvRailFocusMemory {
  final Map<int, FocusNode> _nodes = {};

  int _rememberedIndex = 0;
  bool _hasMemory = false;

  /// Index of the last card that held focus (0 before the row is visited).
  int get rememberedIndex => _rememberedIndex;

  /// Whether the viewer has actually focused a card in this row. Until
  /// then, entering the row lands on the card nearest the one above/below
  /// (plain geometric traversal); afterwards it lands on the remembered
  /// card, Leanback-style.
  bool get hasMemory => _hasMemory;

  /// The stable focus node for the card at [index], created on first use.
  FocusNode nodeFor(int index) => _nodes.putIfAbsent(
    index,
    () => FocusNode(debugLabel: 'tv-rail-card-$index'),
  );

  /// Records that the card at [index] now holds focus.
  void noteFocused(int index) {
    _rememberedIndex = index;
    _hasMemory = true;
  }

  /// Drops nodes at or past [count] after the row shrank, so a stale node
  /// can never be re-focused and the map cannot grow without bound.
  void prune(int count) {
    final stale = [
      for (final index in _nodes.keys)
        if (index >= count) index,
    ];
    var prunedFocused = false;
    for (final index in stale) {
      final node = _nodes.remove(index);
      if (node != null && node.hasFocus) {
        prunedFocused = true;
        node.unfocus();
      }
      node?.dispose();
    }
    // The focused card vanished under the viewer: land on the new last
    // card instead of dropping focus to the scope, where D-pad arrows
    // would restart traversal from an unpredictable place.
    if (prunedFocused && count > 0) {
      // Post-frame: prune runs from didUpdateWidget, and requesting focus
      // mid-build would fire focus-change setStates during the build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final last = nodeFor(count - 1);
        if (last.context != null && last.canRequestFocus) {
          last.requestFocus();
        }
      });
    }
    if (_rememberedIndex >= count && count > 0) {
      _rememberedIndex = count - 1;
    }
  }

  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    _nodes.clear();
  }
}

/// Wraps one horizontal TV rail so D-pad Up/Down between rails lands on
/// each row's remembered card instead of whichever card happens to sit
/// geometrically above/below — the classic "leaving a row and returning
/// lands on item 0 / the wrong column" TV bug.
///
/// Behaviour, deliberately conservative:
///  * Only Up/Down are intercepted, and only when another visible
///    [TvRailFocusRegion] sits directly above/below with no other
///    focusable row in between. A non-rail row in between (the streaming
///    services row, a header, a button) is never skipped: the key falls
///    through to Flutter's default traversal.
///  * First entry into a row lands on the built card horizontally nearest
///    the card the viewer came from; later entries land on the remembered
///    card (clamped if the row shrank), scrolling the row first when that
///    card is not currently built.
///  * Offstage / hidden rails (the inactive catalogue pane) and rails on a
///    covered route never take part, as source or target.
///  * Left/Right, OK and Back are untouched.
class TvRailFocusRegion extends StatefulWidget {
  const TvRailFocusRegion({
    super.key,
    required this.memory,
    required this.itemCount,
    required this.child,
    this.estimateItemOffset,
    this.scrollToOffset,
  });

  /// The rail's focus memory (owned by the rail, not by this widget).
  final TvRailFocusMemory memory;

  /// Number of focusable cards in the row, including any trailing
  /// "See all" card.
  final int itemCount;

  /// Estimated horizontal scroll offset that brings card [index] into the
  /// row's viewport, used only when the remembered card is not built.
  /// Null disables the scroll-then-focus path (nearest built card wins).
  final double Function(int index)? estimateItemOffset;

  /// Scrolls the row to the offset from [estimateItemOffset].
  final void Function(double offset)? scrollToOffset;

  final Widget child;

  @override
  State<TvRailFocusRegion> createState() => _TvRailFocusRegionState();
}

class _TvRailFocusRegionState extends State<TvRailFocusRegion> {
  /// Every mounted rail region. Small (one per visible row); entries are
  /// removed in [dispose] and re-validated on every key press.
  static final Set<_TvRailFocusRegionState> _regions = {};

  final FocusNode _regionNode = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
    debugLabel: 'tv-rail-region',
  );

  bool _focusScheduled = false;

  @override
  void initState() {
    super.initState();
    _regions.add(this);
  }

  @override
  void dispose() {
    _regions.remove(this);
    _regionNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _regionNode,
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: widget.child,
  );

  /// This rail's on-screen rect, or null when it cannot take part:
  /// unmounted, covered route, offstage/hidden ancestor, or no size.
  Rect? get _visibleRect {
    if (!mounted || widget.itemCount <= 0) return null;
    if (ModalRoute.of(context)?.isCurrent == false) return null;
    if (_isHidden(context)) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  static bool _isHidden(BuildContext context) {
    var hidden = false;
    context.visitAncestorElements((element) {
      final w = element.widget;
      if (w is Offstage && w.offstage) hidden = true;
      if (w is Visibility && !w.visible) hidden = true;
      // Inactive shell tabs stay laid out in the IndexedStack under
      // ExcludeFocus; their rails must never take (or block) the beam.
      if (w is ExcludeFocus && w.excluding) hidden = true;
      return !hidden;
    });
    return hidden;
  }

  bool _containsNode(FocusNode node) =>
      identical(node, _regionNode) || node.ancestors.contains(_regionNode);

  KeyEventResult _onKey(FocusNode scope, KeyEvent event) {
    if (!event.isDownOrRepeat) return KeyEventResult.ignored;
    final direction = event.direction;
    if (direction != TraversalDirection.down &&
        direction != TraversalDirection.up) {
      return KeyEventResult.ignored;
    }
    final down = direction == TraversalDirection.down;
    final current = FocusManager.instance.primaryFocus;
    if (current == null || !_containsNode(current)) {
      return KeyEventResult.ignored;
    }
    final sourceRect = _visibleRect;
    if (sourceRect == null) return KeyEventResult.ignored;

    // Nearest visible rail in the pressed direction that overlaps this
    // rail horizontally (a side menu or a neighbouring pane never counts).
    _TvRailFocusRegionState? target;
    Rect? targetRect;
    for (final region in _regions) {
      if (identical(region, this)) continue;
      final rect = region._visibleRect;
      if (rect == null) continue;
      final overlapsX =
          rect.left < sourceRect.right - 2 && rect.right > sourceRect.left + 2;
      if (!overlapsX) continue;
      final ahead = down
          ? rect.top >= sourceRect.bottom - 2
          : rect.bottom <= sourceRect.top + 2;
      if (!ahead) continue;
      final nearer =
          targetRect == null ||
          (down ? rect.top < targetRect.top : rect.bottom > targetRect.bottom);
      if (nearer) {
        target = region;
        targetRect = rect;
      }
    }
    if (target == null || targetRect == null) return KeyEventResult.ignored;

    // Never skip a focusable row that sits between the two rails (the
    // streaming-services row, a header button, …): if anything focusable
    // that belongs to neither rail lies in the band between them and
    // overlaps this rail horizontally, default traversal owns the key.
    final bandTop = down ? sourceRect.bottom - 2 : targetRect.bottom - 2;
    final bandBottom = down ? targetRect.top + 2 : sourceRect.top + 2;
    for (final node in FocusManager.instance.rootScope.traversalDescendants) {
      if (!node.canRequestFocus || node.context == null) continue;
      // Scopes span the whole screen; they are containers, not rows.
      if (node is FocusScopeNode) continue;
      if (_containsNode(node) || target._containsNode(node)) continue;
      final rect = node.rect;
      if (rect.isEmpty) continue;
      final overlapsX =
          rect.left < sourceRect.right - 2 && rect.right > sourceRect.left + 2;
      if (!overlapsX) continue;
      final inBand = rect.bottom > bandTop + 2 && rect.top < bandBottom - 2;
      // A control overlapping the target rail's own band but outside the
      // rail (e.g. a button beside the row) also owns its row — unless it
      // also overlaps the source rail (a tall side element spanning both).
      final overlapsTargetBand =
          rect.top < targetRect.bottom - 2 && rect.bottom > targetRect.top + 2;
      final overlapsSourceBand =
          rect.top < sourceRect.bottom - 2 && rect.bottom > sourceRect.top + 2;
      if (!inBand && !(overlapsTargetBand && !overlapsSourceBand)) continue;
      // Controls on a covered route or in a hidden pane are not rows the
      // viewer could land on; they must not block the beam either. Checked
      // last: the ancestor walks only run for geometric candidates, so a
      // held D-pad repeat stays cheap on low-end boxes.
      if (ModalRoute.of(node.context!)?.isCurrent == false) continue;
      if (_isHidden(node.context!)) continue;
      return KeyEventResult.ignored;
    }

    return target._receiveFocus(from: current) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Moves focus into this rail: the remembered card when the row has
  /// been visited, else the built card nearest [from] horizontally.
  /// Returns false when no card could take focus (caller falls through
  /// to default traversal).
  bool _receiveFocus({required FocusNode from}) {
    final count = widget.itemCount;
    if (count <= 0) return false;
    final memory = widget.memory;
    if (memory.hasMemory) {
      final index = memory.rememberedIndex.clamp(0, count - 1);
      final node = memory.nodeFor(index);
      if (node.context != null && node.canRequestFocus) {
        node.requestFocus();
        return true;
      }
      // Remembered card is not built (row scrolled / lazily built):
      // scroll it into the viewport, then focus it next frame.
      final estimate = widget.estimateItemOffset;
      final scroll = widget.scrollToOffset;
      if (estimate != null && scroll != null && !_focusScheduled) {
        _focusScheduled = true;
        scroll(estimate(index));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _focusScheduled = false;
          if (!mounted) return;
          final retry = memory.nodeFor(
            memory.rememberedIndex.clamp(0, widget.itemCount - 1),
          );
          if (retry.context != null && retry.canRequestFocus) {
            retry.requestFocus();
          } else {
            _focusNearestBuilt(from);
          }
        });
        return true;
      }
    }
    return _focusNearestBuilt(from);
  }

  bool _focusNearestBuilt(FocusNode from) {
    final x = from.rect.center.dx;
    FocusNode? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.itemCount; i++) {
      final node = widget.memory.nodeFor(i);
      if (node.context == null || !node.canRequestFocus) continue;
      final rect = node.rect;
      if (rect.isEmpty) continue;
      final distance = (rect.center.dx - x).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        best = node;
      }
    }
    if (best == null) return false;
    best.requestFocus();
    return true;
  }
}
