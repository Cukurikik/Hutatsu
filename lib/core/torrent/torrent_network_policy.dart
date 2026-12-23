/// AY71: explicit torrent transport categories and the
/// fail-closed required-VPN gate.
///
/// Proxy, VPN and Tor are distinct named categories so the
/// UI and the gate can never blur them: a proxy is not a
/// VPN, and Tor is only a category label here — no Tor
/// daemon is built or bundled ([torrentTorDaemonBuilt]),
/// so nothing may claim Tor protection.
enum TorrentTransport { unknown, direct, proxy, vpn, tor }

/// Declared, not implied: Hutatsu ships no Tor daemon.
const bool torrentTorDaemonBuilt = false;

/// Highest rate cap the prefs accept, in KB/s (100 MB/s).
const int torrentLimitMaxKbps = 102400;

/// 0 = unlimited. Negative or absurd stored values clamp
/// instead of reaching the engine as-is.
int clampTorrentLimitKbps(int kbps) =>
    kbps <= 0 ? 0 : (kbps > torrentLimitMaxKbps ? torrentLimitMaxKbps : kbps);

/// The required-VPN decision. When the user requires a VPN
/// for torrents, only a transport proven to be a VPN may
/// contact peers: unknown (no detector proof yet), direct,
/// proxy and Tor all fail closed with a named reason.
({bool allowed, String reason}) torrentVpnGate({
  required bool requireVpn,
  required TorrentTransport transport,
}) {
  if (!requireVpn || transport == TorrentTransport.vpn) {
    return (allowed: true, reason: '');
  }
  return (
    allowed: false,
    reason: 'Torrents require a VPN in Settings, but the current '
        'connection is not a proven VPN (${transport.name}). '
        'Nothing contacted a peer.',
  );
}

/// Thrown before any peer contact when required-VPN is on
/// and the transport is not a proven VPN.
class TorrentVpnRequired implements Exception {
  const TorrentVpnRequired(this.reason);
  final String reason;
  @override
  String toString() => reason;
}
