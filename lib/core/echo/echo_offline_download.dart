import 'dart:convert';

import 'package:crypto/crypto.dart';

/// EA5 — Echo offline downloads + offline library: PURE policy foundation.
///
/// Nothing here downloads, stores, plays, or activates anything. The gate
/// is CLOSED by default (owner gate R80): until the owner opens it, every
/// enqueue decision is a refusal, so shipping this file changes no user
/// behaviour. When a later activation round wires a real engine, it must
/// go through these decisions instead of inventing its own rules.
///
/// Rules baked in, mirroring the honesty rules of `smart_download.dart`
/// without duplicating its episode/chapter planner (this is audio tracks
/// from Echo extensions, a different surface):
/// * Incognito never enqueues: a persistent file would leak listening
///   history the mode promises not to keep.
/// * Only tracks whose extension is installed+enabled AND declares
///   offline download support are eligible; a stream URL alone is never
///   treated as permission to download.
/// * Wi-Fi-only by default; metered or unknown network HOLDS new starts
///   (a running download is not killed — engines have no uniform pause).
/// * Unknown final size is never counted as 0: at most one unknown-size
///   item may start per cycle, and only while known usage is provably
///   under the cap.
/// * Eviction only ever touches finished, unpinned, auto-origin
///   (playlist/smart) items, least-recently-played first. Manual
///   downloads are never evicted and never counted against the auto cap.
/// * A partial file is never playable. Ready requires byte-size match
///   AND a verified SHA-256; resume requires range support plus the
///   same ETag, otherwise restart from zero.
/// * No stream URL or token is ever stored in the offline record —
///   identity is (profile, extension, track) plus a content hash.
/// * Audit events carry only a hash of the track identity, never
///   title/artist/album text.

/// Owner activation gate. Closed unless explicitly opened by an
/// activation round after the R80 owner decision.
class EchoOfflineGate {
  const EchoOfflineGate({this.open = false});

  final bool open;
}

enum EchoDownloadOrigin { manual, playlist, smart }

enum EchoDownloadStatus { queued, downloading, paused, ready, failed }

enum EchoHoldReason {
  gateClosed,
  incognito,
  extensionUnavailable,
  offlineNotDeclared,
  profileMismatch,
  alreadyReady,
  alreadyQueued,
  queueFull,
  meteredNetwork,
  unknownNetwork,
  capExceeded,
  unknownSizeHold,
  lowFreeSpace,
}

enum EchoNetworkKind { wifi, metered, unknown }

/// Identity of one offline track. No title/artist/URL by construction.
class EchoOfflineKey {
  const EchoOfflineKey({
    required this.profileId,
    required this.extensionKey,
    required this.trackId,
  });

  final String profileId;
  final String extensionKey;
  final String trackId;

  String get auditHash =>
      sha256.convert(utf8.encode('$profileId|$extensionKey|$trackId'))
          .toString();

  @override
  bool operator ==(Object other) =>
      other is EchoOfflineKey &&
      other.profileId == profileId &&
      other.extensionKey == extensionKey &&
      other.trackId == trackId;

  @override
  int get hashCode => Object.hash(profileId, extensionKey, trackId);
}

/// One stored offline record. Deliberately has no stream URL/token
/// field: re-download always re-resolves through the extension.
class EchoOfflineRecord {
  const EchoOfflineRecord({
    required this.key,
    required this.origin,
    required this.status,
    this.bytesTotal,
    this.bytesDone = 0,
    this.sha256Hex,
    this.pinned = false,
    this.lastPlayedAtMs,
    this.licenseExpiresAtMs,
    this.sourceWithdrawn = false,
  });

  final EchoOfflineKey key;
  final EchoDownloadOrigin origin;
  final EchoDownloadStatus status;

  /// Null = unknown size, never treated as zero.
  final int? bytesTotal;
  final int bytesDone;

  /// Set only after verification; ready without it is invalid.
  final String? sha256Hex;
  final bool pinned;
  final int? lastPlayedAtMs;

  /// Source-declared offline licence expiry, if any.
  final int? licenseExpiresAtMs;

