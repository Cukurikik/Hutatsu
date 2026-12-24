import 'dart:convert';
import 'dart:io';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Whether a journaled HLS [job] may resume under
/// [allowedProfileId] (the iOS background-processing profile).
/// Manual jobs (stamped `profileId: null`) are device-wide and
/// may resume; smart jobs only under their owning profile; a
/// job with NO stamp is legacy-unknown and fails closed in
/// background mode. A null [allowedProfileId] is foreground
/// mode: everything may resume, as before.
bool hlsJobAllowedForProfile(
  Map<String, dynamic> job,
  String? allowedProfileId,
) {
  if (allowedProfileId == null) return true;
  if (allowedProfileId == hlsJournalDenyAllProfile) return false;
  if (!job.containsKey('profileId')) return false;
  final owner = job['profileId'];
  return owner == null || owner == allowedProfileId;
}

/// Marker value meaning "a restriction exists but could not be
/// proven" (marker present yet empty/corrupt/unreadable):
/// restore NOTHING, manual jobs included. The old behaviour
/// read every marker failure as null = foreground =
/// unrestricted, so a failed marker write silently revived
/// every profile's jobs in a background window (fix2 F3).
const String hlsJournalDenyAllProfile = '\u0000deny-all';

/// Who paused a journaled HLS job, stamped into the job itself
/// (`pauseKind`) so it survives isolate/process death (fix3
/// HIGH2). The two pauses have opposite resume rules and the
/// old single in-isolate `paused` set conflated them: a
/// USER-paused job revived on the next recovery once the
/// isolate restarted (empty set, journal still held the job),
/// while a BACKGROUND-window pause never resumed as long as
/// the isolate stayed alive (its `paused` set refused every
/// restore sync). The marker is the durable truth; the
/// isolate set is only the live stop signal.
const String hlsPauseKindUser = 'user';
const String hlsPauseKindBackground = 'background';

/// The user paused this job: no recovery — foreground, boot,
/// or background window — may revive it. Only an explicit
/// user resume (which re-enqueues a fresh, unmarked job)
/// starts it again.
bool hlsJobUserPaused(Map<String, dynamic> job) =>
    job['pauseKind'] == hlsPauseKindUser;

/// A closing background window paused this job: the next
/// gated window or foreground recovery resumes it, even when
/// the download isolate is still alive and still holds the id
/// in its live paused set.
bool hlsJobBackgroundPaused(Map<String, dynamic> job) =>
    job['pauseKind'] == hlsPauseKindBackground;

/// Whether recovery may auto-resume [job] given its record's
/// paused state. A user marker never resumes. A paused record
/// with NO marker is a legacy pause from before the marker
/// existed — the kind is unprovable, so it fails closed as a
/// user pause (one explicit resume re-queues it) instead of
/// reviving what may have been the user's own pause. A
/// background marker resumes even though the record parks as
/// paused; an unpaused record with no marker is an ordinary
/// interrupted job and resumes as before.
bool hlsJobMayAutoResume(
  Map<String, dynamic> job, {
  required bool recordPaused,
}) {
  if (hlsJobUserPaused(job)) return false;
  if (recordPaused && !hlsJobBackgroundPaused(job)) return false;
  return true;
}

/// Small app-private journal that lets the HLS service restore jobs after its
/// isolate or the app process is restarted.
class HlsDownloadJournal {
  const HlsDownloadJournal(this.directory);

  final Directory directory;

