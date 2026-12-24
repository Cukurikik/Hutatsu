import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'torrent_network_policy.dart';
import 'torrent_prefs.dart';
import 'torrent_privacy.dart';

/// One progress event for a torrent DOWNLOAD (offline save), distinct from the
/// streaming engine. `status` in: queued | downloading | copying | done |
/// failed | paused.
class TorrentDownloadProgress {
  const TorrentDownloadProgress({
    required this.id,
    required this.status,
    required this.progress,
    required this.peers,
    required this.downSpeedBps,
    this.upSpeedBps = 0,
    this.filePath,
    this.error,
  });

  final EntityId id;
  final String status;
  final double progress; // 0..1
  final int peers;
  final int downSpeedBps;
  /// AY71: upload shown honestly next to download.
  final int upSpeedBps;
  final String? filePath; // final path/content:// once done
  final String? error;

  // Native EventChannel payload is untrusted: a mistyped or
  // non-finite field must fail closed per field (0/empty/queued/
  // null) instead of throwing and killing the download progress
  // stream, and negative counts or a progress fraction outside
  // 0..1 must never poison the UI. Valid values are preserved
  // exactly.
  static TorrentDownloadProgress fromMap(Map<dynamic, dynamic> m) =>
      TorrentDownloadProgress(
        id: EntityId(m['id'] is String ? m['id'] as String : ''),
        status: m['status'] is String ? m['status'] as String : 'queued',
        progress: _fraction(m['progress']),
        peers: _count(m['peers']),
        downSpeedBps: _count(m['downSpeedBps']),
        upSpeedBps: _count(m['upSpeedBps']),
        filePath: m['filePath'] is String ? m['filePath'] as String : null,
        error: m['error'] is String ? m['error'] as String : null,
      );

  static double _fraction(Object? v) =>
      v is num && v.isFinite && v >= 0 && v <= 1 ? v.toDouble() : 0;

  static int _count(Object? v) =>
      v is num && v.isFinite && v >= 0 ? v.toInt() : 0;
}

/// Dart client for the native torrent DOWNLOAD engine (offline save). Separate
/// from [TorrentService] (streaming) — different channels, different engine.
///
/// The per-profile P2P consent gate is REQUIRED, not optional
/// (ronde 58 review HIGH 1): there is no construction path that
/// reaches the native engine without it, and enqueue / resume /
/// boot-resume all throw [TorrentPrivacyConsentRequired] before
/// any native call when the active profile has not consented —
/// zero peer/tracker/DHT contact. The profile id rides along so
/// native persistence can refuse to resume one profile's
/// downloads under another.
class TorrentDownloadService {
  TorrentDownloadService({required TorrentPrivacy privacy, TorrentPrefs? prefs})
    : _privacy = privacy,
      _prefs = prefs;

  final TorrentPrivacy _privacy;
  final TorrentPrefs? _prefs;

  /// AY71 required-VPN gate (fail-closed, see TorrentService).
  void _requireVpnGate() {
    final gate = torrentVpnGate(
      requireVpn: _prefs?.requireVpn ?? false,
      transport: TorrentTransport.unknown,
    );
    if (!gate.allowed) throw TorrentVpnRequired(gate.reason);
  }

  @visibleForTesting
  TorrentPrivacy get privacyForTest => _privacy;

  static const MethodChannel _method =
      MethodChannel('com.hutatsu.app/torrent_download');
  static const EventChannel _events =
      EventChannel('com.hutatsu.app/torrent_download/events');

  /// Start (or queue) an offline download of [uri] (magnet/.torrent) under [id].
  /// [saveTreeUri] is the user's chosen SAF folder (null = app storage). Throws
  /// a `wifi_only` PlatformException when metered + [allowMobileData] is false,
  /// and [TorrentPrivacyConsentRequired] before any native call when the
  /// active profile has not consented.
  Future<void> enqueue(
    EntityId id,
    ResourceUri uri, {
    TreeUri? saveTreeUri,
    required bool allowMobileData,
    int? fileIndex,
    int? episode,
  }) async {
    _privacy.requireConsent();
    _requireVpnGate();
    return _method.invokeMethod('enqueue', {
      'id': id,
      'uri': uri,
      'saveTreeUri': saveTreeUri,
      'allowMobileData': allowMobileData,
      'profileId': _privacy.profileId,
      'fileIndex': ?fileIndex,
      if (episode != null && episode > 0) 'episode': episode,
    });
  }

  Future<void> pause(EntityId id) => _method.invokeMethod('pause', {'id': id});

  /// Resume one download. Consent is re-checked here (ronde 58
  /// review HIGH 2): revoking consent, or switching to a profile
  /// that never consented, makes resume throw before any native
  /// call instead of silently rejoining the swarm. Native also
  /// refuses a download persisted under another profile.
  Future<void> resume(EntityId id) async {
    _privacy.requireConsent();
    _requireVpnGate();
    return _method.invokeMethod('resume', {
      'id': id,
      'profileId': _privacy.profileId,
    });
  }

  Future<void> cancel(EntityId id) => _method.invokeMethod('cancel', {'id': id});

  /// Stop every active/starting download now. [reason] `revoke`
  /// (consent withdrawn) parks downloads as user-paused: they
  /// only run again on an explicit resume after re-consent.
  /// [reason] `profile` (profile switch) parks them as
  /// profile-paused: they may auto-resume only when the same
  /// profile is active again and still consented. Either way
  /// peer connections close now and nothing seeds afterwards.
  Future<void> pauseAll({required String reason}) =>
      _method.invokeMethod('pauseAll', {'reason': reason});

  /// Boot/profile-return resume of downloads that were mid-flight
  /// when the app was killed. Native never resumes on its own at
  /// engine creation; this gated call is the only path, and it
  /// resumes only entries persisted as active/profile-paused
  /// under the CURRENT profile. Without consent it returns empty
  /// with zero native calls. Returns the ids now running for
  /// this profile so the caller can reconcile its records.
  Future<List<EntityId>> resumePersisted() async {
    if (!_privacy.consented) return const [];
    _requireVpnGate();
    final ids = await _method.invokeListMethod<String>('resumePersisted', {
      'profileId': _privacy.profileId,
    });
    return [for (final id in ids ?? const <String>[]) EntityId(id)];
  }

  // A non-Map native event is corrupt: drop it fail-closed
  // instead of throwing in the cast and erroring the stream.
  Stream<TorrentDownloadProgress> events() => _events
      .receiveBroadcastStream()
      .where((x) => x is Map)
      .map((x) => TorrentDownloadProgress.fromMap(x as Map));
}
