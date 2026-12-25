import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Content-free receipt markers for background/terminated
/// FCM deliveries (BE7).
///
/// A background isolate has no loaded identity, profile, or
/// incognito state to evaluate, so the payload itself must
/// never be stored from there (the F4 rule). What may be
/// stored is the bare fact that a validated broadcast
/// arrived: one empty marker file per message, named by a
/// hash of the message id so a re-delivery dedupes. No
/// title, body, route, image, or sender data exists in the
/// marker to leak. The main isolate drains the markers on
/// the next sync: under an open gate the bucketed count is
/// reported to the push funnel; under a definitively closed
/// gate they are discarded silently; while identity is still
/// loading they are kept, mirroring the tap-to-launch
/// message rule.
///
/// One file per marker (instead of a shared counter file)
/// keeps the background writer and the main-isolate drainer
/// from racing on the same bytes: marking creates a new
/// file, draining lists and deletes. A marker created while
/// a drain is listing simply survives to the next drain.
class PushBackgroundInbox {
  PushBackgroundInbox(this.directory);

  final Directory directory;

  /// Abuse bound: a sender flooding data messages cannot
  /// grow this directory without limit. Past the cap new
  /// markers are dropped; the funnel bucket already reads
  /// `many` long before that.
  static const int maxMarkers = 50;

  /// Markers older than FCM's maximum 28-day message TTL are
  /// stale receipts from a long-closed stretch, not current
  /// deliveries; draining discards them uncounted.
  static const Duration maxAge = Duration(days: 28);

  static final RegExp _markerPattern = RegExp(r'^[a-z0-9]{1,64}$');

  File _fileFor(String marker) => File('${directory.path}/$marker.mark');

  /// Mark serialization per directory, shared across instances:
  /// production builds a fresh inbox per message, so an
  /// instance queue would serialize nothing. Concurrent
  /// handlers in this isolate queue here; without it every
  /// handler passes the cap check before any marker file
  /// exists and a flooding sender grows the directory past
  /// [maxMarkers] without bound.
  static final Map<String, Future<void>> _markQueues = {};

  /// Record one receipt. Returns false when the marker name
  /// is malformed, the same message was already marked, or
  /// the cap is reached. Never throws for those; genuine IO
  /// failures propagate to the caller, which swallows them
  /// (a lost receipt must never crash a background handler).
  Future<bool> mark(String marker) {
    if (!_markerPattern.hasMatch(marker)) {
      return Future<bool>.value(false);
    }
    final key = directory.absolute.path;
    final previous = _markQueues[key] ?? Future<void>.value();
    final run = previous.then((_) => _markLocked(marker));
    // The stored tail never throws, so one failed mark cannot
    // poison the queue; it removes itself once drained.
    late final Future<void> tail;
    tail = run.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_markQueues[key], tail)) _markQueues.remove(key);
    });
    _markQueues[key] = tail;
    return run;
  }

  Future<bool> _markLocked(String marker) async {
    await directory.create(recursive: true);
    final file = _fileFor(marker);
    if (await file.exists()) return false;
    var count = 0;
    await for (final entity in directory.list()) {
      if (entity is File && entity.path.endsWith('.mark')) count++;
    }
    if (count >= maxMarkers) return false;
    try {
      // Exclusive: a re-delivery racing in another isolate
      // creates the marker first and this mark dedupes
      // instead of reporting a second receipt.
      await file.create(exclusive: true);
    } on FileSystemException {
      if (await file.exists()) return false;
      rethrow;
    }
    return true;
  }

  /// Delete every marker and return how many were fresh
  /// enough to count. Stale markers (older than [maxAge], or
  /// stamped implausibly far in the future) are deleted
  /// uncounted. A missing directory drains to zero.
  Future<int> drain({DateTime? now}) async {
    if (!await directory.exists()) return 0;
    final at = now ?? DateTime.now();
    var counted = 0;
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.mark')) continue;
      try {
        final modified = (await entity.stat()).modified;
        final age = at.difference(modified);
        if (!age.isNegative && age <= maxAge) counted++;
      } catch (_) {
        // An unreadable marker is deleted uncounted below.
      }
      try {
        await entity.delete();
      } catch (_) {}
    }
    return counted;
  }
}

/// The production inbox location: app-support storage, the
/// same private area other per-device state uses. Resolving
/// it needs the path_provider plugin, which a background
/// isolate may or may not have registered; callers swallow
/// failures, so an unregistered plugin degrades to the old
/// behaviour (background receipts uncounted), never a crash.
Future<PushBackgroundInbox> defaultPushBackgroundInbox() async {
  final support = await getApplicationSupportDirectory();
  return PushBackgroundInbox(
    Directory('${support.path}/push_background_inbox'),
  );
}