  Future<void> save(Map<String, dynamic> job) async {
    final id = job['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('HLS download job needs an id');
    }

    await directory.create(recursive: true);
    final file = File('${directory.path}/${_fileName(EntityId(id))}.json');
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'job': job,
      }),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  Future<List<Map<String, dynamic>>> pending() async {
    if (!await directory.exists()) return const [];

    final entries = <({int savedAt, Map<String, dynamic> job})>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final envelope = jsonDecode(await entity.readAsString()) as Map;
        final rawJob = envelope['job'];
        final id = rawJob is Map ? rawJob['id'] : null;
        if (rawJob is! Map || id is! String || id.isEmpty) {
          await entity.delete();
          continue;
        }
        entries.add((
          // A corrupt/legacy non-num savedAt must not poison
          // the whole entry: the job id above is already
          // proven valid, so fall back to the existing 0
          // default instead of throwing into the catch below
          // and deleting a resumable job (siklus190).
          savedAt: envelope['savedAt'] is num
              ? (envelope['savedAt'] as num).toInt()
              : 0,
          job: Map<String, dynamic>.from(rawJob),
        ));
      } catch (_) {
        // A malformed journal entry cannot be resumed. Remove it so it does
        // not poison every future service startup.
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
    // Listing order is filesystem-arbitrary; equal savedAt breaks by
    // job id so resume order is the same on every launch.
    final ordered =
        stableSorted<({int savedAt, Map<String, dynamic> job})>(
      entries,
      (a, b) {
        final c = a.savedAt.compareTo(b.savedAt);
        return c != 0
            ? c
            : '${a.job['id'] ?? ''}'.compareTo('${b.job['id'] ?? ''}');
      },
    );
    return [for (final entry in ordered) entry.job];
  }

  /// Background profile restriction shared with the download
  /// isolate: while set, restore only resumes jobs
  /// [hlsJobAllowedForProfile] allows for this profile, so a
  /// background window under one profile never revives another
  /// profile's smart downloads. Cleared on foreground recovery.
  File get _allowedProfileFile =>
      File('${directory.path}/allowed-profile.txt');

  /// Write the restriction marker atomically (tmp + rename, so
  /// the isolate never reads a half-written profile id).
  /// Returns false when the marker could not be proven
  /// written — callers must then NOT start/sync the isolate,
  /// because restore would run unrestricted (fix2 F3).
  /// Clearing with [onlyIfProfile] deletes the marker only
  /// when it still names that profile: a stale window's
  /// finally must not clear a newer window's restriction
  /// (fix2 F3 race).
  Future<bool> setAllowedProfile(
    String? profileId, {
    String? onlyIfProfile,
  }) async {
    try {
      if (profileId == null) {
        if (!await _allowedProfileFile.exists()) return true;
        if (onlyIfProfile != null &&
            await allowedProfile() != onlyIfProfile) {
          return true; // Someone else's marker: leave it.
        }
        await _allowedProfileFile.delete();
        return !await _allowedProfileFile.exists();
      }
      if (profileId.isEmpty || profileId.contains('\n')) return false;
      await directory.create(recursive: true);
      final temporary = File('${_allowedProfileFile.path}.tmp');
      await temporary.writeAsString(profileId, flush: true);
      await temporary.rename(_allowedProfileFile.path);
      // Read back: only a proven marker may gate a restore.
      return await allowedProfile() == profileId;
    } catch (_) {
      return false;
    }
  }

  /// The marker's profile, null when no marker exists
  /// (foreground, unrestricted), or [hlsJournalDenyAllProfile]
  /// when a marker exists but cannot be proven — fail-closed,
  /// never read as unrestricted.
  Future<String?> allowedProfile() async {
    try {
      if (!await _allowedProfileFile.exists()) return null;
      final value = (await _allowedProfileFile.readAsString()).trim();
      if (value.isEmpty || value.contains('\n')) {
        return hlsJournalDenyAllProfile;
      }
      return value;
    } catch (_) {
      return hlsJournalDenyAllProfile;
    }
  }

  /// Stamp (or clear, with null) the pause kind on the
  /// journaled job [id], preserving its savedAt resume order.
  /// Returns false when no such job is journaled — the caller
  /// still stops the live isolate; a job journaled afterwards
  /// is stamped by the enqueue path that finds the record
  /// paused. Atomic tmp + rename like [save], so the isolate
  /// never reads a half-written marker.
  Future<bool> markPaused(EntityId id, String? pauseKind) async {
    try {
      final file = File('${directory.path}/${_fileName(id)}.json');
      if (!await file.exists()) return false;
      final envelope = jsonDecode(await file.readAsString()) as Map;
      final rawJob = envelope['job'];
      if (rawJob is! Map) return false;
      final job = Map<String, dynamic>.from(rawJob);
      if (pauseKind == null) {
        job.remove('pauseKind');
      } else {
        job['pauseKind'] = pauseKind;
      }
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode({'savedAt': envelope['savedAt'], 'job': job}),
        flush: true,
      );
      await temporary.rename(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> remove(EntityId id) async {
    final file = File('${directory.path}/${_fileName(id)}.json');
    final temporary = File('${file.path}.tmp');
    for (final candidate in [file, temporary]) {
      try {
        if (await candidate.exists()) await candidate.delete();
      } catch (_) {}
    }
  }

  static String _fileName(EntityId id) => base64Url.encode(utf8.encode(id));
}
