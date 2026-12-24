import 'dart:async';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_config.dart';
import '../locator/service_locator.dart';
import '../platform/platform_info.dart';
import '../models/episode.dart';
import '../models/video_source.dart';
import '../platform/apple_tv.dart';
import '../repository/catalogue_repository.dart';
import '../torrent/torrent_download_service.dart';
import '../torrent/torrent_privacy.dart';
import '../torrent/torrent_prefs.dart';
import '../ui/data_saver_prefs.dart';
import '../zmode/metadata_repository.dart';
import '../zmode/zmode_ids.dart';
import 'download_prefs.dart';
import 'hls_downloader.dart';
import 'hls_download_journal.dart';
import 'download_record.dart';
import 'metered_download.dart';
import 'offline_file_store.dart' show survivingPlainFile;
import 'smart_download.dart' show DownloadOrigin;
import 'download_service.dart';
import 'external_subtitle_export.dart';
import 'video_destination.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// The record a MANUAL retry should queue, or null when retry must be
/// a no-op (torrent, done, active, or finalizing — re-queueing a file
/// being remuxed would overwrite its record mid-flight). A manual
/// retry is an explicit user request, so it becomes manual: it can
/// never be auto-evicted afterwards, and the smart retry bookkeeping
/// is cleared. The user's pin survives.
DownloadRecord? manualRetryRecord(DownloadRecord rec) {
  if (rec.isTorrent ||
      rec.status == DownloadStatus.done ||
      rec.isActive ||
      rec.status == DownloadStatus.finalizing) {
    return null;
  }
  return rec.copyWith(
    status: DownloadStatus.queued,
    error: () => null,
    origin: DownloadOrigin.manual,
    profileId: () => null,
    smartAttempts: 0,
    nextRetryAtMs: () => null,
    finishedObservedAtMs: () => null,
    deferredMetered: false,
  );
}

/// Measured partial bytes on disk for [rec] right now: recorded
/// progress × expected total, clamped; 0 when either is unknown
/// (HLS/torrent never learn a total). Captured into
/// [DownloadRecord.partialBytes] at cancel time, before progress
/// resets, so the smart budget gate sees a measured partial
/// instead of an unknown that holds every smart start.
int measuredPartialBytes(DownloadRecord rec) {
  if (rec.bytesTotal <= 0 || rec.progress <= 0) return rec.partialBytes;
  final fraction = rec.progress > 1 ? 1.0 : rec.progress;
  final partial = (rec.bytesTotal * fraction).round();
  final clamped = partial > rec.bytesTotal ? rec.bytesTotal : partial;
  return clamped > rec.partialBytes ? clamped : rec.partialBytes;
}

/// Owns offline downloads. Direct-file (MP4/MKV) sources go through
/// background_downloader (true background); HLS (m3u8) sources go through the
/// in-app [HlsDownloader] (segment fetch + decrypt + concat, foreground). Both
/// finish in the public Downloads folder. Records persist in the Hive
/// `downloads` box so the library survives restarts. A [ChangeNotifier] so the
/// UI can rebuild live. See docs/downloads-feature.md.
class DownloadManager extends ChangeNotifier {
  // The torrent service is REQUIRED and carries the per-profile
  // P2P consent gate (ronde 58 review HIGH 1). There is no
  // default construction: a manager built without the gated
  // service cannot exist, so no download path can contact peers
  // for a profile that never consented. Production passes the
  // injector singleton.
  DownloadManager(
    this._repo, {
    DownloadPrefs? downloadPrefs,
    required TorrentDownloadService torrentSvc,
    PlatformInfo? platform,
    bool Function()? parentalDownloadBlocked,
    MeteredDownloadGuard? meteredGuard,
    Future<void> Function()? notificationPermissionRequester,
  }) : _downloadPrefs = downloadPrefs ?? DownloadPrefs(),
       _torrentSvc = torrentSvc,
       _platform = platform ?? PlatformInfo.system(),
       _parentalDownloadBlocked = parentalDownloadBlocked,
       _meteredGuard = meteredGuard,
       _notificationPermissionRequester =
           notificationPermissionRequester ??
           (() async {
             await Permission.notification.request();
           }) {
    // Seam B8: penjaga memutuskan tunda/lanjut, mesin tetap di sini.
    _meteredGuard?.registerResumer(
      DeferredDownloadKind.video,
      resumeMeteredDeferred,
    );
  }

  /// Penjaga kebijakan metered/Wi-Fi (B8). Null di tes/alat yang
  /// tidak memasangnya: perilaku lama persis.
  final MeteredDownloadGuard? _meteredGuard;

  /// AY11 just-in-time seam: asks the OS notification
  /// permission so the download progress notification can
  /// show. Only ever called for a MANUAL download the user
  /// just started — a smart/background enqueue must never
  /// prompt out of nowhere.
  final Future<void> Function() _notificationPermissionRequester;

  Future<void> _requestNotificationPermission() async {
    try {
      await _notificationPermissionRequester();
    } catch (e) {
      ErrorReporting.warning(
        'swallowed ${e.runtimeType} in notification.request',
        context: 'download',
      );
    }
  }

  MeteredDownloadGuard? get meteredGuard => _meteredGuard;

  /// The ROUTER, not the source repository.
  ///
  /// It dispatches on the url, so a `zm://` episode reaches the metadata
  /// catalogue, which resolves the matched source itself. Asking
  /// [SourceRepository] directly threw `Provider not loaded: zm` for every
  /// metadata title — caught below and shown as "Resolve failed", so no Z Mode
  /// title could be downloaded at all. Same mistake [SubscriptionChecker] had.
  final CatalogueRepository _repo;
  final DownloadPrefs _downloadPrefs;
  final TorrentDownloadService _torrentSvc;

  /// Local parental-controls gate (B18): true when the active
  /// profile may not start/resume downloads. Production wires it
  /// in the injector; a throwing gate fails closed.
  final bool Function()? _parentalDownloadBlocked;

  bool get _parentalBlocksDownload {
    final gate = _parentalDownloadBlocked;
    if (gate == null) return false;
    try {
      return gate();
    } catch (_) {
      return true;
    }
  }

  @visibleForTesting
  TorrentDownloadService get torrentSvcForTest => _torrentSvc;
  final PlatformInfo _platform;

  /// Latest torrent-download progress per id (peers/speed for the UI), kept
  /// out of [DownloadRecord] so it isn't persisted every tick.
  final Map<String, TorrentDownloadProgress> torrentProgress = {};

  static const String boxName = 'downloads';

  /// App-private staging folder under application documents. The legacy
  /// name is persisted in download records/job journals (class C), so it
  /// stays; only PUBLIC Downloads writes use [kDownloadsFolder].
  static const String _sharedDir = 'Hutatsu';

