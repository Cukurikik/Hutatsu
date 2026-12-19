/// Live dispatch for TV remote colour/media/channel keys.
///
/// Audit Skills A4 built the pure classification and gate policy in
/// tv_remote_keys.dart, but nothing consumed it: a media key press
/// still fell through to whatever screen happened to hold focus.
/// This file is the consuming widget layer.
///
/// [TvRemoteKeyScope] wraps a surface (player, dialog, sheet, TV
/// screen) and binds handlers for the actions that surface owns.
/// Key events bubble from the focused descendant up through this
/// scope, so nesting works the way remotes expect:
///
/// * the innermost scope that binds an action runs it;
/// * an action the gate blocks is *swallowed* by the innermost
///   scope — it never reaches a handler underneath a dialog;
/// * an unbound, gate-allowed, non-colour action is ignored here
///   and may still be handled by an outer scope, unless the scope
///   shields unbound keys (popup/dialog surfaces);
/// * colour slots are screen-defined shortcuts: unbound colour
///   presses are swallowed (see decideTvRemoteKey). Colour keys
///   have no Flutter logical key, so they arrive through the
///   native keycode forward in tv_color_key_bridge.dart; mounting
///   a scope registers it there and installs the channel handler.
///
/// The gate is read fresh on every press through [gateOf], never
/// cached at build time: a profile switch to Kids, or incognito
/// turning on, must close non-transport keys on the very next
/// press. A [gateOf] that throws is treated as "identity unknown"
/// — transport of already-playing content still works, everything
/// else is blocked. A handler that throws is reported through
/// [FlutterError] and the key stays handled: one broken shortcut
/// must neither crash the app nor fall through to the screen
/// underneath.
library;

import 'package:flutter/widgets.dart';

import 'tv_color_key_bridge.dart';
import 'tv_focus_trap.dart';
import 'tv_overscan.dart';
import 'tv_remote_keys.dart';

typedef TvRemoteHandler = void Function(TvRemoteAction action);

class TvRemoteKeyScope extends StatefulWidget {
  const TvRemoteKeyScope({
    super.key,
    required this.gateOf,
    required this.handlers,
    required this.child,
    this.enabled = true,
    this.shieldUnbound = false,
  });

  /// Fresh gate facts at press time. See the library doc for why
  /// this is a callback and what a throw means.
  final TvRemoteGate Function() gateOf;

  /// Actions this surface owns. Unbound actions follow the
  /// swallow/ignore rules in decideTvRemoteKey.
  final Map<TvRemoteAction, TvRemoteHandler> handlers;

  final Widget child;

  /// A disabled scope ignores every key, as if it were absent —
  /// for surfaces that are mounted but not current. It does not
  /// swallow: a hidden surface must not eat the visible one's keys.
  final bool enabled;

  /// Popup/dialog surfaces set this so unbound non-transport keys
  /// are swallowed here instead of falling through to the screen
  /// underneath, whatever the gate says. Transport keys the
  /// surface does not bind still fall through, so pause keeps
  /// working over a dialog.
  final bool shieldUnbound;

  @override
  State<TvRemoteKeyScope> createState() => _TvRemoteKeyScopeState();
}

class _TvRemoteKeyScopeState extends State<TvRemoteKeyScope> {
  late final TvColorKeyScopeEntry _colorEntry;

  @override
  void initState() {
    super.initState();
    _colorEntry = TvColorKeyBridge.register(
      gateOf: widget.gateOf,
      handlers: widget.handlers,
      enabled: widget.enabled,
      shieldUnbound: widget.shieldUnbound,
    );
  }

  @override
  void didUpdateWidget(TvRemoteKeyScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _colorEntry
      ..gateOf = widget.gateOf
      ..handlers = widget.handlers
      ..enabled = widget.enabled
      ..shieldUnbound = widget.shieldUnbound;
  }

  @override
  void dispose() {
    TvColorKeyBridge.unregister(_colorEntry);
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.enabled) return KeyEventResult.ignored;
    final action = TvRemoteAction.fromLogicalKey(event.logicalKey);
    if (action == null) return KeyEventResult.ignored;
    TvRemoteGate gate;
    try {
      gate = widget.gateOf();
    } catch (_) {
      gate = TvRemoteGate.unknown;
    }
    final handler = widget.handlers[action];
    final decision = decideTvRemoteKey(
      action: action,
      phase: tvRemotePhaseOf(event),
      gate: gate,
      bound: handler != null,
      shieldUnbound: widget.shieldUnbound,
    );
    switch (decision) {
      case TvRemoteDecision.ignore:
        return KeyEventResult.ignored;
      case TvRemoteDecision.swallow:
        return KeyEventResult.handled;
      case TvRemoteDecision.act:
        try {
          handler!(action);
        } catch (error, stack) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'tv_remote_scope',
              context: ErrorDescription(
                'while handling TV remote action ${action.name}',
              ),
            ),
          );
        }
        return KeyEventResult.handled;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: widget.child,
    );
  }
}

/// A TV popup surface: D-pad focus trap plus remote-key dispatch.
///
/// Sheets and custom popups that are not a TvAlertDialog get both
/// protections in one wrap: focus lands on the first mounted
/// [targets] entry and is reclaimed from the screen underneath,
/// and remote actions the popup does not bind (or the gate blocks)
/// are swallowed instead of reaching that screen. Transport keys
/// the popup does not bind still fall through, so pause keeps
/// working over a dialog.
class TvPopupSurface extends StatelessWidget {
  const TvPopupSurface({
    super.key,
    required this.targets,
    required this.gateOf,
    required this.child,
    this.handlers = const {},
    this.restoreFocusOnDispose = true,
  });

  final List<FocusNode> targets;
  final TvRemoteGate Function() gateOf;
  final Map<TvRemoteAction, TvRemoteHandler> handlers;
  final Widget child;
  final bool restoreFocusOnDispose;

  @override
  Widget build(BuildContext context) {
    return TvFocusTrap(
      targets: targets,
      restoreFocusOnDispose: restoreFocusOnDispose,
      child: TvRemoteKeyScope(
        gateOf: gateOf,
        handlers: handlers,
        shieldUnbound: true,
        child: child,
      ),
    );
  }
}

/// A full-screen TV surface: overscan-safe padding plus remote-key
/// dispatch. Backgrounds that bleed to the edge stay outside this
/// wrap; primary content and its focus rings go inside.
class TvSafeSurface extends StatelessWidget {
  const TvSafeSurface({
    super.key,
    required this.gateOf,
    required this.child,
    this.handlers = const {},
    this.overscan = TvOverscan.standard,
  });

  final TvRemoteGate Function() gateOf;
  final Map<TvRemoteAction, TvRemoteHandler> handlers;
  final TvOverscan overscan;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TvRemoteKeyScope(
      gateOf: gateOf,
      handlers: handlers,
      child: TvOverscanSafe(overscan: overscan, child: child),
    );
  }
}
