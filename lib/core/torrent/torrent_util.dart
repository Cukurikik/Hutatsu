import 'package:hutatsu/core/network/public_https_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
/// Whether a source url is a torrent (magnet link or .torrent file) rather
/// than a directly-playable http(s) url.
bool isTorrentUrl(WebUrl url) {
  final u = url.trim().toLowerCase();
  return u.startsWith('magnet:') || u.endsWith('.torrent');
}

/// 40-char hex or 32-char base32 BitTorrent info hash.
bool isValidTorrentHash(String hash) =>
    RegExp(r'^[a-fA-F0-9]{40}$').hasMatch(hash) ||
    RegExp(r'^[A-Za-z2-7]{32}$').hasMatch(hash);

/// A tracker an extension/addon may point the device at: known
/// tracker scheme, no userinfo, and a PUBLIC host only (ronde 58
/// review MEDIUM 5). A LAN/loopback tracker would make libtorrent
/// announce to a local service; non-default ports stay legal
/// because public trackers commonly use them.
bool isPublicTrackerUrl(String value) {
  if (value.length > 512) return false;
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  if (!const {'http', 'https', 'udp', 'ws', 'wss'}.contains(uri.scheme)) {
    return false;
  }
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return false;
  return isPublicHost(uri.host);
}

/// Builds the exact magnet a Stremio torrent link describes. [fileIndex] is
/// forwarded as the conventional `so` parameter and preserved even when zero.
/// Returns null for a malformed hash.
String? buildTorrentMagnet({
  required String infoHash,
  List<String> trackers = const [],
  int? fileIndex,
}) {
  if (!isValidTorrentHash(infoHash)) return null;
  if (fileIndex != null && fileIndex < 0) return null;
  final parts = <String>[
    'xt=urn:btih:${infoHash.toLowerCase()}',
    // Filter first, then cap: capping first would let 20 LAN
    // trackers crowd out every public one behind them.
    for (final tracker in trackers.where(isPublicTrackerUrl).take(20))
      'tr=${Uri.encodeQueryComponent(tracker)}',
    if (fileIndex != null) 'so=$fileIndex',
  ];
  return 'magnet:?${parts.join('&')}';
}
