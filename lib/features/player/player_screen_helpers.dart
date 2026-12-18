// God-file ronde 4: diekstrak jadi library terpisah, tanpa
// perubahan perilaku.
import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/playback/playback_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Fullscreen player: a live [Video] with a tap-to-toggle
/// overlay (auto-hiding), configurable double-tap seek, long-press 2x speed, a
/// stream-bound seek slider, and Speed / Audio / Quality / Source / Next
/// controls. Forces landscape + immersive UI while open and restores portrait
/// on dispose.
/// External players that forward HTTP request headers (Referer/Origin/Cookie)
/// to the stream. Players NOT on this list (VLC, SPlayer, LeePlayer, …) ignore
/// them, so a header-gated source 403s — for those, `launchExternalThenPop`
/// hands the player the local header-injecting proxy URL instead (which adds
/// the headers upstream). Prefix-matched to cover package variants (e.g. MX
/// Player free `.ad` + `.pro`).
const List<String> kHeaderForwardingPlayers = [
  'com.mxtech.videoplayer', // MX Player (free .ad + pro)
  'com.brouken.player', // Just Player
];
/// True when [headers] carry a gating header (Referer/Origin/Cookie) that the
/// chosen external player [pkg] cannot forward — so the stream would 403 and we
/// should use the built-in player instead. Pure so it is unit-testable.
bool headerGatedButPlayerCant(Map<String, String>? headers, String pkg) {
  if (headers == null || headers.isEmpty || pkg.isEmpty) return false;
  final gated = headers.keys.any((k) {
    final lk = k.toLowerCase();
    return lk == 'referer' || lk == 'origin' || lk == 'cookie';
  });
  if (!gated) return false;
  return !kHeaderForwardingPlayers.any(pkg.startsWith);
}
/// Physical turns switch between the portrait page and landscape fullscreen.
/// Returns null when nothing should change.
PlayerPresentation? rotationPresentation({
  required Orientation? last,
  required Orientation current,
  required PlayerPresentation presentation,
  bool portraitFullscreen = false,
}) {
  if (portraitFullscreen || last == null || last == current) {
    return null;
  }
  if (current == Orientation.landscape &&
      presentation == PlayerPresentation.watchPage) {
    return PlayerPresentation.fullscreen;
  }
  if (current == Orientation.portrait &&
      presentation == PlayerPresentation.fullscreen) {
    return PlayerPresentation.watchPage;
  }
  return null;
}
PlayerPresentation initialPresentation({
  required bool isTv,
  required String orientation,
  required bool isLandscape,
}) {
  if (isTv ||
      (orientation != 'portrait' && (orientation != 'system' || isLandscape))) {
    return PlayerPresentation.fullscreen;
  }
  return PlayerPresentation.watchPage;
}
/// True when [url] is already served by a local proxy (localhost / 127.0.0.1) —
/// e.g. a CloudStream extractor's own proxy.
///
/// No longer gates the external-player hand-off. It used to: such URLs were
/// passed through untouched because they were assumed to be header-injected
/// already. They aren't — an extractor's proxy forwards whatever UA called it,
/// so VLC's UA reached Cloudflare and drew a 403. They now go through our proxy
/// like any other header-gated source.
bool isLocalStreamUrl(WebUrl url) {
  final u = url.toLowerCase();
  return u.startsWith('http://localhost') ||
      u.startsWith('http://127.0.0.1') ||
      u.startsWith('https://localhost') ||
      u.startsWith('https://127.0.0.1');
}
/// True when [url] is an MPEG-DASH manifest (`.mpd`, ignoring any query string).
/// External players can't reliably play header-gated DASH and our proxy only
/// rewrites HLS, so these route to the built-in player.
bool isDashUrl(WebUrl url) =>
    url.toLowerCase().split('?').first.endsWith('.mpd');
/// The speed a hold-to-speed gesture goes back to when the finger lifts:
/// whatever was playing when the hold began.
///
/// It used to be a hard-coded 1.0, so holding for a second threw away a speed
/// the viewer had chosen by hand — pick 2x, hold, let go, and you were at 1x
/// with nothing saying why.
///
/// [current] is guarded because mpv reports a rate of 0 in the moment a track
/// is still opening. Restoring that would leave the video stopped with no
/// obvious way back, so anything not positive falls back to normal speed.
double rateToRestoreAfterHold(double current) => current > 0 ? current : 1.0;
