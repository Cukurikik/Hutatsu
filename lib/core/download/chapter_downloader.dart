import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart';

import '../locator/service_locator.dart';
import '../mode/content_mode.dart';
import '../models/episode.dart';
import '../models/page_content.dart';
import '../repository/source_repository.dart';
import 'chapter_download.dart';
import 'chapter_download_store.dart';
import 'download_prefs.dart';
import 'offline_file_store.dart';
import 'metered_download.dart';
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
/// AY11: a manual chapter download deliberately does NOT ask
/// for the OS notification permission, unlike a manual video
/// download. Video prompts because its foreground service
/// shows a progress notification; chapters have no OS
/// notification surface at all (foreground-only above, no
/// foreground service, terminal states land in the in-app
/// inbox and the Downloads screen), so prompting would ask
/// for a permission nothing ever uses. If a chapter
/// completion notification is ever added, prompt manual-only
/// at enqueue like the video engine and flip the gate test
/// (chapter_notification_permission_gate_test) consciously.
///
/// A chapter caught mid-flight by a kill comes back as `failed` (see
/// [ChapterDownload.fromJson]) with its partial pages intact. [resumeInterrupted]
/// re-queues those on the next launch, and the fetch skips whatever's already
/// in the staging folder, so it picks up where it stopped rather than starting
/// over.
class ChapterDownloader extends ChangeNotifier {
  ChapterDownloader(
    this._repo,
    this._store, {
    Dio? dio,
    bool Function()? parentalDownloadBlocked,
    MeteredDownloadGuard? meteredGuard,
    this.resumeGate,
  }) : _dio = dio ?? NetworkClientProfile.chapterDownload.create(),
       _parentalDownloadBlocked = parentalDownloadBlocked,
       _meteredGuard = meteredGuard {
    _meteredGuard?.registerResumer(
      DeferredDownloadKind.chapter,
      resumeMeteredDeferred,
    );
  }

  /// Penjaga kebijakan metered/Wi-Fi (B8), sama dengan video.
  final MeteredDownloadGuard? _meteredGuard;

  /// B8: automatic resume gate. When set and it answers false (metered /
  /// roaming / offline under the profile policy), interrupted MANUAL
  /// chapters stay interrupted for the next launch instead of spending
  /// data unasked. Smart chapters keep their own planner gate; the iOS
  /// BG window path (smartProfileId set) already passed its gates.
  final Future<bool> Function()? resumeGate;

  final SourceRepository _repo;
  final ChapterDownloadStore _store;
  final Dio _dio;

  /// Local parental-controls gate (B18), same contract as the
  /// video DownloadManager: a throwing gate fails closed.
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

  /// Attempt generations (re-review4): every enqueue/resume of an
  /// id is a new generation, and park/discard owners carry the
  /// generation they belong to. Two owners of the same id can be
  /// measuring/parking at once (the previous attempt still in its
  /// async window while a fresh re-enqueue reaches its own), and
  /// id-keyed flags cannot tell them apart: the first owner to
  /// finish consumed [_cancelled] and the second resurrected a
  /// failed record after a cancel-all, and a stale owner could
  /// park over (or delete) the fresh attempt's row. Generations
  /// fix all three: cancel flags are per-generation and never
  /// consumed by another owner, and an owner whose generation is
  /// no longer the latest for its id is superseded — the fresh
  /// attempt owns the store row and the .part folder, so the
  /// stale owner must neither put nor delete either.
  int _nextGeneration = 0;
  final Map<String, int> _latestGeneration = {};
  final Map<String, int> _liveGeneration = {};
  final Set<int> _cancelledGenerations = {};

  int _assignGeneration(String id) {
    final gen = ++_nextGeneration;
    _latestGeneration[id] = gen;
    _liveGeneration[id] = gen;
    return gen;
  }

  bool _isLatest(String id, int gen) => _latestGeneration[id] == gen;

  /// Mark every known owner generation of [id] cancelled: the
  /// live attempt, every parking owner, and the latest attempt
  /// (which may be measuring in the failure path). Each owner
  /// later honours only its own flag.
  void _markCancelledGenerations(String id) {
    final live = _liveGeneration[id];
    if (live != null) _cancelledGenerations.add(live);
    final parking = _parking[id];
    if (parking != null) _cancelledGenerations.addAll(parking);
    final latest = _latestGeneration[id];
    if (latest != null) _cancelledGenerations.add(latest);
  }

