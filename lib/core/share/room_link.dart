/// Watch-party room deep links (`hutatsu://room/CODE`, P8) and the
/// safe-fallback decision for app-scheme links no handler claimed.
///
/// The room link was already emitted (party bar / room panel copy
/// `hutatsu://room/$code` to the clipboard) and already registered
/// in the Android manifest, but [OpenLinkService] had no room
/// branch: tapping the link opened the app and silently did
/// nothing. Parsing is an allowlist like every other link here:
/// exactly one path segment, exactly the 6-character room-code
/// alphabet `generateRoomCode` emits, no query/userinfo/port, so a
/// forged link can at most name a room code the join flow then
/// looks up (and honestly reports missing/ended).
library;

import '../environment.dart';

abstract final class RoomLink {
  static const String host = 'room';

  /// Same alphabet as `generateRoomCode` (no I/O/0/1 lookalikes).
  static final RegExp _codePattern = RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$');

  /// Canonical link for [code], or null when [code] is not a room
  /// code this app would ever emit.
  static String? deepLink(String code) {
    final upper = code.trim().toUpperCase();
    if (!_codePattern.hasMatch(upper)) return null;
    return 'hutatsu://$host/$upper';
  }

  /// Parses [uri] as a room link, returning the upper-case code,
  /// or null when it is not one. The legacy scheme is accepted
  /// because the manifest still registers it for older builds.
  static String? parse(Uri uri) {
    if (uri.scheme != Environment.openLinkScheme &&
        uri.scheme != Environment.trackerRedirectScheme) {
      return null;
    }
    if (uri.host != host) return null;
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    if (uri.query.isNotEmpty || uri.fragment.isNotEmpty) return null;
    final segments = uri.pathSegments;
    if (segments.length != 1) return null;
    final code = segments.single.toUpperCase();
    return _codePattern.hasMatch(code) ? code : null;
  }
}

/// Whether an app-scheme link that reached the end of
/// [OpenLinkService] routing unclaimed should land on the safe
/// fallback (a generic, content-free refusal toast; the user
/// stays on whatever safe screen they were on) instead of being
/// silently dropped.
///
/// Tracker OAuth redirects are the one exclusion: they share the
/// link stream, are owned by the tracker listeners, and must
/// never draw a refusal toast here. Foreign schemes (https site
/// links, file/content, discord-*) are not ours to judge.
bool isBrokenAppLink(Uri uri) {
  final appSchemes = {
    Environment.openLinkScheme,
    Environment.trackerRedirectScheme,
    '${Environment.openLinkScheme}-remote',
    '${Environment.trackerRedirectScheme}-remote',
  };
  if (!appSchemes.contains(uri.scheme)) return false;
  final trackerAuthHosts = {
    Environment.anilistRedirectHost.toString(),
    Environment.malRedirectHost.toString(),
    Environment.simklRedirectHost.toString(),
    Environment.mangabakaRedirectHost.toString(),
  };
  return !trackerAuthHosts.contains(uri.host);
}
