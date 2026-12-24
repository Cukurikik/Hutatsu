import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:path_provider/path_provider.dart';

import '../app_config.dart';
import '../platform/apple_tv.dart';
import 'download_prefs.dart';
import 'hls_download_journal.dart';
import 'hls_downloader.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Foreground-service host for HLS downloads so they continue with the app
/// backgrounded, screen off, or swiped away (Android). The UI isolate resolves
/// the m3u8 + headers and hands a job here; this isolate fetches/decrypts/
/// concatenates the segments, moves the file to public Downloads, and reports
/// progress back via [FlutterBackgroundService]. Completions are also written as
/// small result files so the UI can reconcile work finished while it was killed.
class DownloadService {
  static final FlutterBackgroundService _service = FlutterBackgroundService();
  static FlutterBackgroundService get instance => _service;

  static const ChannelId channelId = ChannelId('hutatsu_downloads');

  /// App-private folder (results/journal) under application documents.
  /// Legacy name persisted across isolates/updates (class C); public
  /// Downloads writes use [kDownloadsFolder] instead.
  static const String sharedDir = 'Hutatsu';
  static const String resultsDirName = '.results';

  /// Configure the service once at app start (does not start it).
  ///
  /// No-op on Apple TV / any platform without a registered background-service
  /// plugin — tvOS has none, and [FlutterBackgroundServicePlatform.instance]
  /// throws a string if nothing registered.
  static Future<void> initialize() async {
    if (isAppleTv) return;
    try {
      await _service.configure(
        androidConfiguration: AndroidConfiguration(
          onStart: downloadServiceOnStart,
          autoStart: false,
          isForegroundMode: true,
          autoStartOnBoot: false,
          // Leave notificationChannelId null so the plugin creates + uses its own
          // default channel (it only auto-creates one when this is null).
          initialNotificationTitle: 'Hutatsu',
          initialNotificationContent: 'Preparing downloads…',
          foregroundServiceTypes: [AndroidForegroundType.dataSync],
        ),
        iosConfiguration: IosConfiguration(
          autoStart: false,
          onForeground: downloadServiceOnStart,
          // NO onBackground callback, deliberately: the plugin's
          // legacy background-fetch/BGAppRefreshTask handler
          // (identifier dev.flutter.background.refresh, not in
          // Info.plist's permitted list) must stay inert now
          // that ronde 74 declares the fetch background mode for
          // Hutatsu's own BGTaskScheduler tasks. With no callback
          // handle stored, the plugin's performFetch answers
          // noData and its refresh task is never delivered —
          // background work happens only through the gated
          // BGTaskScheduler path, never ungated through the
          // plugin. HLS resumes through the journal inside
          // BGProcessingTask windows / foreground launches.
          onBackground: null,
        ),
      );
    } catch (_) {
      // Unsupported platform (tvOS, desktop, tests) — downloads stay UI-bound.
    }
  }

  /// Directory where the background isolate drops completion markers.
  static Future<Directory> resultsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/$sharedDir/$resultsDirName');
  }

  /// Private job journal shared by the UI isolate and the background service.
  static Future<HlsDownloadJournal> jobJournal() async {
    final docs = await getApplicationDocumentsDirectory();
    return HlsDownloadJournal(Directory('${docs.path}/$sharedDir/.jobs'));
  }
}


