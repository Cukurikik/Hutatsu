import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_network_policy.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Persists torrent behavior prefs. `allowMobileData` defaults to false =
/// torrents only run on Wi-Fi (protects mobile data).
class TorrentPrefs {
  static const String boxName = 'torrent_prefs';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  Box get _box => Hive.box(boxName);

  bool get allowMobileData =>
      _box.get('allowMobileData', defaultValue: false) as bool;

  Future<void> setAllowMobileData(bool value) =>
      _box.put('allowMobileData', value);

  /// AY71 rate caps in KB/s; 0 = unlimited. Stored values
  /// clamp on read so a corrupt box cannot set absurd caps.
  int get downloadLimitKbps =>
      clampTorrentLimitKbps((_box.get('downloadLimitKbps') as num?)?.toInt() ?? 0);
  Future<void> setDownloadLimitKbps(int kbps) =>
      _box.put('downloadLimitKbps', clampTorrentLimitKbps(kbps));

  int get uploadLimitKbps =>
      clampTorrentLimitKbps((_box.get('uploadLimitKbps') as num?)?.toInt() ?? 0);
  Future<void> setUploadLimitKbps(int kbps) =>
      _box.put('uploadLimitKbps', clampTorrentLimitKbps(kbps));

  /// DHT peer discovery. On by default (current engine
  /// behaviour); turning it off is the user's privacy call.
  bool get dhtEnabled => _box.get('dhtEnabled', defaultValue: true) as bool;
  Future<void> setDhtEnabled(bool value) => _box.put('dhtEnabled', value);

  /// Local Service Discovery announces on the LAN, so it is
  /// off by default until the user opts in.
  bool get lsdEnabled => _box.get('lsdEnabled', defaultValue: false) as bool;
  Future<void> setLsdEnabled(bool value) => _box.put('lsdEnabled', value);

  /// When on, torrents fail closed unless the transport is
  /// a proven VPN (see torrentVpnGate).
  bool get requireVpn => _box.get('requireVpn', defaultValue: false) as bool;
  Future<void> setRequireVpn(bool value) => _box.put('requireVpn', value);
}