  void _removeLiveIfOwn(String id, int gen) {
    if (_liveGeneration[id] != gen) return;
    _live.remove(id);
    _liveGeneration.remove(id);
  }

  /// Chapters paused by a closing background window (fix2
  /// F2): fetching stops between pages/images, but the record
  /// and part files SURVIVE as interrupted (failed, no error)
  /// for the next window / foreground resume — unlike
  /// [_cancelled], which deletes both.
  final Set<String> _paused = {};

  /// Owners already taken out of [_live] (or measuring in the
  /// failure path) while their parked/failed record is still
  /// being measured/persisted, keyed by id then generation.
  /// [cancelAll] only sees [_live] keys, so without this a
  /// cancel-all landing in that async window was silently
  /// dropped and the record parked anyway. Owners are tracked
  /// per generation: a fresh re-enqueue can reach its own
  /// park/failure window while the previous attempt's park of
  /// the same id is still measuring, and the first owner
  /// finishing must not unmark — or consume the cancel flag
  /// of — the second.
  final Map<String, Set<int>> _parking = {};

  void _markParking(String id, int gen) =>
      (_parking[id] ??= <int>{}).add(gen);

  void _unmarkParking(String id, int gen) {
    final owners = _parking[id];
    if (owners == null) return;
    owners.remove(gen);
    if (owners.isEmpty) _parking.remove(id);
  }
  bool _running = false;

