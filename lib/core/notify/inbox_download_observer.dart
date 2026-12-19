import 'dart:async';

import 'package:flutter/foundation.dart';

import '../download/chapter_download.dart';
import '../download/download_record.dart';
import 'inbox_log.dart';

/// Watches the two download engines and records terminal
/// transitions (done/failed) into the notification inbox (UX4).
///
/// Transition-based, not state-based: the first snapshot is a
/// baseline, so downloads that finished before this process
/// started do not flood the inbox at boot. A record that leaves
/// a terminal state (retry) and lands in one again is a new
/// event with a new key; the same transition observed twice is
/// the same key and dedupes in the store.
///
/// The engines arrive as plain listenables + snapshot readers so
/// this stays testable without Hive or the network.
class InboxDownloadObserver {
  InboxDownloadObserver({
    required InboxLog log,
    required Listenable videoChanges,
    required List<DownloadRecord> Function() videoRecords,
    required Listenable chapterChanges,
    required List<ChapterDownload> Function() chapterRecords,
  }) : _log = log,
       _videoChanges = videoChanges,
       _videoRecords = videoRecords,
       _chapterChanges = chapterChanges,
       _chapterRecords = chapterRecords;

  final InboxLog _log;
  final Listenable _videoChanges;
  final List<DownloadRecord> Function() _videoRecords;
  final Listenable _chapterChanges;
  final List<ChapterDownload> Function() _chapterRecords;

  /// Last terminal-ness per record id: true = done, false =
  /// failed, absent = not terminal (or never seen).
  final Map<String, bool> _videoTerminal = {};
  final Map<String, bool> _chapterTerminal = {};
  bool _started = false;
  int _sequence = 0;

  /// Per-process salt: event keys must not collide with a row a
  /// previous process recorded for the same record and outcome,
  /// or a genuine retry after a restart would dedupe away.
  final String _salt =
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  /// Profile active when a record was first seen non-terminal.
  /// Manual downloads carry no owner stamp, so this is who the
  /// outcome belongs to even if the profile switches mid-flight.
  final Map<String, String> _videoOwner = {};
  final Map<String, String> _chapterOwner = {};

  void start() {
    if (_started) return;
    _started = true;
    // Baseline first: whatever already finished is history, not
    // news. Only transitions after this point record.
    _snapshotVideo(record: false);
    _snapshotChapters(record: false);
    _videoChanges.addListener(_onVideo);
    _chapterChanges.addListener(_onChapters);
  }

  void dispose() {
    if (!_started) return;
    _started = false;
    _videoChanges.removeListener(_onVideo);
    _chapterChanges.removeListener(_onChapters);
  }

  void _onVideo() => _snapshotVideo(record: true);
  void _onChapters() => _snapshotChapters(record: true);

  void _snapshotVideo({required bool record}) {
    final List<DownloadRecord> records;
    try {
      records = _videoRecords();
    } catch (_) {
      return;
    }
    final seen = <String>{};
    for (final r in records) {
      seen.add(r.id);
      final terminal = switch (r.status) {
        DownloadStatus.done => true,
        DownloadStatus.failed => false,
        _ => null,
      };
      final previous = _videoTerminal[r.id];
      if (terminal == null) {
        _videoTerminal.remove(r.id);
        _videoOwner.putIfAbsent(r.id, () => _log.currentProfileId);
        continue;
      }
      _videoTerminal[r.id] = terminal;
      if (!record || previous == terminal) continue;
      unawaited(
        _log.recordDownload(
          eventKey:
              'video|${r.id}|${terminal ? 'done' : 'failed'}|$_salt|${++_sequence}',
          showTitle: r.showTitle,
          itemTitle: r.episodeTitle,
          done: terminal,
          ownerProfileId: r.profileId?.value ?? _videoOwner[r.id],
          cover: r.cover,
          coverHeaders: r.coverHeaders,
        ),
      );
    }
    // Deleted records forget their state, so a fresh download of
    // the same episode can record its own outcome.
    _videoTerminal.removeWhere((id, _) => !seen.contains(id));
    _videoOwner.removeWhere((id, _) => !seen.contains(id));
  }

  void _snapshotChapters({required bool record}) {
    final List<ChapterDownload> records;
    try {
      records = _chapterRecords();
    } catch (_) {
      return;
    }
    final seen = <String>{};
    for (final r in records) {
      seen.add(r.id);
      final terminal = switch (r.status) {
        ChapterDownloadStatus.done => true,
        ChapterDownloadStatus.failed => false,
        _ => null,
      };
      final previous = _chapterTerminal[r.id];
      if (terminal == null) {
        _chapterTerminal.remove(r.id);
        _chapterOwner.putIfAbsent(r.id, () => _log.currentProfileId);
        continue;
      }
      _chapterTerminal[r.id] = terminal;
      if (!record || previous == terminal) continue;
      unawaited(
        _log.recordDownload(
          eventKey:
              'chapter|${r.id}|${terminal ? 'done' : 'failed'}|$_salt|${++_sequence}',
          showTitle: r.showTitle,
          itemTitle: r.chapterTitle,
          done: terminal,
          ownerProfileId: r.profileId?.value ?? _chapterOwner[r.id],
          cover: r.cover,
        ),
      );
    }
    _chapterTerminal.removeWhere((id, _) => !seen.contains(id));
    _chapterOwner.removeWhere((id, _) => !seen.contains(id));
  }
}
