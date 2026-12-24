import 'package:flutter/services.dart';
import 'package:hutatsu/core/async/latest_only.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'torrent_network_policy.dart';
import 'torrent_prefs.dart';
import 'torrent_privacy.dart';

enum TorrentState { finding, buffering, ready, error }

class TorrentProgress {
  const TorrentProgress({
    required this.id,
    required this.state,
    required this.bufferPct,
    required this.peers,
    required this.downSpeedBps,
    this.upSpeedBps = 0,
    this.error,
  });
  final EntityId id;
  final TorrentState state;
  final double bufferPct;
  final int peers;
  final int downSpeedBps;
  /// AY71: upload shown honestly next to download.
  final int upSpeedBps;
  final String? error;

  // Native EventChannel payload is untrusted: a mistyped or
  // non-finite field must fail closed per field (0/empty/finding/
  // null) instead of throwing and killing the progress stream, and
  // negative counts or a buffer fraction outside 0..1 must never
  // poison the UI. Valid values are preserved exactly.
  static TorrentProgress fromMap(Map<dynamic, dynamic> m) => TorrentProgress(
    id: EntityId(m['id'] is String ? m['id'] as String : ''),
    state: _stateFrom(m['state'] is String ? m['state'] as String : null),
    bufferPct: _fraction(m['bufferPct']),
    peers: _count(m['peers']),
    downSpeedBps: _count(m['downSpeedBps']),
    upSpeedBps: _count(m['upSpeedBps']),
    error: m['error'] is String ? m['error'] as String : null,
  );

  static double _fraction(Object? v) =>
      v is num && v.isFinite && v >= 0 && v <= 1 ? v.toDouble() : 0;

  static int _count(Object? v) =>
      v is num && v.isFinite && v >= 0 ? v.toInt() : 0;

  static TorrentState _stateFrom(String? s) => switch (s) {
    'finding' => TorrentState.finding,
    'buffering' => TorrentState.buffering,
    'ready' => TorrentState.ready,
    'error' => TorrentState.error,
    _ => TorrentState.finding,
  };
}

class TorrentService {
  TorrentService({required TorrentPrivacy privacy, TorrentPrefs? prefs})
    : _privacy = privacy,
      _prefs = prefs;

  final TorrentPrefs? _prefs;

  /// AY71 required-VPN gate, checked before any native
  /// call. No transport detector proof exists yet, so the
  /// transport is [TorrentTransport.unknown] and required
  /// VPN fails closed until a detector lands.
  void _requireVpnGate() {
    final gate = torrentVpnGate(
      requireVpn: _prefs?.requireVpn ?? false,
      transport: TorrentTransport.unknown,
    );
    if (!gate.allowed) throw TorrentVpnRequired(gate.reason);
  }

  /// The per-profile gate is required (ronde 58 review HIGH 1):
  /// no construction path reaches the native engine without it,
  /// and a start without consent throws before any peer contact.
  final TorrentPrivacy _privacy;

  static const MethodChannel _method = MethodChannel(
    'com.hutatsu.app/torrent',
  );
  static const EventChannel _events = EventChannel(
    'com.hutatsu.app/torrent/events',
  );

  final _latestStream = LatestOnly();
  EntityId? _activeId;
  Future<Map<String, dynamic>?>? _opening;
  Future<void>? _stopping;
  // A non-Map native event is corrupt: drop it fail-closed
  // instead of throwing in the cast and erroring the stream.
  late final Stream<TorrentProgress> _progress = _events
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map((event) => TorrentProgress.fromMap(event as Map));

  /// Starts streaming a magnet/.torrent; returns the torrent id + a local URL
  /// the player can open. Throws on Wi-Fi block (a `wifi_only` PlatformException
  /// when metered + [allowMobileData] is false), no-metadata, or engine error.
  Future<({EntityId id, WebUrl localUrl})> startStream(
    ResourceUri uri, {
    bool allowMobileData = false,
    int? fileIndex,
    int? episode,
  }) async {
    _privacy.requireConsent();
    _requireVpnGate();
    final generation = _latestStream.next();
    await _stopCurrent();
    if (!_latestStream.isCurrent(generation)) {
      throw StateError('torrent request cancelled');
    }
    final args = <String, dynamic>{
      'uri': uri,
      'allowMobileData': allowMobileData,
    };
    // Omitted when not requested, so every existing caller keeps the
    // engine's largest-video default.
    if (fileIndex != null) args['fileIndex'] = fileIndex;
    // Batch torrents: select this episode's file natively
    // instead of the largest video.
    if (episode != null && episode > 0) args['episode'] = episode;
    final opening = _method.invokeMapMethod<String, dynamic>(
      'startStream',
      args,
    );
    _opening = opening;
    Map<String, dynamic>? res;
    try {
      res = await opening;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
    if (!_latestStream.isCurrent(generation)) {
      throw StateError('torrent request cancelled');
    }
    // Native result is untrusted: mistyped id/localUrl fail
    // closed to empty (same as a null result), valid strings
    // are preserved exactly.
    final rawId = res?['id'];
    final id = rawId is String ? rawId : '';
    final rawLocalUrl = res?['localUrl'];
    _activeId = EntityId(id);
    return (
      id: EntityId(id),
      localUrl: WebUrl(rawLocalUrl is String ? rawLocalUrl : ''),
    );
  }

  Stream<TorrentProgress> events() => _progress;

  /// Stops any stream and deletes the buffered-piece cache.
  /// The cache is bounded by the selected file, lives in the
  /// app cache directory, and is also deleted on every stop;
  /// this is the explicit user-facing clear.
  Future<void> clearCache() async {
    _latestStream.invalidate();
    await _stopCurrent();
    await _method.invokeMethod<void>('clearCache');
  }

  Future<void> stop(EntityId id) {
    _latestStream.invalidate();
    return _stopCurrent(id: id);
  }

  Future<void> _stopCurrent({EntityId? id}) {
    final previous = _stopping;
    final opening = _opening;
    final active = _activeId;
    if (previous != null && opening == null && active == null) return previous;
    if (opening == null && active == null && id == null) {
      return Future<void>.value();
    }
    _opening = null;
    _activeId = null;
    final operation = () async {
      if (previous != null) await previous;
      try {
        await _method.invokeMethod<void>('stopStream', {
          'id': id ?? active ?? '',
        });
      } finally {
        // An old native worker must finish cleanup before a new torrent starts.
        if (opening != null) {
          await opening.then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {},
          );
        }
      }
    }();
    late final Future<void> stopping;
    stopping = operation.whenComplete(() {
      if (identical(_stopping, stopping)) _stopping = null;
    });
    _stopping = stopping;
    return stopping;
  }
}
