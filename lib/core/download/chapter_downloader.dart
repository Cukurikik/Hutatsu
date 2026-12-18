import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart';

import '../di/injector.dart';
import '../mode/content_mode.dart';
import '../models/episode.dart';
import '../models/page_content.dart';
import '../repository/source_repository.dart';
import 'chapter_download.dart';
import 'chapter_download_store.dart';
import 'download_prefs.dart';
import 'smart_download.dart' show DownloadOrigin;
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Fetches manga pages / novel text for offline reading.
///
/// Foreground only — this runs while the app is open and dies with it. A
/// chapter is small enough (seconds, not the tens of minutes a video takes)
/// that the foreground service the video downloader needs would be pure
/// overhead here.
///
/// A chapter caught mid-flight by a kill comes back as `failed` (see
/// [ChapterDownload.fromJson]) with its partial pages intact. [resumeInterrupted]
/// re-queues those on the next launch, and the fetch skips whatever's already
/// in the staging folder, so it picks up where it stopped rather than starting
/// over.
class ChapterDownloader extends ChangeNotifier {
  ChapterDownloader(this._repo, this._store, {Dio? dio})
    : _dio =
          dio ??
          NetworkClientProfile.chapterDownload.create();

  final SourceRepository _repo;
  final ChapterDownloadStore _store;
  final Dio _dio;

  /// How many page images of ONE chapter are fetched at a time — the
  /// "Connections per download" setting, which is the same idea as the segment
  /// connections a video download uses.
  ///
  /// Read through the locator rather than the constructor so tests that don't
  /// register prefs still get the default. Chapters stay strictly one at a
  /// time whatever "Parallel downloads" says: several chapters at once
  /// multiplies the per-host request rate and is what gets a source to start
  /// answering 403.
  int get _pageConcurrency => sl.isRegistered<DownloadPrefs>()
      ? sl<DownloadPrefs>().connectionsPerDownload
      : 4;

  /// Chapters download one after another. Racing several would multiply the
  /// per-host request rate by the queue length and get us 429'd.
  final List<String> _queue = [];
  final Map<String, ChapterDownload> _live = {};
  final Set<String> _cancelled = {};

  /// Chapters paused by a closing background window (fix2
  /// F2): fetching stops between pages/images, but the record
  /// and part files SURVIVE as interrupted (failed, no error)
  /// for the next window / foreground resume — unlike
  /// [_cancelled], which deletes both.
  final Set<String> _paused = {};

  /// Ids already taken out of [_live] while their parked/failed
  /// record is still being measured/persisted (queued pause,
  /// paused unwind, failure persist). [cancelAll] only sees
  /// [_live] keys, so without this a cancel-all landing in that
  /// async window was silently dropped and the record parked
  /// anyway. Owners are counted: a fresh re-enqueue can reach
  /// its own park/failure window while the previous attempt's
  /// park of the same id is still measuring, and the first
  /// owner finishing must not unmark the second. A cancel-all
  /// in between marks the id in [_cancelled] and the owner's
  /// checks discard record + part instead of parking.
  final Map<String, int> _parking = {};

  void _markParking(String id) =>
      _parking[id] = (_parking[id] ?? 0) + 1;

  void _unmarkParking(String id) {
    final left = (_parking[id] ?? 1) - 1;
    if (left <= 0) {
      _parking.remove(id);
    } else {
      _parking[id] = left;
    }
  }
  bool _running = false;

  bool _stopped(String id) =>
      _cancelled.contains(id) || _paused.contains(id);

  int _lastWriteMs = 0;

  /// Queued + downloading chapters with live progress, keyed by id. Records
  /// that have finished (or failed) leave here and live in the store.
  Map<String, ChapterDownload> get inFlight => Map.unmodifiable(_live);

  ChapterDownload? progressOf(EntityId id) => _live[id];

  bool isBusy(EntityId id) => _live.containsKey(id);

