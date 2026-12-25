import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import 'profile_scope.dart';

/// AY16: two-phase orphan sweep for per-profile rows.
///
/// Deleting a profile used to be a single moment: the delete path
/// swept the `p:<id>::` prefix in a fixed list of open boxes and
/// a hand-wired list of `forgetProfile` calls. Anything outside
/// that moment became a permanent orphan — a profile deleted on
/// another device, a crash mid-delete, a box that happened to be
/// closed, or a per-profile key outside the `p:` schema
/// (`coachSeen:<id>` in the settings box `ui_prefs`,
/// `uses:`/`banner:<id>`, `__master_enabled:<id>`, announcement
/// rows stamped with a `profileId` value, scoped keys in
/// `search_history`/`app_prefs`/`saved_links`/`session_snapshot`
/// which the old list never named).
///
/// This sweep is the susulan: a registry declares, per box, how a
/// key (or a stamped value) names its owning profile. A run
/// combines the live profile ids of EVERY owner on the device
/// (`profiles:` + `recoverable:` + `pending:` + `active:` in the
/// `viewer_profiles` box, plus default/guest), marks orphan keys
/// in a ledger, and deletes a marked key only after [grace] has
/// passed with the profile still absent. The grace period is
/// what protects a profile created offline, not yet synced, or
/// waiting in the recovery list from being swept by a device
/// that simply has not seen it yet. If the profile comes back,
/// its marks are cleared and the clock restarts from zero.
///
/// Fail-closed rules:
///  - No readable `viewer_profiles` box (closed, or a malformed
///    top-level shape) means no sweep at all: without the live
///    set, every row would look orphaned.
///  - Closed registry boxes are counted as skipped, never opened
///    blind: their value type is unknown here, and opening one
///    untyped would break the owner's later typed open. They are
///    swept on a later run once the app has them open (the
///    settings/notification boxes open during bootstrap).
///  - Legacy unprefixed rows belong to the default profile and
///    are never orphans; the default and guest buckets are live.
///  - The ledger stores only a hash of box+key plus the box name
///    and first-seen time — never the key itself, which can
///    embed titles or search queries. Reports are counts per
///    box only: no keys, no profile ids, no content.

enum ProfileKeyPatternKind {
  /// `p:<id>::<legacy>` — [profileScopedKey] rows.
  scopedPrefix,

  /// `<prefix><id>` — out-of-schema keys like `coachSeen:<id>`.
  suffix,

  /// The key names something else; the stored Map value carries
  /// a `profileId` stamp (announcements).
  valueProfileId,
}

class ProfileKeyPattern {
  const ProfileKeyPattern(
    this.boxName,
    this.kind, {
    this.prefix = '',
    this.tombstoneDeletedId = false,
  });

  final String boxName;
  final ProfileKeyPatternKind kind;

  /// For [ProfileKeyPatternKind.suffix]: the literal key prefix
  /// before the profile id.
  final String prefix;

  /// Announcements only: deleting a row also writes the
  /// `deleted:<id>` tombstone [AnnouncementStore.purgeProfile]
  /// writes, so a feed re-fetch cannot resurrect the row under a
  /// recycled profile id.
  final bool tombstoneDeletedId;
}

