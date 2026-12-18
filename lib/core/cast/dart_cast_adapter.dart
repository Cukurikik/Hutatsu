import 'dart:async';

import 'package:dart_cast/dart_cast.dart' as dc;

import '../models/video_source.dart';

/// Host seam for the pure-Dart `dart_cast` package (Chromecast CASTV2,
/// AirPlay, DLNA) — an ADDITIONAL cast path next to the native
/// CastController, which stays the working default.
///
/// Safety contract (fail-closed, same order as the plugin gate):
/// identity not loaded -> Kids -> incognito -> NSFW media without the
/// explicit 18+ toggle. The gate runs before discovery, session, or
/// metadata is touched. Discovery never auto-connects; a session only
/// starts from an explicit [DartCastAdapter.load] naming a target that
/// discovery actually returned. Adult titles/posters never reach the
/// target (always null for NSFW media, even with the 18+ toggle on).
/// There is deliberately NO headers parameter: secret request headers
/// stay with the host LAN proxy (`CastProxyServer`), never the target.
/// URLs carrying credentials (user-info, credential query keys) are
/// refused; plain HTTP is only accepted for a private-LAN host proxy.
/// `dc.CastLogger` is forced silent: the package logs URLs and request
/// headers when a callback is installed, so Hutatsu never installs one.
/// Result objects and [logSummary] strings never contain titles, URLs,
/// device labels, addresses, or device ids.
enum DartCastProtocol { chromecast, airplay, dlna }

/// Gate snapshot supplied by the host UI at every call.
class DartCastGateContext {
  const DartCastGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Explicit 18+ toggle on an adult profile.
  final bool adultToggle18;
}

/// Why a discovery/load/transport call did not proceed. Honest reasons,
/// never carrying media or device details.
enum DartCastBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  disposed,
  discoveryInProgress,
  discoveryFailed,
  unknownTarget,
  unsupportedContainer,
  invalidMediaUrl,
  credentialMediaUrl,
  connectFailed,
  loadFailed,
  transportFailed,
  noActiveSession,
}

/// A discovered target as the host may see it: no address, no metadata.
class DartCastTarget {
  const DartCastTarget({
    required this.id,
    required this.label,
    required this.protocol,
  });

  final String id;
  final String label;
  final DartCastProtocol protocol;
}

enum DartCastDiscoveryStatus {
  /// At least one target was actually reported by discovery.
  found,

  /// Discovery ran and reported an empty list.
  noneFound,

  /// Discovery produced no report at all (error/silence): availability
  /// is unknown and is never claimed as available or empty.
  unknown,

  /// The gate refused before discovery was touched.
  blocked,
}

class DartCastDiscoveryResult {
  const DartCastDiscoveryResult({
    required this.status,
    this.targets = const [],
    this.block,
  });

  final DartCastDiscoveryStatus status;
  final List<DartCastTarget> targets;
  final DartCastBlock? block;

  String get logSummary {
    final protocols = targets.map((t) => t.protocol.name).toSet().join(',');
    return 'dart_cast discovery status=${status.name} '
        'targets=${targets.length}'
        '${protocols.isEmpty ? '' : ' protocols=$protocols'}'
        '${block == null ? '' : ' block=${block!.name}'}';
  }
}

class DartCastSubtitleRequest {
  const DartCastSubtitleRequest({
    required this.url,
    required this.lang,
    this.label,
    this.format,
  });

  final String url;
  final String lang;
  final String? label;

  /// `vtt` or `srt`; anything else is dropped, never sent.
  final String? format;
}

/// Media the host asks to load. No headers field by design (see above).
class DartCastMediaRequest {
  const DartCastMediaRequest({
    required this.url,
    required this.container,
    this.title,
    this.posterUrl,
    this.subtitles = const [],
    this.startAt = Duration.zero,
    this.duration = Duration.zero,
    required this.isNsfw,
  });

  final String url;
  final SourceContainer container;
  final String? title;
  final String? posterUrl;
  final List<DartCastSubtitleRequest> subtitles;
  final Duration startAt;
  final Duration duration;
  final bool isNsfw;
}

class DartCastLoadResult {
  const DartCastLoadResult({
    required this.ok,
    this.block,
    this.protocol,
    this.droppedSubtitleCount = 0,
  });

  final bool ok;
  final DartCastBlock? block;
  final DartCastProtocol? protocol;
  final int droppedSubtitleCount;