  /// When a source clearly supplies both cuts, keep only the selected one.
  /// Single-cut and unlabelled lists stay untouched; language tracks on a
  /// VideoSource are not separate Sub/Dub links and are never filtered here.
  static List<VideoSource> sourcesForDownloadCategory(
    List<VideoSource> sources,
    String category,
  ) {
    final wanted = switch (category) {
      'sub' => AudioKind.sub,
      'dub' => AudioKind.dub,
      _ => AudioKind.unknown,
    };
    if (wanted == AudioKind.unknown) return sources;

    final hasSub = sources.any((source) => source.kind == AudioKind.sub);
    final hasDub = sources.any((source) => source.kind == AudioKind.dub);
    if (!hasSub || !hasDub) return sources;

    return sources.where((source) => source.kind == wanted).toList();
  }

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  /// The box if it is open in a readable spelling, else null.
  /// A box already open as a foreign typed box
  /// (`Box<String>` and friends) or closed under a shutdown
  /// race is a quiet no-op: a plain `Hive.box<Map>(boxName)`
  /// then throws HiveError, aborting setup at boot and every
  /// persist/delete after it, despite [init] deliberately
  /// skipping an already-open box. Only the
  /// Map/dynamic/Object?/Object spellings are read or
  /// written, non-Map values and maps without a String id
  /// are filtered out, and a foreign/closed box is left
  /// untouched (fail-closed: empty defaults on read,
  /// zero-write on write; the in-memory session records
  /// still stand).
  _DownloadsBox? get _openBoxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return _DownloadsBox(Hive.box<Map>(boxName));
    } on HiveError {
      // Fall through to the dynamic/Object spellings.
    }
    try {
      return _DownloadsBox(Hive.box<dynamic>(boxName));
    } on HiveError {
      // Fall through.
    }
    try {
      return _DownloadsBox(Hive.box<Object?>(boxName));
    } on HiveError {
      // Fall through.
    }
    try {
      return _DownloadsBox(Hive.box<Object>(boxName));
    } on HiveError {
      return null;
    }
  }
  FileDownloader? _dl;
  FileDownloader get _fileDownloader => _dl ??= FileDownloader();
  // Throttles direct-file (MP4) downloads to the "Parallel downloads" setting.
  // background_downloader runs enqueued tasks concurrently, so without this the
  // limit was silently HLS-only. The queue holds extras until a slot frees.
  final MemoryTaskQueue _mp4Queue = MemoryTaskQueue();
  // Small HTTP client for fetching subtitle sidecar files (they're tiny, so a
  // direct GET in the UI isolate beats threading them through the downloaders).
  final Dio _dio = NetworkClientProfile.longFetch.create();

  /// In-memory cache of records, keyed by id (mirrors the Hive box).
  final Map<String, DownloadRecord> _records = {};
  final Set<String> _publishingExternalSubtitles = {};
  // Live DownloadTask objects for in-session control (pause/resume/move).
  final Map<String, DownloadTask> _tasks = {};
  // Remaining fallback mirrors per record (CloudStream-style try-next): when a
  // download fails or saves a web page, we advance to the next candidate.
  final Map<String, List<VideoSource>> _candidates = {};
  // Every stream subscription setup() opens, so dispose() can
  // cancel ALL of them (S6 ronde 21: only the FileDownloader
  // updates sub was cancelled; the background-service,
  // enqueue-error and torrent listeners leaked and could
  // notifyListeners() after dispose).
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _setupDone = false;
  bool _disposed = false;

  void _track<T>(StreamSubscription<T> sub) => _subs.add(sub);

  /// Pause kind per record for THIS session (fix3 HIGH2):
  /// the durable copy is the journal job's `pauseKind`
  /// marker, but a pause landing before the job is journaled
  /// (still resolving) has nowhere durable to stamp yet —
  /// the enqueue path stamps from here when it finds the
  /// record paused. User vs background have opposite resume
  /// rules; see hls_download_journal.dart.
  final Map<String, String> _pauseKinds = {};

  /// Wire notifications + the update streams. Call once at app start;
  /// a second call is a no-op (it used to throw on the
  /// single-subscription updates stream, after double-listening
  /// the torrent/service streams), and setup after dispose is
  /// ignored.
  void setup() {
    if (_setupDone || _disposed) return;
    _setupDone = true;
    for (final raw in _openBoxOrNull?.values ?? const <Map>[]) {
      final r = DownloadRecord.fromMap(raw);
      _records[r.id] = r;
    }
    // background_downloader persists to Application Support, which tvOS cannot
    // create — constructing FileDownloader there logs errors and can stall boot.
    if (isAppleTv) {
      _listenTorrentDownloads();
      return;
    }
    final dl = _fileDownloader;
    dl.configureNotification(
      // Generic body on purpose: '{filename}' put the show title on the
      // Lock Screen for every download, including sensitive ones.
      running: const TaskNotification('Downloading', 'Hutatsu'),
      complete: const TaskNotification('Downloaded', 'Hutatsu'),
      error: const TaskNotification('Download failed', 'Hutatsu'),
      progressBar: true,
    );
    _track(dl.updates.listen(_onUpdate));
    // Route MP4 downloads through the concurrency-limited queue.
    _mp4Queue.maxConcurrent = _downloadPrefs.parallelDownloads;
    dl.addTaskQueue(_mp4Queue);
    // A task the queue couldn't enqueue at all (rare) → same fallback as a
    // failed start: try the next mirror, else mark failed.
    _track(_mp4Queue.enqueueErrors.listen((task) async {
      final rec = _records[task.taskId];
      if (rec == null ||
          rec.status == DownloadStatus.canceled ||
          rec.status == DownloadStatus.paused) {
        return;
      }
      ErrorReporting.error(
        "[download] MP4 couldn't enqueue — ${rec.showTitle} · "
        '${rec.episodeTitle} [${rec.quality}]');
      if (await _tryNext(rec)) return;
      _put(
        rec.copyWith(
          status: DownloadStatus.failed,
          error: () => "Couldn't start download",
        ),
      );
      if (!_disposed) notifyListeners();
    }));
    _listenBackgroundService();
    _listenTorrentDownloads();
    unawaited(_publishPreviouslyDownloadedSubtitles());
    // iOS: identity is not loaded yet and this launch may be a
    // BGTask cold launch — recovering here revived EVERY
    // profile's journaled HLS jobs before any gate ran, and
    // cleared the background window's profile marker
    // (fix2 F3). iOS recovery happens after identity loads
    // (foreground, hutatsu_app) or inside the gated
    // BGProcessingTask window, restricted to the active
    // profile. Android keeps its existing boot recovery.
    if (!_platform.isIos) {
      unawaited(_recoverBackgroundHlsJobs());
    }
    unawaited(_reregisterMeteredDeferred());
  }

  /// Record tunda-metered yang selamat dari restart didaftarkan ulang
  /// ke penjaga (registry bisa hilang; flag record adalah bukti) lalu
  /// dicek: Wi-Fi = lanjut otomatis, metered = tetap antre. Scope
  /// belum terbukti = penjaga menolak, dicoba lagi saat profil termuat.
  Future<void> _reregisterMeteredDeferred() async {
    final guard = _meteredGuard;
    if (guard == null) return;
    for (final rec in _records.values.toList()) {
      if (rec.deferredMetered &&
          rec.status == DownloadStatus.queued) {
        await guard.defer(
          recordId: rec.id,
          kind: DeferredDownloadKind.video,
        );
      }
    }
    await guard.checkNow();
  }

  /// Callback resume penjaga metered: lanjutkan record tunda yang
  /// hash-nya cocok. Pause pengguna menang (tidak dilanjutkan, entri
  /// dibuang penjaga); record hilang/dibatalkan juga tidak diklaim.
  Future<Set<String>> resumeMeteredDeferred(
    Set<String> recordHashes,
  ) async {
    final resumed = <String>{};
    // Lanjut tunda-metered mengikuti prioritas antrean pengguna
    // (UX6): yang diseret ke depan mulai lebih dulu.
    final ordered = _records.values.toList()
      ..sort((a, b) {
        final pa = a.queuePriority;
        final pb = b.queuePriority;
        if (pa != null && pb != null && pa != pb) {
          return pa.compareTo(pb);
        }
        if (pa != null && pb == null) return -1;
        if (pa == null && pb != null) return 1;
        final created = a.createdAt.compareTo(b.createdAt);
        return created != 0 ? created : a.id.compareTo(b.id);
      });
    for (final rec in ordered) {
      final hash = DeferredDownload.hashOf(rec.id);
      if (!recordHashes.contains(hash)) continue;
      if (!rec.deferredMetered ||
          rec.status != DownloadStatus.queued) {
        continue;
      }
      final fresh = rec.copyWith(deferredMetered: false);
      _put(fresh);
      resumed.add(hash);
      final candidates = _candidates[rec.id];
      if (candidates != null && candidates.isNotEmpty) {
        unawaited(_enqueueTaskFor(fresh, candidates.first));
      } else {
        unawaited(_resolveAndEnqueue(fresh));
      }
    }
    if (resumed.isNotEmpty) notifyListeners();
    return resumed;
  }

  /// Existing completed downloads predate public subtitle copies. Publish them
  /// once in the background too, so users can open those videos directly from
  /// a file browser without having to download the episode again. The publisher
  /// checks each video's actual path, so private videos remain private even if
  /// the setting changes later.
  Future<void> _publishPreviouslyDownloadedSubtitles() async {
    if (!_platform.isAndroid) return;
    for (final rec in _records.values.toList()) {
      if (rec.status == DownloadStatus.done &&
          rec.filePath != null &&
          rec.subtitles.any((s) => s.publicPath == null)) {
        await _publishExternalSubtitles(rec);
      }
    }
  }

  /// Apply a new "Parallel downloads" limit live to BOTH paths — the MP4 queue
  /// here and the HLS service — so a change takes effect on the current batch.
  /// Raising it starts queued episodes right away; lowering it only stops new
  /// ones spawning (running downloads are never interrupted).
  void setParallel(int n) {
    final v = n.clamp(DownloadPrefs.parallelMin, DownloadPrefs.parallelMax);
    _mp4Queue.maxConcurrent = v;
    // The queue only re-checks on add/finish, not when maxConcurrent changes —
    // so nudge it, otherwise raising the limit wouldn't start queued downloads
    // until the current one ended.
    _mp4Queue.advanceQueue();
    if (!isAppleTv) {
      try {
        DownloadService.instance.invoke('setParallel', {'n': v});
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in instance.invoke', context: 'download'); }
    }
  }

  /// Apply progress/done/failed events the foreground-service isolate sends for
  /// HLS downloads (live, while the UI is alive).
  void _listenBackgroundService() {
    // tvOS (and any host without the plugin) — touching FlutterBackgroundService
    // throws as soon as the platform instance is read.
    if (isAppleTv) return;
    try {
      final svc = DownloadService.instance;
      _track(svc.on('progress').listen(_onServiceProgress));
      _track(svc.on('done').listen((d) {
        _onServiceDone(d);
      }));
      _track(svc.on('paused').listen(_onServicePaused));
      _track(svc.on('failed').listen((d) {
        _onServiceFailed(d);
      }));
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _finalizeHls', context: 'download'); }
  }

  /// Test seam for the live background-service event handlers above, same
  /// pattern as [applyTorrentProgress] / [onUpdateForTest].
  @visibleForTesting
  Future<void> applyBackgroundServiceEventForTest(
    String kind,
    Map<String, dynamic>? d,
  ) async {
    switch (kind) {
      case 'progress':
        _onServiceProgress(d);
      case 'done':
        await _onServiceDone(d);
      case 'paused':
        _onServicePaused(d);
      case 'failed':
        await _onServiceFailed(d);
    }
  }

  // Per-field fail-closed (siklus193): one mistyped legacy
  // field from the service isolate must not throw inside a
  // stream listener and lose the whole live event, mirroring
  // the marker reconcile guard (siklus192).
  static String? _serviceStrField(Map<String, dynamic>? d, String key) =>
      d?[key] is String ? d![key] as String : null;

  void _onServiceProgress(Map<String, dynamic>? d) {
    final id = _serviceStrField(d, 'id');
    if (id == null) return;
    final rec = _records[id];
    // A paused record must not be revived by a progress
    // event that was already in flight when the pause
    // landed (fix2 F2).
    if (rec == null ||
        rec.status == DownloadStatus.canceled ||
        rec.status == DownloadStatus.paused) {
      return;
    }
    final rawProgress = d?['progress'];
    final p =
        rawProgress is num ? rawProgress.toDouble() : rec.progress;
    _put(
      rec.copyWith(
        status: DownloadStatus.downloading,
        progress: p,
        isHls: true,
      ),
    );
    notifyListeners();
  }

  Future<void> _onServiceDone(Map<String, dynamic>? d) async {
    final id = _serviceStrField(d, 'id');
    if (id == null) return;
    final rec = _records[id];
    if (rec == null || rec.status == DownloadStatus.canceled) return;
    _candidates.remove(id);
    var path = _serviceStrField(d, 'filePath');
    // The isolate handed back the local .ts temp; remux it to a real .mp4
    // (Android) and move it into shared storage / the user's SAF folder here.
    if (path != null && d?['needsFinalize'] == true) {
      // Say so. Joining, remuxing and moving rewrite the whole file, and
      // the progress bar only ever measured the fetch — so it has been
      // sitting at 100% through all of it, looking hung.
      _put(
        rec.copyWith(status: DownloadStatus.finalizing, isHls: true),
      );
      notifyListeners();
      final finalized = await _finalizeHls(
        path,
        customUri: ResourceUri.fromNullable(_serviceStrField(d, 'customUri')),
        subDir: _serviceStrField(d, 'sharedSubDir'),
      );
      if (finalized != null) path = finalized;
    }
    await _markDone(rec, path);
    if (!_disposed) notifyListeners();
  }

  void _onServicePaused(Map<String, dynamic>? d) {
    final id = _serviceStrField(d, 'id');
    if (id == null) return;
    final rec = _records[id];
    if (rec == null ||
        rec.status == DownloadStatus.done ||
        rec.status == DownloadStatus.canceled) {
      return;
    }
    _put(rec.copyWith(status: DownloadStatus.paused, isHls: true));
    notifyListeners();
  }

  Future<void> _onServiceFailed(Map<String, dynamic>? d) async {
    final id = _serviceStrField(d, 'id');
    if (id == null) return;
    final rec = _records[id];
    if (rec == null ||
        d?['canceled'] == true ||
        rec.status == DownloadStatus.paused) {
      return;
    }
    final err = _serviceStrField(d, 'error') ?? 'Download failed';
    ErrorReporting.error(
      '[download] HLS failed — ${rec.showTitle} · ${rec.episodeTitle} '
      '[${rec.quality}]: $err');
    if (await _tryNext(rec)) return; // fell back to another mirror
    _put(rec.copyWith(status: DownloadStatus.failed, error: () => err));
    if (!_disposed) notifyListeners();
  }

  /// Apply progress events from the native torrent download engine onto records
  /// (peers/speed are cached in [torrentProgress] for the UI).
  void _listenTorrentDownloads() {
    // Android-only Method/EventChannel — tvOS has no torrent engine.
    if (isAppleTv) return;
    _track(_torrentSvc.events().listen(applyTorrentProgress));
  }

  /// Apply one native torrent progress event to its record.
  @visibleForTesting
  Future<void> applyTorrentProgress(TorrentDownloadProgress p) async {
      if (_disposed) return;
      final rec = _records[p.id];
      if (rec == null || rec.status == DownloadStatus.canceled) return;
      torrentProgress[p.id] = p;
      switch (p.status) {
        case 'done':
          _candidates.remove(p.id);
          await _markDone(rec, p.filePath);
        case 'failed':
          _put(
            rec.copyWith(
              status: DownloadStatus.failed,
              error: () => p.error ?? 'Torrent download failed',
            ),
          );
        case 'paused':
          _put(rec.copyWith(status: DownloadStatus.paused));
        default: // queued | downloading | copying — keep it "downloading"
          // A stale progress event (poller snapshot taken before
          // pause/cancel/completion, delivered after it) must
          // not revive a paused/done/failed record (ronde 58
          // re-review LOW 8). Legitimate resume/boot-resume set
          // the record downloading themselves, so ignoring
          // progress for non-active records loses nothing.
          if (rec.status != DownloadStatus.downloading &&
              rec.status != DownloadStatus.queued &&
              rec.status != DownloadStatus.resolving &&
              rec.status != DownloadStatus.finalizing) {
            return;
          }
          _put(
            rec.copyWith(
              status: DownloadStatus.downloading,
              progress: p.progress,
            ),
          );
      }
      if (!_disposed) notifyListeners();
  }

  /// Apply completion markers the background service wrote while the UI was
  /// away (app backgrounded or killed), finalizing + marking done. Safe to
  /// call on every resume: handled markers are deleted, and records already
  /// done/canceled are skipped. Non-blocking; call with unawaited.
  Future<void> reconcileBackgroundResults() => _reconcileServiceResults();

  /// Read completion markers written by the service while the app was killed,
  /// apply them to records, then delete them.
  Future<void> _reconcileServiceResults() async {
    try {
      final dir = await DownloadService.resultsDir();
      if (!await dir.exists()) return;
      for (final entity in dir.listSync()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        try {
          final decoded = jsonDecode(await entity.readAsString());
          // Per-field fail-closed (siklus192): one mistyped
          // legacy field must not throw away a marker that
          // is deleted right after this block, losing a
          // completion that already happened offline.
          String? strField(Map m, String key) =>
              m[key] is String ? m[key] as String : null;
          final m = decoded is Map ? decoded : const {};
          final id = strField(m, 'id');
          final rec = id == null ? null : _records[id];
          if (rec != null &&
              rec.status != DownloadStatus.done &&
              rec.status != DownloadStatus.canceled) {
            final status = strField(m, 'status');
            if (status == 'done') {
              _candidates.remove(id);
              var path = strField(m, 'filePath');
              // App was killed before the live finalize ran — remux + move now.
              if (path != null && m['needsFinalize'] == true) {
                _put(
            rec.copyWith(status: DownloadStatus.finalizing, isHls: true),
          );
                notifyListeners();
                final finalized = await _finalizeHls(
                  path,
                  customUri:
                      ResourceUri.fromNullable(strField(m, 'customUri')),
                  subDir: strField(m, 'sharedSubDir'),
                );
                if (finalized != null) path = finalized;
              }
              await _markDone(rec, path);
            } else if (status == 'failed') {
              final err = strField(m, 'error') ?? 'Download failed';
              ErrorReporting.error(
                '[download] HLS failed (finished offline) — '
                '${rec.showTitle} · ${rec.episodeTitle}: $err');
              _put(
                rec.copyWith(
                  status: DownloadStatus.failed,
                  error: () => err,
                  isHls: true,
                ),
              );
            }
          }
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in entity.readAsString', context: 'download'); }
        try {
          await entity.delete();
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in entity.delete', context: 'download'); }
      }
      notifyListeners();
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DownloadService.resultsDir', context: 'download'); }
  }

  /// Ronde 74: BGProcessingTask entry — resume journaled HLS jobs
  /// inside the window iOS grants, restricted to [activeProfileId]
  /// (plus device-wide manual jobs): a background window under
  /// one profile must never revive another profile's smart
  /// downloads. When the window ends the journal still holds
  /// whatever did not finish, for the next window or foreground
  /// launch.
  Future<void> recoverBackgroundHlsJobs({
    required ProfileId activeProfileId,
  }) => _recoverBackgroundHlsJobs(onlyProfileId: activeProfileId);

  /// Lift the background journal restriction (processing window
  /// over / foreground recovery). Queued isolate work is
  /// unaffected; only future restores widen again. With
  /// [onlyIfProfile] the marker is cleared only when it still
  /// names that profile — a stale window must not clear a
  /// newer window's restriction (fix2 F3 race).
  Future<void> clearBackgroundJournalProfile({
    ProfileId? onlyIfProfile,
  }) async {
    try {
      await (await DownloadService.jobJournal()).setAllowedProfile(
        null,
        onlyIfProfile: onlyIfProfile,
      );
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DownloadService.jobJournal', context: 'download'); }
  }

  /// Whether downloads relevant to a background window under
  /// [activeProfileId] are still queued/running — the processing
  /// task waits on this instead of completing before its
  /// downloads have run. Other profiles' work neither keeps the
  /// window open nor is touched by it.
  bool hasActiveBackgroundDownloads(ProfileId activeProfileId) =>
      _records.values.any(
        (rec) =>
            (rec.profileId == null || rec.profileId == activeProfileId) &&
            (rec.status == DownloadStatus.queued ||
                rec.status == DownloadStatus.resolving ||
                rec.status == DownloadStatus.downloading ||
                rec.status == DownloadStatus.finalizing),
      );

  /// Pause the background-relevant active downloads (gates
  /// closed mid-window: Wi-Fi lost, battery, incognito, profile
  /// switch). HLS jobs stay journaled for the next window;
  /// their records park as paused so nothing claims to run.
  Future<void> pauseBackgroundDownloads(ProfileId activeProfileId) async {
    for (final rec in _records.values.toList()) {
      if (rec.profileId != null && rec.profileId != activeProfileId) {
        continue;
      }
      if (rec.status != DownloadStatus.queued &&
          rec.status != DownloadStatus.resolving &&
          rec.status != DownloadStatus.downloading) {
        continue;
      }
      // Mark paused FIRST: resolve/enqueue continuations and
      // in-flight progress events check the record and must
      // not revive it while the engine pause is in flight.
      _put(rec.copyWith(status: DownloadStatus.paused));
      try {
        // Background kind: the next gated window / foreground
        // recovery resumes it (journal marker, fix3 HIGH2).
        await pause(rec, background: true);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in pause', context: 'download'); }
      final fresh = _records[rec.id];
      if (fresh != null &&
          fresh.status != DownloadStatus.done &&
          fresh.status != DownloadStatus.canceled) {
        _put(fresh.copyWith(status: DownloadStatus.paused));
      }
    }
    notifyListeners();
  }

  /// Reconcile completed work first, then ask the foreground service to resume
  /// any HLS jobs whose isolate was stopped with the app process.
  /// [onlyProfileId] restricts a background window to that
  /// profile's (plus manual) jobs; null is foreground recovery.
  Future<void> _recoverBackgroundHlsJobs({
    ProfileId? onlyProfileId,
  }) async {
    await _reconcileServiceResults();
    try {
      final journal = await DownloadService.jobJournal();
      // Restrict (or clear) the isolate's restore BEFORE it can
      // run: the marker is what stops the service isolate from
      // reviving every profile's journaled jobs. If the marker
      // cannot be proven written, do NOT start/sync the
      // isolate — restore would run unrestricted (fix2 F3
      // fail-open). Jobs stay journaled for the next attempt.
      if (!await journal.setAllowedProfile(onlyProfileId)) {
        ErrorReporting.warning(
          '[download] journal profile marker unprovable; '
          'HLS restore held fail-closed');
        return;
      }
      var hasPendingJobs = false;
      final resumeIds = <String>[];
      for (final job in await journal.pending()) {
        final id = job['id'] as String?;
        final rec = id == null ? null : _records[id];
        if (rec == null ||
            rec.isTorrent ||
            rec.status == DownloadStatus.done ||
            rec.status == DownloadStatus.failed ||
            rec.status == DownloadStatus.canceled ||
            rec.status == DownloadStatus.unsupported) {
          if (id != null) await journal.remove(EntityId(id));
          continue;
        }
        if (onlyProfileId != null &&
            rec.profileId != null &&
            rec.profileId != onlyProfileId) {
          // Another profile's smart job: leave it journaled,
          // untouched, for its own profile/foreground.
          continue;
        }
        // Pause kind decides revival (fix3 HIGH2): a
        // user-paused job (or a legacy paused record with no
        // marker) is never auto-resumed — recovery reviving
        // it undid the user's pause. A background-paused job
        // resumes here, in this gated window/foreground.
        if (!hlsJobMayAutoResume(
          job,
          recordPaused: rec.status == DownloadStatus.paused,
        )) {
          continue;
        }
        hasPendingJobs = true;
        if (hlsJobBackgroundPaused(job)) {
          resumeIds.add(rec.id);
          _pauseKinds.remove(rec.id);
          if (rec.status == DownloadStatus.paused) {
            // Un-park the record before the isolate restarts
            // it: progress events for a paused record are
            // ignored, and the BG wait would read idle and
            // complete the window before bytes move.
            _put(
              rec.copyWith(status: DownloadStatus.queued, isHls: true),
            );
          }
        } else if (!rec.isHls) {
          _put(rec.copyWith(isHls: true));
        }
        // Stamp ownership so the isolate filter can prove this
        // job belongs here (legacy jobs carry no stamp).
        if (!job.containsKey('profileId') ||
            job['profileId'] != rec.profileId) {
          await journal.save({...job, 'profileId': rec.profileId});
        }
      }
      if (!hasPendingJobs) return;
      notifyListeners();

      final service = DownloadService.instance;
      if (await service.isRunning()) {
        // resumeIds lifts the live isolate's paused set for
        // background-paused jobs — without it a still-alive
        // isolate refused every restore sync and the job
        // never resumed (fix3 HIGH2).
        service.invoke('sync', {'resumeIds': resumeIds});
      } else {
        await service.startService();
        if (resumeIds.isNotEmpty) {
          service.invoke('sync', {'resumeIds': resumeIds});
        }
      }
    } catch (e) {
      ErrorReporting.warning(
        '[download] could not resume background HLS jobs: $e');
    }
  }

  /// Cancel every subscription setup() opened. Idempotent: a
  /// second call is a no-op instead of tripping ChangeNotifier's
  /// double-dispose assert. In-flight async callbacks check
  /// [_disposed] before notifyListeners().
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    super.dispose();
  }

  // ── Reads ────────────────────────────────────────────────────────────────

  List<DownloadRecord> get all => stableSorted(
    _records.values.toList(),
    ((DownloadRecord a, DownloadRecord b) =>
            b.createdAt.compareTo(a.createdAt))
        .thenBy((r) => r.id),
  );

  /// Records grouped by show, newest show first.
  Map<String, List<DownloadRecord>> get byShow {
    final out = <String, List<DownloadRecord>>{};
    for (final r in all) {
      (out[r.showId] ??= []).add(r);
    }
    return out;
  }

  DownloadRecord? recordFor(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      _records[_idFor(sourceId, showId, episodeId)];

  /// Smart-download bookkeeping update (pin, retry schedule, finished
  /// stamp) without touching download state. No-op for a deleted record.
  void updateSmartMeta(
    EntityId id, {
    bool? pinned,
    int? smartAttempts,
    int? Function()? nextRetryAtMs,
    int? Function()? finishedObservedAtMs,
  }) {
    final rec = _records[id];
    if (rec == null) return;
    _put(
      rec.copyWith(
        pinned: pinned,
        smartAttempts: smartAttempts,
        nextRetryAtMs: nextRetryAtMs,
        finishedObservedAtMs: finishedObservedAtMs,
      ),
    );
    notifyListeners();
  }

  /// Pin/unpin against smart eviction. Pinning always wins over rules.
  void setPinned(DownloadRecord rec, bool pinned) =>
      updateSmartMeta(rec.id, pinned: pinned);

  /// Seret prioritas antrean tunggu (UX6): [orderedIds] adalah
  /// urutan baru item berstatus queued. Hanya item yang masih
  /// queued yang diubah; yang berjalan/pause/selesai tidak pernah
  /// diinterupsi reorder. Prioritas dipersist per record, dan
  /// task MP4 yang masih menunggu di antrean paralel dimasukkan
  /// ulang mengikuti urutan baru (task yang sudah jalan tidak
  /// disentuh removeTasksWithIds). Id tak dikenal/duplikat diabaikan.
  void reorderQueue(List<EntityId> orderedIds) {
    final seen = <String>{};
    final waitingTasks = <DownloadTask>[];
    var priority = 0;
    var changed = false;
    for (final id in orderedIds) {
      if (!seen.add(id)) continue;
      final rec = _records[id];
      if (rec == null || rec.status != DownloadStatus.queued) continue;
      if (rec.queuePriority != priority) {
        _put(rec.copyWith(queuePriority: () => priority));
        changed = true;
      }
      final task = _tasks[id];
      // Hanya task yang benar-benar masih menunggu slot: record
      // queued juga mencakup task enqueued yang sudah diserahkan
      // ke FileDownloader, dan memasukkannya ulang akan menduplikat
      // unduhan yang sama.
      final stillWaiting = task != null &&
          _mp4Queue.waiting.unorderedElements
              .any((waiting) => waiting.taskId == id);
      if (task != null && stillWaiting) {
        // Prioritas task background_downloader 0..10 (0 tertinggi):
        // sebelas terdepan terbedakan persis, sisanya berbagi 10.
        final reprioritized = task.copyWith(
          priority: priority.clamp(0, 10),
        );
        _tasks[id] = reprioritized;
        waitingTasks.add(reprioritized);
      }
      priority++;
    }
    if (waitingTasks.isNotEmpty) {
      _mp4Queue.removeTasksWithIds([
        for (final task in waitingTasks) task.taskId,
      ]);
      _mp4Queue.addAll(waitingTasks);
    }
    if (changed) notifyListeners();
  }

  /// Finished download for this episode, even when today's title page differs
  /// from the one it was saved from (source page then, metadata page now —
  /// the keys embed the opening page). Exact keys first; then the source
  /// episode URL (identical URL = identical file); then MAL id + episode
  /// number. Title-only matching is deliberately absent: remakes share
  /// titles, and playing the wrong file is worse than streaming.
  Future<DownloadRecord?> finishedForEpisode({
    required SourceId sourceId,
    required ShowId showId,
    required EpisodeId episodeId,
    EpisodeUrl? episodeUrl,
    MalId? malId,
    double? episodeNumber,
  }) async {
    final exact = recordFor(sourceId, showId, episodeId);
    if (exact != null && await filePresent(exact)) return exact;
    final candidates = <DownloadRecord>[];
    for (final r in _records.values) {
      if (r.status != DownloadStatus.done) continue;
      if (episodeUrl != null &&
          episodeUrl.isNotEmpty &&
          r.episodeUrl == episodeUrl) {
        candidates.insert(0, r);
        continue;
      }
      if (malId != null &&
          r.malId == malId &&
          episodeNumber != null &&
          r.episodeNumber == episodeNumber) {
        candidates.add(r);
      }
    }
    for (final r in candidates) {
      if (await filePresent(r)) return r;
    }
    return null;
  }

  /// True when a finished record's file is still on disk and playable.
  /// Same leniency as [pruneMissing]: a content:// URI that can't be checked
  /// counts as present, so a transient SAF failure never reads as deleted.
  /// Read-only: never prunes, moves, or rewrites anything.
  Future<bool> filePresent(DownloadRecord rec) async {
    if (rec.status != DownloadStatus.done) return false;
    final fp = rec.filePath;
    if (fp == null || fp.isEmpty) return false;
    try {
      if (isUriPath(fp)) return await _documentExists(ResourceUri(fp));
      return await File(fp).exists();
    } catch (_) {
      return false;
    }
  }

  // ── Enqueue ───────────────────────────────────────────────────────────────

  /// Persist a [DownloadStatus.queued] record for each episode, then resolve +
  /// enqueue them in the background. Safe to not await.
  Future<void> enqueueEpisodes({
    required SourceId sourceId,
    required ShowId showId,
    required String showTitle,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    required ShowUrl showUrl,
    required String category,
    required String quality,
    required List<Episode> episodes,
    required int nowMs,
    MalId? malId,
    DownloadOrigin origin = DownloadOrigin.manual,
    ProfileId? profileId,
    bool allowMeteredOverride = false,
    int? estimatedBytesPerEpisode,
  }) async {
    if (_parentalBlocksDownload) return;
    // B8: unduhan manual sadar metered. Smart sudah digerbang
    // planner-nya sendiri (Wi-Fi-only opt-in), tidak digerbang dobel.
    MeteredDecision? meteredDecision;
    if (origin == DownloadOrigin.manual && _meteredGuard != null) {
      meteredDecision = await _meteredGuard.decide(
        estimatedBytes: estimatedBytesPerEpisode == null
            ? null
            : estimatedBytesPerEpisode * episodes.length,
        explicitOverride: allowMeteredOverride,
      );
      if (meteredDecision.blocked) return;
    }

    // First-episode-first: dispatch in (season, number) order so E1 resolves +
    // starts before later episodes, regardless of selection order upstream.
    // The HLS queue and MP4 queue are both FIFO, so dispatch order is start
    // order. ponytail: sort here, not in every caller.
    final ordered = stableSorted(episodes, (a, b) {
      final s = (a.season ?? 0).compareTo(b.season ?? 0);
      if (s != 0) return s;
      final n = (a.number ?? 0).compareTo(b.number ?? 0);
      if (n != 0) return n;
      final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return t != 0 ? t : a.id.compareTo(b.id);
    });
    final pending = <DownloadRecord>[];
    final alreadyDeferred = <DownloadRecord>[];
    for (final ep in ordered) {
      final id = _idFor(sourceId, showId, EpisodeId(ep.id));
      final existing = _records[id];
      // Skip ones already done or in flight. Finalizing counts as in
      // flight here even though isActive omits it: re-queueing a file
      // being remuxed/moved would overwrite its record mid-flight.
      if (existing != null &&
          (existing.status == DownloadStatus.done ||
              existing.isActive ||
              existing.status == DownloadStatus.finalizing)) {
        // Re-tap pada record tunda-metered: daftarkan ulang antre-nya
        // (registry bisa hilang) atau lanjutkan bila kini boleh.
        if (existing.deferredMetered &&
            existing.status == DownloadStatus.queued) {
          alreadyDeferred.add(existing);
        }
        continue;
      }
      // Last gate against hijack: a smart enqueue never overwrites a
      // manual record or another profile's smart record (ownership
      // would transfer to the active profile, which could then evict
      // it). The planner/executor already hold these; the engine
      // refuses too so no caller can bypass the rule.
      if (origin == DownloadOrigin.smart &&
          existing != null &&
          (existing.origin == DownloadOrigin.manual ||
              existing.profileId != profileId)) {
        continue;
      }
      // A smart retry replaces its own failed record but keeps the retry
      // bookkeeping and the user's pin; a manual re-download of a smart
      // record becomes manual (the user asked explicitly) and can then
      // never be auto-evicted.
      final carrySmart = existing != null &&
          existing.origin == DownloadOrigin.smart &&
          origin == DownloadOrigin.smart;
      final rec = DownloadRecord(
        id: EntityId(id),
        sourceId: sourceId,
        showId: showId,
        showTitle: showTitle,
        cover: cover,
        coverHeaders: coverHeaders,
        showUrl: showUrl,
        episodeId: EpisodeId(ep.id),
        episodeUrl: EpisodeUrl(ep.url),
        episodeNumber: ep.number,
        episodeSeason: ep.season,
        episodeTitle: ep.title,
        episodeThumbnail: ep.thumbnail,
        category: category,
        quality: quality,
        malId: malId,
        createdAt: nowMs,
        origin: origin,
        profileId: origin == DownloadOrigin.smart ? profileId : null,
        pinned: existing?.pinned ?? false,
        smartAttempts: carrySmart ? existing.smartAttempts : 0,
        nextRetryAtMs: carrySmart ? existing.nextRetryAtMs : null,
        finishedObservedAtMs:
            carrySmart ? existing.finishedObservedAtMs : null,
        deferredMetered: meteredDecision?.deferred ?? false,
      );
      _put(rec);
      pending.add(rec);
    }
    notifyListeners();

    // Best-effort notification permission so the progress
    // notification shows — manual downloads only, and only
    // when something actually starts now (siklus43, aligning
    // with retry): a smart enqueue never asks (AY11), a
    // metered-deferred enqueue starts nothing yet, and a
    // re-tap where everything is already done/active has no
    // download to attach a prompt to.
    final willStart =
        pending.isNotEmpty ||
        (alreadyDeferred.isNotEmpty &&
            (meteredDecision?.allowed ?? false));
    if (origin == DownloadOrigin.manual &&
        willStart &&
        !(meteredDecision?.deferred ?? false)) {
      await _requestNotificationPermission();
    }

    if (alreadyDeferred.isNotEmpty && _meteredGuard != null) {
      if (meteredDecision?.deferred ?? false) {
        for (final rec in alreadyDeferred) {
          await _meteredGuard.defer(
            recordId: rec.id,
            kind: DeferredDownloadKind.video,
            estimatedBytes: estimatedBytesPerEpisode,
          );
        }
      } else if (meteredDecision?.allowed ?? false) {
        await resumeMeteredDeferred({
          for (final rec in alreadyDeferred)
            DeferredDownload.hashOf(rec.id),
        });
        for (final rec in alreadyDeferred) {
          await _meteredGuard.forget(
            rec.id,
            DeferredDownloadKind.video,
          );
        }
      }
    }
    if (meteredDecision?.deferred ?? false) {
      // Antre tunda persisten; lanjut otomatis saat Wi-Fi. Tanpa
      // resolve: resolve sendiri memakai jaringan metered.
      for (final rec in pending) {
        await _meteredGuard!.defer(
          recordId: rec.id,
          kind: DeferredDownloadKind.video,
          estimatedBytes: estimatedBytesPerEpisode,
        );
      }
      return;
    }
    for (final rec in pending) {
      await _resolveAndEnqueue(rec);
    }
  }

  /// Enqueue a single episode against an ALREADY-CHOSEN source (the CloudStream
  /// "pick a server" flow) — no re-resolution, so the exact url + headers the
  /// player would stream are what we download.
  Future<void> enqueueSource({
    required SourceId sourceId,
    required ShowId showId,
    required String showTitle,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    required ShowUrl showUrl,
    required String category,
    required Episode episode,
    required VideoSource source,
    required String qualityLabel,
    required int nowMs,
    MalId? malId,
    List<VideoSource> fallbacks = const [],
    bool allowMeteredOverride = false,
    int? estimatedBytes,
  }) async {
    if (_parentalBlocksDownload) return;
    MeteredDecision? meteredDecision;
    if (_meteredGuard != null) {
      meteredDecision = await _meteredGuard.decide(
        estimatedBytes: estimatedBytes,
        explicitOverride: allowMeteredOverride,
      );
      if (meteredDecision.blocked) return;
    }
    // Carry the outgoing file on the new record so it survives a restart —
    // in memory it was lost if the app died mid re-download, stranding the old
    // file for good. A previous supersededPath wins if this record never got a
    // file of its own (a re-download that failed, then was retried).
    final replacing = _records[_idFor(sourceId, showId, EpisodeId(episode.id))];
    final outgoing = (replacing?.filePath?.isNotEmpty ?? false)
        ? replacing!.filePath
        : replacing?.supersededPath;
    final rec = DownloadRecord(
      id: EntityId(_idFor(sourceId, showId, EpisodeId(episode.id))),
      sourceId: sourceId,
      showId: showId,
      showTitle: showTitle,
      cover: cover,
      coverHeaders: coverHeaders,
      showUrl: showUrl,
      episodeId: EpisodeId(episode.id),
      episodeUrl: EpisodeUrl(episode.url),
      episodeNumber: episode.number,
      episodeSeason: episode.season,
      episodeTitle: episode.title,
      episodeThumbnail: episode.thumbnail,
      category: category,
      quality: qualityLabel,
      malId: malId,
      supersededPath: outgoing,
      createdAt: nowMs,
      // Explicit user-chosen source = manual download, even when it
      // replaces a smart record; the pin survives either way.
      pinned: replacing?.pinned ?? false,
      deferredMetered: meteredDecision?.deferred ?? false,
    );
    _put(rec);
    notifyListeners();
    // The user's chosen source first, then the other mirrors as fallback (so a
    // dead mirror auto-advances instead of just failing).
    _candidates[rec.id] = [
      source,
      ...fallbacks.where((s) => s.url != source.url),
    ];
    if (meteredDecision?.deferred ?? false) {
      // Sumber pilihan disimpan sesi ini; sesudah restart resume
      // me-resolve ulang (sumber pilihan tidak dipersist sebagai URL
      // di registry tunda).
      await _meteredGuard!.defer(
        recordId: rec.id,
        kind: DeferredDownloadKind.video,
        estimatedBytes: estimatedBytes,
      );
      return;
    }
    // Explicit user-chosen source that actually starts now:
    // just-in-time prompt (siklus43: deferred above prompts
    // never, same rule as retry/enqueueEpisodes).
    await _requestNotificationPermission();
    await _enqueueTaskFor(rec, source);
  }

  /// Resolve a source for [rec] (batch path) then enqueue it, keeping the rest
  /// as fallback mirrors.
  Future<void> _resolveAndEnqueue(DownloadRecord rec) async {
    _put(rec.copyWith(status: DownloadStatus.resolving));
    notifyListeners();
    try {
      final sources = await _repo.sources(
        rec.episodeUrl,
        sourceId: rec.sourceId,
      );
      if (_isStopped(rec.id)) return; // canceled while resolving
      final ranked = _ranked(sources, rec.quality, category: rec.category);
      if (ranked.isEmpty) {
        // Everything this source offers is a manifest. Another source may
        // serve real files — that is worth trying before saying no.
        if (await _tryAnotherSource(rec) || _isStopped(rec.id)) return;
        ErrorReporting.error(
          '[download] no downloadable source — ${rec.showTitle} · '
          '${rec.episodeTitle} (${sources.length} source(s), all DASH/unusable)');
        _put(
          rec.copyWith(
            status: DownloadStatus.unsupported,
            error: () => 'No downloadable (non-HLS) source',
          ),
        );
        notifyListeners();
        return;
      }
      _candidates[rec.id] = ranked;
      await _enqueueTaskFor(rec, ranked.first);
    } catch (e) {
      if (_isStopped(rec.id)) return;
      ErrorReporting.error(
        'download resolve failed (${rec.showTitle}): $e');
      _put(
        rec.copyWith(
          status: DownloadStatus.failed,
          error: () => 'Resolve failed',
        ),
      );
      notifyListeners();
    }
  }

  /// Advance [rec] to its next fallback mirror. Returns true if one was
  /// enqueued or the record was canceled, false when mirrors are exhausted.
  Future<bool> _tryNext(DownloadRecord rec) async {
    if (_isStopped(rec.id)) return true;
    final cands = _candidates[rec.id];
    if (cands != null && cands.length > 1) {
      cands.removeAt(0); // drop the one that just failed
      if (cands.isNotEmpty) {
        _put(rec.copyWith(status: DownloadStatus.resolving, progress: 0));
        notifyListeners();
        await _enqueueTaskFor(rec, cands.first);
        return true;
      }
    }
    // Mirrors exhausted. They all came from ONE source, so a source that is
    // undownloadable is undownloadable on every server it offers — AnimePahe
    // serves DASH from all of them. Ask the catalogue for another source
    // before giving up.
    final found = await _tryAnotherSource(rec);
    return found || _isStopped(rec.id);
  }

  /// Records currently mid-sweep, so a record can't start a second one for
  /// itself while the first is still running.
  final Set<String> _sweeping = {};

  /// Find a source that can actually produce a file, in ONE sweep.
  ///
  /// Auto Resolve already walks every candidate in priority order; this hands
  /// it the extra condition downloading needs, so it keeps going past a source
  /// whose streams are all manifests instead of settling on it. One sweep, not
  /// one sweep per rejected source — that was quadratic and froze the app.
  Future<bool> _tryAnotherSource(DownloadRecord rec) async {
    if (!ZmodeIds.isZ(WebUrl(rec.episodeUrl))) {
      return false; // only the catalogue sweeps
    }
    if (!sl.isRegistered<MetadataRepository>()) return false;
    if (_sweeping.contains(rec.id)) {
      return false; // already looking for this one
    }
    _sweeping.add(rec.id);
    try {
      final next = await sl<MetadataRepository>().sourcesWhere(
        rec.episodeUrl,
        (streams) => sourcesForDownloadCategory(
          streams,
          rec.category,
        ).any((s) => !isDash(s)),
      );
      if (_isStopped(rec.id)) return true;
      final ranked = _ranked(next.streams, rec.quality, category: rec.category);
      if (ranked.isEmpty) return false;
      ErrorReporting.info(
        '[download] ${rec.showTitle} · ${rec.episodeTitle}: swept past the '
        'undownloadable sources to ${next.sourceId}',
      );
      _candidates[rec.id] = ranked;
      _put(rec.copyWith(status: DownloadStatus.resolving, progress: 0));
      notifyListeners();
      await _enqueueTaskFor(rec, ranked.first);
      return true;
    } catch (e) {
      if (_isStopped(rec.id)) return true;
      ErrorReporting.error(
        'download: no downloadable source for ${rec.showTitle}: $e');
      return false;
    } finally {
      _sweeping.remove(rec.id);
    }
  }

  /// Start [rec] from a concrete [source] — HLS via the in-app segment
  /// downloader, everything else via background_downloader.
  Future<void> _enqueueTaskFor(DownloadRecord rec, VideoSource source) async {
    if (_isStopped(rec.id)) return; // don't (re)start a canceled download
    // Save any soft subtitles this source advertises, in parallel with the
    // video (they're tiny and best-effort — never block or fail the download).
    unawaited(_fetchSubtitles(rec, source));
    if (_isHls(source)) {
      await _startHlsDownload(rec, source);
      return;
    }
    if (isTorrentSource(source)) {
      await _startTorrentDownload(rec, source);
      return;
    }
    final filename =
        '${_safe(rec.showTitle)}_E${rec.episodeNumber?.toInt() ?? ''}'
        '_${_safe(rec.quality)}${_ext(source.url)}';
    final displayName =
        '${rec.showTitle} · E${rec.episodeNumber?.toInt() ?? ''}';
    final headers = source.headers ?? const <String, String>{};
    // Flaky file hosts (4khdhub's HubCloud/gamerxyt CDN) drop the connection
    // mid-transfer. retries + allowPause let background_downloader RESUME from
    // the partial (the host supports range — mpv can seek it) on each drop
    // instead of restarting from 0. waitingToRetry / negative retry-progress
    // are already handled in _onUpdate, so this only adds resilience.
    // A picked SAF folder (content://) streams straight into that tree. A
    // detected drive (a plain volume path) or the default both download to
    // app-docs first — _finish then moves a drive download onto the volume.
    // A picked SAF folder (content://) streams straight into that tree, which
    // would put the file in public storage. keepPrivate overrides that: stream
    // to app-docs like the default, and never move it out.
    final safUri =
        videoDestination(
              keepPrivate: _downloadPrefs.keepPrivate,
              locationUri: _downloadPrefs.locationUri,
            ) ==
            VideoDestination.safTree
        ? _downloadPrefs.locationUri
        : null;
    final DownloadTask task = safUri != null
        // Custom SAF folder: stream straight into the user's picked directory
        // (the file ends up as a content:// URI — see _finish). No post-move.
        ? UriDownloadTask(
            taskId: rec.id,
            url: source.url,
            filename: filename,
            headers: headers,
            directoryUri: Uri.parse(safUri),
            updates: Updates.statusAndProgress,
            retries: 5,
            allowPause: true,
            priority: (rec.queuePriority ?? 5).clamp(0, 10),
            displayName: displayName,
          )
        : DownloadTask(
            taskId: rec.id,
            url: source.url,
            filename: filename,
            headers: headers,
            directory: '$_sharedDir/${_safe(rec.showTitle)}',
            baseDirectory: BaseDirectory.applicationDocuments,
            updates: Updates.statusAndProgress,
            retries: 5,
            allowPause: true,
            priority: (rec.queuePriority ?? 5).clamp(0, 10),
            displayName: displayName,
          );
    _tasks[rec.id] = task;
    // Mark it waiting ("Queued"); the queue enqueues it when a parallel slot is
    // free (→ enqueued/running in _onUpdate). Start failures come back via
    // _mp4Queue.enqueueErrors + _onUpdate's failed case.
    _put(
      rec.copyWith(status: DownloadStatus.queued, progress: 0, isHls: false),
    );
    notifyListeners();
    _mp4Queue.add(task);
  }

  /// Hand an HLS source to the foreground-service isolate so it downloads in
  /// true background. We resolve the path here (UI isolate owns path_provider),
  /// start the service, and dispatch the job; progress/done/failed come back via
  /// [_listenBackgroundService].
  Future<void> _startHlsDownload(DownloadRecord rec, VideoSource source) async {
    if (_isStopped(rec.id)) return;
    _put(
      rec.copyWith(
        status: DownloadStatus.downloading,
        progress: 0,
        isHls: true,
      ),
    );
    notifyListeners();
    HlsDownloadJournal? journal;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final safeShow = _safe(rec.showTitle);
      final dir = Directory('${docs.path}/$_sharedDir/$safeShow');
      await dir.create(recursive: true);
      // Download the concatenated TS to a local temp with an honest .ts name;
      // the main isolate finalizes it (remux → real .mp4 on Android, else keep
      // the .ts) once the service reports done — see _finalizeHls.
      final outputPath =
          '${dir.path}/${safeShow}_E${rec.episodeNumber?.toInt() ?? ''}'
          '_${_safe(rec.quality)}.ts';

      // Background HLS isolate needs flutter_background_service (Android/iOS only).
      if (isAppleTv) {
        throw UnsupportedError(
          'Background HLS downloads are not available on Apple TV',
        );
      }

      final job = <String, dynamic>{
        'id': rec.id,
        'url': source.url,
        'headers': source.headers ?? const <String, String>{},
        'outputPath': outputPath,
        'quality': rec.quality,
        'label': 'E${rec.episodeNumber?.toInt() ?? ''}',
        'showTitle': rec.showTitle,
        'sharedSubDir': publicDownloadsSubDir(safeShow),
        // Custom SAF folder (if any): the isolate can't SAF-write, so it hands
        // the local temp back and the main isolate moves it into this tree.
        'customUri': _downloadPrefs.locationUri,
        // How many episodes run at once + segment connections per download.
        'parallel': _downloadPrefs.parallelDownloads,
        'connections': _downloadPrefs.connectionsPerDownload,
        // Owning profile (null = manual/device-wide), so a
        // background window can prove which journaled jobs are
        // its to resume.
        'profileId': rec.profileId,
      };
      journal = await DownloadService.jobJournal();
      await journal.save(job);
      if (_isStopped(rec.id)) {
        // Canceled deletes the journal entry; paused keeps it
        // stamped with its kind (fix3 HIGH2) — a user pause
        // during resolving must not revive on recovery, a
        // background pause must resume next window.
        if (_isCanceled(rec.id)) {
          await journal.remove(rec.id);
        } else {
          await journal.markPaused(
            rec.id,
            _pauseKinds[rec.id] ?? hlsPauseKindUser,
          );
        }
        return;
      }

      final service = DownloadService.instance;
      if (!await service.isRunning()) await service.startService();
      service.invoke('download', job);
    } catch (_) {
      if (!_isStopped(rec.id) || _isCanceled(rec.id)) {
        await journal?.remove(rec.id);
      }
      if (_isStopped(rec.id)) return;
      if (await _tryNext(rec)) return;
      _put(
        rec.copyWith(
          status: DownloadStatus.failed,
          error: () => "Couldn't start download",
        ),
      );
      notifyListeners();
    }
  }

  /// Native TS→MP4 remux channel (Android only). See MainActivity + TsRemuxer.
  static const MethodChannel downloadChannel = MethodChannel(
    'hutatsu/download',
  );

  /// Remux the concatenated-TS file at [input] into a real MP4 at [output] via
  /// the native MediaMuxer (stream-copy). Returns true on success; false on
  /// non-Android and on any native failure, so callers fall back to a `.ts`.
  Future<bool> _remuxToMp4(String input, String output) async {
    if (!_platform.isAndroid) return false;
    try {
      final ok = await downloadChannel
          .invokeMethod<bool>('remuxTsToMp4', {
            'input': input,
            'output': output,
          })
          // MediaMuxer can sit forever on a stream it cannot parse, and a
          // native call that never returns is not an error — nothing throws,
          // the await simply never completes and the download is stuck at
          // 100% until the app is force-stopped. Falling back to the .ts
          // costs seeking; hanging costs the download.
          .timeout(_remuxTimeout, onTimeout: () => false);
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Long enough for a slow phone to stream-copy a 1080p episode, short
  /// enough that a wedged muxer doesn't hold the download all day.
  static const Duration _remuxTimeout = Duration(minutes: 5);

  /// Storage volumes downloads can target WITHOUT the SAF picker (internal +
  /// any USB/SSD/SD drive), for the TV location picker. Each is a plain
  /// app-specific external path stored as the download location. Android only;
  /// empty elsewhere.
  Future<List<({String path, String label, bool removable})>>
  listDownloadVolumes() async {
    if (!_platform.isAndroid) return const [];
    try {
      final raw = await downloadChannel.invokeMethod<List<dynamic>>(
        'listDownloadVolumes',
      );
      if (raw == null) return const [];
      // Per-entry fail-closed: one malformed native entry must not
      // discard every valid volume (the TV picker would go empty).
      final volumes = <({String path, String label, bool removable})>[];
      for (final e in raw) {
        if (e is! Map) continue;
        final path = e['path'];
        if (path is! String || path.isEmpty) continue;
        final label = e['label'];
        final removable = e['removable'];
        volumes.add((
          path: path,
          label: label is String ? label : 'Storage',
          removable: removable is bool ? removable : false,
        ));
      }
      return volumes;
    } catch (_) {
      return const [];
    }
  }

  /// Finalizes an HLS download the isolate left as a local `.ts` temp: on Android
  /// remux it into a real, seekable `.mp4` (falling back to the `.ts` if the
  /// remux can't handle the stream); iOS keeps the `.ts` (no MediaMuxer, and mpv
  /// plays a correctly-named `.ts` fine — the frame-skipping was purely the old
  /// `.mp4` mislabel). Then move the result into the custom SAF folder or public
  /// Downloads. Returns the final stored path (or the local one on move failure).
  Future<String?> _finalizeHls(
    String tsPath, {
    ResourceUri? customUri,
    String? subDir,
  }) async {
    final dir = normalizePublicDownloadsSubDir(subDir);
    // A detected drive is a plain volume path (not a content:// SAF tree) — an
    // app-specific external dir we can write to with plain File I/O. Remux the
    // .ts into a real .mp4 STRAIGHT onto the volume, avoiding a big post-move.
    final dest = videoDestination(
      // keepPrivate is read live from the singleton; `customUri` stays the
      // enqueue-time snapshot it has always been, so a mid-flight folder
      // change behaves exactly as before.
      keepPrivate: _downloadPrefs.keepPrivate,
      locationUri: customUri,
    );
    final isVolume = dest == VideoDestination.detectedVolume;
    if (isVolume && _platform.isAndroid) {
      try {
        final destDir = Directory('$customUri/$dir');
        await destDir.create(recursive: true);
        final mp4 =
            '${destDir.path}/${_withExt(tsPath.split('/').last, 'mp4')}';
        if (await _remuxToMp4(tsPath, mp4)) {
          try {
            await File(tsPath).delete();
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in File.delete', context: 'download'); }
          return mp4;
        }
        // Remux couldn't handle the stream → keep the .ts, on the volume.
        return await _moveToVolume(tsPath, customUri!, dir) ?? tsPath;
      } catch (_) {
        return tsPath; // volume write failed → keep the local temp
      }
    }
    if (isVolume) {
      // iOS (no MediaMuxer): just move the .ts onto the chosen location.
      return await _moveToVolume(tsPath, customUri!, dir) ?? tsPath;
    }

    // ── Picked SAF folder / default public Downloads (unchanged) ──
    var publish = tsPath; // already an honest .ts
    if (_platform.isAndroid) {
      final mp4 = _withExt(tsPath, 'mp4');
      final remuxed = mp4 != tsPath && await _remuxToMp4(tsPath, mp4);
      ErrorReporting.debug(
        '[dl] HLS finalize: ${remuxed ? 'remuxed to mp4' : 'kept .ts'}',
      );
      if (remuxed) {
        publish = mp4;
        try {
          await File(tsPath).delete();
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in File.delete', context: 'download'); }
      }
      // Remux failed on an odd stream → keep the honestly-labelled .ts.
    }
    if (dest == VideoDestination.safTree) {
      final moved = await _moveIntoTree(
        publish,
        customUri!,
        publish.split('/').last,
      );
      return moved ?? publish;
    }
    if (dest != VideoDestination.publicDownloads) {
      // privateStorage: the remuxed file is already in app-documents.
      return publish;
    }
    try {
      final moved = await _fileDownloader.moveFileToSharedStorage(
        publish,
        SharedStorage.downloads,
        directory: dir,
      );
      return moved ?? publish;
    } catch (_) {
      return publish;
    }
  }

  /// Move a finished local file onto a detected drive (a plain app-specific
  /// external volume path — USB/SSD/SD). Cross-filesystem, so copy+delete
  /// (rename fails across mounts). Returns the new path, or null on failure so
  /// the caller keeps the local copy.
  Future<String?> _moveToVolume(
    String localPath,
    String volumeBase,
    String subDir,
  ) async {
    try {
      final dir = Directory('$volumeBase/$subDir');
      await dir.create(recursive: true);
      final dest = '${dir.path}/${localPath.split('/').last}';
      await File(localPath).copy(dest);
      try {
        await File(localPath).delete();
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in File.delete', context: 'download'); }
      return dest;
    } catch (_) {
      return null;
    }
  }

  /// [path] with its extension swapped to [ext] (e.g. `foo.ts` → `foo.mp4`).
  String _withExt(String path, String ext) {
    final slash = path.lastIndexOf('/');
    final dot = path.lastIndexOf('.');
    final base = dot > slash ? path.substring(0, dot) : path;
    return '$base.$ext';
  }

  /// Save this download's subtitles beside it, from both places they come in:
  /// the sidecar files a [source] advertises, and — for HLS — the subtitle
  /// renditions named in the master playlist.
  ///
  /// The second is why a downloaded episode could come back with none. An HLS
  /// stream carries its subtitles as their own rendition, nothing read the
  /// master's `#EXT-X-MEDIA:TYPE=SUBTITLES` lines, and the remux to MP4 cannot
  /// carry a subtitle track anyway — MediaMuxer refuses the format and
  /// [TsRemuxer] logs it as unsupported. Pulled out as a sidecar they survive.
  ///
  /// Best-effort: stored in private app storage, idempotent (skips if already
  /// saved), and any failure just leaves the download without sidecar subs.
  Future<void> _fetchSubtitles(DownloadRecord rec, VideoSource source) async {
    final fromHls = _isHls(source);
    if (source.subtitles.isEmpty && !fromHls) return;
    final live = _records[rec.id];
    if (live == null || live.status == DownloadStatus.canceled) return;
    if (live.subtitles.isNotEmpty) {
      return; // already saved (e.g. a retry mirror)
    }
    try {
      final docs = await getApplicationDocumentsDirectory();
      final safeShow = _safe(rec.showTitle);
      final dir = Directory('${docs.path}/$_sharedDir/$safeShow/subs');
      await dir.create(recursive: true);
      final epTag = 'E${rec.episodeNumber?.toInt() ?? ''}';
      final saved = <OfflineSubtitle>[];
      var idx = 0;
      for (final sub in source.subtitles) {
        idx++;
        try {
          final path =
              '${dir.path}/${safeShow}_${epTag}_${_safe(sub.lang)}_$idx'
              '${_subExt(sub.url, sub.format)}';
          final resp = await _dio.get<List<int>>(
            sub.url,
            options: Options(
              responseType: ResponseType.bytes,
              headers: source.headers,
            ),
          );
          final bytes = resp.data;
          if (bytes == null || bytes.isEmpty) continue;
          await File(path).writeAsBytes(bytes, flush: true);
          saved.add(
            OfflineSubtitle(
              lang: sub.lang,
              label: sub.label,
              path: path,
              isDefault: sub.isDefault,
            ),
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _dio.get', context: 'download'); }
      }
      // HLS renditions, merged into one .vtt each. After the sidecars so an
      // explicitly advertised track wins when a stream offers both.
      if (fromHls) {
        final seen = saved.map((s) => '${s.lang}|${s.label}').toSet();
        final tracks = await HlsDownloader(_dio).fetchSubtitleTracks(
          MediaUrl(source.url),
          source.headers ?? const {},
          canceled: () => _records[rec.id]?.status == DownloadStatus.canceled,
        );
        for (final t in tracks) {
          if (!seen.add('${t.lang}|${t.label}')) continue;
          idx++;
          try {
            final path = '${dir.path}/${safeShow}_${epTag}_$idx.vtt';
            await File(path).writeAsString(t.vtt, flush: true);
            saved.add(
              OfflineSubtitle(
                lang: t.lang,
                label: t.label,
                path: path,
                isDefault: t.isDefault,
              ),
            );
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in File.delete', context: 'download'); }
        }
      }
      if (saved.isEmpty) return;
      // Re-read: the download may have been canceled/deleted while we fetched.
      final cur = _records[rec.id];
      if (cur == null || cur.status == DownloadStatus.canceled) {
        for (final s in saved) {
          try {
            await File(s.path).delete();
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in File.delete', context: 'download'); }
        }
        return;
      }
      final updated = cur.copyWith(subtitles: saved);
      _put(updated);
      notifyListeners();
      if (updated.status == DownloadStatus.done) {
        await _publishExternalSubtitles(updated);
      }
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in getApplicationDocumentsDirectory', context: 'download'); }
  }

  /// Publish a public copy of saved subtitles so file-browser-launched players
  /// can discover them beside videos in Downloads. The private originals remain
  /// the app's playback/handoff source. WebVTT is converted only for the public
  /// copy because MX Player's local subtitle scanner expects common sidecar
  /// formats such as SRT.
  Future<void> _publishExternalSubtitles(DownloadRecord rec) async {
    if (!_platform.isAndroid || isAppleTv) return;
    final current = _records[rec.id] ?? rec;
    if (current.status != DownloadStatus.done ||
        current.filePath == null ||
        !_publishingExternalSubtitles.add(current.id)) {
      return;
    }
    final processedPaths = current.subtitles.map((s) => s.path).toSet();

    Directory? stagingDir;
    try {
      final videoPath = current.filePath!;
      final privateStorage = await getApplicationDocumentsDirectory();
      final destination = externalSubtitleDestination(
        videoPath: videoPath,
        privateStorageRoot: privateStorage.path,
        locationUri: _downloadPrefs.locationUri,
      );
      if (destination == ExternalSubtitleDestination.privateStorage) {
        return;
      }
      final safTreeUri =
          externalSubtitleTreeUri(videoPath) ??
          (_downloadPrefs.locationUri?.startsWith('content://') == true
              ? _downloadPrefs.locationUri
              : null);
      if (destination == ExternalSubtitleDestination.safTree &&
          safTreeUri == null) {
        return;
      }
      final directory = publicDownloadsSubDir(_safe(current.showTitle));
      final temp = await getTemporaryDirectory();
      stagingDir = Directory(
        '${temp.path}/external_subtitles/${_safe(current.id)}',
      );
      await stagingDir.create(recursive: true);

      final duplicateLangs = <String, int>{};
      for (final subtitle in current.subtitles) {
        final safeLang = subtitle.lang.trim().replaceAll(
          RegExp(r'[^A-Za-z0-9_-]'),
          '_',
        );
        duplicateLangs[safeLang] = (duplicateLangs[safeLang] ?? 0) + 1;
      }
      final seenLangs = <String, int>{};

      for (final subtitle in current.subtitles) {
        if (subtitle.publicPath != null &&
            await _publicSubtitleExists(subtitle.publicPath!)) {
          continue;
        }
        final source = File(subtitle.path);
        if (!await source.exists()) continue;

        final safeLang = subtitle.lang.trim().replaceAll(
          RegExp(r'[^A-Za-z0-9_-]'),
          '_',
        );
        final index = (seenLangs[safeLang] ?? 0) + 1;
        seenLangs[safeLang] = index;
        final ext = publicSubtitleExtension(subtitle.path);
        var filename = externalSubtitleFileName(
          videoPath: videoPath,
          language: subtitle.lang,
          extension: ext,
        );
        if ((duplicateLangs[safeLang] ?? 0) > 1) {
          final dot = filename.lastIndexOf('.');
          filename =
              '${filename.substring(0, dot)}_$index${filename.substring(dot)}';
        }

        final staged = File('${stagingDir.path}/$filename');
        final sourceBytes = await source.readAsBytes();
        if (subtitle.path.toLowerCase().endsWith('.vtt')) {
          final converted = webVttToSrt(
            utf8.decode(sourceBytes, allowMalformed: true),
          );
          if (converted.isEmpty) continue;
          await staged.writeAsString(converted, flush: true);
        } else {
          await staged.writeAsBytes(sourceBytes, flush: true);
        }

        String? publicPath;
        if (destination == ExternalSubtitleDestination.besideVideo) {
          final target = File('${File(videoPath).parent.path}/$filename');
          try {
            if (await target.exists()) await target.delete();
            publicPath = (await staged.copy(target.path)).path;
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in target.exists', context: 'download'); }
        } else if (destination == ExternalSubtitleDestination.safTree) {
          publicPath = await _moveIntoTree(
            staged.path,
            ResourceUri(safTreeUri!),
            filename,
            mimeType: _subtitleMimeType(ext),
          );
        } else {
          // Android assigns an indexed name when a MediaStore item with the
          // same name already exists. Remove it first so re-downloads keep one
          // predictable filename next to the episode.
          String? existing;
          try {
            existing = await _fileDownloader.pathInSharedStorage(
              staged.path,
              SharedStorage.downloads,
              directory: directory,
            );
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.pathInSharedStorage', context: 'download'); }
          if (existing != null) {
            try {
              await _fileDownloader.uri.deleteFile(Uri.parse(existing));
            } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in Uri.parse', context: 'download'); }
          }

          publicPath = await _fileDownloader.moveFileToSharedStorage(
            staged.path,
            SharedStorage.downloads,
            directory: directory,
            mimeType: _subtitleMimeType(ext),
          );
        }
        if (publicPath == null) continue;

        // The record could have been deleted while MediaStore was writing.
        final latest = _records[current.id];
        if (latest == null || latest.status == DownloadStatus.canceled) {
          await _deleteMediaFile(publicPath);
          return;
        }
        final subtitles = latest.subtitles
            .map(
              (item) => item.path == subtitle.path
                  ? item.copyWith(publicPath: publicPath)
                  : item,
            )
            .toList();
        _put(latest.copyWith(subtitles: subtitles));
        notifyListeners();
      }
    } catch (e) {
      ErrorReporting.warning(
        '[download] could not publish subtitle sidecar: $e');
    } finally {
      if (stagingDir != null) {
        try {
          if (await stagingDir.exists()) {
            await stagingDir.delete(recursive: true);
          }
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in stagingDir.exists', context: 'download'); }
      }
      _publishingExternalSubtitles.remove(rec.id);
    }

    // A subtitle fetch can finish while this publisher is waiting on storage.
    // It will see the in-flight guard and return, so pick up tracks added after
    // the snapshot without retrying a failed publication forever.
    final latest = _records[rec.id];
    if (latest != null &&
        latest.status == DownloadStatus.done &&
        latest.subtitles.any((s) => !processedPaths.contains(s.path))) {
      await _publishExternalSubtitles(latest);
    }
  }

  Future<bool> _publicSubtitleExists(String path) async {
    try {
      if (isUriPath(path)) return await _documentExists(ResourceUri(path));
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }

  String _subtitleMimeType(String extension) => switch (extension) {
    '.srt' => 'application/x-subrip',
    '.vtt' => 'text/vtt',
    '.ass' || '.ssa' => 'text/x-ssa',
    _ => 'application/octet-stream',
  };

  // ── Controls ───────────────────────────────────────────────────────────────

  /// Pause [rec]. [background] marks a closing BG window's
  /// pause, which the next gated window/foreground resumes;
  /// the default is the USER's pause, which no recovery may
  /// revive (fix3 HIGH2 — the journal marker carries the
  /// distinction across isolate/process death).
  Future<void> pause(
    DownloadRecord rec, {
    bool background = false,
  }) async {
    if (rec.isTorrent) {
      try {
        await _torrentSvc.pause(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _torrentSvc.pause', context: 'download'); }
      _put(rec.copyWith(status: DownloadStatus.paused));
      notifyListeners();
      return;
    }
    final kind = background
        ? hlsPauseKindBackground
        : hlsPauseKindUser;
    // A user pause always wins over an earlier background
    // pause; a background pause never downgrades a user
    // pause already recorded this session.
    if (!background || _pauseKinds[rec.id] != hlsPauseKindUser) {
      _pauseKinds[rec.id] = kind;
    }
    // Park the record FIRST so in-flight progress/resolve
    // continuations cannot revive it while engines stop.
    final current = _records[rec.id];
    if (current != null &&
        current.status != DownloadStatus.done &&
        current.status != DownloadStatus.canceled) {
      _put(current.copyWith(status: DownloadStatus.paused));
      notifyListeners();
    }
    // HLS jobs live in the service isolate; pausing only the
    // record left segments fetching (fix2 F2). Stamp the
    // journal marker BEFORE the live stop, so a kill in
    // between still knows whose pause this was.
    if (rec.isHls && !isAppleTv) {
      try {
        await (await DownloadService.jobJournal()).markPaused(
          rec.id,
          _pauseKinds[rec.id],
        );
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DownloadService.jobJournal', context: 'download'); }
      try {
        DownloadService.instance.invoke('pause', {
          'ids': [rec.id],
          'kind': _pauseKinds[rec.id],
        });
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in instance.invoke', context: 'download'); }
    }
    // Direct-file task: the in-session object may be gone
    // after a restart while the native task still runs —
    // look it up by id instead of pausing nothing.
    var t = _tasks[rec.id];
    if (t == null && !rec.isHls) {
      try {
        final found = await _fileDownloader.taskForId(rec.id);
        if (found is DownloadTask) t = found;
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.taskForId', context: 'download'); }
    }
    if (t != null) {
      _mp4Queue.removeTasksWithIds([rec.id]);
      var pauseAttempted = false;
      try {
        pauseAttempted = await _fileDownloader.pause(t);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.pause', context: 'download'); }
      if (!pauseAttempted) {
        // Partial pause (fix3 LOW): the native task was not
        // pausable (still queued natively / waiting to retry
        // / allowPause refused) and would keep fetching
        // under a paused record, finishing or retrying past
        // the pause. Cancel it natively so bytes actually
        // stop; the record stays paused (the canceled update
        // is guarded in _onUpdate) and resume re-resolves.
        try {
          await _fileDownloader.cancelTaskWithId(rec.id);
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.cancelTaskWithId', context: 'download'); }
      }
    }
    final fresh = _records[rec.id];
    if (fresh != null &&
        fresh.status != DownloadStatus.done &&
        fresh.status != DownloadStatus.canceled) {
      _put(fresh.copyWith(status: DownloadStatus.paused));
      notifyListeners();
    }
  }

  Future<void> resume(DownloadRecord rec) async {
    if (_parentalBlocksDownload) return;
    // Explicit resume clears the pause kind; the re-enqueued
    // HLS job is journaled fresh without a marker.
    _pauseKinds.remove(rec.id);
    if (rec.deferredMetered && !rec.isTorrent && _meteredGuard != null) {
      // Resume eksplisit pada unduhan tunda = override metered
      // pengguna untuk unduhan ini (Kids tetap ditolak kebijakan,
      // tanpa jaringan tetap tunda).
      final decision = await _meteredGuard.decide(
        explicitOverride: true,
      );
      if (!decision.allowed) return;
      await _meteredGuard.forget(rec.id, DeferredDownloadKind.video);
      rec = rec.copyWith(
        status: DownloadStatus.queued,
        deferredMetered: false,
      );
      _put(rec);
      notifyListeners();
    }
    if (rec.isTorrent) {
      try {
        await _torrentSvc.resume(rec.id);
      } catch (e) {
        // Consent revoked / another profile / Wi-Fi gate: the
        // download did NOT resume, so the record must not claim
        // it is downloading (ronde 58 review HIGH 2).
        final consent = e is TorrentPrivacyConsentRequired;
        final wifi = e is PlatformException && e.code == 'wifi_only';
        _put(
          rec.copyWith(
            status: DownloadStatus.paused,
            error: () => consent
                ? 'Peer-to-peer is off for this profile. Review the '
                      'privacy warning in Settings › Torrents first.'
                : wifi
                ? 'Torrents are set to Wi-Fi only (Settings › Torrents).'
                : 'Torrent download could not resume.',
          ),
        );
        notifyListeners();
        return;
      }
      _put(
        rec.copyWith(status: DownloadStatus.downloading, error: () => null),
      );
      notifyListeners();
      return;
    }
    final t = _tasks[rec.id];
    var resumed = false;
    if (t != null && !rec.isHls) {
      try {
        resumed = await _fileDownloader.resume(t);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.resume', context: 'download'); }
    }
    if (!resumed) {
      // Task object lost (restart), HLS job paused in the
      // isolate, or a queued MP4 task removed from the queue
      // by pause(): re-resolve and enqueue fresh. The HLS
      // journal entry is overwritten by the new job.
      await _resolveAndEnqueue(rec.copyWith(status: DownloadStatus.queued));
    }
  }

  /// Stop every torrent download now (consent revoked or profile
  /// switched) and mark the records paused. Native closes the
  /// peer connections and parks persistence so a later launch
  /// cannot silently revive them (ronde 58 review HIGH 2).
  Future<void> pauseAllTorrents({required String reason}) async {
    try {
      await _torrentSvc.pauseAll(reason: reason);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _torrentSvc.pauseAll', context: 'download'); }
    var changed = false;
    for (final rec in _records.values.toList()) {
      if (rec.isTorrent &&
          (rec.status == DownloadStatus.downloading ||
              rec.status == DownloadStatus.queued ||
              rec.status == DownloadStatus.resolving)) {
        _put(rec.copyWith(status: DownloadStatus.paused));
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Gated boot/profile-return resume: only downloads persisted
  /// as active under the current, consented profile run again.
  /// Torrent records that claim to be downloading but were not
  /// resumed (paused, revoked, another profile, no consent) are
  /// reconciled to paused instead of lying about seeding.
  Future<void> resumePersistedTorrents() async {
    if (_parentalBlocksDownload) return;
    List<EntityId> running;
    try {
      running = await _torrentSvc.resumePersisted();
    } catch (_) {
      running = const [];
    }
    final runningIds = running.toSet();
    var changed = false;
    for (final rec in _records.values.toList()) {
      if (!rec.isTorrent) continue;
      final claimsRunning =
          rec.status == DownloadStatus.downloading ||
          rec.status == DownloadStatus.queued ||
          rec.status == DownloadStatus.resolving;
      if (claimsRunning && !runningIds.contains(rec.id)) {
        _put(rec.copyWith(status: DownloadStatus.paused));
        changed = true;
      } else if (!claimsRunning &&
          rec.status == DownloadStatus.paused &&
          runningIds.contains(rec.id)) {
        _put(rec.copyWith(status: DownloadStatus.downloading));
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Profile context changed: the previous profile's downloads
  /// stop now; the new profile's own interrupted downloads may
  /// resume only if that profile consented.
  Future<void> onProfileContextChanged() async {
    await pauseAllTorrents(reason: 'profile');
    await resumePersistedTorrents();
    // Identitas profil baru saja termuat/berganti: antre tunda scope
    // ini boleh dicek; antre scope lain tetap tidak disentuh.
    await _reregisterMeteredDeferred();
  }

  /// Re-download a failed record from scratch: forget any stale mirror list,
  /// clear the error, and resolve a fresh source. No-op for done/active
  /// downloads and for torrents (those are re-added from the detail screen).
  Future<void> retry(DownloadRecord rec) async {
    if (_parentalBlocksDownload) return;
    final manual = manualRetryRecord(rec);
    if (manual == null) return;
    _candidates.remove(rec.id); // resolve fresh mirrors
    // Retry manual tetap sadar metered (B8): tap retry bukan override
    // metered eksplisit.
    if (_meteredGuard != null) {
      final decision = await _meteredGuard.decide();
      if (decision.blocked) return;
      if (decision.deferred) {
        _put(manual.copyWith(deferredMetered: true));
        notifyListeners();
        await _meteredGuard.defer(
          recordId: rec.id,
          kind: DeferredDownloadKind.video,
        );
        return;
      }
    }
    // Explicit retry tap = manual download just started, so it
    // carries the same just-in-time notification prompt as a
    // manual enqueue (AY11). A smart-origin record was never
    // prompted; without this its progress notification is
    // silently absent. Blocked/deferred above never prompts:
    // nothing is starting now.
    await _requestNotificationPermission();
    await _resolveAndEnqueue(manual);
  }

  Future<void> cancel(DownloadRecord rec) async {
    _candidates.remove(rec.id); // user stopped it — don't auto-advance mirrors
    // Mark canceled FIRST so any in-flight resolve/update sees it and bails
    // (otherwise a resolve finishing after cancel would re-enqueue, leaving the
    // tile stuck "loading" despite saying canceled).
    final current = _records[rec.id] ?? rec;
    _put(
      current.copyWith(
        status: DownloadStatus.canceled,
        progress: 0,
        partialBytes: measuredPartialBytes(current),
      ),
    );
    notifyListeners();
    await _meteredGuard?.forget(rec.id, DeferredDownloadKind.video);
    if (rec.isTorrent) {
      try {
        await _torrentSvc.cancel(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _torrentSvc.cancel', context: 'download'); }
      torrentProgress.remove(rec.id);
      _tasks.remove(rec.id);
      return;
    }
    _mp4Queue.removeTasksWithIds([rec.id]); // drop it if still waiting in line
    try {
      await _fileDownloader.cancelTaskWithId(
        rec.id,
      ); // direct-file task (if enqueued/running)
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.cancelTaskWithId', context: 'download'); }
    if (!isAppleTv) {
      try {
        await (await DownloadService.jobJournal()).remove(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DownloadService.jobJournal', context: 'download'); }
      try {
        DownloadService.instance.invoke('cancel', {
          'id': rec.id,
        }); // HLS job (if any)
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in instance.invoke', context: 'download'); }
    }
    _tasks.remove(rec.id);
  }

  bool _isCanceled(EntityId id) =>
      _records[id]?.status == DownloadStatus.canceled ||
      !_records.containsKey(id); // deleted

  /// Canceled, deleted, or PAUSED: a resolve/enqueue
  /// continuation must not start work for any of them. Pause
  /// during resolving previously enqueued anyway once the
  /// source list arrived (fix2 F2).
  bool _isStopped(EntityId id) =>
      _isCanceled(id) ||
      _records[id]?.status == DownloadStatus.paused;

  /// Cancel (if active) and forget the record + delete the saved file.
  Future<void> delete(DownloadRecord rec) async {
    _candidates.remove(rec.id);
    final current = _records[rec.id];
    if (current != null && current.status != DownloadStatus.canceled) {
      // Stop late callbacks/resolvers before cleanup awaits give them a chance
      // to persist progress or completion over the delete operation.
      _put(current.copyWith(status: DownloadStatus.canceled, progress: 0));
      notifyListeners();
    }
    await _meteredGuard?.forget(rec.id, DeferredDownloadKind.video);
    if (rec.isTorrent) {
      try {
        await _torrentSvc.cancel(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _torrentSvc.cancel', context: 'download'); }
      torrentProgress.remove(rec.id);
    }
    try {
      await _fileDownloader.cancelTaskWithId(rec.id);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.cancelTaskWithId', context: 'download'); }
    if (!isAppleTv) {
      try {
        await (await DownloadService.jobJournal()).remove(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DownloadService.jobJournal', context: 'download'); }
      try {
        DownloadService.instance.invoke('cancel', {
          'id': rec.id,
        }); // stop HLS job
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in instance.invoke', context: 'download'); }
    }
    _tasks.remove(rec.id);
    // Remove any saved subtitle sidecar files too.
    for (final s in rec.subtitles) {
      try {
        final f = File(s.path);
        if (await f.exists()) await f.delete();
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in f.exists', context: 'download'); }
      if (s.publicPath != null) await _deleteMediaFile(s.publicPath);
    }
    // Delete the actual media file on disk. Two cases:
    //  • SAF custom folder → a content:// URI, removed via UriUtils.
    //  • Default download (public Download/Hutatsu) → a plain file path the
    //    app owns. Previously ONLY the content:// case was handled, so default
    //    downloads left the file on disk (the "still in the folder" bug). Delete
    //    it directly; if scoped storage blocks the raw delete, fall back to the
    //    plugin's native (MediaStore-aware) delete. Then drop the empty show dir.
    await _deleteMediaFile(rec.filePath);
    // A re-download that never finished leaves the file it was going to
    // replace pointed at here; it has no other owner, so it goes too.
    if (rec.supersededPath != rec.filePath) {
      await _deleteMediaFile(rec.supersededPath);
    }
    // Honest delete (P0 RB5): survivor keeps record + named failure.
    final survivor = await survivingPlainFile(rec.filePath) ??
        await survivingPlainFile(rec.supersededPath);
    if (survivor != null) {
      final kept = (_records[rec.id] ?? rec).copyWith(
          status: DownloadStatus.failed,
          error: () => 'Storage refused the delete — file still there');
      _put(kept);
      notifyListeners();
      return;
    }
    _records.remove(rec.id);
    await _openBoxOrNull?.delete(rec.id);
    notifyListeners();
  }

  /// Delete every download in [recs] — a whole show group in one go. Cancels
  /// active ones, removes the records + files. Best-effort per item (one
  /// failure never blocks the rest); snapshots first since [delete] mutates the
  /// record map as it goes.
  Future<void> deleteAll(Iterable<DownloadRecord> recs) async {
    for (final r in recs.toList()) {
      try {
        await delete(r);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in delete', context: 'download'); }
    }
    notifyListeners();
  }

  static const MethodChannel _deviceChannel = MethodChannel(
    'com.hutatsu.app/device',
  );

  /// Does a SAF `content://` download still exist? Checked natively via
  /// DocumentFile (Dart can't stat a content:// URI). Returns true on any
  /// uncertainty so a valid download is never wrongly pruned.
  Future<bool> _documentExists(ResourceUri uri) async {
    try {
      final r = await _deviceChannel.invokeMethod<bool>('documentExists', {
        'uri': uri,
      });
      return r ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Byte size of a SAF content:// document (-1 if unknown), via native
  /// DocumentFile — Dart can't stat a content:// URI.
  Future<int> _documentSize(ResourceUri uri) async {
    try {
      final r = await _deviceChannel.invokeMethod<int>('documentSize', {
        'uri': uri,
      });
      return r ?? -1;
    } catch (_) {
      return -1;
    }
  }

  /// Move a finished local file into a user-picked SAF tree (via native
  /// DocumentFile — works without a foreground activity). Returns the new
  /// content:// URI, or null on failure so the caller keeps the local path.
  Future<String?> _moveIntoTree(
    String localPath,
    ResourceUri treeUri,
    String filename, {
    String mimeType = 'video/mp4',
  }) async {
    try {
      return await _deviceChannel.invokeMethod<String>('moveIntoTree', {
        'localPath': localPath,
        'treeUri': treeUri,
        'filename': filename,
        'mimeType': mimeType,
      });
    } catch (_) {
      return null;
    }
  }

  /// Reconcile the list with disk: drop `done` records whose file was removed
  /// OUTSIDE the app (a file manager), so the UI can't show phantom downloads.
  /// Handles BOTH default downloads (plain file path — a cheap `exists` syscall)
  /// and custom-folder SAF downloads (content:// — via native DocumentFile).
  /// Skips in-flight records; emits a single [notifyListeners] if anything went.
  // ponytail: deliberately reads ONLY rec.filePath — never DownloadPrefs, and
  // never moves a file. That is what makes flipping keepPrivate safe for a user
  // with 20 finished public downloads: their records still stat true and
  // survive untouched. Do NOT "improve" this by consulting keepPrivate here to
  // migrate them. Relocating existing files needs per-file copy, progress,
  // failure rollback and record rewriting; it is a separate feature, and the
  // toggle says "applies to new downloads" for exactly this reason.
  Future<void> pruneMissing() async {
    final gone = <String>[];
    // Downloads that finished before the size was recorded on completion. They
    // sat at "0 B" forever and dragged the storage total down with them, so
    // measure them here — this already stats every file, so it costs nothing
    // extra. Collected and applied after the loop rather than written inline,
    // to avoid mutating the map being iterated.
    final measured = <DownloadRecord>[];
    for (final rec in _records.values) {
      if (rec.status != DownloadStatus.done) continue;
      final fp = rec.filePath;
      if (fp == null || fp.isEmpty) continue;
      try {
        if (isUriPath(fp)) {
          if (!await _documentExists(ResourceUri(fp))) gone.add(rec.id);
          continue;
        }
        final f = File(fp);
        if (await f.exists()) {
          if (rec.bytesTotal <= 0) {
            final len = await sizeOf(fp);
            if (len != null) measured.add(rec.copyWith(bytesTotal: len));
          }
          continue; // file present → keep
        }
        // Storage is "available" if ANY ancestor dir still exists (walk up), so
        // a missing file means it was deleted — not that the volume is unmounted.
        var storageOk = false;
        var d = f.parent;
        for (var i = 0; i < 8; i++) {
          if (await d.exists()) {
            storageOk = true;
            break;
          }
          final up = d.parent;
          if (up.path == d.path) break;
          d = up;
        }
        if (storageOk) gone.add(rec.id);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _documentExists', context: 'download'); }
    }
    if (measured.isNotEmpty) {
      for (final rec in measured) {
        _put(rec);
      }
      notifyListeners();
    }
    if (gone.isEmpty) return;
    for (final id in gone) {
      _records.remove(id);
      _candidates.remove(id);
      _tasks.remove(id);
      await _openBoxOrNull?.delete(id);
    }
    notifyListeners();
  }

  // ── Update stream ──────────────────────────────────────────────────────────

  /// Test seam for the stream listener below (the native
  /// FileDownloader.updates stream cannot be driven in tests).
  @visibleForTesting
  Future<void> onUpdateForTest(TaskUpdate update) => _onUpdate(update);

  /// Stream listener: contained (S6 ronde 21). A throw inside
  /// handling — Hive write, _finish's unguarded filePath(), a
  /// mirror retry — used to escape as an unhandled async error;
  /// now it is logged and the record is left for the next
  /// update / reconcile pass. Late updates after dispose are
  /// dropped instead of notifying a disposed notifier.
  Future<void> _onUpdate(TaskUpdate update) async {
    if (_disposed) return;
    try {
      await _onUpdateInner(update);
    } catch (e) {
      ErrorReporting.error(
        '[download] update handling failed for '
        '${update.task.taskId}: $e');
    }
  }

  Future<void> _onUpdateInner(TaskUpdate update) async {
    final id = update.task.taskId;
    final rec = _records[id];
    if (rec == null) return;
    // Ignore late updates for a download the user canceled/deleted, so a
    // trailing progress/running event can't flip it back to "downloading".
    if (rec.status == DownloadStatus.canceled) return;

    if (update is TaskProgressUpdate) {
      if (rec.status == DownloadStatus.paused) return;
      if (update.progress >= 0) {
        _put(
          rec.copyWith(
            status: DownloadStatus.downloading,
            isHls: false,
            progress: update.progress,
            bytesTotal: update.expectedFileSize > 0
                ? update.expectedFileSize
                : null,
          ),
        );
        notifyListeners();
      }
      return;
    }

    if (update is TaskStatusUpdate) {
      switch (update.status) {
        case TaskStatus.enqueued:
          if (rec.status != DownloadStatus.paused) {
            _put(rec.copyWith(status: DownloadStatus.queued));
          }
        case TaskStatus.running:
          if (rec.status != DownloadStatus.paused) {
            _put(rec.copyWith(status: DownloadStatus.downloading));
          }
        case TaskStatus.paused:
          _put(rec.copyWith(status: DownloadStatus.paused));
        case TaskStatus.complete:
          await _finish(rec, update.task as DownloadTask, update.mimeType);
        case TaskStatus.canceled:
          // A paused record stays paused: pause()'s native
          // cancel fallback for an unpausable MP4 task emits
          // this update, and it must not eat the user's
          // resumable pause (fix3 LOW).
          if (rec.status != DownloadStatus.paused) {
            _put(
              rec.copyWith(
                status: DownloadStatus.canceled,
                partialBytes: measuredPartialBytes(rec),
              ),
            );
          }
        case TaskStatus.notFound:
        case TaskStatus.failed:
          ErrorReporting.error(
            '[download] MP4 ${update.status.name} — ${rec.showTitle} · '
            '${rec.episodeTitle} [${rec.quality}]: '
            '${update.exception?.description ?? 'no detail'}');
          if (await _tryNext(rec)) return; // fall through to the next mirror
          _put(
            rec.copyWith(
              status: DownloadStatus.failed,
              error: () => update.exception?.description ?? 'Download failed',
            ),
          );
        case TaskStatus.waitingToRetry:
          if (rec.status != DownloadStatus.paused) {
            _put(rec.copyWith(status: DownloadStatus.downloading));
          }
      }
      notifyListeners();
    }
  }

  Future<void> _finish(
    DownloadRecord rec,
    DownloadTask task,
    String? mimeType,
  ) async {
    String? path;

    if (task is UriDownloadTask) {
      // Custom-folder download: the file streamed straight into the user's
      // picked SAF folder, so it's already published as a content:// URI.
      path = task.fileUri?.toString();
      if (path == null) {
        if (await _tryNext(rec)) return;
        _put(
          rec.copyWith(
            status: DownloadStatus.failed,
            error: () => "Couldn't save to the chosen folder",
          ),
        );
        notifyListeners();
        return;
      }
      // Same content-guard as the default path, but via a native size check
      // (Dart can't stat content://). A tiny file is a stub, NOT a video — e.g.
      // MovieBox streams DASH and hands back a ~95 KB `.mpd` manifest. Bin it and
      // try the next mirror; only reject on a CONFIDENT small size (>0), so an
      // unknown size (-1) never discards a real download.
      final size = await _documentSize(ResourceUri(path));
      if (size > 0 && size < 524288) {
        try {
          await _fileDownloader.uri.deleteFile(Uri.parse(path));
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in Uri.parse', context: 'download'); }
        if (await _tryNext(rec)) return;
        _put(
          rec.copyWith(
            status: DownloadStatus.failed,
            error: () =>
                "This source can't be downloaded (stream-only / DASH) — "
                'try a different server',
          ),
        );
        notifyListeners();
        return;
      }
    } else {
      // Content guard: if the server handed back a web/landing page instead of
      // a video (the 4khdhub HubCloud/gamerxyt case), don't keep it.
      final mt = (mimeType ?? '').toLowerCase();
      final looksHtml = mt.contains('html') || mt.startsWith('text/');
      int size = 0;
      try {
        final f = File(await task.filePath());
        if (await f.exists()) size = await f.length();
        if (looksHtml || (size > 0 && size < 524288)) {
          // <512KB or HTML → not a real video file; bin it and try the next
          // mirror before giving up.
          if (await f.exists()) await f.delete();
          if (await _tryNext(rec)) return;
          _put(
            rec.copyWith(
              status: DownloadStatus.failed,
              error: () =>
                  'That server returned a web page, not a video — '
                  'try a different server',
            ),
          );
          return;
        }
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in task.filePath', context: 'download'); }

      final subDir = publicDownloadsSubDir(_safe(rec.showTitle));
      final dest = videoDestination(
        keepPrivate: _downloadPrefs.keepPrivate,
        locationUri: _downloadPrefs.locationUri,
      );
      if (dest == VideoDestination.detectedVolume) {
        // Detected drive (USB/SSD/SD): move the file onto that volume.
        path = await _moveToVolume(
          await task.filePath(),
          _downloadPrefs.locationUri!,
          subDir,
        );
      } else if (dest == VideoDestination.publicDownloads) {
        try {
          path = await _fileDownloader.moveToSharedStorage(
            task,
            SharedStorage.downloads,
            directory: subDir,
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fileDownloader.moveToSharedStorage', context: 'download'); }
      }
      // privateStorage: the temp already lives in app-documents, so there is
      // nothing to move and `path` stays null. safTree is unreachable here — a
      // content:// location makes _enqueueTaskFor build a UriDownloadTask, and
      // that case returns earlier in this method. Either way the fallback below
      // adopts the private path, which is also the move-failure fallback.
      path ??= await task.filePath();
    }

    _candidates.remove(rec.id); // success — no more fallbacks needed
    await _markDone(rec, path);
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  /// Delete a downloaded media file. Two cases:
  ///  • SAF custom folder → a content:// URI, removed via UriUtils.
  ///  • Default download (public Download/Hutatsu) → a plain file path the
  ///    app owns. Previously ONLY the content:// case was handled, so default
  ///    downloads left the file on disk (the "still in the folder" bug). Delete
  ///    it directly; if scoped storage blocks the raw delete, fall back to the
  ///    plugin's native (MediaStore-aware) delete. Then drop the empty show dir.
  Future<void> _deleteMediaFile(String? fp) async {
    if (fp == null || fp.isEmpty) return;
    try {
      if (isUriPath(fp)) {
        await _fileDownloader.uri.deleteFile(Uri.parse(fp));
      } else {
        final f = File(fp);
        try {
          if (await f.exists()) await f.delete();
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in f.exists', context: 'download'); }
        if (await f.exists()) {
          try {
            await _fileDownloader.uri.deleteFile(f.uri);
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in uri.deleteFile', context: 'download'); }
        }
        try {
          final dir = f.parent;
          if (await dir.exists() && await dir.list().isEmpty) {
            await dir.delete();
          }
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in dir.exists', context: 'download'); }
      }
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in f.exists', context: 'download'); }
  }

  /// Size of a finished download, or null to leave what's already recorded.
  ///
  /// Only the background_downloader path reports a size (via
  /// `expectedFileSize`), so HLS — which is fetched in-app and remuxed — always
  /// finished at 0 and the storage total under-counted every anime source.
  /// A content:// URI can't be stat'd, so those keep whatever they had.
  @visibleForTesting
  static Future<int?> sizeOf(String? path) async {
    if (path == null || path.isEmpty || isUriPath(path)) return null;
    try {
      final f = File(path);
      if (!await f.exists()) return null;
      final len = await f.length();
      return len > 0 ? len : null;
    } catch (_) {
      return null;
    }
  }

  /// Finish a download: record its real size, then clear out the file a
  /// previous download of the same episode left behind.
  ///
  /// The record id is source+show+episode with no quality or mirror in it, so
  /// re-downloading an episode at another quality overwrites the record and
  /// used to strand the old file — invisible to the app and a few hundred MB
  /// each. Deleted only once the replacement is safely on disk, so a failed
  /// re-download doesn't cost the copy that already worked.
  Future<void> _markDone(DownloadRecord rec, String? path) async {
    var latest = _records[rec.id];
    if (latest == null || latest.status == DownloadStatus.canceled) {
      await _deleteMediaFile(path);
      return;
    }
    final bytesTotal = latest.bytesTotal > 0 ? null : await sizeOf(path);
    latest = _records[rec.id];
    if (latest == null || latest.status == DownloadStatus.canceled) {
      await _deleteMediaFile(path);
      return;
    }
    final done = latest.copyWith(
      status: DownloadStatus.done,
      progress: 1,
      filePath: () => path,
      bytesTotal: bytesTotal,
      supersededPath: () => null,
    );
    _put(done);
    await _publishExternalSubtitles(done);
    final superseded = rec.supersededPath;
    if (superseded != null && superseded.isNotEmpty && superseded != path) {
      await _deleteMediaFile(superseded);
    }
  }

  void _put(DownloadRecord rec) {
    _records[rec.id] = rec;
    _openBoxOrNull?.put(rec.id, rec.toMap());
  }

  /// Deterministic record id. Includes the SHOW id because providers like
  /// AllAnime reuse episode ids ('sub:1', 'sub:2', …) across every show — so
  /// without the show id, episode 1 of one anime collides with episode 1 of
  /// another and the second download gets skipped.
  String _idFor(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      _safe('${sourceId}_${showId}_$episodeId');

  static String _safe(String s) =>
      s.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  /// File extension (incl. dot) from a url path, defaulting to .mp4.
  static String _ext(WebUrl url) {
    final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
    for (final e in const ['.mp4', '.mkv', '.webm', '.mov', '.m4v']) {
      if (path.endsWith(e)) return e;
    }
    return '.mp4';
  }

  /// Subtitle file extension (incl. dot) from the url, then the declared
  /// [format], defaulting to .vtt.
  static String _subExt(WebUrl url, String? format) {
    final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
    for (final e in const ['.vtt', '.srt', '.ass', '.ssa', '.sub']) {
      if (path.endsWith(e)) return e;
    }
    final f = (format ?? '').toLowerCase();
    if (f.contains('srt')) return '.srt';
    if (f.contains('ass')) return '.ass';
    if (f.contains('ssa')) return '.ssa';
    return '.vtt';
  }

  /// HLS sources route through the in-app segment downloader; everything else
  /// through background_downloader.
  static bool _isHls(VideoSource s) {
    if (s.container == SourceContainer.hls) return true;
    return (Uri.tryParse(s.url)?.path ?? s.url).toLowerCase().endsWith('.m3u8');
  }

  /// A DASH manifest — a few KB of XML listing where the video lives, not the
  /// video. There is no DASH segment downloader here (HLS has one), so these
  /// can never produce a file.
  ///
  /// Worth spotting BEFORE downloading: without this the manifest is fetched
  /// as if it were the episode, and only the "under 512KB isn't a video" guard
  /// catches it — after a request, a write and a delete, per server, on a
  /// source where every server is DASH.
  static bool isDash(VideoSource s) =>
      (Uri.tryParse(s.url)?.path ?? s.url).toLowerCase().endsWith('.mpd');

  /// Torrent (magnet/.torrent) sources route through the native torrent
  /// download engine — a distinct branch that never touches the HTTP/HLS paths.
  @visibleForTesting
  static bool isTorrentSource(VideoSource s) =>
      s.container == SourceContainer.torrent;

  Future<void> _startTorrentDownload(
    DownloadRecord rec,
    VideoSource source,
  ) async {
    _put(
      rec.copyWith(
        isTorrent: true,
        isHls: false,
        status: DownloadStatus.downloading,
      ),
    );
    notifyListeners();
    try {
      // Torrent save-to-folder is SAF-only; a detected-drive (plain path) choice
      // isn't wired through the native torrent side yet, so fall back to default.
      final loc = _downloadPrefs.locationUri;
      await _torrentSvc.enqueue(
        rec.id,
        ResourceUri(source.url),
        saveTreeUri: TreeUri.fromNullable(loc != null && isUriPath(loc) ? loc : null),
        allowMobileData: DataSaverPrefs.effectiveAllowMobileData(
          TorrentPrefs().allowMobileData,
        ),
        fileIndex: source.torrentFileIndex,
        episode:
            source.torrentEpisode ??
            (rec.episodeNumber != null && rec.episodeNumber! > 0
                ? rec.episodeNumber!.round()
                : null),
      );
    } catch (e) {
      if (_isCanceled(rec.id)) return;
      final wifi = e is PlatformException && e.code == 'wifi_only';
      final consent = e is TorrentPrivacyConsentRequired;
      ErrorReporting.error(
        'torrent download start failed (${rec.showTitle}): $e');
      _put(
        rec.copyWith(
          status: DownloadStatus.failed,
          error: () => consent
              ? 'Peer-to-peer is off for this profile. Review the '
                    'privacy warning in Settings › Torrents first.'
              : wifi
              ? 'Torrents are set to Wi-Fi only (Settings › Torrents).'
              : 'Torrent download failed to start.',
        ),
      );
      notifyListeners();
    }
  }

  static int _height(VideoSource s) {
    final m = RegExp(r'(\d{3,4})').firstMatch(s.quality ?? '');
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  /// All sources (HLS + direct, both downloadable now) ordered for the requested
  /// quality. 'best' = highest first; otherwise by CLOSENESS to the requested
  /// height (so 360p gets the smallest file) — ties go to the higher quality.
  /// The full ordered list doubles as the try-next fallback.
  /// Test seam: the ranking rule itself (equal heights keep provider
  /// order) is otherwise only reachable through a live download.
  @visibleForTesting
  static List<VideoSource> rankedSourcesForTest(
    List<VideoSource> sources,
    String quality, {
    String category = '',
  }) => _ranked(sources, quality, category: category);

  static List<VideoSource> _ranked(
    List<VideoSource> sources,
    String quality, {
    required String category,
  }) {
    // Drop what cannot become a file at all, rather than finding out by
    // downloading it.
    final byCategory = sourcesForDownloadCategory(sources, category);
    final list = List<VideoSource>.from(byCategory.where((s) => !isDash(s)));
    if (list.isEmpty) return const [];
    // Equal heights keep provider order: that order is the provider's
    // own mirror preference (the rule sortByQuality already follows),
    // and the head of this list is what gets downloaded first.
    if (quality == 'best') {
      return stableSorted(list, (a, b) => _height(b).compareTo(_height(a)));
    }
    final want = int.tryParse(
      RegExp(r'(\d{3,4})').firstMatch(quality)?.group(1) ?? '',
    );
    if (want == null) {
      return stableSorted(list, (a, b) => _height(b).compareTo(_height(a)));
    }
    return stableSorted(list, (a, b) {
      final da = (_height(a) - want).abs();
      final db = (_height(b) - want).abs();
      if (da != db) return da.compareTo(db); // closest to requested first
      return _height(b).compareTo(_height(a)); // tie → higher quality
    });
  }
}

/// Whitelist adapter over the `downloads` box: only the
/// Map/dynamic/Object?/Object spellings reach here (see
/// [DownloadManager._openBoxOrNull]).
class _DownloadsBox {
  _DownloadsBox(this._box);

  final Box<dynamic> _box;

  Iterable<Map> get values =>
      _box.values.whereType<Map>().where((raw) => raw['id'] is String);

  Future<void> put(Object key, Map value) => _box.put(key, value);

  Future<void> delete(Object key) => _box.delete(key);
}
