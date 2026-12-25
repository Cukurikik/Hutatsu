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

  // A closed box (boot race, test seam) or a foreign-typed open box
  // must fail closed to the Wi-Fi-only default, never crash callers
  // in download/player/settings paths. Reads never reopen the box.
  Box<dynamic>? get _boxOrNull =>
      whitelistedBoxOrNull(boxName);

  bool get allowMobileData =>
      _boxOrNull?.get('allowMobileData', defaultValue: false) == true;

  Future<void> setAllowMobileData(bool value) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('allowMobileData', value);
  }

  /// AY71 rate caps in KB/s; 0 = unlimited. Stored values
  /// clamp on read so a corrupt box cannot set absurd caps.
  int get downloadLimitKbps {
    final v = _boxOrNull?.get('downloadLimitKbps');
    return clampTorrentLimitKbps(
        v is num && v.isFinite ? v.toInt() : 0);
  }

  Future<void> setDownloadLimitKbps(int kbps) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('downloadLimitKbps', clampTorrentLimitKbps(kbps));
  }

  int get uploadLimitKbps {
    final v = _boxOrNull?.get('uploadLimitKbps');
    return clampTorrentLimitKbps(
        v is num && v.isFinite ? v.toInt() : 0);
  }

  Future<void> setUploadLimitKbps(int kbps) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('uploadLimitKbps', clampTorrentLimitKbps(kbps));
  }

  /// DHT peer discovery. On by default (current engine
  /// behaviour); turning it off is the user's privacy call.
  bool get dhtEnabled {
    final v = _boxOrNull?.get('dhtEnabled', defaultValue: true);
    return v is bool ? v : true;
  }

  Future<void> setDhtEnabled(bool value) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('dhtEnabled', value);
  }

  /// Local Service Discovery announces on the LAN, so it is
  /// off by default until the user opts in.
  bool get lsdEnabled =>
      _boxOrNull?.get('lsdEnabled', defaultValue: false) == true;

  Future<void> setLsdEnabled(bool value) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('lsdEnabled', value);
  }

  /// When on, torrents fail closed unless the transport is
  /// a proven VPN (see torrentVpnGate).
  bool get requireVpn =>
      _boxOrNull?.get('requireVpn', defaultValue: false) == true;

  Future<void> setRequireVpn(bool value) async {
    final box = await whitelistedBoxOrOpen(boxName);
    if (box == null) return;
    await box.put('requireVpn', value);
  }
}
