import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/platform_info.dart';
import 'tv_remote_keys.dart';

/// Native Android keycode -> remote action, for keys Flutter cannot be
/// trusted to deliver on a TV.
///
/// Colour keys (KEYCODE_PROG_RED..BLUE 183-186) have no reliable Flutter
/// logical-key delivery across TV vendors, and media transport keys can be
/// claimed by the system/media session before the Flutter view sees them.
/// MainActivity therefore forwards these keycodes over a channel, but ONLY
/// while a Dart handler is registered (see [TvNativeKeyBridge.register]):
/// forwarding consumes the press, so it must never be on app-wide, or media
/// keys would be stolen from surfaces that never asked for them (Echo,
/// reader, home). While forwarding is on, the native side consumes the
/// press before Flutter, so there is no double dispatch with the logical
/// keys tv_remote_keys.dart classifies.
///
/// Blue (186) is forwarded and swallowed with no action, mirroring the
/// deliberate unmapped-blue rule in tv_remote_keys.dart. Unknown keycodes
/// are never guessed.
TvRemoteAction? tvRemoteActionForAndroidKeyCode(int keyCode) {
  return switch (keyCode) {
    183 => TvRemoteAction.toggleDanmaku, // KEYCODE_PROG_RED
    184 => TvRemoteAction.openSubtitles, // KEYCODE_PROG_GREEN
    175 => TvRemoteAction.openSubtitles, // KEYCODE_CAPTIONS
    185 => TvRemoteAction.openQuality, // KEYCODE_PROG_YELLOW
    222 => TvRemoteAction.openAudio, // KEYCODE_MEDIA_AUDIO_TRACK
    126 => TvRemoteAction.play, // KEYCODE_MEDIA_PLAY
    127 => TvRemoteAction.pause, // KEYCODE_MEDIA_PAUSE
    85 => TvRemoteAction.playPause, // KEYCODE_MEDIA_PLAY_PAUSE
    79 => TvRemoteAction.playPause, // KEYCODE_HEADSETHOOK
    86 => TvRemoteAction.stop, // KEYCODE_MEDIA_STOP
    90 => TvRemoteAction.fastForward, // KEYCODE_MEDIA_FAST_FORWARD
    89 => TvRemoteAction.rewind, // KEYCODE_MEDIA_REWIND
    87 => TvRemoteAction.nextEpisode, // KEYCODE_MEDIA_NEXT
    88 => TvRemoteAction.previousEpisode, // KEYCODE_MEDIA_PREVIOUS
    _ => null,
  };
}

/// Keycodes MainActivity forwards. Keep in sync with the Kotlin set; the
/// contract test pins both sides. Includes blue (186) so it is swallowed
/// deliberately instead of falling through to whatever is underneath.
const Set<int> tvNativeForwardedKeyCodes = {
  79, 85, 86, 87, 88, 89, 90, 126, 127, 175, 183, 184, 185, 186, 222,
};

enum TvNativeKeyPhase { down, repeat, up }

/// Defensive parse of the native payload. Anything malformed is null and
/// ignored, never guessed.
({int keyCode, TvNativeKeyPhase phase})? parseTvNativeKeyPayload(
  Object? arguments,
) {
  if (arguments is! Map) return null;
  final keyCode = arguments['keyCode'];
  final phase = arguments['phase'];
  if (keyCode is! int || !tvNativeForwardedKeyCodes.contains(keyCode)) {
    return null;
  }
  final parsedPhase = switch (phase) {
    'down' => TvNativeKeyPhase.down,
    'repeat' => TvNativeKeyPhase.repeat,
    'up' => TvNativeKeyPhase.up,
    _ => null,
  };
  if (parsedPhase == null) return null;
  return (keyCode: keyCode, phase: parsedPhase);
}