  /// Whether attempt [gen] of [id] must stop fetching: its own
  /// cancel flag, a superseding fresh attempt (which owns the
  /// .part folder now), or — while it is still the latest
  /// attempt — the id-keyed cancel/pause flags.
  bool _stoppedAttempt(String id, int gen) =>
      _cancelledGenerations.contains(gen) ||
      !_isLatest(id, gen) ||
      _cancelled.contains(id) ||
      _paused.contains(id);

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
    if (_parentalBlocksDownload) return;
    if (smartProfileId == null && resumeGate != null) {
      final allowed = await resumeGate!().catchError((_) => false);
      if (!allowed) return;
    }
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
      // Tunda-metered (B8) bukan interupsi: hanya penjaga yang
      // melanjutkannya saat jaringan mengizinkan.
      if (rec.deferredMetered) continue;
      if (_live.containsKey(rec.id)) continue;
      _cancelled.remove(rec.id);
      _paused.remove(rec.id);
      _assignGeneration(rec.id);
      _live[rec.id] = rec.copyWith(status: ChapterDownloadStatus.queued);
      _queue.add(rec.id);
      if (rec.pagesDone > 0) pages++;
    }
    // Antre tunda-metered dicek penjaga (identitas belum termuat =
    // ditolak fail-closed, dicoba lagi pemicu berikutnya).
    _meteredGuard?.checkNow().ignore();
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
    bool allowMeteredOverride = false,
    int? estimatedBytesPerChapter,
  }) => enqueueMany(
    chapters: [chapter],
    sourceId: sourceId,
    showId: showId,
    showTitle: showTitle,
    cover: cover,
    mode: mode,
    origin: origin,
    profileId: profileId,
    allowMeteredOverride: allowMeteredOverride,
    estimatedBytesPerChapter: estimatedBytesPerChapter,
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
    bool allowMeteredOverride = false,
    int? estimatedBytesPerChapter,
  }) async {
    if (_parentalBlocksDownload) return;
    MeteredDecision? meteredDecision;
    if (origin == DownloadOrigin.manual && _meteredGuard != null) {
      meteredDecision = await _meteredGuard.decide(
        estimatedBytes: estimatedBytesPerChapter == null
            ? null
            : estimatedBytesPerChapter * chapters.length,
        explicitOverride: allowMeteredOverride,
      );
      if (meteredDecision.blocked) return;
    }
    final deferred = meteredDecision?.deferred ?? false;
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
        deferredMetered: deferred,
      );
      _assignGeneration(id);
      if (!deferred) {
        _live[id] = rec;
        _queue.add(id);
      }
      fresh.add(rec);
    }

    if (fresh.isEmpty) return;
    await _store.putAll(fresh);
    notifyListeners();
    if (deferred) {
      for (final rec in fresh) {
        await _meteredGuard!.defer(
          recordId: rec.id,
          kind: DeferredDownloadKind.chapter,
          estimatedBytes: estimatedBytesPerChapter,
        );
      }
      return;
    }
    unawaited(_pump());
  }

  /// Callback resume penjaga metered untuk chapter tunda.
  Future<Set<String>> resumeMeteredDeferred(
    Set<String> recordHashes,
  ) async {
    final resumed = <String>{};
    for (final rec in _store.all()) {
      final hash = DeferredDownload.hashOf(rec.id);
      if (!recordHashes.contains(hash)) continue;
      if (!rec.deferredMetered || _live.containsKey(rec.id)) continue;
      // Sesudah restart status terbaca failed-tanpa-error; di sesi
      // yang sama queued. Keduanya bentuk antre yang sah di sini.
      if (rec.status == ChapterDownloadStatus.done) continue;
      if (rec.status == ChapterDownloadStatus.failed &&
          rec.error != null) {
        continue;
      }
      final fresh = rec.copyWith(
        status: ChapterDownloadStatus.queued,
        deferredMetered: false,
        error: () => null,
      );
      _cancelled.remove(rec.id);
      _paused.remove(rec.id);
      _live[rec.id] = fresh;
      _queue.add(rec.id);
      await _store.put(fresh);
      resumed.add(hash);
    }
    if (resumed.isNotEmpty) {
      notifyListeners();
      unawaited(_pump());
    }
    return resumed;
  }

  /// Stops a download and throws away whatever it had — both the record and
  /// the files. A running chapter notices between pages; the mop-up happens
  /// when its loop unwinds.
  Future<void> cancel(EntityId id) async {
    await _meteredGuard?.forget(id, DeferredDownloadKind.chapter);
    _cancelled.add(id);
    _markCancelledGenerations(id);
    _paused.remove(id);
    _queue.remove(id);
    final liveGen = _liveGeneration[id];
    final removed = _live.remove(id);
    if (liveGen != null) _liveGeneration.remove(id);
    final wasQueued = removed?.status == ChapterDownloadStatus.queued;
    notifyListeners();
    // A downloading chapter cleans up its own part folder on the way out —
    // doing it here would race the workers still writing into it.
    if (wasQueued && removed != null) {
      // Identity-checked: a fresh re-enqueue landing while this
      // remove is in flight owns the row and must survive it.
      await _store.removeIfMatches(id, createdAt: removed.createdAt);
      // A queued attempt has no owner left to consume its
      // cancel flag (a parking owner of the same generation
      // would consume its own).
      if (liveGen != null &&
          !(_parking[id]?.contains(liveGen) ?? false)) {
        _cancelledGenerations.remove(liveGen);
      }
    }
    // Chapter tunda-metered tidak ada di _live: record antre-nya di
    // store tetap harus hilang saat dibatalkan.
    final stored = _store.get(id);
    if (stored != null && stored.deferredMetered) {
      await _store.remove(id);
    }
  }

  /// Stop everything: the running chapter and the whole queue behind it.
  ///
  /// Queueing hundreds of chapters is one tap, so unqueueing them has to be
  /// one tap too — cancelling them one at a time isn't a real option at that
  /// size.
  Future<void> cancelAll() async {
    final queued = _live.values
        .where((c) => c.status == ChapterDownloadStatus.queued)
        .toList();
    final queuedGens = <String, int?>{
      for (final c in queued) c.id: _liveGeneration[c.id],
    };
    _cancelled.addAll(_live.keys);
    // Chapters mid-park are out of _live but not done: mark them
    // too, their owner discards instead of parking (see _parking).
    // Every owner generation is marked individually, so two
    // owners measuring the same id both discard — the first to
    // finish cannot consume the second's cancel.
    _cancelled.addAll(_parking.keys);
    for (final id in {..._live.keys, ..._parking.keys}) {
      _markCancelledGenerations(id);
    }
    _queue.clear();
    _live.clear();
    _liveGeneration.clear();
    notifyListeners();
    // The running chapter clears its own part folder as its loop unwinds;
    // doing it here would race the workers still writing into it.
    for (final rec in queued) {
      final gen = queuedGens[rec.id];
      try {
        // A fresh re-enqueue after the cancel-all owns the row
        // now; removing it would delete the new download.
        if (gen != null && !_isLatest(rec.id, gen)) continue;
        if (_live.containsKey(rec.id)) continue;
        await _store.removeIfMatches(rec.id, createdAt: rec.createdAt);
      } finally {
        if (gen != null &&
            !(_parking[rec.id]?.contains(gen) ?? false)) {
          _cancelledGenerations.remove(gen);
        }
      }
    }
    for (final rec in _store.all()) {
      if (rec.deferredMetered) {
        await _meteredGuard?.forget(
          rec.id,
          DeferredDownloadKind.chapter,
        );
        await _store.remove(rec.id);
      }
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
    final snapshotGens = Map<String, int>.of(_liveGeneration);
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
      // A different generation is a fresh attempt enqueued after
      // this pause began, even when it reuses the same createdAt
      // (resume) and is already downloading.
      if (_liveGeneration[rec.id] != snapshotGens[rec.id]) continue;
      if (!identical(current, rec) &&
          (current.status == ChapterDownloadStatus.queued ||
              current.createdAt != rec.createdAt)) {
        continue;
      }
      _paused.add(rec.id);
      changed = true;
      if (identical(current, rec) &&
          rec.status == ChapterDownloadStatus.queued) {
        final gen = _liveGeneration[rec.id] ?? _assignGeneration(rec.id);
        _queue.remove(rec.id);
        _markParking(rec.id, gen);
        _removeLiveIfOwn(rec.id, gen);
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
          if (_cancelledGenerations.contains(gen)) {
            // User cancelled while measuring: cancel() saw no
            // live queued record to remove, so discard here
            // instead of resurrecting a failed record for
            // resume/retry. Only this owner's own flag is
            // honoured — a second owner of the same id keeps
            // its flag and discards too (re-review4).
            await _discardAttempt(rec, gen, partDir);
            continue;
          }
          // Re-enqueued while measuring: the fresh attempt owns
          // the store row and .part folder now — whether it is
          // still live or already parked by its own owner — so
          // parking this stale record over it would clobber it.
          if (!_isLatest(rec.id, gen)) continue;
          if (_live.containsKey(rec.id)) continue;
          await _putParked(
            rec.copyWith(
              status: ChapterDownloadStatus.failed,
              bytes: partialBytes > 0 ? partialBytes : rec.bytes,
              error: () => null,
            ),
            partDir,
            gen,
          );
        } finally {
          _unmarkParking(rec.id, gen);
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// Persist a parked/failed [record] for attempt [gen], then
  /// honour a cancel that landed while the put itself was in
  /// flight: the pre-put checks had already passed and cancel()
  /// saw no live queued record to remove, so without this
  /// re-check the put resurrects a record the user explicitly
  /// threw away.
  ///
  /// Before the put, the store row's identity is checked, not
  /// just [_live] (re-review4): a fresh attempt may already
  /// have parked and left [_live] while this stale owner was
  /// measuring, and putting the old record would overwrite the
  /// fresh one. A superseded generation, a row with a
  /// different createdAt, or a finished row all mean this
  /// record no longer owns the row — skip the put entirely.
  Future<void> _putParked(
    ChapterDownload record,
    Directory? partDir,
    int gen,
  ) async {
    if (!_isLatest(record.id, gen)) {
      _cancelledGenerations.remove(gen);
      return;
    }
    if (_cancelledGenerations.contains(gen)) {
      await _discardAttempt(record, gen, partDir);
      return;
    }
    final current = _store.get(record.id);
    if (current != null &&
        (current.createdAt != record.createdAt ||
            current.status == ChapterDownloadStatus.done)) {
      _cancelledGenerations.remove(gen);
      return;
    }
    await _store.put(record);
    if (!_cancelledGenerations.contains(gen)) return;
    await _discardAttempt(record, gen, partDir);
  }

  /// Throw away attempt [gen]'s record and .part folder after a
  /// cancel. A superseded owner deletes nothing: the fresh
  /// attempt owns the row and the folder, even when this owner
  /// was cancelled too. Identity/live are re-checked after the
  /// folder delete, before the row remove (re-review4): a fresh
  /// re-enqueue landing during the delete — and parking again
  /// before this owner resumes — must not lose its row to the
  /// stale owner's remove. The remove itself is additionally
  /// identity-checked inside the store's mutation lock, so a
  /// fresh row landing between the re-check and the remove
  /// body still survives.
  Future<void> _discardAttempt(
    ChapterDownload record,
    int gen,
    Directory? partDir,
  ) async {
    try {
      if (!_isLatest(record.id, gen)) return;
      if (_live.containsKey(record.id) &&
          _liveGeneration[record.id] != gen) {
        return;
      }
      _removeLiveIfOwn(record.id, gen);
      if (partDir != null) {
        await ChapterDownloadStore.deleteDir(partDir);
      }
      if (!_isLatest(record.id, gen)) return;
      if (_live.containsKey(record.id)) return;
      final current = _store.get(record.id);
      if (current == null || current.createdAt != record.createdAt) {
        return;
      }
      _cancelled.remove(record.id);
      _paused.remove(record.id);
      await _store.removeIfMatches(
        record.id,
        createdAt: record.createdAt,
      );
    } finally {
      _cancelledGenerations.remove(gen);
    }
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
      // A fresh re-enqueue after the snapshot owns the row now.
      if (_live.containsKey(c.id)) continue;
      await _store.removeIfMatches(c.id, createdAt: c.createdAt);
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
    final gen = _liveGeneration[id] ?? _assignGeneration(id);
    var rec = start;

    // The staging folder is declared here so the finally below can still
    // clean it up, but the lookup itself lives inside the try: a dirFor
    // that throws (path_provider failing) used to escape _download, kill
    // _pump, and strand the rest of the queue with no record of the
    // failure. Inside the try it marks this chapter failed and the queue
    // moves on.
    Directory? partDir;
    // True once this attempt's terminal record (done/failed)
    // has been persisted: a pause landing during that persist
    // must not park over it in the finally below.
    var settled = false;
    try {
      final dir = await _store.dirFor(rec);
      final part = Directory('${dir.path}${ChapterDownloadStore.partSuffix}');
      partDir = part;
      if (_stoppedAttempt(id, gen)) return;
      rec = rec.copyWith(
        status: ChapterDownloadStatus.downloading,
        error: () => null,
      );
      await _emit(rec, gen: gen, force: true);
      await part.create(recursive: true);

      if (rec.mode == ContentMode.novel) {
        rec = await _downloadText(rec, part, gen);
      } else {
        rec = await _downloadPages(rec, part, gen);
      }
      // A superseded attempt must not rename/publish over the
      // fresh attempt that now owns the folder and row.
      if (_stoppedAttempt(id, gen)) return;

      // Rename last: until this moment nothing reads as downloaded.
      await ChapterDownloadStore.deleteDir(dir);
      await part.rename(dir.path);
      // Then out of app storage and into the user's download folder. Falls
      // back to leaving it here if that move fails, so the chapter is readable
      // either way.
      rec = await _store.publish(rec, dir);

      if (_stoppedAttempt(id, gen)) return;
      rec = rec.copyWith(status: ChapterDownloadStatus.done);
      _removeLiveIfOwn(id, gen);
      await _store.put(rec);
      settled = true;
      notifyListeners();
    } catch (e) {
      if (!_isLatest(id, gen)) return;
      if (_stoppedAttempt(id, gen)) return;
      ErrorReporting.error(
        '[chapters] ${rec.showTitle} · ${rec.chapterTitle} failed — $e');
      // Marked as a parking owner BEFORE measuring, so a
      // cancel/cancelAll landing in the measurement window
      // marks this generation (re-review4) instead of being
      // dropped because the attempt is neither live-queued
      // nor parked yet.
      _markParking(id, gen);
      try {
        // Partial pages stay in the .part folder so a retry skips
        // them. Persist their measured size: `rec` here is the
        // pre-download snapshot (bytes 0), and discarding the
        // measured partial would read as unknown-size to the smart
        // budget gate and lock every smart start behind it.
        final partialBytes = await _measureDir(partDir);
        // User may have cancelled during the async measurement;
        // the finally below then discards record + part instead
        // of persisting a failed record for retry.
        if (_cancelledGenerations.contains(gen)) return;
        // Re-enqueued while measuring: the fresh attempt owns
        // the row and queue slot — removing live or persisting
        // this failure would kill it. The part files stay for
        // the fresh attempt to reuse.
        if (!_isLatest(id, gen)) return;
        if (_live[id]?.status == ChapterDownloadStatus.queued) return;
        _removeLiveIfOwn(id, gen);
        await _putParked(
          rec.copyWith(
            status: ChapterDownloadStatus.failed,
            bytes: partialBytes > 0 ? partialBytes : rec.bytes,
            error: () => _humanError(e),
          ),
          partDir,
          gen,
        );
        settled = true;
      } finally {
        _unmarkParking(id, gen);
      }
      notifyListeners();
    } finally {
      if (!_isLatest(id, gen)) {
        // Superseded by a fresh attempt: it owns the row, the
        // .part folder and the id-keyed flags. This owner must
        // not consume those flags or delete anything.
        _cancelledGenerations.remove(gen);
        _removeLiveIfOwn(id, gen);
      } else if (_cancelledGenerations.contains(gen) ||
          _cancelled.contains(id)) {
        await _discardAttempt(rec, gen, partDir);
        notifyListeners();
      } else if (settled) {
        _paused.remove(id);
      } else if (_paused.remove(id)) {
        // Paused by a closing BG window: park as interrupted
        // (failed, no error), part files intact for resume. The
        // measured .part size is persisted for the same reason
        // as in the catch above (progress writes are throttled,
        // so the stored bytes can lag the files on disk).
        _markParking(id, gen);
        try {
          _removeLiveIfOwn(id, gen);
          final fresh = _store.get(id) ?? rec;
          final partialBytes = await _measureDir(partDir);
          if (_cancelledGenerations.contains(gen)) {
            // User cancelled while the .part was being measured:
            // cancel() saw no live queued record to remove (this
            // branch already took it out of _live/_paused), so
            // discard record + part here instead of persisting a
            // failed record the user explicitly threw away.
            await _discardAttempt(rec, gen, partDir);
          } else if (!_isLatest(id, gen)) {
            _cancelledGenerations.remove(gen);
          } else if (!_live.containsKey(id) &&
              fresh.createdAt == rec.createdAt) {
            // Not re-enqueued while measuring (a new live record
            // would own the store row; parking over it would
            // clobber the fresh download), and the row read
            // before measuring is still this attempt's record.
            await _putParked(
              fresh.copyWith(
                status: ChapterDownloadStatus.failed,
                bytes: partialBytes > 0 ? partialBytes : fresh.bytes,
                error: () => null,
              ),
              partDir,
              gen,
            );
          }
          notifyListeners();
        } finally {
          _unmarkParking(id, gen);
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
    int gen,
  ) async {
    final text = await _repo.chapterText(
      rec.chapterUrl,
      sourceId: rec.sourceId,
    );
    if (_stoppedAttempt(rec.id, gen)) {
      throw Exception('Chapter download paused');
    }
    if (text.html.trim().isEmpty) throw Exception('Chapter has no text');
    final (html, imageBytes) = await _downloadImages(
      rec.id,
      text.html,
      rec.chapterUrl,
      part,
      gen,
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
    int gen,
  ) async {
    final matches = _imgTagSrc.allMatches(html).toList();
    if (matches.isEmpty) return (html, 0);

    final base = Uri.tryParse(chapterUrl);
    final out = StringBuffer();
    var cursor = 0;
    var bytes = 0;
    var index = 0;

    for (final m in matches) {
      if (_stoppedAttempt(id, gen)) {
        throw Exception('Chapter download paused');
      }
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
    int gen,
  ) async {
    final pages = await _repo.pages(rec.chapterUrl, sourceId: rec.sourceId);
    if (_stoppedAttempt(rec.id, gen)) {
      throw Exception('Chapter download paused');
    }
    if (pages.isEmpty) throw Exception('Chapter has no pages');

    var current = rec.copyWith(pageCount: pages.length, pagesDone: 0, bytes: 0);
    await _emit(current, gen: gen, force: true);

    var next = 0;
    var done = 0;
    var bytes = 0;
    Object? firstError;

    Future<void> worker() async {
      while (firstError == null && !_stoppedAttempt(rec.id, gen)) {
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
          await _emit(current, gen: gen);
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
    // Verified write: `.part` staging, flush, rename and a
    // read-back length check, with storage-full/refused
    // mapped to an honest error instead of a raw OS message.
    return writeOfflineFileVerified(file, data);
  }

  /// Hive write throttled to ~2/s. The in-memory notify is unthrottled — a
  /// progress bar should move on every page, but a 60-page chapter shouldn't
  /// cost 60 box writes.
  Future<void> _emit(
    ChapterDownload rec, {
    required int gen,
    bool force = false,
  }) async {
    if (_stoppedAttempt(rec.id, gen)) return;
    _live[rec.id] = rec;
    _liveGeneration[rec.id] = gen;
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
    if (e is OfflineStorageException) return e.message;
    if (e is FileSystemException) {
      return classifyStorageError(e).message;
    }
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
