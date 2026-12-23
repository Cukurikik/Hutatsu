import 'dart:async';

import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';

import 'dock_visibility.dart';

/// Dismissal of the live [showAppToastIn] toast, if any
/// (siklus48, jarum review47 #1): the two toast paths used
/// to stack pills at the identical position -- global
/// notices piled on each other and on screen toasts,
/// unreadably. One active toast total, whichever path
/// raised it; the newest replaces whatever is up.
VoidCallback? _activeGlobalToastDismiss;

/// The app's toast — a dark pill above the dock.
///
/// The app deliberately doesn't use SnackBars: they push content, sit under
/// the floating dock, and look nothing like the rest of the chrome. This was
/// copy-pasted in three places before it earned a home.
void showAppToast(BuildContext context, String message) {
  // FToast queues every showToast for its full duration
  // (siklus47, jarum review46 #1): repeated taps while the
  // profile loaded stacked identical still-loading toasts
  // that replayed long after it landed. A toast is a notice,
  // not a queue -- the newest replaces whatever is up.
  // removeQueuedCustomToasts removes the showing entry as
  // well as the queue (fluttertoast 10 source), and the
  // global-path toast is dismissed first (siklus48).
  _activeGlobalToastDismiss?.call();
  final toast = FToast()..init(context);
  toast.removeQueuedCustomToasts();
  toast.showToast(
    gravity: ToastGravity.BOTTOM,
    toastDuration: _duration,
    child: Padding(
      // Clears the dock, which floats over content — the same figure the
      // shell's exit toast uses.
      padding: EdgeInsets.only(
        bottom: kDockClearance + MediaQuery.paddingOf(context).bottom,
        left: 24,
        right: 24,
      ),
      child: _pill(message),
    ),
  );
}

/// The same pill, for a caller that has no widget context of its own — a
/// global callback fired from a service rather than from a screen.
///
/// It inserts into [overlay] directly instead of going through [showAppToast],
/// because that resolves the overlay with `Overlay.of(context)`, which searches
/// a context's ANCESTORS. Neither context reachable from a navigator key works:
/// the key's own context sits above the overlay, and the overlay's context
/// cannot find itself. Both throw "Overlay is null", which is how the Z Mode
/// provider-fallback notice silently never appeared.
VoidCallback showAppToastIn(OverlayState overlay, String message) {
  // Replace, never stack (siklus48): dismiss the previous
  // global toast and any screen toast already up.
  _activeGlobalToastDismiss?.call();
  FToast().removeQueuedCustomToasts();
  var dismissed = false;
  Timer? timer;
  late final OverlayEntry entry;
  late final VoidCallback dismissSelf;
  void dismiss() {
    if (dismissed) return;
    dismissed = true;
    if (identical(_activeGlobalToastDismiss, dismissSelf)) {
      _activeGlobalToastDismiss = null;
    }
    timer?.cancel();
    if (!overlay.mounted) return;
    try {
      entry.remove();
    } on AssertionError {
      // The overlay already detached this transient entry.
    } on TypeError {
      // Release builds report a repeated remove as a null-check error.
    }
  }

  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 24,
      right: 24,
      bottom: kDockClearance + MediaQuery.paddingOf(context).bottom,
      // Never eat a tap: this is a notice, and it floats over live content.
      child: IgnorePointer(
        // An overlay entry has no Material above it, and text without one
        // renders in Flutter's debug style — monospace with a yellow
        // underline. [showAppToast] never hit this because FToast wraps its
        // own child.
        child: Material(
          type: MaterialType.transparency,
          child: Center(child: _pill(message)),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  timer = Timer(_duration, dismiss);
  dismissSelf = dismiss;
  _activeGlobalToastDismiss = dismiss;
  return dismiss;
}

const Duration _duration = Duration(seconds: 2);

// RB4 siklus54 audit: a notice a screen reader never
// announces is a silent notice -- liveRegion on both
// toast paths (they share this pill), label carried
// once, visual text excluded from semantics.
Widget _pill(String message) => Semantics(
  liveRegion: true,
  label: message,
  child: ExcludeSemantics(child: _pillBody(message)),
);

Widget _pillBody(String message) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
  decoration: BoxDecoration(
    color: const Color(0xF01C1C1E),
    borderRadius: BorderRadius.circular(24),
  ),
  child: Text(
    message,
    textAlign: TextAlign.center,
    style: const TextStyle(color: Colors.white, fontSize: 14),
  ),
);