/// Optional HLS job fields with their existing defaults,
/// read once for [downloadServiceOnStart]'s runJob.
/// Per-field fail-closed (siklus194): one mistyped legacy
/// optional field in the persisted journal must not throw
/// into runJob's catch and fail/delete a job that could
/// run on the existing defaults, mirroring the journal
/// savedAt guard (siklus190). Valid values pass through
/// exactly; non-String header entries are dropped while
/// valid entries are kept.
({String quality, String label, String showTitle, String sharedSubDir, int? connections, String? customUri, Map<String, String> headers})
    hlsJobOptionalFields(Map<String, dynamic> job) {
  String? strField(String key) =>
      job[key] is String ? job[key] as String : null;
  final rawHeaders = job['headers'];
  return (
    quality: strField('quality') ?? 'best',
    label: strField('label') ?? 'Episode',
    showTitle: strField('showTitle') ?? '',
    sharedSubDir: normalizePublicDownloadsSubDir(strField('sharedSubDir')),
    connections: job['connections'] is int ? job['connections'] as int : null,
    customUri: strField('customUri'),
    headers: rawHeaders is Map
        ? {
            for (final e in rawHeaders.entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
          }
        : <String, String>{},
  );
}

/// Id from a download/cancel listener payload, or null
/// when absent. Fail-closed (siklus195): a mistyped
/// legacy id crossing the isolate channel must read as
/// the existing absent-id path, mirroring the pause/
/// sync/setParallel listeners in this file, instead of
/// throwing inside the async listen callback before
/// queueJob (which already guards id type) or the
/// cancel journal cleanup can run. Valid ids pass
/// through exactly.
String? downloadListenerId(Map<String, dynamic>? data) =>
    data?['id'] is String ? data!['id'] as String : null;

/// Background-isolate entry point. Must be top-level + vm:entry-point.
@pragma('vm:entry-point')
void downloadServiceOnStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  final dio = NetworkClientProfile.episodeDownload.create();
  final hls = HlsDownloader(dio);
  final queue = <Map<String, dynamic>>[];
  final canceled = <String>{};

  /// Jobs paused live in this isolate (fix2 F2): fetching
  /// stops, the journal entry survives. WHO paused is the
  /// journal job's `pauseKind` marker (fix3 HIGH2): a user
  /// pause must never auto-resume, a background-window pause
  /// resumes on the next gated restore — this set alone
  /// conflated them across isolate restarts.
  final paused = <String>{};
  final queuedIds = <String>{};
  final runningIds = <String>{};
  final journalFuture = DownloadService.jobJournal();
  // How many episodes download at once (from the user's setting; last job wins).
  var parallelLimit = 3;
  // Live worker count — [pump] tops it back up to [parallelLimit] as jobs arrive.
  var running = 0;

  Future<void> setNotif(String title, String content) async {
    if (service is AndroidServiceInstance) {
      await service.setForegroundNotificationInfo(title: title, content: content);
    }
  }

  // Download ONE HLS job end-to-end. Fully self-contained (its own output
  // sink + local state in [HlsDownloader]), so multiple runJob() calls are
  // safe to run concurrently.
  Future<void> runJob(Map<String, dynamic> job) async {
    final id = job['id'] as String;
    queuedIds.remove(id);
    runningIds.add(id);
    HlsDownloadJournal? journal;
    try {
      journal = await journalFuture;
      if (canceled.remove(id)) {
        await journal.remove(EntityId(id));
        return;
      }
      if (paused.contains(id)) {
        service.invoke('paused', {'id': id});
        return;
      }

      final url = job['url'] as String;
      final outputPath = job['outputPath'] as String;
      final optional = hlsJobOptionalFields(job);
      final headers = optional.headers;
      final quality = optional.quality;
      final label = optional.label;
      final showTitle = optional.showTitle;
      final sharedSubDir = optional.sharedSubDir;
      final connections = optional.connections;

      await setNotif('Downloading $showTitle', '$label · 0%');
      service.invoke('progress', {'id': id, 'progress': 0.0});

      var lastPct = -1;
      final failReason = await hls.download(
        url: WebUrl(url),
        headers: headers,
        outputPath: outputPath,
        preferredQuality: quality,
        connections: connections,
        onProgress: (p) {
          service.invoke('progress', {'id': id, 'progress': p});
          final pct = (p * 100).floor();
          if (pct != lastPct) {
            lastPct = pct;
            setNotif('Downloading $showTitle', '$label · $pct%');
          }
        },
        canceled: () => canceled.contains(id) || paused.contains(id),
      );

      if (paused.contains(id) && !canceled.contains(id)) {
        // Paused mid-fetch: keep the journal entry, write no
        // result marker (nothing finished or failed), and tell
        // the UI isolate the record parks as paused.
        service.invoke('paused', {'id': id});
        return;
      }
      if (canceled.remove(id)) {
        await _writeResult(EntityId(id), status: 'canceled');
        await journal.remove(EntityId(id));
        service.invoke('failed', {'id': id, 'canceled': true});
        return;
      }
      if (failReason != null) {
        await _writeResult(EntityId(id), status: 'failed', error: failReason);
        await journal.remove(EntityId(id));
        service.invoke('failed', {'id': id, 'error': failReason});
        return;
      }

      // Hand the local temp back to the main isolate to FINALIZE: remux the
      // concatenated TS into a real MP4 (Android MediaMuxer) and move it into
      // shared storage / the user's SAF tree. Neither MediaMuxer nor the SAF/
      // MediaStore move is reachable from this background isolate.
      final customUri = optional.customUri;
      await _writeResult(
        EntityId(id),
        status: 'done',
        filePath: outputPath,
        needsFinalize: true,
        customUri: ResourceUri.fromNullable(customUri),
        sharedSubDir: sharedSubDir,
      );
      await journal.remove(EntityId(id));
      service.invoke('done', {
        'id': id,
        'filePath': outputPath,
        'needsFinalize': true,
        'customUri': customUri,
        'sharedSubDir': sharedSubDir,
      });
    } catch (_) {
      if (paused.contains(id) && !canceled.contains(id)) {
        service.invoke('paused', {'id': id});
      } else if (canceled.remove(id)) {
        await _writeResult(EntityId(id), status: 'canceled');
        await journal?.remove(EntityId(id));
        service.invoke('failed', {'id': id, 'canceled': true});
      } else {
        await _writeResult(
          EntityId(id),
          status: 'failed',
          error: 'Background download stopped',
        );
        await journal?.remove(EntityId(id));
        service.invoke('failed', {
          'id': id,
          'error': 'Background download stopped',
        });
      }
    } finally {
      runningIds.remove(id);
    }
  }

  // One worker: drains queued jobs until the queue is empty, then retires.
  // removeAt(0) is synchronous, so the single-threaded isolate never hands the
  // same job to two workers.
  Future<void> workerLoop() async {
    while (queue.isNotEmpty) {
      await runJob(queue.removeAt(0));
    }
    running--;
    if (running == 0) {
      if (service is AndroidServiceInstance) {
        await service.setAsBackgroundService();
      }
      if (running == 0 && queue.isEmpty) await service.stopSelf();
    }
  }

  // Spawn workers until [parallelLimit] are live (or the queue empties). Called
  // on EVERY new job, so episodes queued one-by-one still fill all the parallel
  // slots — not just the first worker.
  void pump() {
    final limit = parallelLimit.clamp(1, DownloadPrefs.parallelMax);
    while (running < limit && queue.isNotEmpty) {
      if (running == 0 && service is AndroidServiceInstance) {
        service.setAsForegroundService();
      }
      running++;
      workerLoop();
    }
  }

  Future<void> queueJob(
    Map<String, dynamic> job, {
    required bool persist,
  }) async {
    final id = job['id'];
    if (id is! String ||
        id.isEmpty ||
        canceled.contains(id) ||
        paused.contains(id) ||
        queuedIds.contains(id) ||
        runningIds.contains(id)) {
      return;
    }
    queuedIds.add(id);
    try {
      final journal = await journalFuture;
      if (persist) await journal.save(job);
      if (canceled.contains(id)) {
        queuedIds.remove(id);
        await journal.remove(EntityId(id));
        return;
      }
      if (paused.contains(id)) {
        queuedIds.remove(id);
        return; // journal entry stays for the next resume
      }
      queue.add(job);
      pump();
    } catch (_) {
      queuedIds.remove(id);
      try {
        await (await journalFuture).remove(EntityId(id));
      } catch (_) {}
      await _writeResult(
        EntityId(id),
        status: 'failed',
        error: 'Could not queue download',
      );
      service.invoke('failed', {'id': id, 'error': 'Could not queue download'});
    }
  }

  Future<void> restorePendingJobs() async {
    try {
      final journal = await journalFuture;
      // Background windows restrict the journal to the active
      // profile (marker written by DownloadManager); foreground
      // recovery clears it and restores everything as before.
      final allowed = await journal.allowedProfile();
      for (final job in await journal.pending()) {
        if (!hlsJobAllowedForProfile(job, allowed)) continue;
        final id = job['id'] as String?;
        if (id == null) continue;
        if (hlsJobUserPaused(job)) {
          // The user's pause survives isolate restarts via
          // the marker: hold it in the live set too, so a
          // later sync in this isolate cannot revive it.
          paused.add(id);
          continue;
        }
        if (hlsJobBackgroundPaused(job)) {
          // Resume even while this isolate stayed alive with
          // the id in its paused set (fix3 HIGH2); the marker
          // is consumed so a kill mid-run reads as an
          // ordinary interrupted job next recovery.
          paused.remove(id);
          await journal.markPaused(EntityId(id), null);
          job.remove('pauseKind');
        }
        await queueJob(job, persist: false);
      }
    } catch (_) {}
  }

  service.on('download').listen((data) async {
    if (data == null) return;
    final id = downloadListenerId(data);
    if (id != null) {
      canceled.remove(id);
      paused.remove(id);
    }
    final p = data['parallel'];
    if (p is int) parallelLimit = p;
    // A background window's profile restriction binds direct
    // enqueues too, not only journal restore: another
    // profile's smart job handed here mid-window is journaled
    // and held, never run (fix2 F3). Manual (profileId null)
    // and the window's own profile pass as before.
    try {
      final journal = await journalFuture;
      final allowed = await journal.allowedProfile();
      if (!hlsJobAllowedForProfile(data, allowed)) {
        await journal.save(data);
        return;
      }
    } catch (_) {
      return; // restriction unprovable: fail closed
    }
    await queueJob(data, persist: true);
  });
  service.on('pause').listen((data) {
    final ids = data?['ids'];
    if (ids is! List) return;
    for (final raw in ids) {
      if (raw is! String) continue;
      paused.add(raw);
      queuedIds.remove(raw);
      queue.removeWhere((job) => job['id'] == raw);
      service.invoke('paused', {'id': raw});
    }
  });
  service.on('sync').listen((data) {
    // Background-paused ids the manager proved resumable in
    // this window/foreground: lift the live stop before the
    // restore reads the journal (marker check there is the
    // second lock).
    final resumeIds = data?['resumeIds'];
    if (resumeIds is List) {
      for (final raw in resumeIds) {
        if (raw is String) paused.remove(raw);
      }
    }
    unawaited(restorePendingJobs());
  });
  // Live setting change: raising the limit mid-batch starts queued episodes
  // right away (pump spawns the extra workers). Lowering it just stops NEW
  // workers spawning — running downloads are never interrupted.
  service.on('setParallel').listen((data) {
    final n = data?['n'];
    if (n is int) {
      parallelLimit = n;
      pump();
    }
  });
  service.on('cancel').listen((data) async {
    final id = downloadListenerId(data);
    if (id != null) {
      canceled.add(id);
      paused.remove(id);
      queuedIds.remove(id);
      queue.removeWhere((job) => job['id'] == id);
      try {
        await (await journalFuture).remove(EntityId(id));
      } catch (_) {}
    }
  });
  service.on('stop').listen((_) => service.stopSelf());

  await restorePendingJobs();
}

/// Persist a completion marker the UI reconciles on next launch (covers
/// downloads that finished while the app was killed).
Future<void> _writeResult(
  EntityId id, {
  required String status,
  String? filePath,
  String? error,
  bool needsFinalize = false,
  ResourceUri? customUri,
  String? sharedSubDir,
}) async {
  try {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}/${DownloadService.sharedDir}/${DownloadService.resultsDirName}',
    );
    await dir.create(recursive: true);
    final f = File('${dir.path}/$id.json');
    await f.writeAsString(
      jsonEncode({
        'id': id,
        'status': status,
        'filePath': filePath,
        'error': error,
        'needsFinalize': needsFinalize,
        'customUri': customUri,
        'sharedSubDir': sharedSubDir,
      }),
    );
  } catch (_) {}
}