  String get logSummary =>
      'dart_cast load ok=$ok'
      '${protocol == null ? '' : ' protocol=${protocol!.name}'}'
      ' droppedSubtitles=$droppedSubtitleCount'
      '${block == null ? '' : ' block=${block!.name}'}';
}

/// Engine seam so the adapter is testable with fakes — no real device
/// or network in tests.
abstract class DartCastEngine {
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  );
  void stopDiscovery();
  Future<dc.CastSession> connect(dc.CastDevice device);
  Future<void> dispose();
}

/// Real engine over `dc.CastService` with all three protocol providers.
class DartCastRealEngine implements DartCastEngine {
  DartCastRealEngine() {
    // The package logs media URLs and request headers through this
    // callback; Hutatsu keeps it silent, always.
    dc.CastLogger.setCallback(null);
    _service = dc.CastService(
      discoveryProviders: [
        dc.ChromecastDiscoveryProvider(),
        dc.AirPlayDiscoveryProvider(),
        dc.DlnaDiscoveryProvider(),
      ],
      sessionFactory: (device) => switch (device.protocol) {
        dc.CastProtocol.chromecast => dc.ChromecastSession(device: device),
        dc.CastProtocol.airplay => dc.AirPlaySession(device),
        // Throws when discovery metadata lacks control URLs; the
        // adapter surfaces that as an honest connect failure.
        dc.CastProtocol.dlna => dc.DlnaSession.fromDevice(device),
      },
    );
  }

  late final dc.CastService _service;

  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) => _service.startDiscovery(protocols: protocols, timeout: timeout);

  @override
  void stopDiscovery() => _service.stopDiscovery();

  @override
  Future<dc.CastSession> connect(dc.CastDevice device) =>
      _service.connect(device);

  @override
  Future<void> dispose() => _service.dispose();
}

class DartCastAdapter {
  DartCastAdapter({
    DartCastEngine? engine,
    this.connectTimeout = const Duration(seconds: 15),
    this.loadTimeout = const Duration(seconds: 20),
  }) : _engine = engine ?? DartCastRealEngine();

  static const int maxTargets = 32;
  static const int maxSubtitles = 8;
  static const Duration maxDiscoveryTimeout = Duration(seconds: 15);
  static const Duration minDiscoveryTimeout = Duration(seconds: 1);

  final DartCastEngine _engine;
  final Duration connectTimeout;
  final Duration loadTimeout;

  final Map<String, dc.CastDevice> _devices = {};
  dc.CastSession? _session;
  String? _activeTargetId;
  bool _discovering = false;
  bool _disposed = false;

  /// Bumped on disconnect/dispose so an in-flight load that finishes
  /// late cannot resurrect a session the host already tore down.
  int _generation = 0;

  bool get isDisposed => _disposed;
  String? get activeTargetId => _activeTargetId;

  DartCastBlock? _gate(DartCastGateContext context, {required bool isNsfw}) {
    if (_disposed) return DartCastBlock.disposed;
    if (!context.identityLoaded) return DartCastBlock.identityNotLoaded;
    if (context.isKids) return DartCastBlock.kidsProfile;
    if (context.isIncognito) return DartCastBlock.incognito;
    if (isNsfw && !context.adultToggle18) {
      return DartCastBlock.nsfwNeedsAdultToggle;
    }
    return null;
  }

