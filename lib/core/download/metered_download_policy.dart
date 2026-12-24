import 'chapter_download.dart';
import 'download_record.dart';
import 'smart_download.dart' show DownloadOrigin, NetworkGateState;

/// Metered-aware download policy (B8). Pure: values in, verdict out, no IO.
///
/// Before this, only SMART (automatic) downloads had a Wi-Fi gate. A manual
/// batch started on a metered or roaming connection with no warning, and
/// roaming was invisible because the platform signal was only
/// `isActiveNetworkMetered`. This module is the one decision table shared
/// by manual starts, manual resume/retry, and automatic starts:
///
/// * Automatic work never warns and never overrides: under [warn] or
///   [wifiOnly] it defers until a proven-unmetered network. Roaming defers
///   automatic work under EVERY policy — a roaming surprise bill must not
///   ride on an "allow metered" choice made for home data.
/// * Manual work is the user's explicit tap: [warn] asks once, [wifiOnly]
///   defers but an explicit override in the dialog still wins, [allow]
///   starts — except roaming, which warns under every policy.
/// * Unknown network is not unmetered. Automatic work defers unless the
///   policy is [allow]. Manual work under [wifiOnly] defers, but under
///   [warn] it proceeds: warn means "warn on a PROVEN metered/roaming
///   path" — platforms with no metered signal (desktop, tests) must not
///   nag on every download for a fact nobody can prove.
/// * Offline automatic work defers; offline manual work warns (queueing
///   for later is legitimate, but the user should know nothing moves now).
/// * A blocked gate (Kids / incognito / identity not loaded / NSFW
///   fail-closed, decided by the caller) blocks everything, override
///   included. Community content is never auto-downloaded: callers only
///   pass automatic=true for the user's own smart-download opt-in.
enum MeteredPolicy {
  warn,
  wifiOnly,
  allow;

  /// Stored-value reader. Anything unrecognised (older build, junk) reads
  /// as [warn] — never as [allow].
  static MeteredPolicy fromName(String? name) => switch (name) {
    'wifiOnly' => MeteredPolicy.wifiOnly,
    'allow' => MeteredPolicy.allow,
    _ => MeteredPolicy.warn,
  };
}

/// What the platform could prove about the current connection.
/// [unmetered] means proven unmetered (Wi-Fi/ethernet, not roaming).
/// [unknown] is the fail-safe state: no signal, channel error, or a
/// platform with no metered API.
enum DownloadNetwork { unmetered, metered, roaming, offline, unknown }

/// Map the existing smart-download gate state. It cannot see roaming, so
/// this is the fallback when detailed facts are unavailable.
DownloadNetwork downloadNetworkFromGate(NetworkGateState state) =>
    switch (state) {
      NetworkGateState.wifi => DownloadNetwork.unmetered,
      NetworkGateState.metered => DownloadNetwork.metered,
      NetworkGateState.none => DownloadNetwork.offline,
      NetworkGateState.unknown => DownloadNetwork.unknown,
    };

/// Map detailed platform facts. Any missing fact that the verdict needs
/// yields [DownloadNetwork.unknown], never unmetered: a null [roaming]
/// on a metered path stays metered (already cautious), but a null
/// [roaming] can never upgrade a path to proven-unmetered when the path
/// is expensive/metered, and [expensive] null with a satisfied network
/// is unknown, not Wi-Fi.
/// One detailed-network fact from the native channel, or
/// null when absent. Fail-closed (siklus196): a mistyped
/// legacy fact must read as the existing absent-fact path
/// in [downloadNetworkFromFacts] (null never upgrades to
/// unmetered), mirroring PlatformNetworkGate.state()'s
/// tolerant == true/false reads, instead of throwing on
/// a cast and discarding every valid sibling fact into
/// the catch-all unknown/fallback. Valid bools pass
/// through exactly.
bool? networkFactBool(Object? value) => value is bool ? value : null;

DownloadNetwork downloadNetworkFromFacts({
  required bool? satisfied,
  required bool? expensive,
  bool? roaming,
  bool? constrained,
}) {
  if (satisfied == false) return DownloadNetwork.offline;
  if (satisfied != true) return DownloadNetwork.unknown;
  if (roaming == true) return DownloadNetwork.roaming;
  if (expensive == true || constrained == true) {
    return DownloadNetwork.metered;
  }
  if (expensive == false) return DownloadNetwork.unmetered;
  return DownloadNetwork.unknown;
}