  /// Source withdrew the track: stop offering it, but never silently
  /// delete a manual download — the user decides.
  final bool sourceWithdrawn;

  bool get isAuto => origin != EchoDownloadOrigin.manual;

  /// Playable offline only when complete, hash-verified, not withdrawn,
  /// and inside its licence window.
  bool playableAt(int nowMs) =>
      status == EchoDownloadStatus.ready &&
      sha256Hex != null &&
      bytesTotal != null &&
      bytesDone == bytesTotal &&
      !sourceWithdrawn &&
      (licenseExpiresAtMs == null || nowMs < licenseExpiresAtMs!);
}

class EchoEnqueueRequest {
  const EchoEnqueueRequest({
    required this.key,
    required this.origin,
    required this.extensionInstalledEnabled,
    required this.offlineDeclared,
    required this.activeProfileId,
    this.incognito = false,
    this.estimatedBytes,
  });

  final EchoOfflineKey key;
  final EchoDownloadOrigin origin;
  final bool extensionInstalledEnabled;

  /// Extension explicitly declares offline download support.
  final bool offlineDeclared;
  final String activeProfileId;
  final bool incognito;

  /// Null = unknown size.
  final int? estimatedBytes;
}

class EchoOfflinePolicy {
  const EchoOfflinePolicy({
    this.gate = const EchoOfflineGate(),
    this.maxQueue = 200,
    this.maxConcurrent = 2,
    this.wifiOnly = true,
    this.autoCapBytes = 2 * 1024 * 1024 * 1024,
    this.minFreeBytes = 256 * 1024 * 1024,
  });

  final EchoOfflineGate gate;
  final int maxQueue;
  final int maxConcurrent;
  final bool wifiOnly;

  /// Cap for auto-origin (playlist/smart) ready+active bytes per profile.
  /// Manual downloads are outside this cap by design.
  final int autoCapBytes;
  final int minFreeBytes;

  /// Known auto-origin bytes for [profileId]; unknown sizes excluded
  /// from the sum but reported via [hasUnknownAuto].
  int knownAutoBytes(List<EchoOfflineRecord> records, String profileId) =>
      records
          .where((r) =>
              r.key.profileId == profileId &&
              r.isAuto &&
              r.status != EchoDownloadStatus.failed)
          .fold(0, (sum, r) => sum + (r.bytesTotal ?? 0));

  bool hasUnknownAuto(List<EchoOfflineRecord> records, String profileId) =>
      records.any((r) =>
          r.key.profileId == profileId &&
          r.isAuto &&
          r.bytesTotal == null &&
          (r.status == EchoDownloadStatus.queued ||
              r.status == EchoDownloadStatus.downloading));

  /// Decide one enqueue. Returns null when allowed, else the hold
  /// reason. Pure: callers re-run this immediately before starting,
  /// because state can go stale between planning and execution.
  EchoHoldReason? enqueueHold({
    required EchoEnqueueRequest request,
    required List<EchoOfflineRecord> records,
    required EchoNetworkKind network,
    required int freeBytes,
  }) {
    if (!gate.open) return EchoHoldReason.gateClosed;
    if (request.incognito) return EchoHoldReason.incognito;
    if (request.key.profileId != request.activeProfileId) {
      return EchoHoldReason.profileMismatch;
    }
    if (!request.extensionInstalledEnabled) {
      return EchoHoldReason.extensionUnavailable;
    }
    if (!request.offlineDeclared) return EchoHoldReason.offlineNotDeclared;

    final existing = records.where((r) => r.key == request.key);
    if (existing.any((r) => r.status == EchoDownloadStatus.ready)) {
      return EchoHoldReason.alreadyReady;
    }
    if (existing.any((r) =>
        r.status == EchoDownloadStatus.queued ||
        r.status == EchoDownloadStatus.downloading ||
        r.status == EchoDownloadStatus.paused)) {
      return EchoHoldReason.alreadyQueued;
    }

    final queued = records
        .where((r) =>
            r.status == EchoDownloadStatus.queued ||
            r.status == EchoDownloadStatus.downloading)
        .length;
    if (queued >= maxQueue) return EchoHoldReason.queueFull;

    if (wifiOnly && network == EchoNetworkKind.metered) {
      return EchoHoldReason.meteredNetwork;
    }
    if (wifiOnly && network == EchoNetworkKind.unknown) {
      return EchoHoldReason.unknownNetwork;
    }

    if (freeBytes < minFreeBytes) return EchoHoldReason.lowFreeSpace;

    if (request.origin != EchoDownloadOrigin.manual) {
      final known = knownAutoBytes(records, request.key.profileId);
      if (request.estimatedBytes == null) {
        // One unknown at a time, and only provably under the cap.
        if (hasUnknownAuto(records, request.key.profileId) ||
            known >= autoCapBytes) {
          return EchoHoldReason.unknownSizeHold;
        }
      } else if (known + request.estimatedBytes! > autoCapBytes) {
        return EchoHoldReason.capExceeded;
      }
    }
    return null;
  }

