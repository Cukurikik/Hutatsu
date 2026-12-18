import 'package:flutter/widgets.dart';

/// Per-tab D-pad focus memory for the TV shell.
///
/// The shell keeps every tab mounted in one `IndexedStack` under a single
/// content focus scope, with non-active tabs wrapped in `ExcludeFocus`.
/// Without memory, selecting a tab always landed on its first focusable
/// descendant — the classic TV "tabs forget where I was" bug (flutter-tv-dev
/// rule: a region inside a section switcher needs a memory key, because
/// plain focus state dies with the switch). Leaving Home deep in a rail,
/// checking Schedule, and coming back dumped the viewer on the first card.
///
/// The shell records the content leaf that held focus when the viewer left
/// a tab (opened the rail, selected another tab, or pressed Back to Home)
/// and restores that exact node when the tab is shown again. A remembered
/// node is only restored while it is still usable: attached to the tree,
/// able to request focus, and not a bare scope (a scope renders no cursor).
/// Anything else — the page was rebuilt for a profile switch, the row was
/// removed by a refresh, the node was disposed — falls back to the tab's
/// first focusable descendant, exactly the old behaviour.
///
/// Profile switches clear the memory outright (fail-closed): a position
/// remembered under one viewer profile (e.g. an adult profile) must never
/// be restored under another (e.g. Kids), even if a node happened to
/// survive the rebuild.
class TvTabFocusMemory {
  final Map<int, FocusNode> _lastByTab = <int, FocusNode>{};

  /// Remember [node] as the focus position for [tab]. Nulls, scopes and
  /// nodes that cannot take focus are ignored, so a stray capture (focus
  /// already in the rail, a dialog on top) never overwrites a good memory.
  void remember(int tab, FocusNode? node) {
    if (!isUsable(node)) return;
    _lastByTab[tab] = node!;
  }

  /// The remembered node for [tab], or null when there is none or it is no
  /// longer usable. A stale entry is dropped so it cannot be retried.
  FocusNode? recall(int tab) {
    final node = _lastByTab[tab];
    if (node == null) return null;
    if (!isUsable(node)) {
      _lastByTab.remove(tab);
      return null;
    }
    return node;
  }

  /// Forget every tab (profile switch: positions belong to the old profile).
  void clear() => _lastByTab.clear();

  /// Whether [node] can be landed on right now: a real leaf (not a scope),
  /// still attached, and currently allowed to request focus (not inside an
  /// `ExcludeFocus`d hidden tab).
  static bool isUsable(FocusNode? node) {
    return node != null &&
        node is! FocusScopeNode &&
        node.context != null &&
        node.canRequestFocus;
  }
}