enum DownloadStartVerdict {
  /// Start now.
  allow,

  /// Ask the user first (manual only). Confirming is the explicit
  /// override; cancelling starts nothing.
  warn,

  /// Do not start; wait for a proven-unmetered network. For manual work
  /// the UI may offer an explicit override, which re-decides with
  /// explicitOverride=true.
  deferWifi,

  /// Do not start; there is no network.
  deferOffline,

  /// A safety gate blocks this download entirely.
  blocked,
}

DownloadStartVerdict decideDownloadStart({
  required MeteredPolicy policy,
  required DownloadNetwork network,
  required bool automatic,
  bool explicitOverride = false,
  bool gateBlocked = false,
}) {
  if (gateBlocked) return DownloadStartVerdict.blocked;
  switch (network) {
    case DownloadNetwork.unmetered:
      return DownloadStartVerdict.allow;
    case DownloadNetwork.offline:
      if (automatic) return DownloadStartVerdict.deferOffline;
      return explicitOverride
          ? DownloadStartVerdict.allow
          : DownloadStartVerdict.warn;
    case DownloadNetwork.roaming:
      // Roaming outranks every policy, automatic and manual alike.
      if (automatic) return DownloadStartVerdict.deferWifi;
      return explicitOverride
          ? DownloadStartVerdict.allow
          : DownloadStartVerdict.warn;
    case DownloadNetwork.metered:
    case DownloadNetwork.unknown:
      if (automatic) {
        return policy == MeteredPolicy.allow
            ? DownloadStartVerdict.allow
            : DownloadStartVerdict.deferWifi;
      }
      if (explicitOverride) return DownloadStartVerdict.allow;
      if (network == DownloadNetwork.unknown) {
        return policy == MeteredPolicy.wifiOnly
            ? DownloadStartVerdict.deferWifi
            : DownloadStartVerdict.allow;
      }
      return switch (policy) {
        MeteredPolicy.allow => DownloadStartVerdict.allow,
        MeteredPolicy.warn => DownloadStartVerdict.warn,
        MeteredPolicy.wifiOnly => DownloadStartVerdict.deferWifi,
      };
  }
}

// ── Offline-readiness report ─────────────────────────────────────────────

/// Honest per-item offline verdict. [ready] requires a finished item AND
/// a verified-present file; a finished record whose file was never probed
/// is [unverified], never silently ready, and a probed-missing file is
/// [missingFile] even though the record says done.
enum OfflineReadiness {
  ready,
  readyUnknownSize,
  unverified,
  partial,
  missingFile,
  active,
  failed,
  unsupported,
  canceled,
}

class OfflineItemReport {
  const OfflineItemReport({
    required this.id,
    required this.isChapter,
    required this.readiness,
    required this.bytes,
    required this.origin,
    required this.profileId,
    this.subtitleCount = 0,
    this.pinned = false,
  });

  final String id;
  final bool isChapter;
  final OfflineReadiness readiness;

  /// Known size in bytes; 0 means unknown, never "free".
  final int bytes;
  final DownloadOrigin origin;

  /// Owning profile for smart items; null for manual/legacy (shared).
  final String? profileId;
  final int subtitleCount;
  final bool pinned;

  bool get isReady =>
      readiness == OfflineReadiness.ready ||
      readiness == OfflineReadiness.readyUnknownSize;
}

/// [filePresent] is the caller's disk probe: true/false when probed,
/// null when not probed (report stays [OfflineReadiness.unverified]).
OfflineItemReport videoOfflineReport(
  DownloadRecord rec, {
  required bool? filePresent,
}) {
  final readiness = switch (rec.status) {
    DownloadStatus.done =>
      (rec.filePath == null || rec.filePath!.isEmpty)
          ? OfflineReadiness.missingFile
          : filePresent == null
          ? OfflineReadiness.unverified
          : !filePresent
          ? OfflineReadiness.missingFile
          : rec.bytesTotal > 0
          ? OfflineReadiness.ready
          : OfflineReadiness.readyUnknownSize,
    DownloadStatus.queued ||
    DownloadStatus.resolving ||
    DownloadStatus.downloading ||
    DownloadStatus.finalizing ||
    DownloadStatus.paused => OfflineReadiness.active,
    DownloadStatus.failed => OfflineReadiness.failed,
    DownloadStatus.unsupported => OfflineReadiness.unsupported,
    DownloadStatus.canceled => OfflineReadiness.canceled,
  };
  return OfflineItemReport(
    id: rec.id,
    isChapter: false,
    readiness: readiness,
    bytes: rec.bytesTotal < 0 ? 0 : rec.bytesTotal,
    origin: rec.origin,
    profileId: rec.profileId,
    subtitleCount: rec.subtitles.length,
    pinned: rec.pinned,
  );
}

