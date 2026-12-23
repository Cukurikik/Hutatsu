// Focus memory TV (RB6 isi ulang 28).
//
// Dulu di core/tv; app_navigator (core/routing) mengimpornya untuk
// pushDetail/pushDetailPlain sementara tv_load_error_dialog
// mengimpor app_navigator untuk pushProvidersHub, membentuk
// pasangan bidirectional core/tv<->core/routing (1 lawan 1).
// File ini daun (hanya app_mode + locator), jadi kini modul
// core/focus sendiri: routing dan tv sama-sama menunjuk ke sini
// tanpa siklus. Shim re-export di core/tv menjaga importir lama.
import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../locator/service_locator.dart';

/// Whether D-pad focus memory applies on this device. Phone focus is
/// touch/text-field driven: restoring it after a route pops would reopen
/// the keyboard over a search field the viewer already left, so every
/// capture is a no-op unless the TV shell is running.
bool get tvFocusMemoryEnabled =>
    sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

/// UR15 focus memory for one excursion away from the current screen:
/// a dialog, a bottom sheet, or the Detail route pushed over a rail.
///
/// Rail memory (TvRailFocusMemory) and tab memory
/// (TvTabFocusMemory) already keep a position while the viewer moves
/// *within* Home / between tabs, but nothing remembered the exact card
/// or tile that opened a popup or Detail. Flutter's own scope memory
/// does not survive this app's shapes: dialogs hoist to the root
/// navigator, sheets claim focus with TvFocusClaim, Detail autofocuses
/// its own actions, and the shell wraps inactive tabs in ExcludeFocus.
/// Returning therefore landed on the first focusable descendant (or on
/// no leaf at all, where the next D-pad press restarts traversal from
/// an unpredictable place) instead of the card the viewer came from.
///
/// Usage: capture before opening, restore when the excursion's future
/// completes. runWithTvFocusRestore wraps that pair for the common
/// `Future<T?>` shape (showDialog / showModalBottomSheet / pushNamed).
///
/// Fail-closed rules, mirroring TvTabFocusMemory:
///  * Only a real leaf is remembered (never a scope: it renders no
///    cursor), and only while it can take focus.
///  * Restore re-validates: the node must still be mounted, able to
///    request focus, not hidden (Offstage / Visibility / ExcludeFocus
///    ancestor, e.g. its tab was switched away), and on the current
///    route (a popup still open above it owns focus; restoring under
///    it would let D-pad walk the covered screen). Anything stale is
///    dropped silently and the old fallback behaviour stands.
///  * A profile switch rebuilds the tree, so remembered nodes detach
///    and fail validation instead of restoring one viewer's position
///    under another profile.
///  * Restore runs post-frame (the popped route may still be
///    disposing when its future completes) with one retry frame for a
///    rail card that is being rebuilt, then gives up.
class TvFocusRestore {
  TvFocusRestore._(this._node);

  final FocusNode? _node;
  bool _restored = false;

  /// Remember the leaf that holds focus right now. Returns an inert
  /// handle on phone, or when focus sits on a scope / nowhere.
  factory TvFocusRestore.capture() {
    if (!tvFocusMemoryEnabled) return TvFocusRestore._(null);
    final node = FocusManager.instance.primaryFocus;
    return TvFocusRestore._(_isUsable(node) ? node : null);
  }

  /// Whether a position was actually remembered (tests / callers that
  /// want a fallback only when nothing was captured).
  bool get hasMemory => _node != null;

  static bool _isUsable(FocusNode? node) =>
      node != null &&
      node is! FocusScopeNode &&
      (node.context?.mounted ?? false) &&
      node.canRequestFocus;

  static bool _isHidden(BuildContext context) {
    var hidden = false;
    context.visitAncestorElements((element) {
      final w = element.widget;
      if (w is Offstage && w.offstage) hidden = true;
      if (w is Visibility && !w.visible) hidden = true;
      if (w is ExcludeFocus && w.excluding) hidden = true;
      return !hidden;
    });
    return hidden;
  }

  bool _tryRestore() {
    final node = _node;
    if (!_isUsable(node)) return false;
    final context = node!.context!;
    if (_isHidden(context)) return false;
    // A popup / route still covering the remembered screen owns focus.
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (node.hasFocus) return true;
    node.requestFocus();
    return node.hasFocus;
  }

  /// Put focus back on the remembered leaf. Safe to call more than
  /// once; only the first call acts. No-op without a memory.
  void restore() {
    if (_restored || _node == null) return;
    _restored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_tryRestore()) return;
      // One retry: a lazily built rail card can be mid-rebuild on the
      // first frame after Detail pops. After that, give up quietly.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryRestore());
    });
  }
}

/// Run [open] (dialog / sheet / route push) and restore the D-pad
/// position that held focus before it, once it completes. The result
/// and any error pass through untouched; focus is restored on both.
Future<T?> runWithTvFocusRestore<T>(Future<T?> Function() open) {
  final memory = TvFocusRestore.capture();
  return open().whenComplete(memory.restore);
}

/// [showModalBottomSheet] with UR15 focus memory: closing the sheet
/// returns D-pad focus to the card/tile that opened it. Same
/// parameters the core sheets use, forwarded untouched; on phone the
/// capture is inert and this is exactly the stock sheet.
Future<T?> showTvModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  Color? backgroundColor,
  ShapeBorder? shape,
  Color? barrierColor,
  BoxConstraints? constraints,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
}) {
  return runWithTvFocusRestore<T>(
    () => showModalBottomSheet<T>(
      context: context,
      builder: builder,
      isScrollControlled: isScrollControlled,
      backgroundColor: backgroundColor,
      shape: shape,
      barrierColor: barrierColor,
      constraints: constraints,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      useRootNavigator: useRootNavigator,
    ),
  );
}
