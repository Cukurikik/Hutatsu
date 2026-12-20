/// Colour / media / channel keys on a TV remote (Audit Skills A4).
///
/// Two key universes reach a Flutter TV app and neither alone is
/// complete:
///
/// * Flutter logical keys cover the media transport family
///   (play/pause/stop/fast-forward/rewind/next/previous), channel
///   up/down, guide, info, captions and the audio-track key.
/// * The four colour keys have **no** Flutter logical key at all.
///   Android delivers them as `KEYCODE_PROG_RED` (183) ..
///   `KEYCODE_PROG_BLUE` (186), so they can only arrive through a
///   native keycode forward. [TvRemoteAction.fromAndroidKeyCode]
///   is that contract; until a native forwarder exists the colour
///   actions simply never fire — nothing is claimed.
///
/// Dispatch policy is fail-closed where it matters and permissive
/// only where refusing would be unsafe: transport of content that
/// is already playing (play/pause/stop/seek, caption/audio track)
/// always works, including for a Kids profile, incognito, or
/// before identity loads — a remote that cannot pause is a
/// hazard, not a safeguard. Actions that navigate to new content
/// (next/previous episode, channel change), disclose state, or
/// run a screen-defined shortcut (guide, info, record, colour
/// slots) are blocked unless identity
/// is loaded and the profile is neither Kids nor incognito.
/// A blocked action is *swallowed*, never left to fall through to
/// the screen underneath the dialog/player that owns the key.
library;

import 'package:flutter/services.dart';

enum TvRemoteAction {
  play,
  pause,
  playPause,
  stop,
  fastForward,
  rewind,
  next,
  previous,
  record,
  channelUp,
  channelDown,
  guide,
  info,
  captions,
  audioTrack,
  colorRed,
  colorGreen,
  colorYellow,
  colorBlue,
  toggleDanmaku,
  openSubtitles,
  openQuality,
  openAudio,
  nextEpisode,
  previousEpisode;

  /// Transport of already-playing content. Always allowed: see the
  /// library doc. Captions/audio-track switch a track of the
  /// current item only, so they are transport too.
  bool get isTransport => switch (this) {
        TvRemoteAction.play ||
        TvRemoteAction.pause ||
        TvRemoteAction.playPause ||
        TvRemoteAction.stop ||
        TvRemoteAction.fastForward ||
        TvRemoteAction.rewind ||
        TvRemoteAction.captions ||
        TvRemoteAction.audioTrack =>
          true,
        _ => false,
      };

  bool get isColor => switch (this) {
        TvRemoteAction.colorRed ||
        TvRemoteAction.colorGreen ||
        TvRemoteAction.colorYellow ||
        TvRemoteAction.colorBlue =>
          true,
        _ => false,
      };

  /// Holding the key may keep acting. Seek and channel-zap repeat;
  /// toggles and shortcuts must not: a held play/pause or colour
  /// key would otherwise storm the handler dozens of times.
  bool get allowsRepeat => switch (this) {
        TvRemoteAction.fastForward ||
        TvRemoteAction.rewind ||
        TvRemoteAction.channelUp ||
        TvRemoteAction.channelDown =>
          true,
        _ => false,
      };

  /// Flutter logical key -> action, null for anything else
  /// (arrows/OK/back stay with the okKeys/backKeys classification
  /// in tv_keys.dart; volume stays with the OS).
  static TvRemoteAction? fromLogicalKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.mediaPlay) return TvRemoteAction.play;
    if (key == LogicalKeyboardKey.mediaPause) return TvRemoteAction.pause;
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      return TvRemoteAction.playPause;
    }
    if (key == LogicalKeyboardKey.mediaStop) return TvRemoteAction.stop;
    if (key == LogicalKeyboardKey.mediaFastForward) {
      return TvRemoteAction.fastForward;
    }
    if (key == LogicalKeyboardKey.mediaRewind) return TvRemoteAction.rewind;
    if (key == LogicalKeyboardKey.mediaTrackNext) return TvRemoteAction.next;
    if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      return TvRemoteAction.previous;
    }
    if (key == LogicalKeyboardKey.mediaRecord) return TvRemoteAction.record;
    if (key == LogicalKeyboardKey.channelUp) return TvRemoteAction.channelUp;
    if (key == LogicalKeyboardKey.channelDown) {
      return TvRemoteAction.channelDown;
    }
    if (key == LogicalKeyboardKey.guide) return TvRemoteAction.guide;
    if (key == LogicalKeyboardKey.info) return TvRemoteAction.info;
    if (key == LogicalKeyboardKey.subtitle) return TvRemoteAction.captions;
    if (key == LogicalKeyboardKey.mediaAudioTrack) {
      return TvRemoteAction.audioTrack;
    }
    return null;
  }

  /// Android `KeyEvent` keycode -> action. This is the only route
  /// the colour keys can take, and a native forwarder must use
  /// exactly these codes. Unknown codes map to null (ignored),
  /// never guessed.
  static TvRemoteAction? fromAndroidKeyCode(int keyCode) =>
      _androidKeyCodes[keyCode];

  static const Map<int, TvRemoteAction> _androidKeyCodes = {
    85: TvRemoteAction.playPause, // KEYCODE_MEDIA_PLAY_PAUSE
    86: TvRemoteAction.stop, // KEYCODE_MEDIA_STOP
    87: TvRemoteAction.next, // KEYCODE_MEDIA_NEXT
    88: TvRemoteAction.previous, // KEYCODE_MEDIA_PREVIOUS
    89: TvRemoteAction.rewind, // KEYCODE_MEDIA_REWIND
    90: TvRemoteAction.fastForward, // KEYCODE_MEDIA_FAST_FORWARD
    126: TvRemoteAction.play, // KEYCODE_MEDIA_PLAY
    127: TvRemoteAction.pause, // KEYCODE_MEDIA_PAUSE
    130: TvRemoteAction.record, // KEYCODE_MEDIA_RECORD
    165: TvRemoteAction.info, // KEYCODE_INFO
    166: TvRemoteAction.channelUp, // KEYCODE_CHANNEL_UP
    167: TvRemoteAction.channelDown, // KEYCODE_CHANNEL_DOWN
    172: TvRemoteAction.guide, // KEYCODE_GUIDE
    175: TvRemoteAction.captions, // KEYCODE_CAPTIONS
    183: TvRemoteAction.colorRed, // KEYCODE_PROG_RED
    184: TvRemoteAction.colorGreen, // KEYCODE_PROG_GREEN
    185: TvRemoteAction.colorYellow, // KEYCODE_PROG_YELLOW
    186: TvRemoteAction.colorBlue, // KEYCODE_PROG_BLUE
    222: TvRemoteAction.audioTrack, // KEYCODE_MEDIA_AUDIO_TRACK
  };
}

