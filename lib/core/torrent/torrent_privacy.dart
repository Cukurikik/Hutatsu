import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Per-profile peer-to-peer privacy consent (ronde 58).
///
/// Torrent playback/download exposes the device's IP address
/// to peers, trackers, and the DHT, and uploads pieces while
/// it runs. No peer contact may happen for a profile before
/// that profile has accepted the warning, and rejecting (or
/// never seeing) it means torrents simply do not run — the
/// streaming and download entry points check here before any
/// native call. Consent is per ACTUAL profile id — never the
/// source-list bucket (`ProfileSources.effective()`), so a
/// profile reading the primary's sources does not inherit the
/// primary's consent (ronde 58 re-review HIGH 1). It is stored
/// only on this device and never enters a backup: a restored
/// profile on another device must decide again.
class TorrentPrivacy {
  TorrentPrivacy({String Function()? profileId})
    : _profileId = profileId ?? (() => 'default');

  static const String boxName = 'torrent_privacy';

  /// Identity read before the actual profile has loaded (or
  /// while an auth transition has changed the owner but the
  /// profile load has not landed yet). It never consents: the
  /// pre-load identity would otherwise read as the default
  /// profile, so a boot-time resume could revive the default
  /// profile's downloads under a stored kids/guest profile
  /// that never consented (ronde 58 re-review ke-2 HIGH 1).
  static const String notLoadedProfileId = '__profile_not_loaded__';

  final String Function() _profileId;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  Box get _box => Hive.box(boxName);

  String get _key => 'p2pConsent:${_profileId()}';

  bool get consented => _box.get(_key, defaultValue: false) == true;

  /// The profile consent is currently read for. Native download
  /// persistence is tagged with it so a later launch (or another
  /// profile) cannot resume this profile's downloads.
  String get profileId => _profileId();

  /// Throws [TorrentPrivacyConsentRequired] when the active
  /// profile has not consented. Every peer-contact entry point
  /// (stream start, download enqueue, download resume, boot
  /// resume) calls this BEFORE any native call.
  void requireConsent() {
    if (!consented) throw const TorrentPrivacyConsentRequired();
  }

  Future<void> setConsented(bool value) => _box.put(_key, value);
}

/// Thrown before any peer contact when the active profile has
/// not accepted the P2P privacy warning. Callers render the
/// honest direction to the warning (Settings › Torrents or the
/// Hayase screen); nothing has contacted a peer, tracker, or
/// DHT when this is thrown.
class TorrentPrivacyConsentRequired implements Exception {
  const TorrentPrivacyConsentRequired();
  @override
  String toString() =>
      'Peer-to-peer is off for this profile. Review the privacy '
      'warning in Settings › Torrents to allow it.';
}