/// Chapter readiness needs the actual payload shape: a CBZ archive, a
/// novel text file, or a complete page set. A done record with none of
/// those (or a short page set) is [OfflineReadiness.partial], not ready.
OfflineItemReport chapterOfflineReport(
  ChapterDownload rec, {
  required bool? filePresent,
}) {
  final hasPayload =
      (rec.archivePath != null && rec.archivePath!.isNotEmpty) ||
      (rec.textPath != null && rec.textPath!.isNotEmpty) ||
      (rec.pageCount > 0 &&
          rec.pagesDone >= rec.pageCount &&
          rec.pagePaths.length >= rec.pageCount);
  final readiness = switch (rec.status) {
    ChapterDownloadStatus.done =>
      !hasPayload
          ? OfflineReadiness.partial
          : filePresent == null
          ? OfflineReadiness.unverified
          : !filePresent
          ? OfflineReadiness.missingFile
          : rec.bytes > 0
          ? OfflineReadiness.ready
          : OfflineReadiness.readyUnknownSize,
    ChapterDownloadStatus.queued ||
    ChapterDownloadStatus.downloading => OfflineReadiness.active,
    ChapterDownloadStatus.failed => OfflineReadiness.failed,
  };
  return OfflineItemReport(
    id: rec.id,
    isChapter: true,
    readiness: readiness,
    bytes: rec.bytes < 0 ? 0 : rec.bytes,
    origin: rec.origin,
    profileId: rec.profileId,
    pinned: rec.pinned,
  );
}

/// Aggregate for ONE profile. Smart items of other profiles are excluded
/// entirely (never counted, never leaked into this profile's totals);
/// manual/legacy items have no profile owner and are counted separately
/// as shared so the UI can label them honestly. A blocked gate (Kids /
/// incognito / identity not loaded) yields an empty, blocked report.
class OfflineProfileReport {
  const OfflineProfileReport({
    required this.blocked,
    required this.items,
    required this.sharedManualCount,
  });

  factory OfflineProfileReport.build({
    required Iterable<OfflineItemReport> reports,
    required String activeProfileId,
    bool gateBlocked = false,
  }) {
    if (gateBlocked) {
      return const OfflineProfileReport(
        blocked: true,
        items: [],
        sharedManualCount: 0,
      );
    }
    final items = <OfflineItemReport>[];
    var shared = 0;
    for (final r in reports) {
      if (r.origin == DownloadOrigin.smart) {
        if (r.profileId != activeProfileId) continue;
      } else {
        shared++;
      }
      items.add(r);
    }
    return OfflineProfileReport(
      blocked: false,
      items: items,
      sharedManualCount: shared,
    );
  }

  final bool blocked;
  final List<OfflineItemReport> items;
  final int sharedManualCount;

  int countOf(OfflineReadiness r) =>
      items.where((i) => i.readiness == r).length;

  int get readyCount => items.where((i) => i.isReady).length;
  int get readyVideoCount =>
      items.where((i) => i.isReady && !i.isChapter).length;
  int get readyChapterCount =>
      items.where((i) => i.isReady && i.isChapter).length;

  /// Known bytes of ready items only. Unknown-size ready items are
  /// counted in [readyUnknownSizeCount], never folded in as 0.
  int get readyKnownBytes =>
      items.where((i) => i.isReady).fold(0, (s, i) => s + i.bytes);
  int get readyUnknownSizeCount =>
      countOf(OfflineReadiness.readyUnknownSize);
  int get needsAttentionCount =>
      countOf(OfflineReadiness.missingFile) +
      countOf(OfflineReadiness.partial) +
      countOf(OfflineReadiness.failed);
}
