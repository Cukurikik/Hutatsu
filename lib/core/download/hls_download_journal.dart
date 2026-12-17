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
          savedAt: (envelope['savedAt'] as num?)?.toInt() ?? 0,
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