/// Every box that holds per-profile rows, and how its keys name
/// the owner. A new per-profile store adds its pattern here —
/// the delete path and the orphan sweep share this registry, so
/// the two can never drift apart again.
///
/// Deliberately absent: pure device settings boxes (playback,
/// theme, locale, …) hold no per-profile keys and must survive
/// profile deletion; `subscriptions` is device-scoped with no
/// profile stamp; `profile_lock_<id>` lives in secure storage,
/// not Hive, and keeps its own `forgetDeletedProfile` path;
/// owner+profile stores (echo rate, release subscriptions,
/// local library, personal annotations, plugin records) already
/// purge via the injector on delete and need an owner-aware
/// registry before their orphans can be swept safely.
abstract final class ProfileKeyRegistry {
  static const List<ProfileKeyPattern> patterns = [
    // Scoped `p:<id>::` rows. The first fourteen are the boxes
    // the old delete path named; the rest held scoped keys it
    // never swept.
    ProfileKeyPattern('my_list', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('watch_history', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('read_history', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern(
      'resume_positions',
      ProfileKeyPatternKind.scopedPrefix,
    ),
    ProfileKeyPattern('read_positions', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('list_status', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('list_categories', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern(
      'library_sync_meta',
      ProfileKeyPatternKind.scopedPrefix,
    ),
    ProfileKeyPattern('activity_ledger', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('home_rows_prefs', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('saved_searches', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('ui_prefs', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('title_prefs', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern(
      'foreign_import_library',
      ProfileKeyPatternKind.scopedPrefix,
    ),
    ProfileKeyPattern('search_history', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('app_prefs', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('saved_links', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern('echo_library', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern(
      'smart_collections',
      ProfileKeyPatternKind.scopedPrefix,
    ),
    ProfileKeyPattern('session_snapshot', ProfileKeyPatternKind.scopedPrefix),
    // AY14 RB2: SearchPrefs state, filter presets and smart
    // download prefs are profileScopedKey-keyed too.
    ProfileKeyPattern('search_view_prefs', ProfileKeyPatternKind.scopedPrefix),
    ProfileKeyPattern(
      'search_filter_presets',
      ProfileKeyPatternKind.scopedPrefix,
    ),
    ProfileKeyPattern('download_prefs', ProfileKeyPatternKind.scopedPrefix),
    // Out-of-schema per-profile keys.
    ProfileKeyPattern(
      'ui_prefs',
      ProfileKeyPatternKind.suffix,
      prefix: 'coachSeen:',
    ),
    ProfileKeyPattern(
      'profile_sources',
      ProfileKeyPatternKind.suffix,
      prefix: 'uses:',
    ),
    ProfileKeyPattern(
      'profile_sources',
      ProfileKeyPatternKind.suffix,
      prefix: 'banner:',
    ),
    ProfileKeyPattern(
      'echo_repos',
      ProfileKeyPatternKind.suffix,
      prefix: '__master_enabled:',
    ),
    ProfileKeyPattern(
      'seanime_repos',
      ProfileKeyPatternKind.suffix,
      prefix: '__master_enabled:',
    ),
    // Notifications: rows stamped with the owning profile.
    ProfileKeyPattern(
      'announcements',
      ProfileKeyPatternKind.valueProfileId,
      tombstoneDeletedId: true,
    ),
  ];

  static Set<String> get boxNames => {for (final p in patterns) p.boxName};
}

/// Counts-only outcome of one sweep run. Safe to log verbatim:
/// box names and numbers, never keys, profile ids or content.
class ProfileOrphanSweepReport {
  const ProfileOrphanSweepReport({
    required this.aborted,
    required this.liveProfiles,
    required this.scannedBoxes,
    required this.skippedClosedBoxes,
    required this.markedByBox,
    required this.deletedByBox,
    required this.clearedMarks,
  });

  const ProfileOrphanSweepReport.aborted()
    : aborted = true,
      liveProfiles = 0,
      scannedBoxes = 0,
      skippedClosedBoxes = 0,
      markedByBox = const {},
      deletedByBox = const {},
      clearedMarks = 0;

  /// True when the live set could not be read and nothing ran.
  final bool aborted;
  final int liveProfiles;
  final int scannedBoxes;

  /// Registry boxes that were closed and therefore not scanned.
  final int skippedClosedBoxes;
  final Map<String, int> markedByBox;
  final Map<String, int> deletedByBox;

  /// Ledger marks dropped because the profile is live again (or
  /// the key is already gone).
  final int clearedMarks;

  int get marked => markedByBox.values.fold(0, (a, b) => a + b);
  int get deleted => deletedByBox.values.fold(0, (a, b) => a + b);

  @override
  String toString() =>
      'ProfileOrphanSweep(aborted=$aborted live=$liveProfiles '
      'scanned=$scannedBoxes skippedClosed=$skippedClosedBoxes '
      'marked=$markedByBox deleted=$deletedByBox '
      'clearedMarks=$clearedMarks)';
}

abstract final class ProfileOrphanSweep {
  /// Ledger box: hash(box+key) -> [firstSeenMillis, boxName].
  /// Not in any backup/sync allowlist; marks are device-local.
  static const String ledgerBoxName = 'profile_orphan_sweep';

  /// How long an orphan must stay orphaned before deletion.
  static const Duration grace = Duration(days: 7);

  /// Most recent run's counts, for observability surfaces.
  static ProfileOrphanSweepReport? lastReport;

  static bool _running = false;

  /// Live profile ids across every owner on this device, or
  /// null when the registry box is unreadable (fail-closed).
  /// [profilesBoxName] comes from the box owner
  /// (`ViewerProfileStore.boxName`); this file must not declare
  /// a second owner for that box.
  static Set<String>? liveProfileIds(String profilesBoxName) {
    if (!Hive.isBoxOpen(profilesBoxName)) return null;
    final box = _openBox(profilesBoxName);
    if (box == null) return null;
    final live = <String>{kDefaultProfileId.value, kGuestProfileId.value};
    try {
      for (final key in box.keys) {
        if (key is! String) continue;
        if (key.startsWith('profiles:') || key.startsWith('recoverable:')) {
          final raw = box.get(key);
          if (raw is! List) return null;
          for (final entry in raw) {
            if (entry is Map && entry['id'] is String) {
              live.add(entry['id'] as String);
            }
          }
        } else if (key.startsWith('pending:')) {
          final raw = box.get(key);
          if (raw is Map) {
            live.addAll(raw.keys.whereType<String>());
          } else if (raw is List) {
            live.addAll(raw.whereType<String>());
          } else {
            return null;
          }
        } else if (key.startsWith('active:')) {
          final raw = box.get(key);
          if (raw is String && raw.isNotEmpty) live.add(raw);
        }
      }
    } catch (_) {
      return null;
    }
    return live;
  }

  /// One two-phase run. Never throws: any failure aborts the run
  /// with the rows untouched.
  static Future<ProfileOrphanSweepReport> run({
    required String profilesBoxName,
    DateTime? now,
    Duration gracePeriod = grace,
    Set<String> extraLiveIds = const {},
  }) async {
    if (_running) return lastReport ?? const ProfileOrphanSweepReport.aborted();
    _running = true;
    try {
      final report = await _run(
        profilesBoxName: profilesBoxName,
        now: now ?? DateTime.now(),
        gracePeriod: gracePeriod,
        extraLiveIds: extraLiveIds,
      );
      lastReport = report;
      return report;
    } catch (_) {
      const report = ProfileOrphanSweepReport.aborted();
      lastReport = report;
      return report;
    } finally {
      _running = false;
    }
  }

  static Future<ProfileOrphanSweepReport> _run({
    required String profilesBoxName,
    required DateTime now,
    required Duration gracePeriod,
    required Set<String> extraLiveIds,
  }) async {
    final live = liveProfileIds(profilesBoxName);
    if (live == null) return const ProfileOrphanSweepReport.aborted();
    live.addAll(extraLiveIds);
    // Scoped keys embed hiveKey(id, maxBytes: 96): a live id
    // longer than that appears hashed, and must still match.
    final liveScoped = {
      for (final id in live) hiveKey(id, maxBytes: 96),
    };

    final ledger = await openBoxSafely<dynamic>(ledgerBoxName);
    final markedByBox = <String, int>{};
    final deletedByBox = <String, int>{};
    var scanned = 0;
    var skippedClosed = 0;
    final orphanHashes = <String>{};
    final scannedBoxNames = <String>{};

    for (final boxName in ProfileKeyRegistry.boxNames) {
      if (!Hive.isBoxOpen(boxName)) {
        skippedClosed++;
        continue;
      }
      final box = _openBox(boxName);
      if (box == null) {
        skippedClosed++;
        continue;
      }
      scanned++;
      scannedBoxNames.add(boxName);
      final patterns = ProfileKeyRegistry.patterns
          .where((p) => p.boxName == boxName)
          .toList();
      for (final key in box.keys.toList()) {
        if (key is! String) continue;
        final pattern = _orphanPattern(
          patterns,
          box: box,
          key: key,
          live: live,
          liveScoped: liveScoped,
        );
        if (pattern == null) continue;
        final hash = _hash(boxName, key);
        orphanHashes.add(hash);
        final rawMark = ledger.get(hash);
        final firstSeen = rawMark is List && rawMark.isNotEmpty
            ? rawMark.first
            : null;
        if (firstSeen is! int || firstSeen > now.millisecondsSinceEpoch) {
          // Phase one (or a clock-skewed mark): (re)start the
          // grace clock, delete nothing.
          await ledger.put(hash, [now.millisecondsSinceEpoch, boxName]);
          markedByBox[boxName] = (markedByBox[boxName] ?? 0) + 1;
          continue;
        }
        final age = now.millisecondsSinceEpoch - firstSeen;
        if (age < gracePeriod.inMilliseconds) continue;
        // Phase two: still orphaned after the full grace.
        await _deleteRow(box, pattern, key, now);
        await ledger.delete(hash);
        deletedByBox[boxName] = (deletedByBox[boxName] ?? 0) + 1;
      }
    }

    // Marks whose key is no longer an orphan in a scanned box
    // (profile revived, or the row was deleted meanwhile) are
    // cleared so a later disappearance restarts the grace clock.
    // Marks for closed boxes stay: unverifiable is not revived.
    var cleared = 0;
    for (final hash in ledger.keys.toList()) {
      if (hash is! String || orphanHashes.contains(hash)) continue;
      final rawMark = ledger.get(hash);
      final boxName = rawMark is List && rawMark.length > 1
          ? rawMark[1]
          : null;
      if (boxName is String && scannedBoxNames.contains(boxName)) {
        await ledger.delete(hash);
        cleared++;
      }
    }

    return ProfileOrphanSweepReport(
      aborted: false,
      liveProfiles: live.length,
      scannedBoxes: scanned,
      skippedClosedBoxes: skippedClosed,
      markedByBox: markedByBox,
      deletedByBox: deletedByBox,
      clearedMarks: cleared,
    );
  }

  /// Immediate purge of one deleted profile across the whole
  /// registry — the delete() path. Same patterns as the sweep,
  /// no grace: the user just deleted this profile here. Closed
  /// boxes are left for the two-phase sweep once they open.
  /// Returns how many rows were deleted.
  static Future<int> purgeProfileNow(ProfileId profileId) async {
    if (profileId == kDefaultProfileId || profileId == kGuestProfileId) {
      return 0;
    }
    var deleted = 0;
    for (final boxName in ProfileKeyRegistry.boxNames) {
      // AY18 RB2: one box failing must not cut the sweep of
      // the boxes after it.
      try {
        deleted += await _purgeProfileBox(boxName, profileId);
      } catch (_) {
        // Best effort per box; remaining boxes still sweep.
      }
    }
    return deleted;
  }

  /// AY18 RB2: a closed box used to be skipped silently, so
  /// its rows resurrected when the profile id was reused. A
  /// closed box that exists on disk is opened with its
  /// production type, swept and closed again. Deliberately
  /// NOT openBoxSafely: quarantining an unreadable box would
  /// empty every other profile's rows in it. A box that
  /// never existed is not created.
  static const Set<String> _mapBoxNames = {
    'my_list',
    'watch_history',
    'read_history',
    'resume_positions',
    'read_positions',
    'activity_ledger',
    'title_prefs',
    'foreign_import_library',
    'session_snapshot',
  };

  static Future<int> _purgeProfileBox(
    String boxName,
    ProfileId profileId,
  ) async {
    Box? opened;
    var wrongTypeRetry = false;
    dynamic box;
    if (Hive.isBoxOpen(boxName)) {
      box = _openBox(boxName);
    } else {
      if (!await Hive.boxExists(boxName)) return 0;
      if (Hive.isBoxOpen(boxName)) {
        box = _openBox(boxName);
      } else {
        try {
          opened = _mapBoxNames.contains(boxName)
              ? await Hive.openBox<Map>(boxName)
              : await Hive.openBox(boxName);
        } catch (_) {
          if (Hive.isBoxOpen(boxName)) {
            box = _openBox(boxName);
          } else {
            try {
              opened = await Hive.openBox(boxName);
              wrongTypeRetry = _mapBoxNames.contains(boxName);
            } catch (_) {
              return 0;
            }
          }
        }
        box ??= opened;
      }
    }
    if (box == null) return 0;
    try {
      var deleted = 0;
      final patterns = ProfileKeyRegistry.patterns
          .where((p) => p.boxName == boxName)
          .toList();
      for (final key in box.keys.toList()) {
        if (key is! String) continue;
        for (final pattern in patterns) {
          if (_ownedBy(pattern, box: box, key: key, profileId: profileId)) {
            await _deleteRow(box, pattern, key, DateTime.now());
            deleted++;
            break;
          }
        }
      }
      return deleted;
    } finally {
      // AY19 RB2: close only a wrong-type dynamic-retry box.
      // Closing a production-typed box races a concurrent
      // owner open of the same instance (Hive has no
      // refcount) and breaks the owner's next write.
      if (wrongTypeRetry && opened != null && opened.isOpen) {
        await opened.close();
      }
    }
  }

  static ProfileKeyPattern? _orphanPattern(
    List<ProfileKeyPattern> patterns, {
    required dynamic box,
    required String key,
    required Set<String> live,
    required Set<String> liveScoped,
  }) {
    for (final pattern in patterns) {
      final owner = _ownerOf(pattern, box: box, key: key);
      if (owner == null) continue;
      final alive = pattern.kind == ProfileKeyPatternKind.scopedPrefix
          ? liveScoped.contains(owner)
          : live.contains(owner);
      if (!alive) return pattern;
    }
    return null;
  }

  static bool _ownedBy(
    ProfileKeyPattern pattern, {
    required dynamic box,
    required String key,
    required ProfileId profileId,
  }) {
    final owner = _ownerOf(pattern, box: box, key: key);
    if (owner == null) return false;
    return pattern.kind == ProfileKeyPatternKind.scopedPrefix
        ? owner == hiveKey(profileId.value, maxBytes: 96)
        : owner == profileId.value;
  }

  /// The profile id a key/value names, or null when this pattern
  /// does not claim the key at all (device rows, legacy rows,
  /// unknown shapes — all left untouched).
  static String? _ownerOf(
    ProfileKeyPattern pattern, {
    required dynamic box,
    required String key,
  }) {
    switch (pattern.kind) {
      case ProfileKeyPatternKind.scopedPrefix:
        if (!key.startsWith('p:')) return null;
        final rest = key.substring(2);
        final sep = rest.indexOf('::');
        if (sep <= 0) return null;
        return rest.substring(0, sep);
      case ProfileKeyPatternKind.suffix:
        if (!key.startsWith(pattern.prefix)) return null;
        final id = key.substring(pattern.prefix.length);
        // Profile ids never contain ':'; anything else is some
        // other store's key shape sharing the prefix.
        if (id.isEmpty || id.contains(':')) return null;
        return id;
      case ProfileKeyPatternKind.valueProfileId:
        final raw = box.get(key);
        if (raw is! Map) return null;
        final id = raw['profileId'];
        if (id is! String || id.isEmpty) return null;
        return id;
    }
  }

  static Future<void> _deleteRow(
    dynamic box,
    ProfileKeyPattern pattern,
    String key,
    DateTime now,
  ) async {
    if (pattern.tombstoneDeletedId) {
      final raw = box.get(key);
      final id = raw is Map ? (raw['id'] ?? '').toString() : '';
      await box.delete(key);
      if (id.isNotEmpty) {
        await box.put(hiveKey('deleted:$id'), [
          id,
          now.millisecondsSinceEpoch,
        ]);
      }
      return;
    }
    await box.delete(key);
  }

  static String _hash(String boxName, String key) =>
      sha256.convert(utf8.encode('$boxName\u0000$key')).toString();

  /// The already-open box regardless of its value type; a
  /// mismatched `Hive.box<E>(name)` throws for typed boxes.
  static dynamic _openBox(String name) {
    try {
      return Hive.box<Map>(name);
    } catch (_) {
      /* not a Box<Map> */
    }
    try {
      return Hive.box<String>(name);
    } catch (_) {
      /* not a Box<String> */
    }
    try {
      return Hive.box(name);
    } catch (_) {
      /* not a Box<dynamic> */
    }
    try {
      return Hive.box<Object?>(name);
    } catch (_) {
      /* not a Box<Object?> */
    }
    try {
      return Hive.box<Object>(name);
    } catch (_) {
      return null;
    }
  }
}