  /// How many queued items may start now, honouring concurrency and
  /// the network start-gate. Manual first, then playlist, then smart.
  List<EchoOfflineRecord> startable({
    required List<EchoOfflineRecord> records,
    required EchoNetworkKind network,
  }) {
    if (!gate.open) return const [];
    if (wifiOnly && network != EchoNetworkKind.wifi) return const [];
    final active = records
        .where((r) => r.status == EchoDownloadStatus.downloading)
        .length;
    final slots = maxConcurrent - active;
    if (slots <= 0) return const [];
    final queued = records
        .where((r) => r.status == EchoDownloadStatus.queued)
        .toList()
      ..sort((a, b) => a.origin.index.compareTo(b.origin.index));
    return queued.take(slots).toList();
  }

  /// Eviction candidates to bring auto usage at/under the cap:
  /// ready + unpinned + auto-origin only, least-recently-played first
  /// (never-played counts as oldest). Manual items are untouchable;
  /// if candidates run out over cap, auto enqueueing simply holds.
  List<EchoOfflineRecord> evictionPlan({
    required List<EchoOfflineRecord> records,
    required String profileId,
  }) {
    var known = knownAutoBytes(records, profileId);
    if (known <= autoCapBytes) return const [];
    final candidates = records
        .where((r) =>
            r.key.profileId == profileId &&
            r.isAuto &&
            r.status == EchoDownloadStatus.ready &&
            !r.pinned &&
            r.bytesTotal != null)
        .toList()
      ..sort((a, b) =>
          (a.lastPlayedAtMs ?? 0).compareTo(b.lastPlayedAtMs ?? 0));
    final plan = <EchoOfflineRecord>[];
    for (final c in candidates) {
      if (known <= autoCapBytes) break;
      plan.add(c);
      known -= c.bytesTotal!;
    }
    return plan;
  }

  /// Resume is allowed only with range support and an unchanged ETag;
  /// anything else restarts from zero so bytes never splice two files.
  bool canResume({
    required int bytesDone,
    required bool rangeSupported,
    required String? storedEtag,
    required String? currentEtag,
  }) =>
      bytesDone > 0 &&
      rangeSupported &&
      storedEtag != null &&
      storedEtag == currentEtag;

  /// Completion verdict: size must match exactly and the SHA-256 of
  /// the received bytes must match the declared hash. A missing
  /// declared hash can never become ready.
  bool completionVerified({
    required int bytesReceived,
    required int? declaredBytes,
    required List<int> receivedBytes,
    required String? declaredSha256Hex,
  }) {
    if (declaredBytes == null || bytesReceived != declaredBytes) {
      return false;
    }
    if (declaredSha256Hex == null) return false;
    return sha256.convert(receivedBytes).toString() ==
        declaredSha256Hex.toLowerCase();
  }

  /// Offline library view: only playable records, for one profile.
  List<EchoOfflineRecord> offlineLibrary({
    required List<EchoOfflineRecord> records,
    required String profileId,
    required int nowMs,
  }) =>
      records
          .where((r) => r.key.profileId == profileId && r.playableAt(nowMs))
          .toList();

  /// Audit event: hash identity + outcome only, no track text.
  Map<String, Object?> auditEvent(
          EchoOfflineKey key, String outcome) =>
      {'track': key.auditHash, 'outcome': outcome};
}
