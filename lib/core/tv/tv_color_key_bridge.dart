/// Native colour-key forward: Android keycodes 183-186 into the
/// Dart remote dispatch (caveat left by Audit Skills A4 and the
/// TV remote wiring round).
///
/// The four colour keys have no Flutter logical key, so the
/// Android activity forwards them over the `hutatsu/tv_color_keys`
/// method channel as `{keyCode: int, phase: down|repeat|up}` and
/// consumes the event pair. Only the colour codes are forwarded:
/// media/channel/guide keys already arrive as Flutter logical
/// keys, and forwarding those too would dispatch them twice.
///
/// A channel event has no focus-tree position, so it cannot
/// bubble through [Focus] the way a logical key does. Instead
/// every mounted TvRemoteKeyScope registers an entry here, and
/// dispatch walks entries most-recently-mounted first — a dialog
/// or pushed route mounts after the screen underneath it, and a
/// nested scope after its outer scope, so mount order is the
/// innermost-first order (ancestor depth is not: a dialog route
/// is a separate subtree whose depth says nothing about the
/// nested scopes of the screen below). Dispatch applies exactly
/// the same decideTvRemoteKey
/// policy as the focus path: a gate-blocked or shielded press is
/// swallowed by the innermost scope and never reaches the screen
/// underneath a dialog, an unbound unshielded press may fall to
/// an outer scope, repeats of a held colour key are swallowed,
/// and the gate is read fresh on every press so a profile switch
/// to Kids or incognito closes colour keys immediately. Transport
/// keys are not part of this channel at all and keep working
/// through the logical-key path in every gate state.
///
/// The Dart handler is installed lazily when the first scope
/// mounts; a colour press before that (or with no scope mounted)
/// is consumed natively and simply does nothing, which is the
/// honest pre-existing behaviour for a key no surface owns yet.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'tv_remote_keys.dart';

const String kTvColorKeyChannelName = 'hutatsu/tv_color_keys';
const String kTvColorKeyMethod = 'colorKey';

typedef TvColorKeyHandler = void Function(TvRemoteAction action);

/// One mounted TvRemoteKeyScope, as seen by colour dispatch.
/// Fields are kept in sync by the scope's State on rebuild, so
/// [gateOf] and [handlers] are always the current ones.
class TvColorKeyScopeEntry {
  TvColorKeyScopeEntry({
    required this.gateOf,
    required this.handlers,
    required this.enabled,
    required this.shieldUnbound,
    required this.sequence,
  });

  TvRemoteGate Function() gateOf;
  Map<TvRemoteAction, TvColorKeyHandler> handlers;
  bool enabled;

  /// Popup/dialog scopes shield unbound non-transport keys so
  /// they cannot fall through to the screen underneath.
  bool shieldUnbound;

  /// Mount order; the most recently mounted scope dispatches
  /// first (see the library doc for why mount order, not depth).
  final int sequence;
}

abstract final class TvColorKeyBridge {
  static final List<TvColorKeyScopeEntry> _entries = [];
  static int _nextSequence = 0;
  static bool _channelInstalled = false;
  static const MethodChannel _channel = MethodChannel(
    kTvColorKeyChannelName,
  );

  static TvColorKeyScopeEntry register({
    required TvRemoteGate Function() gateOf,
    required Map<TvRemoteAction, TvColorKeyHandler> handlers,
    required bool enabled,
    required bool shieldUnbound,
  }) {
    final entry = TvColorKeyScopeEntry(
      gateOf: gateOf,
      handlers: handlers,
      enabled: enabled,
      shieldUnbound: shieldUnbound,
      sequence: _nextSequence++,
    );
    _entries.add(entry);
    ensureChannelInstalled();
    return entry;
  }

  static void unregister(TvColorKeyScopeEntry entry) {
    _entries.remove(entry);
  }

  @visibleForTesting
  static int get debugEntryCount => _entries.length;

  static void ensureChannelInstalled() {
    if (_channelInstalled) return;
    _channelInstalled = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  static Future<bool> _handleCall(MethodCall call) async {
    if (call.method != kTvColorKeyMethod) return false;
    final parsed = tvColorKeyEventFromNativeArgs(call.arguments);
    if (parsed == null) return false;
    return dispatch(parsed.action, parsed.phase);
  }

  /// Dispatches one colour press innermost-first. Returns true
  /// when a scope acted on or swallowed it; false when no
  /// mounted scope owns it (including key-up, which never acts).
  static bool dispatch(TvRemoteAction action, TvRemotePhase phase) {
    if (!action.isColor) return false;
    final ordered = [..._entries]
      ..sort((a, b) => b.sequence.compareTo(a.sequence));
    for (final entry in ordered) {
      if (!entry.enabled) continue;
      TvRemoteGate gate;
      try {
        gate = entry.gateOf();
      } catch (_) {
        gate = TvRemoteGate.unknown;
      }
      final handler = entry.handlers[action];
      final decision = decideTvRemoteKey(
        action: action,
        phase: phase,
        gate: gate,
        bound: handler != null,
        shieldUnbound: entry.shieldUnbound,
      );
      switch (decision) {
        case TvRemoteDecision.ignore:
          continue;
        case TvRemoteDecision.swallow:
          return true;
        case TvRemoteDecision.act:
          try {
            handler!(action);
          } catch (error, stack) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stack,
                library: 'tv_color_key_bridge',
                context: ErrorDescription(
                  'while handling TV colour action ${action.name}',
                ),
              ),
            );
          }
          return true;
      }
    }
    return false;
  }
}

/// Parses the native forward payload defensively: anything that
/// is not exactly a colour keycode with a known phase is null
/// (ignored), never guessed. Non-colour keycodes are rejected
/// even though fromAndroidKeyCode knows them, so a future native
/// change cannot double-dispatch keys Flutter already delivers.
({TvRemoteAction action, TvRemotePhase phase})?
tvColorKeyEventFromNativeArgs(Object? args) {
  if (args is! Map) return null;
  final keyCode = args['keyCode'];
  if (keyCode is! int) return null;
  final action = TvRemoteAction.fromAndroidKeyCode(keyCode);
  if (action == null || !action.isColor) return null;
  final phase = switch (args['phase']) {
    'down' => TvRemotePhase.down,
    'repeat' => TvRemotePhase.repeat,
    'up' => TvRemotePhase.up,
    _ => null,
  };
  if (phase == null) return null;
  return (action: action, phase: phase);
}
