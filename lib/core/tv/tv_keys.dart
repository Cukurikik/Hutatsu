import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show TraversalDirection;

import 'tv_remote_keys.dart';

/// Keys that count as "OK"/confirm on a TV remote or D-pad.
///
/// NOTE: this is `final`, not `const`, on purpose. `LogicalKeyboardKey`
/// overrides `==`/`hashCode`, so it lacks "primitive equality" and cannot be a
/// `const` set element (Dart error `const_set_element_not_primitive_equality`).
/// Do not "fix" this to `const` — it will not compile.
final Set<LogicalKeyboardKey> okKeys = {
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.gameButtonA,
};

/// Keys that count as "Back" on a TV remote or D-pad: exactly the set every
/// handler in the app already checked by hand. Adding a key here (e.g.
/// `browserBack` or `gameButtonB`, neither used anywhere today) would be a
/// behavior change, not a refactor. `final`, not `const`, for the same
/// reason as [okKeys].
final Set<LogicalKeyboardKey> backKeys = {
  LogicalKeyboardKey.goBack,
  LogicalKeyboardKey.escape,
};

/// Classification of a remote/D-pad [KeyEvent]: which key it is and which
/// phase it is in. Pure classification only — handlers still decide
/// `KeyEventResult.handled`/`ignored` and keep their own phase gates,
/// because the same key means different things per screen (Back acts on
/// KeyUp in search, on KeyDown elsewhere; repeats scroll in lists but are
/// swallowed by hold-to-confirm). Keys outside this classification
/// (pageUp/pageDown, backspace, media tracks, ...) stay explicit
/// `logicalKey` comparisons in their handlers.
extension TvKeyEvent on KeyEvent {
  /// OK/confirm key ([okKeys]).
  bool get isOk => okKeys.contains(logicalKey);

  /// Back key ([backKeys], exactly {goBack, escape}).
  bool get isBack => backKeys.contains(logicalKey);

  /// D-pad direction for the four arrow keys, null for anything else.
  TraversalDirection? get direction {
    if (logicalKey == LogicalKeyboardKey.arrowDown) {
      return TraversalDirection.down;
    }
    if (logicalKey == LogicalKeyboardKey.arrowUp) {
      return TraversalDirection.up;
    }
    if (logicalKey == LogicalKeyboardKey.arrowLeft) {
      return TraversalDirection.left;
    }
    if (logicalKey == LogicalKeyboardKey.arrowRight) {
      return TraversalDirection.right;
    }
    return null;
  }

  /// Colour/media/channel action for this key, null for
  /// anything else. Colour keys have no logical key and arrive
  /// only via the Android keycode contract in tv_remote_keys.
  TvRemoteAction? get remoteAction =>
      TvRemoteAction.fromLogicalKey(logicalKey);

  bool get isDown => this is KeyDownEvent;

  bool get isRepeat => this is KeyRepeatEvent;

  bool get isUp => this is KeyUpEvent;

  /// KeyDown or KeyRepeat: the gate for handlers where holding the key
  /// keeps acting (scroll/seek). Not the same code shape as a negative
  /// "not KeyUp" gate, which handlers keep as [isUp] where they had it.
  bool get isDownOrRepeat => isDown || isRepeat;
}