/// Phase gate, same policy as the Flutter logical-key path: down always,
/// repeat only for seek keys, up never.
bool tvNativeKeyAccepts(TvRemoteAction action, TvNativeKeyPhase phase) {
  return switch (phase) {
    TvNativeKeyPhase.down => true,
    TvNativeKeyPhase.repeat => tvRemoteActionRepeats(action),
    TvNativeKeyPhase.up => false,
  };
}

typedef TvNativeKeyHandler = bool Function(TvRemoteAction action);

/// Pure dispatch core, testable without a platform channel.
///
/// Only the most recently registered handler is consulted: a player under
/// a dialog must not act on a press the dialog surface declined, so a
/// false return swallows the press instead of falling through the stack.
/// A handler that throws is reported and swallowed for the same reason.
class TvNativeKeyDispatcher {
  final List<({TvNativeKeyHandler handler})> _handlers = [];

  bool get hasHandler => _handlers.isNotEmpty;
  int get handlerCount => _handlers.length;

  /// Registers [handler]; returns an idempotent unregister closure.
  VoidCallback register(TvNativeKeyHandler handler) {
    final entry = (handler: handler);
    _handlers.add(entry);
    var removed = false;
    return () {
      if (removed) return;
      removed = true;
      _handlers.remove(entry);
    };
  }

  /// Dispatches one native payload. Returns true when the press was
  /// consumed (acted on, phase-gated, unmapped blue, or declined by the
  /// top handler); false only for malformed/unknown payloads or when no
  /// handler is registered.
  bool dispatch(Object? arguments) {
    final parsed = parseTvNativeKeyPayload(arguments);
    if (parsed == null || _handlers.isEmpty) return false;
    final action = tvRemoteActionForAndroidKeyCode(parsed.keyCode);
    if (action == null) return true; // blue: deliberate swallow
    if (!tvNativeKeyAccepts(action, parsed.phase)) return true;
    try {
      _handlers.last.handler(action);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'tv_native_key_bridge',
          context: ErrorDescription('dispatching a native TV remote key'),
        ),
      );
    }
    return true;
  }
}

/// Channel glue: native forwarding is enabled exactly while at least one
/// handler is registered, and disabled when the last one leaves.
class TvNativeKeyBridge {
  TvNativeKeyBridge._();

  static const MethodChannel channel =
      MethodChannel('hutatsu/tv_native_keys');

  static final TvNativeKeyDispatcher _dispatcher = TvNativeKeyDispatcher();
  static bool _bound = false;
  static bool _nativeEnabled = false;
  static int _syncGeneration = 0;

  @visibleForTesting
  static TvNativeKeyDispatcher get dispatcher => _dispatcher;

  /// Registers [handler] as the top native-key consumer. Call the
  /// returned closure from dispose. Safe on non-Android (no-op channel,
  /// handler simply never fires).
  static VoidCallback register(
    TvNativeKeyHandler handler, {
    PlatformInfo? platform,
  }) {
    final unregister = _dispatcher.register(handler);
    if ((platform ?? PlatformInfo.system()).isAndroid) {
      _bind();
      _syncNative();
    }
    var done = false;
    return () {
      if (done) return;
      done = true;
      unregister();
      if ((platform ?? PlatformInfo.system()).isAndroid) _syncNative();
    };
  }

  static void _bind() {
    if (_bound) return;
    _bound = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'nativeKey') {
        return _dispatcher.dispatch(call.arguments);
      }
      return null;
    });
  }

  static void _syncNative() {
    final want = _dispatcher.hasHandler;
    if (want == _nativeEnabled) return;
    _nativeEnabled = want;
    final generation = ++_syncGeneration;
    // Fire and forget: an older native build without the channel just
    // keeps the old behaviour (logical keys only). If the call fails the
    // flag is reset so a later register retries, unless a newer sync has
    // already superseded this one.
    channel.invokeMethod<void>('setEnabled', {'enabled': want}).catchError(
      (Object _) {
        if (generation == _syncGeneration) _nativeEnabled = !want;
      },
    );
  }
}
