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
/// primary's consent (ronde 58 re-review HIGH 1), and it is
/// owner-scoped (`<owner>:<profileId>`, see
/// ViewerProfileStore.torrentIdentity) so one account's
/// consented `default` profile is not another account's
/// consent (re-review ke-3 HIGH 1). It is stored
/// only on this device and never enters a backup: a restored
/// profile on another device must decide again.
class TorrentPrivacy {
  TorrentPrivacy({String Function()? profileId})
    : _profileId = profileId ?? (() => 'default');

  static const String boxName = 'torrent_privacy';

  /// AY71: consent is versioned. Accepting stores this
  /// version; when the warning text materially changes the
  /// version bumps and every profile must accept again —
  /// an old acceptance never silently covers new terms.
  /// Legacy stored `true` was version 1.
  static const int currentConsentVersion = 1;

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
    // Clean keys that must never take effect: the not-loaded
    // sentinel (a dialog accepted mid-auth-transition once
    // recorded consent for that fake identity permanently,
    // re-review ke-3 LOW 2) and legacy profile-id-only keys
    // from before owner-scoped identities, which another
    // account's same-id profile could otherwise inherit.
    // Owner-scoped keys always carry the `<owner>:` prefix.
    final box = _boxOrNull;
    if (box == null) return;
    for (final key in box.keys.toList()) {
      if (key is! String || !key.startsWith('p2pConsent:')) continue;
      final identity = key.substring('p2pConsent:'.length);
      if (identity == notLoadedProfileId || !identity.contains(':')) {
        await _deleteOrFalse(key);
      }
    }
  }

  /// Null when the box is closed or open with a foreign type:
  /// consent must fail closed (never consented, writes inert)
  /// instead of crashing on a plain Hive.box call. Reads never
  /// reopen the box; [init] is what opens it.
  static Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  String get _key => 'p2pConsent:${_profileId()}';

  bool get consented {
    if (_profileId() == notLoadedProfileId) return false;
    final stored = _boxOrNull?.get(_key);
    return stored == currentConsentVersion ||
        (stored == true && currentConsentVersion == 1);
  }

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

  /// Record (or revoke) consent for the current identity.
  /// The not-loaded sentinel can never consent: accepting the
  /// dialog mid-auth-transition must not write a permanent
  /// key for a fake identity that a later transition window
  /// would then read as consented (re-review ke-3 LOW 2).
  /// The write is dropped (and any legacy sentinel key
  /// cleaned); the actual profile still has to consent once
  /// it loads — fail-safe, never a leak.
  Future<void> setConsented(bool value) async {
    final box = _boxOrNull;
    if (box == null) return;
    if (_profileId() == notLoadedProfileId) {
      await box.delete(_key);
      return;
    }
    await box.put(_key, value ? currentConsentVersion : false);
  }
  /// Pasangan hapus [_getOrNull], fail-closed yang sama.
  static Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).delete,
      () => Hive.box<Object?>(boxName).delete,
      () => Hive.box<Object>(boxName).delete,
    ]) {
      try {
        await open()(key);
        return true;
      } catch (_) {}
    }
    return false;
  }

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