  /// Runs one bounded discovery. Never connects to anything.
  /// [mediaIsNsfw] lets the host gate discovery for the media it is
  /// about to offer casting for, before any network scan starts.
  Future<DartCastDiscoveryResult> discover(
    DartCastGateContext context, {
    Set<DartCastProtocol> protocols = const {
      DartCastProtocol.chromecast,
      DartCastProtocol.airplay,
      DartCastProtocol.dlna,
    },
    Duration timeout = const Duration(seconds: 10),
    bool mediaIsNsfw = false,
  }) async {
    final block = _gate(context, isNsfw: mediaIsNsfw);
    if (block != null) {
      return DartCastDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: block,
      );
    }
    if (_discovering) {
      return const DartCastDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: DartCastBlock.discoveryInProgress,
      );
    }
    final bounded = timeout < minDiscoveryTimeout
        ? minDiscoveryTimeout
        : (timeout > maxDiscoveryTimeout ? maxDiscoveryTimeout : timeout);
    _discovering = true;
    _devices.clear();
    var emitted = false;
    var sawError = false;
    var latest = <dc.CastDevice>[];
    final done = Completer<void>();
    StreamSubscription<List<dc.CastDevice>>? sub;
    Timer? timer;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    try {
      sub = _engine
          .discover(protocols.map(_toPackageProtocol).toSet(), bounded)
          .listen(
            (devices) {
              emitted = true;
              latest = devices;
            },
            onError: (Object _) {
              sawError = true;
              finish();
            },
            onDone: finish,
          );
      timer = Timer(bounded, finish);
      await done.future;
    } catch (_) {
      sawError = true;
    } finally {
      timer?.cancel();
      await sub?.cancel();
      try {
        _engine.stopDiscovery();
      } catch (_) {
        // Stopping a dead scan must not mask the discovery result.
      }
      _discovering = false;
    }
    if (_disposed) {
      return const DartCastDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: DartCastBlock.disposed,
      );
    }
    if (!emitted) {
      return DartCastDiscoveryResult(
        status: DartCastDiscoveryStatus.unknown,
        block: sawError ? DartCastBlock.discoveryFailed : null,
      );
    }
    final targets = <DartCastTarget>[];
    final seen = <String>{};
    for (final device in latest) {
      if (targets.length >= maxTargets) break;
      if (!seen.add(device.id)) continue;
      _devices[device.id] = device;
      targets.add(
        DartCastTarget(
          id: device.id,
          label: _cleanLabel(device.name),
          protocol: _fromPackageProtocol(device.protocol),
        ),
      );
    }
    return DartCastDiscoveryResult(
      status: targets.isEmpty
          ? DartCastDiscoveryStatus.noneFound
          : DartCastDiscoveryStatus.found,
      targets: List.unmodifiable(targets),
    );
  }

  /// Explicitly connects (if needed) and loads [media] on [targetId],
  /// which must come from a previous [discover] result.
  Future<DartCastLoadResult> load(
    DartCastGateContext context, {
    required String targetId,
    required DartCastMediaRequest media,
  }) async {
    final block = _gate(context, isNsfw: media.isNsfw);
    if (block != null) return DartCastLoadResult(ok: false, block: block);
    final device = _devices[targetId];
    if (device == null) {
      return const DartCastLoadResult(
        ok: false,
        block: DartCastBlock.unknownTarget,
      );
    }
    final protocol = _fromPackageProtocol(device.protocol);
    final type = _mediaType(media);
    if (type == null) {
      return DartCastLoadResult(
        ok: false,
        block: DartCastBlock.unsupportedContainer,
        protocol: protocol,
      );
    }
    final urlBlock = _validateMediaUrl(media.url);
    if (urlBlock != null) {
      return DartCastLoadResult(ok: false, block: urlBlock, protocol: protocol);
    }
    final subtitles = _buildSubtitles(media.subtitles, scrubLabels: media.isNsfw);
    final generation = _generation;
    var connecting = false;
    try {
      if (_session == null || _activeTargetId != targetId) {
        connecting = true;
        await _dropSession();
        final session = await _engine
            .connect(device)
            .timeout(connectTimeout);
        if (generation != _generation || _disposed) {
          await _safeDisconnect(session);
          return const DartCastLoadResult(
            ok: false,
            block: DartCastBlock.disposed,
          );
        }
        _session = session;
        _activeTargetId = targetId;
        connecting = false;
      }
      await _session!
          .loadMedia(
            dc.CastMedia(
              url: media.url,
              type: type,
              // Adult title/poster never reach the target, toggle or not.
              title: media.isNsfw ? null : _cleanTitle(media.title),
              imageUrl: media.isNsfw ? null : _cleanPoster(media.posterUrl),
              startPosition: media.startAt > Duration.zero
                  ? media.startAt
                  : null,
              duration: media.duration > Duration.zero ? media.duration : null,
              subtitles: subtitles.kept,
            ),
          )
          .timeout(loadTimeout);
    } on TimeoutException {
      await _dropSession();
      return DartCastLoadResult(
        ok: false,
        block: connecting
            ? DartCastBlock.connectFailed
            : DartCastBlock.loadFailed,
        protocol: protocol,
        droppedSubtitleCount: subtitles.dropped,
      );
    } catch (_) {
      final wasConnected = _session != null;
      await _dropSession();
      return DartCastLoadResult(
        ok: false,
        block: wasConnected
            ? DartCastBlock.loadFailed
            : DartCastBlock.connectFailed,
        protocol: protocol,
        droppedSubtitleCount: subtitles.dropped,
      );
    }
    if (generation != _generation || _disposed) {
      await _dropSession();
      return const DartCastLoadResult(
        ok: false,
        block: DartCastBlock.disposed,
      );
    }
    return DartCastLoadResult(
      ok: true,
      protocol: protocol,
      droppedSubtitleCount: subtitles.dropped,
    );
  }

  Future<DartCastBlock?> play(DartCastGateContext context) =>
      _transport(context, (s) => s.play());
  Future<DartCastBlock?> pause(DartCastGateContext context) =>
      _transport(context, (s) => s.pause());
  Future<DartCastBlock?> stop(DartCastGateContext context) =>
      _transport(context, (s) => s.stop());
  Future<DartCastBlock?> seek(
    DartCastGateContext context,
    Duration position,
  ) => _transport(
    context,
    (s) => s.seek(position < Duration.zero ? Duration.zero : position),
  );

  Future<DartCastBlock?> _transport(
    DartCastGateContext context,
    Future<void> Function(dc.CastSession) action,
  ) async {
    // A profile that became Kids/incognito/unloaded mid-session loses
    // the session instead of keeping control of the target.
    final block = _gate(context, isNsfw: false);
    if (block != null) {
      if (block != DartCastBlock.disposed) await disconnect();
      return block;
    }
    final session = _session;
    if (session == null) return DartCastBlock.noActiveSession;
    try {
      await action(session).timeout(loadTimeout);
      return null;
    } catch (_) {
      return DartCastBlock.transportFailed;
    }
  }

  /// Always allowed, even from a gated profile: tearing a session down
  /// must never be blocked.
  Future<void> disconnect() async {
    _generation++;
    await _dropSession();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    try {
      _engine.stopDiscovery();
    } catch (_) {}
    await _dropSession();
    try {
      await _engine.dispose();
    } catch (_) {}
    _devices.clear();
  }

  Future<void> _dropSession() async {
    final session = _session;
    _session = null;
    _activeTargetId = null;
    if (session != null) await _safeDisconnect(session);
  }

  Future<void> _safeDisconnect(dc.CastSession session) async {
    try {
      await session.disconnect().timeout(connectTimeout);
    } catch (_) {}
    try {
      session.dispose();
    } catch (_) {}
  }
}