  /// Re-queue everything a kill interrupted. Called once at startup.
  ///
  /// `error == null` is what separates the two kinds of failure: a chapter that
  /// failed for a real reason (dead source, 404) always carries a message, and
  /// retrying those on every launch would be a loop the user can't get out of.
  /// A killed one never got to write an error.
  ///
  /// Deliberately not restricted to chapters with pages already on disk. Most
  /// of an interrupted batch never started — queue a few hundred, swipe the app
  /// away, and only the one that was running would have a staging folder. The
  /// rest would sit as dead rows the user has to clear by hand.
  /// [smartProfileId] is set only by the gated iOS
  /// BGProcessingTask window: that profile's interrupted smart
  /// chapters resume inside the window that already passed
  /// the opt-in/Wi-Fi/battery gates. Every other caller leaves
  /// smart chapters to the planner.
  Future<void> resumeInterrupted({ProfileId? smartProfileId}) async {
    var pages = 0;
    for (final rec in _store.all()) {
      if (rec.status != ChapterDownloadStatus.failed) continue;
      if (rec.error != null) continue; // failed loudly, not killed
      // Smart chapters are NOT resumed here: this path knows nothing
      // about the opt-in, the owning profile, or the Wi-Fi gate. The
      // smart planner re-queues them under those rules on its next
      // cycle; resuming unconditionally would bypass all three.
      if (rec.origin == DownloadOrigin.smart &&
          rec.profileId != smartProfileId) {
        continue;
      }
      if (_live.containsKey(rec.id)) continue;
      _cancelled.remove(rec.id);
      _paused.remove(rec.id);
      _live[rec.id] = rec.copyWith(status: ChapterDownloadStatus.queued);
      _queue.add(rec.id);
      if (rec.pagesDone > 0) pages++;
    }
    if (_queue.isEmpty) return;
    ErrorReporting.info(
      '[chapters] resuming ${_queue.length} interrupted '
      '($pages part-downloaded)',
    );
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> enqueue({
    required Episode chapter,
    required SourceId sourceId,
    required ShowId showId,
    required String showTitle,
    ImageUrl? cover,
    required ContentMode mode,
    DownloadOrigin origin = DownloadOrigin.manual,
    ProfileId? profileId,
  }) => enqueueMany(
    chapters: [chapter],
    sourceId: sourceId,
    showId: showId,
    showTitle: showTitle,
    cover: cover,
    mode: mode,
    origin: origin,
    profileId: profileId,
  );

  /// Queue a run of chapters as one unit.
  ///
  /// The whole batch is one box write and one notify. Looping [enqueue] over a
  /// long series did both per chapter, so queueing a few thousand froze the UI
  /// before a single page had been fetched.
  Future<void> enqueueMany({
    required List<Episode> chapters,
    required SourceId sourceId,
    required ShowId showId,
    required String showTitle,
    ImageUrl? cover,
    required ContentMode mode,
    DownloadOrigin origin = DownloadOrigin.manual,
    ProfileId? profileId,
  }) async {
    // Timestamps step by one so a batch keeps its list order. Stamping them
    // all `now` would leave the sort with nothing to separate them, and the
    // downloads screen reads this back as reading order.
    final base = DateTime.now().millisecondsSinceEpoch;
    final fresh = <ChapterDownload>[];

    for (var i = 0; i < chapters.length; i++) {
      final chapter = chapters[i];
      final id = ChapterDownload.idFor(sourceId, ChapterUrl(chapter.url));
      if (_live.containsKey(id)) continue;
      if (_store.isDownloaded(sourceId, ChapterUrl(chapter.url))) continue;
      _cancelled.remove(id);
      _paused.remove(id);
      // A smart retry keeps its bookkeeping and the user's pin; a manual
      // re-download becomes manual and can never be auto-evicted.
      final existing = _store.get(EntityId(id));
      // Last gate against hijack, mirroring the video engine: a smart
      // enqueue never overwrites a manual record or another profile's
      // smart record.
      if (origin == DownloadOrigin.smart &&
          existing != null &&
          (existing.origin == DownloadOrigin.manual ||
              existing.profileId != profileId)) {
        continue;
      }
      final carrySmart = existing != null &&
          existing.origin == DownloadOrigin.smart &&
          origin == DownloadOrigin.smart;

      final rec = ChapterDownload(
        id: EntityId(id),
        sourceId: sourceId,
        showId: showId,
        showTitle: showTitle,
        cover: cover,
        thumbnail: chapter.thumbnail,
        chapterId: ChapterId(chapter.id),
        chapterUrl: ChapterUrl(chapter.url),
        chapterTitle: chapter.title,
        mode: mode,
        number: chapter.number,
        status: ChapterDownloadStatus.queued,
        createdAt: base + i,
        origin: origin,
        profileId: origin == DownloadOrigin.smart ? profileId : null,
        pinned: existing?.pinned ?? false,
        smartAttempts: carrySmart ? existing.smartAttempts : 0,
        nextRetryAtMs: carrySmart ? existing.nextRetryAtMs : null,
        finishedObservedAtMs:
            carrySmart ? existing.finishedObservedAtMs : null,
      );
      _live[id] = rec;
      _queue.add(id);
      fresh.add(rec);
    }

    if (fresh.isEmpty) return;
    await _store.putAll(fresh);
    notifyListeners();
    unawaited(_pump());
  }

  /// Stops a download and throws away whatever it had — both the record and
  /// the files. A running chapter notices between pages; the mop-up happens
  /// when its loop unwinds.
  Future<void> cancel(EntityId id) async {
    _cancelled.add(id);
    _paused.remove(id);
    _queue.remove(id);
    final wasQueued = _live.remove(id)?.status == ChapterDownloadStatus.queued;
    notifyListeners();
    // A downloading chapter cleans up its own part folder on the way out —
    // doing it here would race the workers still writing into it.
    if (wasQueued) await _store.remove(id);
  }

  /// Stop everything: the running chapter and the whole queue behind it.
  ///
  /// Queueing hundreds of chapters is one tap, so unqueueing them has to be
  /// one tap too — cancelling them one at a time isn't a real option at that
  /// size.
  Future<void> cancelAll() async {
    final queued = _live.values
        .where((c) => c.status == ChapterDownloadStatus.queued)
        .map((c) => c.id)
        .toList();
    _cancelled.addAll(_live.keys);
    // Chapters mid-park are out of _live but not done: mark them
    // too, their owner discards instead of parking (see _parking).
    _cancelled.addAll(_parking.keys);
    _queue.clear();
    _live.clear();
    notifyListeners();
    // The running chapter clears its own part folder as its loop unwinds;
    // doing it here would race the workers still writing into it.
    for (final id in queued) {
      await _store.remove(id);
    }
  }

  /// Pause every in-flight chapter belonging to [profileId]
  /// (manual chapters are device-wide) because the background
  /// window's gates closed (fix2 F2 — previously the pause
  /// only touched video records and chapters kept fetching on
  /// cellular / under Kids / incognito). Queued chapters park
  /// immediately; the running one stops between pages/images
  /// and parks itself. Parked = failed with NO error and part
  /// files intact: the interrupted shape [resumeInterrupted]
  /// and the smart planner already resume, without consuming
  /// a smart retry attempt.
  Future<void> pauseForProfile(ProfileId profileId) async {
    var changed = false;
    for (final rec in _live.values.toList()) {
      if (rec.profileId != null && rec.profileId != profileId) continue;
      // The snapshot can go stale while an earlier queued entry
      // is being measured: this entry may have been cancelled
      // and freshly re-enqueued (a new live object, queued again
      // or already running with a newer createdAt), or finished
      // and left _live. Acting on the stale snapshot would
      // remove/park the FRESH download, so skip it — it was
      // enqueued after this pause began and owns itself. A
      // progress emit also swaps the live object, but keeps
      // createdAt and downloading status: that is the same
      // download and must still pause.
      final current = _live[rec.id];
      if (current == null) continue;
      if (!identical(current, rec) &&
          (current.status == ChapterDownloadStatus.queued ||
              current.createdAt != rec.createdAt)) {
        continue;
      }
      _paused.add(rec.id);
      changed = true;
      if (identical(current, rec) &&
          rec.status == ChapterDownloadStatus.queued) {
        _queue.remove(rec.id);
        _markParking(rec.id);
        _live.remove(rec.id);
        _paused.remove(rec.id);
        try {
          // A queued retry can still have an old .part from a
          // previous attempt; measure it before parking, or the
          // failed record carries the queued snapshot's bytes 0
          // and reads as unknown-size to the smart budget gate.
          Directory? partDir;
          try {
            final dir = await _store.dirFor(rec);
            partDir =
                Directory('${dir.path}${ChapterDownloadStore.partSuffix}');
          } catch (_) {
            // Staging root unresolvable: park with the snapshot
            // bytes rather than losing the record entirely.
          }
          final partialBytes = await _measureDir(partDir);
          if (_cancelled.remove(rec.id)) {
            // User cancelled while measuring: cancel() saw no
            // live queued record to remove, so discard here
            // instead of resurrecting a failed record for
            // resume/retry.
            if (partDir != null) {
              await ChapterDownloadStore.deleteDir(partDir);
            }
            await _store.remove(rec.id);
            continue;
          }
          // Re-enqueued while measuring: the new live record
          // owns the store row now; parking over it would
          // clobber it.
          if (_live.containsKey(rec.id)) continue;
          await _putParked(
            rec.copyWith(
              status: ChapterDownloadStatus.failed,
              bytes: partialBytes > 0 ? partialBytes : rec.bytes,
              error: () => null,
            ),
            partDir,
          );
        } finally {
          _unmarkParking(rec.id);
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// Persist a parked/failed [record], then honour a cancel that
  /// landed while the put itself was in flight: the pre-put
  /// checks had already passed and cancel() saw no live queued
  /// record to remove, so without this re-check the put
  /// resurrects a record the user explicitly threw away. A live
  /// entry means the chapter was re-enqueued after the cancel
  /// (which clears the flag) — that fresh record owns the row
  /// and must never be deleted here.
  Future<void> _putParked(
    ChapterDownload record,
    Directory? partDir,
  ) async {
    await _store.put(record);
    if (!_cancelled.contains(record.id)) return;
    if (_live.containsKey(record.id)) return;
    _cancelled.remove(record.id);
    _paused.remove(record.id);
    if (partDir != null) {
      await ChapterDownloadStore.deleteDir(partDir);
    }
    await _store.remove(record.id);
  }

  /// Drop every record that failed, and the part files behind them. The
  /// leftovers after a big queue is stopped are noise, not something to page
  /// through with an X per row.
  Future<int> clearFailed() async {
    final dead = _store
        .all()
        .where(
          (c) =>
              c.status == ChapterDownloadStatus.failed &&
              !_live.containsKey(c.id),
        )
        .toList();
    for (final c in dead) {
      await _store.remove(c.id);
    }
    if (dead.isNotEmpty) notifyListeners();
    return dead.length;
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        await _download(EntityId(_queue.removeAt(0)));
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _download(EntityId id) async {
    final start = _live[id];
    if (start == null) return;
    var rec = start;

    // The staging folder is declared here so the finally below can still
    // clean it up, but the lookup itself lives inside the try: a dirFor
    // that throws (path_provider failing) used to escape _download, kill
    // _pump, and strand the rest of the queue with no record of the
    // failure. Inside the try it marks this chapter failed and the queue
    // moves on.
    Directory? partDir;
    try {
      final dir = await _store.dirFor(rec);
      final part = Directory('${dir.path}${ChapterDownloadStore.partSuffix}');
      partDir = part;
      if (_stopped(id)) return;
      rec = rec.copyWith(
        status: ChapterDownloadStatus.downloading,
        error: () => null,
      );
      await _emit(rec, force: true);
      await part.create(recursive: true);

      if (rec.mode == ContentMode.novel) {
        rec = await _downloadText(rec, part);
      } else {
        rec = await _downloadPages(rec, part);
      }
      if (_stopped(id)) return;

      // Rename last: until this moment nothing reads as downloaded.
      await ChapterDownloadStore.deleteDir(dir);
      await part.rename(dir.path);
      // Then out of app storage and into the user's download folder. Falls
      // back to leaving it here if that move fails, so the chapter is readable
      // either way.
      rec = await _store.publish(rec, dir);

      rec = rec.copyWith(status: ChapterDownloadStatus.done);
      _live.remove(id);
      await _store.put(rec);
      notifyListeners();
    } catch (e) {
      if (_stopped(id)) return;
      ErrorReporting.error(
        '[chapters] ${rec.showTitle} · ${rec.chapterTitle} failed — $e');
      // Partial pages stay in the .part folder so a retry skips
      // them. Persist their measured size: `rec` here is the
      // pre-download snapshot (bytes 0), and discarding the
      // measured partial would read as unknown-size to the smart
      // budget gate and lock every smart start behind it.
      final partialBytes = await _measureDir(partDir);
      // User may have cancelled during the async measurement;
      // the finally below then discards record + part instead
      // of persisting a failed record for retry.
      if (_cancelled.contains(id)) return;
      // Re-enqueued while measuring: the live entry is queued
      // again (this attempt was downloading), so the fresh
      // record owns the row and the queue slot — removing live
      // or persisting this failure would kill it. The part
      // files stay for the fresh attempt to reuse.
      if (_live[id]?.status == ChapterDownloadStatus.queued) return;
      _markParking(id);
      _live.remove(id);
      try {
        await _putParked(
          rec.copyWith(
            status: ChapterDownloadStatus.failed,
            bytes: partialBytes > 0 ? partialBytes : rec.bytes,
            error: () => _humanError(e),
          ),
          partDir,
        );
      } finally {
        _unmarkParking(id);
      }
      notifyListeners();
    } finally {
      if (_cancelled.remove(id)) {
        _paused.remove(id);
        final doomed = partDir;
        if (doomed != null) await ChapterDownloadStore.deleteDir(doomed);
        await _store.remove(id);
        _live.remove(id);
        notifyListeners();
      } else if (_paused.remove(id)) {
        // Paused by a closing BG window: park as interrupted
        // (failed, no error), part files intact for resume. The
        // measured .part size is persisted for the same reason
        // as in the catch above (progress writes are throttled,
        // so the stored bytes can lag the files on disk).
        _markParking(id);
        try {
          _live.remove(id);
          final fresh = _store.get(id) ?? rec;
          final partialBytes = await _measureDir(partDir);
          if (_cancelled.remove(id)) {
            // User cancelled while the .part was being measured:
            // cancel() saw no live queued record to remove (this
            // branch already took it out of _live/_paused), so
            // discard record + part here instead of persisting a
            // failed record the user explicitly threw away.
            final doomed = partDir;
            if (doomed != null) {
              await ChapterDownloadStore.deleteDir(doomed);
            }
            await _store.remove(id);
          } else if (!_live.containsKey(id)) {
            // Not re-enqueued while measuring (a new live record
            // would own the store row; parking over it would
            // clobber the fresh download).
            await _putParked(
              fresh.copyWith(
                status: ChapterDownloadStatus.failed,
                bytes: partialBytes > 0 ? partialBytes : fresh.bytes,
                error: () => null,
              ),
              partDir,
            );
          }
          notifyListeners();
        } finally {
          _unmarkParking(id);
        }
      }
    }
  }

  /// Total bytes of the files under [dir] (the `.part` staging
  /// folder), 0 when it does not exist or cannot be read. Best
  /// effort: a stat failure must never mask the real failure.
  static Future<int> _measureDir(Directory? dir) async {
    if (dir == null) return 0;
    try {
      var total = 0;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {
            // One unreadable file must not lose the rest.
          }
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<ChapterDownload> _downloadText(
    ChapterDownload rec,
    Directory part,
  ) async {
    final text = await _repo.chapterText(
      rec.chapterUrl,
      sourceId: rec.sourceId,
    );
    if (_stopped(rec.id)) throw Exception('Chapter download paused');
    if (text.html.trim().isEmpty) throw Exception('Chapter has no text');
    final (html, imageBytes) = await _downloadImages(
      rec.id,
      text.html,
      rec.chapterUrl,
      part,
    );
    final file = File('${part.path}/${ChapterDownloadStore.textFile}');
    await file.writeAsString(html, flush: true);
    return rec.copyWith(bytes: await file.length() + imageBytes);
  }

  /// Matches an `<img … src="…">` tag's `src` attribute — group 1 is
  /// everything up to and including `src=`, group 2 the quote character used,
  /// group 3 the URL between the quotes. Requires whitespace right before
  /// `src` so a lazy-load `data-src` attribute is never mistaken for it.
  static final RegExp _imgTagSrc = RegExp(
    r'''(<img\b[^>]*\ssrc\s*=\s*)(["'])(.*?)\2''',
    caseSensitive: false,
    dotAll: true,
  );

  /// Downloads every image an `<img>` tag in [html] points at into [part] as
  /// `img_0.<ext>`, `img_1.<ext>` … and rewrites that tag's `src` to the bare
  /// filename, so the folder reads offline wherever it ends up moved to.
  ///
  /// A relative `src` is resolved against [chapterUrl] first. `data:` URIs
  /// are left alone — already inline, nothing to fetch. One image failing to
  /// download leaves its tag untouched rather than failing the whole
  /// chapter: a chapter with one broken picture beats no chapter.
  ///
  /// Returns the rewritten html and the total bytes written to disk.
  Future<(String, int)> _downloadImages(
    EntityId id,
    String html,
    ChapterUrl chapterUrl,
    Directory part,
  ) async {
    final matches = _imgTagSrc.allMatches(html).toList();
    if (matches.isEmpty) return (html, 0);

    final base = Uri.tryParse(chapterUrl);
    final out = StringBuffer();
    var cursor = 0;
    var bytes = 0;
    var index = 0;

    for (final m in matches) {
      if (_stopped(id)) throw Exception('Chapter download paused');
      out.write(html.substring(cursor, m.start));
      cursor = m.end;
      final src = m.group(3)!;

      if (src.startsWith('data:')) {
        out.write(m.group(0));
        continue;
      }

      final resolved = base?.resolve(src) ?? Uri.tryParse(src);
      if (resolved == null) {
        out.write(m.group(0));
        continue;
      }

      try {
        final res = await _dio.get<List<int>>(
          resolved.toString(),
          options: Options(responseType: ResponseType.bytes),
        );
        final data = res.data;
        if (data == null || data.isEmpty) throw Exception('Empty image');
        final name = 'img_$index${_imgExt(resolved.path)}';
        await File('${part.path}/$name').writeAsBytes(data, flush: true);
        bytes += data.length;
        out
          ..write(m.group(1))
          ..write(m.group(2))
          ..write(name)
          ..write(m.group(2));
        index++;
      } catch (e) {
        ErrorReporting.warning('[chapters] image skipped — $e');
        out.write(m.group(0));
      }
    }
    out.write(html.substring(cursor));
    return (out.toString(), bytes);
  }

  static String _imgExt(String path) {
    final dot = path.lastIndexOf('.');
    return dot < 0 ? '.img' : path.substring(dot);
  }

  Future<ChapterDownload> _downloadPages(
    ChapterDownload rec,
    Directory part,
  ) async {
    final pages = await _repo.pages(rec.chapterUrl, sourceId: rec.sourceId);
    if (_stopped(rec.id)) throw Exception('Chapter download paused');
    if (pages.isEmpty) throw Exception('Chapter has no pages');

    var current = rec.copyWith(pageCount: pages.length, pagesDone: 0, bytes: 0);
    await _emit(current, force: true);

    var next = 0;
    var done = 0;
    var bytes = 0;
    Object? firstError;

    Future<void> worker() async {
      while (firstError == null && !_stopped(rec.id)) {
        final i = next++;
        if (i >= pages.length) return;
        final file = File('${part.path}/${_pageName(i, pages[i].url)}');
        try {
          // Read-modify-write in one go — `bytes += await …` would read the
          // old value before the await and lose the other workers' updates.
          final size = await _fetchPage(pages[i], file);
          bytes += size;
        } catch (e) {
          firstError ??= e;
          return;
        }
        done++;
        current = current.copyWith(pagesDone: done, bytes: bytes);
        try {
          await _emit(current);
        } catch (_) {
          // Progress reporting is best-effort: a Hive write (or a
          // listener) that throws must not fail a chapter whose pages
          // downloaded fine. The final put in _download still persists
          // the finished record — if that fails, the chapter fails
          // properly there.
        }
      }
    }

    await Future.wait([for (var i = 0; i < _pageConcurrency; i++) worker()]);
    if (firstError != null) throw firstError!;
    return current;
  }

  /// Tries per page. Three, matching the HLS segment budget — the failure and
  /// the fix are the same shape on both paths.
  static const int _pageAttempts = 3;

  /// Multiplied by the attempt number: 400ms, then 800ms.
  static const Duration _pageRetryDelay = Duration(milliseconds: 400);

  /// A 4xx means the CDN has answered and the answer is no — usually a dead
  /// link or a missing Referer. Retrying only makes the failure slower.
  static bool _isPermanent(DioException e) {
    final code = e.response?.statusCode;
    return code != null && code >= 400 && code < 500;
  }

  /// Returns the page's size on disk. A file already there from an earlier
  /// attempt is reused rather than re-fetched.
  Future<int> _fetchPage(PageImage page, File file) async {
    if (await file.exists()) {
      final size = await file.length();
      if (size > 0) return size;
    }
    // The headers matter more here than anywhere else in the app: most manga
    // CDNs are Referer-locked or behind Cloudflare and answer a bare GET with
    // 403. They come from the source alongside the URL — always send them.
    //
    // Tried [_pageAttempts] times: one page failing used to fail the whole
    // chapter, and a sixty-page chapter over a patchy connection gives that
    // plenty of chances. Pages already on disk are skipped above, so a retry
    // only re-fetches what is actually missing.
    List<int>? data;
    for (var attempt = 1; attempt <= _pageAttempts; attempt++) {
      try {
        final res = await _dio.get<List<int>>(
          page.url,
          options: Options(
            headers: page.headers,
            responseType: ResponseType.bytes,
          ),
        );
        data = res.data;
        if (data != null && data.isNotEmpty) break;
      } catch (e) {
        // A CDN that says no is not going to say yes on the third ask.
        if (e is DioException && _isPermanent(e)) rethrow;
        if (attempt == _pageAttempts) rethrow;
      }
      if (attempt < _pageAttempts) {
        await Future<void>.delayed(_pageRetryDelay * attempt);
      }
    }
    if (data == null || data.isEmpty) throw Exception('Empty image');
    // Write under a temp name so a kill mid-write can't leave a truncated file
    // that the retry then counts as already done.
    final tmp = File('${file.path}${ChapterDownloadStore.partSuffix}');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(file.path);
    return data.length;
  }

  /// Hive write throttled to ~2/s. The in-memory notify is unthrottled — a
  /// progress bar should move on every page, but a 60-page chapter shouldn't
  /// cost 60 box writes.
  Future<void> _emit(ChapterDownload rec, {bool force = false}) async {
    if (_stopped(rec.id)) return;
    _live[rec.id] = rec;
    notifyListeners();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastWriteMs < 500) return;
    _lastWriteMs = now;
    await _store.put(rec);
  }

  static String _pageName(int index, WebUrl url) =>
      '${(index + 1).toString().padLeft(3, '0')}${_ext(url)}';

  static const Set<String> _imageExts = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.avif',
    '.bmp',
  };

  static String _ext(WebUrl url) {
    final path = Uri.tryParse(url)?.path ?? '';
    final dot = path.lastIndexOf('.');
    if (dot < 0) return '.jpg';
    final ext = path.substring(dot).toLowerCase();
    return _imageExts.contains(ext) ? ext : '.jpg';
  }

  static String _humanError(Object e) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      if (code == 403 || code == 401) return 'Source blocked the download';
      if (code == 429) return 'Source is rate limiting — try again later';
      if (code != null) return 'Source returned $code';
      return 'Network error';
    }
    if (e is UnsupportedError) return "This source can't be downloaded";
    final msg = e.toString().replaceFirst('Exception: ', '').split('\n').first;
    return msg.length > 120 ? '${msg.substring(0, 117)}…' : msg;
  }
}
