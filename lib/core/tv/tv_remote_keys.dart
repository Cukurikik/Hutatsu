import "package:flutter/services.dart";

/// What a colour / media key on a TV remote means in the player.
///
/// Colour keys follow the broadcast convention viewers already know from
/// set-top boxes: red = danmaku (scrolling comments) toggle, green =
/// subtitles, yellow = quality. Blue is deliberately unmapped (no agreed
/// action yet) so it stays ignored instead of surprising the viewer.
enum TvRemoteAction {
  toggleDanmaku,
  openSubtitles,
  openQuality,
  openAudio,
  play,
  pause,
  playPause,
  stop,
  fastForward,
  rewind,
  nextEpisode,
  previousEpisode,
}

/// Pure classification of colour/media keys. Returns null for every other
/// key (D-pad, OK, Back stay with their existing handlers in tv_keys.dart).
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
  if (key == LogicalKeyboardKey.mediaTrackNext) {
    return TvRemoteAction.nextEpisode;
  }
  if (key == LogicalKeyboardKey.mediaTrackPrevious) {
    return TvRemoteAction.previousEpisode;
  }
  return null;
}

/// Whether holding the key down may keep acting. Only seek keys repeat;
/// play/pause/colour actions must fire once per press, otherwise a held
/// green button would reopen the subtitle menu on every repeat tick.
bool tvRemoteActionRepeats(TvRemoteAction action) =>
    action == TvRemoteAction.fastForward ||
    action == TvRemoteAction.rewind;

/// Phase gate for a remote action: KeyDown always, KeyRepeat only for
/// [tvRemoteActionRepeats], KeyUp never (the matching down already acted,
/// and acting on up would double-fire after menus close).
bool tvRemoteActionAccepts(TvRemoteAction action, KeyEvent event) {
  if (event is KeyDownEvent) return true;
  if (event is KeyRepeatEvent) return tvRemoteActionRepeats(action);
  return false;
}