dc.CastProtocol _toPackageProtocol(DartCastProtocol p) => switch (p) {
  DartCastProtocol.chromecast => dc.CastProtocol.chromecast,
  DartCastProtocol.airplay => dc.CastProtocol.airplay,
  DartCastProtocol.dlna => dc.CastProtocol.dlna,
};

DartCastProtocol _fromPackageProtocol(dc.CastProtocol p) => switch (p) {
  dc.CastProtocol.chromecast => DartCastProtocol.chromecast,
  dc.CastProtocol.airplay => DartCastProtocol.airplay,
  dc.CastProtocol.dlna => DartCastProtocol.dlna,
};

dc.CastMediaType? _mediaType(DartCastMediaRequest media) =>
    switch (media.container) {
      SourceContainer.hls => dc.CastMediaType.hls,
      SourceContainer.mp4 => dc.CastMediaType.mp4,
      // A torrent stream cannot be handed to a cast target.
      SourceContainer.torrent => null,
      SourceContainer.unknown =>
        (Uri.tryParse(media.url)?.path ?? media.url).contains('.m3u8')
            ? dc.CastMediaType.hls
            : dc.CastMediaType.mp4,
    };

const _credentialQueryKeys = {
  'token',
  'access_token',
  'refresh_token',
  'api_key',
  'apikey',
  'auth',
  'authorization',
  'password',
  'passwd',
  'secret',
  'signature',
  'sig',
  'key',
  'session',
  'cookie',
  'x-amz-signature',
  'x-amz-credential',
  'x-amz-security-token',
};

bool _hasCredentialQuery(Uri uri) {
  for (final key in uri.queryParameters.keys) {
    final k = key.toLowerCase();
    if (_credentialQueryKeys.contains(k) ||
        k.contains('token') ||
        k.contains('secret') ||
        k.contains('signature') ||
        k.contains('password')) {
      return true;
    }
  }
  return false;
}

bool _isPrivateLanHost(String host) {
  final h = host.toLowerCase();
  if (h.endsWith('.local')) return true;
  final v4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(h);
  if (v4 != null) {
    final octets = [for (var i = 1; i <= 4; i++) int.parse(v4.group(i)!)];
    if (octets.any((o) => o > 255)) return false;
    final a = octets[0];
    final b = octets[1];
    if (a == 10) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    return false;
  }
  // IPv6 unique-local fc00::/7 (host arrives without brackets). The
  // ':' requirement keeps public hostnames like fd.example.com out.
  return h.contains(':') && (h.startsWith('fc') || h.startsWith('fd'));
}

