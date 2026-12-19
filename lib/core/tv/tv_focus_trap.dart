/// Reusable D-pad focus trap for TV dialogs and sheets
/// (Audit Skills A4).
///
/// `TvAlertDialog` and `TvFocusClaim` already trap focus for the
/// surfaces they own; this is the general form for any popup that
/// is neither: a closed-loop [FocusScope] that
///
/// * lands on the first mounted target in priority order,
/// * reclaims focus whenever something underneath steals it while
///   this route is still the current one,
/// * never fights a popup stacked on top of it, and
/// * restores focus to the node that held it before the trap
///   mounted, when the trap goes away — so dismissing a dialog
///   returns the remote to the tile that opened it instead of
///   nowhere.
///
/// Restoration is best-effort and guarded: a previous node that
/// unmounted, or that can no longer request focus, is skipped
/// silently rather than resurrecting focus on a dead element.
library;

import 'package:flutter/widgets.dart';

class TvFocusTrap extends StatefulWidget {
  const TvFocusTrap({
    super.key,
    required this.targets,
    required this.child,
    this.restoreFocusOnDispose = true,
  });

  /// Focus targets in priority order. Unmounted targets are
  /// skipped (a button hidden in the current state).
  final List<FocusNode> targets;

  final Widget child;

  /// Return focus to the pre-trap node on dispose. Turn off only
  /// when the caller moves focus itself (e.g. navigating away).
  final bool restoreFocusOnDispose;

  @override
  State<TvFocusTrap> createState() => _TvFocusTrapState();
}

class _TvFocusTrapState extends State<TvFocusTrap> {
  final FocusScopeNode _scope = FocusScopeNode(
    debugLabel: 'tv-focus-trap',
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );

  FocusNode? _previousFocus;

  @override
  void initState() {
    super.initState();
    // Capture before we claim: this is the tile/button that
    // opened the popup. A scope node is not a restore target.
    final current = FocusManager.instance.primaryFocus;
    if (current != null && current is! FocusScopeNode) {
      _previousFocus = current;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _claim());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _claim());
    });
  }

  void _claim() {
    // Not while closing, or while another popup sits on top.
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    if (_scope.hasFocus) return;
    for (final node in widget.targets) {
      // FocusNode.context survives detach; check mountedness so a
      // requestFocus on a detached node is not silently lost.
      if ((node.context?.mounted ?? false) && node.canRequestFocus) {
        node.requestFocus();
        return;
      }
    }
  }

  void _onScopeFocus(bool has) {
    if (!has && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _claim());
    }
  }

  @override
  void dispose() {
    _scope.dispose();
    final previous = _previousFocus;
    _previousFocus = null;
    if (widget.restoreFocusOnDispose && previous != null) {
      // After the pop settles; restoring synchronously during
      // dispose fights the route transition's own focus handling.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if ((previous.context?.mounted ?? false) &&
            previous.canRequestFocus) {
          previous.requestFocus();
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      node: _scope,
      onFocusChange: _onScopeFocus,
      child: widget.child,
    );
  }
}