/// Gate facts at dispatch time, from the freshest profile state.
/// Every field must be positively safe for a non-transport action.
class TvRemoteGate {
  const TvRemoteGate({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
  });

  /// Nothing known about who holds the remote: non-transport keys
  /// are blocked, transport still works.
  static const TvRemoteGate unknown = TvRemoteGate(
    identityLoaded: false,
    isKids: false,
    incognito: false,
  );

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Null when [action] may run, else the blocking reason. Order:
  /// identity first, then Kids, then incognito — the same order as
  /// the launcher publish gate.
  String? blockReason(TvRemoteAction action) {
    if (action.isTransport) return null;
    if (!identityLoaded) return 'identity-not-loaded';
    if (isKids) return 'kids-profile';
    if (incognito) return 'incognito';
    return null;
  }

  bool allows(TvRemoteAction action) => blockReason(action) == null;
}

enum TvRemotePhase { down, repeat, up }

enum TvRemoteDecision {
  /// Run the bound handler.
  act,

  /// Our key, but the gate is closed or no handler is bound for a
  /// colour slot: consume it so it cannot fall through to the
  /// screen underneath.
  swallow,

  /// Not our key, or a phase that never acts: leave it alone.
  ignore,
}

/// Pure dispatch decision for one remote key event.
///
/// [bound] says whether the owning screen bound a handler for this
/// action. An unbound transport/guide/etc. key is ignored (the
/// screen simply does not offer it), but an unbound *colour* key
/// is swallowed: colour slots are screen-defined shortcuts, and a
/// stray colour press must not reach whatever is underneath a
/// dialog or player surface.
TvRemoteDecision decideTvRemoteKey({
  required TvRemoteAction? action,
  required TvRemotePhase phase,
  required TvRemoteGate gate,
  required bool bound,
  bool shieldUnbound = false,
}) {
  if (action == null) return TvRemoteDecision.ignore;
  if (phase == TvRemotePhase.up) return TvRemoteDecision.ignore;
  if (phase == TvRemotePhase.repeat && !action.allowsRepeat) {
    // Swallow repeats of a held toggle/shortcut so the matching
    // key-up pair stays clean and nothing underneath sees them.
    return TvRemoteDecision.swallow;
  }
  if (!gate.allows(action)) return TvRemoteDecision.swallow;
  if (!bound) {
    // Colour slots always swallow unbound; a shielded popup/dialog
    // scope also swallows unbound non-transport keys so they cannot
    // fall through to the screen underneath. Unbound transport is
    // never shielded: pause must keep working over a dialog.
    return (action.isColor || (shieldUnbound && !action.isTransport))
        ? TvRemoteDecision.swallow
        : TvRemoteDecision.ignore;
  }
  return TvRemoteDecision.act;
}

/// Phase of a Flutter [KeyEvent] in remote terms.
TvRemotePhase tvRemotePhaseOf(KeyEvent event) => switch (event) {
      KeyDownEvent() => TvRemotePhase.down,
      KeyRepeatEvent() => TvRemotePhase.repeat,
      _ => TvRemotePhase.up,
    };

/// Colour/media key classification (daytona3 surface): red danmaku,
/// green subtitles, yellow quality, blue unmapped.
TvRemoteAction? tvRemoteActionFor(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.colorF0Red) {
    return TvRemoteAction.toggleDanmaku;
  }
  if (key == LogicalKeyboardKey.colorF1Green) {
    return TvRemoteAction.openSubtitles;
  }
  if (key == LogicalKeyboardKey.colorF2Yellow) {
    return TvRemoteAction.openQuality;
  }
  if (key == LogicalKeyboardKey.closedCaptionToggle) {
    return TvRemoteAction.openSubtitles;
  }
  if (key == LogicalKeyboardKey.mediaAudioTrack) {
    return TvRemoteAction.openAudio;
  }
  if (key == LogicalKeyboardKey.mediaTrackNext) {
    return TvRemoteAction.nextEpisode;
  }
  if (key == LogicalKeyboardKey.mediaTrackPrevious) {
    return TvRemoteAction.previousEpisode;
  }
  return TvRemoteAction.fromLogicalKey(key);
}

bool tvRemoteActionRepeats(TvRemoteAction action) => action.allowsRepeat;

bool tvRemoteActionAccepts(TvRemoteAction action, KeyEvent event) {
  if (event is KeyDownEvent) return true;
  if (event is KeyRepeatEvent) return tvRemoteActionRepeats(action);
  return false;
}