bool _isLoopbackOrLinkLocal(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h == '::1' || h.startsWith('fe80:')) return true;
  final v4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.\d{1,3}\.\d{1,3}$')
      .firstMatch(h);
  if (v4 == null) return false;
  final a = int.parse(v4.group(1)!);
  final b = int.parse(v4.group(2)!);
  return a == 127 || a == 0 || (a == 169 && b == 254);
}

/// Host forms some resolvers treat as IP addresses (single integer,
/// 0x-hex, dotted parts with leading zeros / out-of-range octets) can
/// alias loopback or LAN addresses behind a public-looking name.
bool _isNumericAliasHost(String host) {
  final h = host.toLowerCase();
  if (RegExp(r'^(0x[0-9a-f]+|\d+)$').hasMatch(h)) return true;
  if (!RegExp(r'^[0-9.]+$').hasMatch(h)) return false;
  final parts = h.split('.');
  if (parts.length != 4) return true;
  for (final part in parts) {
    if (part.isEmpty) return true;
    if (part.length > 1 && part.startsWith('0')) return true;
    if (int.parse(part) > 255) return true;
  }
  return false;
}

/// Clean public HTTPS, or HTTP(S) to the private-LAN host proxy.
/// Anything credential-bearing is refused before the target sees it.
DartCastBlock? _validateMediaUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return DartCastBlock.invalidMediaUrl;
  if (uri.userInfo.isNotEmpty) return DartCastBlock.credentialMediaUrl;
  if (uri.hasFragment) return DartCastBlock.invalidMediaUrl;
  if (_hasCredentialQuery(uri)) return DartCastBlock.credentialMediaUrl;
  if (_isLoopbackOrLinkLocal(uri.host) || _isNumericAliasHost(uri.host)) {
    return DartCastBlock.invalidMediaUrl;
  }
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && _isPrivateLanHost(uri.host)) return null;
  return DartCastBlock.invalidMediaUrl;
}

final _dirtyChars = RegExp(
  '[\\u0000-\\u001F\\u007F\\u200B-\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]',
);

String _cleanText(String? raw, int maxLength) {
  if (raw == null) return '';
  var text = raw.replaceAll(_dirtyChars, ' ').replaceAll(RegExp(r'\s+'), ' ');
  text = text.trim();
  if (text.runes.length > maxLength) {
    text = String.fromCharCodes(text.runes.take(maxLength)).trim();
  }
  return text;
}

String _cleanLabel(String name) {
  final label = _cleanText(name, 64);
  return label.isEmpty ? 'Cast device' : label;
}

String? _cleanTitle(String? title) {
  final text = _cleanText(title, 200);
  return text.isEmpty ? null : text;
}

/// Poster is optional decoration: anything but clean public HTTPS is
/// dropped silently rather than blocking playback.
String? _cleanPoster(String? posterUrl) {
  if (posterUrl == null) return null;
  final uri = Uri.tryParse(posterUrl);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  if (uri.userInfo.isNotEmpty || uri.hasFragment) return null;
  if (_hasCredentialQuery(uri)) return null;
  if (_isLoopbackOrLinkLocal(uri.host) || _isPrivateLanHost(uri.host)) {
    return null;
  }
  return posterUrl;
}

({List<dc.CastSubtitle> kept, int dropped}) _buildSubtitles(
  List<DartCastSubtitleRequest> requests, {
  required bool scrubLabels,
}) {
  final kept = <dc.CastSubtitle>[];
  var dropped = 0;
  final langPattern = RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');
  for (final request in requests) {
    if (kept.length >= DartCastAdapter.maxSubtitles) {
      dropped++;
      continue;
    }
    final path = (Uri.tryParse(request.url)?.path ?? '').toLowerCase();
    final format = (request.format ??
            (path.endsWith('.vtt')
                ? 'vtt'
                : path.endsWith('.srt')
                ? 'srt'
                : ''))
        .toLowerCase();
    if (format != 'vtt' && format != 'srt') {
      dropped++;
      continue;
    }
    if (!langPattern.hasMatch(request.lang)) {
      dropped++;
      continue;
    }
    if (_validateMediaUrl(request.url) != null) {
      dropped++;
      continue;
    }
    // Adult media: subtitle labels can carry the title; lang only.
    final label = scrubLabels ? '' : _cleanText(request.label, 60);
    kept.add(
      dc.CastSubtitle(
        url: request.url,
        label: label.isEmpty ? request.lang : label,
        language: request.lang,
        format: format,
      ),
    );
  }
  return (kept: kept, dropped: dropped);
}
