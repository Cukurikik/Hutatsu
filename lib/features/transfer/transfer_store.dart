import 'dart:async';
import 'dart:convert';

import 'package:hive/hive.dart';

import '../../core/hive/hive_key.dart';
import '../../core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_payload.dart';
import 'transfer_protocol.dart';

/// Hive adapter for transfer: profile-filtered snapshots out, atomic
/// plan commits in.
///
/// Commit protocol (stage → snapshot → writes → mark applied):
/// 1. If the transfer id is already marked applied, return without
///    touching anything (ack-lost retries are idempotent).
/// 2. Snapshot the previous value (or absence) of every key the plan
///    will write into a journal box. If the snapshot cannot be
///    written, the commit does not start.
/// 3. Apply writes one by one. Any failure rolls every touched key
///    back to the snapshot, so the store is wholly before or wholly
///    after — never a mixture.
/// 4. Mark the transfer id applied and clear the journal entry.
/// A crash between 2 and 4 leaves the journal entry behind;
/// [recoverPending] at next use rolls it back to the snapshot and
/// reports the recovered id, so the user can simply run the transfer
/// again with a fresh QR code.
class TransferHiveStore {
  TransferHiveStore({
    this.journalBoxName = 'transfer_journal',
    void Function(int step)? faultInjector,
  }) : _faultInjector = faultInjector;

  final String journalBoxName;

  /// Test seam: throws at a chosen write step to prove rollback.
  final void Function(int step)? _faultInjector;

  static const List<String> _libraryBoxes = [
    'my_list',
    'watch_history',
    'read_history',
    'read_positions',
    'list_status',
  ];

  /// The already-open box for [name] whatever type it was opened
  /// with (same problem SettingsBackup solves), or null if closed.
  dynamic _openBox(String name) {
    if (!Hive.isBoxOpen(name)) return null;
    try {
      return Hive.box<Map>(name);
    } catch (_) {
      // Not a Box<Map>; try the other shapes below.
    }
    try {
      return Hive.box<String>(name);
    } catch (_) {
      // Not a Box<String> either.
    }
    try {
      return Hive.box(name);
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> _boxForWrite(String name) async {
    final open = _openBox(name);
    if (open != null) return open;
    return Hive.openBox(name);
  }

  Map<String, dynamic> _rowMap(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  /// A bucket id that may own scoped keys: the default profile,
  /// the guest bucket, or a strictly valid profile id. Anything
  /// else (e.g. containing `::`) prefix-collides with another
  /// profile's bucket and owns nothing.
  bool _validBucket(String profileId) =>
      profileId == kDefaultProfileId ||
      profileId == kGuestProfileId ||
      isValidProfileId(profileId);

  /// Rows of [box] owned by [profileId], identity-bearing only.
  /// Metadata rows (pending-sync markers, seed flags) have no
  /// source/id identity and never travel.
  List<Map<String, dynamic>> _ownedRows(
    String boxName,
    String profileId,
    String idField,
  ) {
    if (!_validBucket(profileId)) return const [];
    final box = _openBox(boxName);
    if (box == null) return const [];
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      if (key is! String ||
          !profileOwnsKey(key, ProfileId(profileId))) {
        continue;
      }
      final row = _rowMap(box.get(key));
      final source = row['sourceId'];
      final id = row[idField];
      if (source is! String || source.isEmpty || id is! String || id.isEmpty) {
        continue;
      }
      // Prefix ownership alone collides: `p:a::` is a prefix of
      // profile `a::b`'s keys. A row belongs to this bucket only
      // when its key remainder is exactly its own identity key
      // (or a legacy remainder without the `::` separator).
      final prefix = profileId == kDefaultProfileId
          ? ''
          : profileScopePrefix(ProfileId(profileId));
      final remainder = key.substring(prefix.length);
      final identity = '$source::$id';
      if (remainder != identity &&
          remainder != hiveKey(identity) &&
          remainder.contains('::')) {
        continue;
      }
      out.add(row);
    }
    return out;
  }

  /// Keyed rows (`read_positions`, `list_status`) owned by the
  /// profile, with the profile prefix stripped so the receiver can
  /// re-scope them to its chosen target profile. This is also the
  /// sender-side profile filter: another profile's rows are not in
  /// the snapshot at all.
  List<Map<String, dynamic>> _ownedKeyed(
    String boxName,
    String profileId, {
    required bool statusOnly,
    List<Map<String, dynamic>> profiles = const [],
    Set<String> proofIdentities = const {},
  }) {
    if (!_validBucket(profileId)) return const [];
    final box = _openBox(boxName);
    if (box == null) return const [];
    final prefix = profileId == kDefaultProfileId
        ? ''
        : profileScopePrefix(ProfileId(profileId));
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      // Prefix guard: the key must be a string under exactly this
      // bucket's prefix (or unprefixed for default) before any
      // stripping happens.
      if (key is! String ||
          !profileOwnsKey(key, ProfileId(profileId)) ||
          (prefix.isNotEmpty && !key.startsWith(prefix))) {
        continue;
      }
      final legacyKey = prefix.isEmpty
          ? key
          : key.substring(prefix.length);
      if (legacyKey.isEmpty || legacyKey.startsWith('p:')) continue;
      // Longest-owner wins: `p:a::b::legacy` is bucket `a::b`'s
      // row when that legacy profile exists, not profile `a`'s
      // keyed row `b::legacy`. Exporting it under `a` would leak
      // the other profile's rows into the payload.
      final ownedByLonger = profiles.any((profile) {
        final id = profile['id'];
        return id is String &&
            id != profileId &&
            id.contains(':') &&
            key.startsWith('p:$id::');
      });
      if (ownedByLonger) continue;
      // Orphan legacy bucket: `p:a::b::s::9` under profile `a`
      // leaves remainder `b::s::9`, one `::` segment more than a
      // keyed key of this shape may carry. Reject the excess
      // even when `a::b` is no longer a registered profile, so
      // orphan rows never leak into `a`'s export.
      if (transferKeyedKeyHasExcessSegments(
        statusOnly ? 'listStatus' : 'readPositions',
        legacyKey,
      )) {
        continue;
      }
      final value = box.get(key);
      if (statusOnly) {
        // Ambiguous short remainder: `p:a::b::legacy` is either
        // profile a's status for title `b::legacy` or orphan
        // bucket `a::b`'s status for `legacy`, and the bare
        // status string cannot tell them apart. Export it only
        // when a library row in this same bucket proves the
        // identity `b::legacy` belongs here; otherwise withhold
        // it rather than leak another bucket's row. Default
        // bucket keys are unambiguous (orphan buckets are `p:`),
        // and a hashed `h:` remainder names no orphan segment.
        if (profileId != kDefaultProfileId &&
            legacyKey.contains('::') &&
            !legacyKey.startsWith('h:') &&
            !proofIdentities.contains(legacyKey)) {
          continue;
        }
        if (value is String) out.add({'key': legacyKey, 'status': value});
      } else if (value is Map) {
        // An embedded `key` that disagrees with the Hive key
        // remainder is the orphan-bucket tell (`p:a::b::chap`
        // carrying embedded `chap`): reject the row instead of
        // re-scoping it into this profile. A matching or absent
        // embedded key exports under the real Hive key.
        final embedded = value['key'];
        if (embedded != null && embedded != legacyKey) continue;
        out.add({..._rowMap(value), 'key': legacyKey});
      }
    }
    return out;
  }

  /// Transferable snapshot of [profileId] on this device.
  /// [profiles]/[profilesKey] describe the receiver's profile list
  /// when this snapshot is the merge target.
  TransferSnapshot snapshot({
    required Map<String, dynamic> profile,
    List<Map<String, dynamic>> profiles = const [],
    String profilesKey = '',
    String? dataProfileId,
  }) {
    // Effective bucket: a signed-out guest's data lives under
    // kGuestProfileId even though the selected profile definition
    // is the account's default; exporting/importing through the
    // profile id would read/write the account bucket.
    final rawId = profile['id'];
    final profileId =
        dataProfileId ??
        (rawId is String && rawId.isNotEmpty ? rawId : kDefaultProfileId);
    final settings = <String, Map<String, dynamic>>{};
    for (final entry in transferSettingsAllowlist.entries) {
      final box = _openBox(entry.key);
      if (box == null) continue;
      final values = <String, dynamic>{};
      for (final key in entry.value) {
        final value = box.get(key);
        if (value != null) values[key] = value;
      }
      if (values.isNotEmpty) settings[entry.key] = values;
    }
    final myList = _ownedRows('my_list', profileId, 'id');
    final history = _ownedRows('watch_history', profileId, 'showId');
    final readHistory = _ownedRows('read_history', profileId, 'showId');
    // Identities proven to belong to this bucket by an embedded
    // source/id pair; the proof ambiguous list-status remainders
    // need before they may export (see _ownedKeyed).
    final proofIdentities = <String>{
      for (final row in myList) '${row['sourceId']}::${row['id']}',
      for (final row in history) '${row['sourceId']}::${row['showId']}',
      for (final row in readHistory) '${row['sourceId']}::${row['showId']}',
    };
    return TransferSnapshot(
      profile: profile,
      myList: myList,
      history: history,
      readHistory: readHistory,
      readPositions: _ownedKeyed(
        'read_positions',
        profileId,
        statusOnly: false,
        profiles: profiles,
      ),
      listStatus: _ownedKeyed(
        'list_status',
        profileId,
        statusOnly: true,
        profiles: profiles,
        proofIdentities: proofIdentities,
      ),
      settings: settings,
      profiles: profiles,
      profilesKey: profilesKey,
      bucketId: profileId,
    );
  }

  Future<Box> _journal() async {
    final open = _openBox(journalBoxName);
    if (open is Box) return open;
    return Hive.openBox(journalBoxName);
  }

  String _appliedKey(String transferId) => 'applied:$transferId';
  String _pendingKey(String transferId) => 'pending:$transferId';

  /// True when this transfer id was already committed here.
  Future<bool> alreadyApplied(String transferId) async =>
      (await _journal()).containsKey(_appliedKey(transferId));

  /// A journal snapshot value must be plain Hive-shaped data:
  /// scalars, strings, and bounded lists/maps of the same. A
  /// crafted journal must not be able to write arbitrary objects
  /// (or unbounded structures) into a box during recovery.
  bool _validJournalValue(Object? value, int depth) {
    if (depth > 12) return false;
    if (value == null || value is bool) return true;
    if (value is num) return value.isFinite;
    if (value is String) return value.length <= 1048576;
    if (value is List) {
      return value.length <= 100000 &&
          value.every((item) => _validJournalValue(item, depth + 1));
    }
    if (value is Map) {
      return value.length <= 10000 &&
          value.entries.every(
            (entry) =>
                entry.key is String &&
                (entry.key as String).length <= 1024 &&
                _validJournalValue(entry.value, depth + 1),
          );
    }
    return false;
  }

  /// Whole-snapshot shape check, run before ANY rollback write:
  /// every entry must name an allowlisted writable box (never
  /// e.g. an auth/token box), a bounded key, a boolean `existed`,
  /// a plain-data value, and no box+key may repeat. One bad entry
  /// invalidates the snapshot as a whole, so recovery can never
  /// half-apply a crafted journal.
  /// Profile definitions currently stored under [key], for the
  /// legacy-id round-trip rule: only ids already here may appear
  /// in a written/restored list.
  Future<List<Map<String, dynamic>>> _existingProfiles(String key) async {
    try {
      final box = await _boxForWrite('viewer_profiles');
      final value = box.get(key);
      if (value is List) {
        return [
          for (final entry in value)
            if (entry is Map) Map<String, dynamic>.from(entry),
        ];
      }
    } catch (_) {
      // Unreadable profile box: no legacy id is proven existing.
    }
    return const [];
  }

  /// Every profile definition stored on this device, across
  /// owner keys: the context that tells a Kids bucket and a
  /// hashed long-id bucket from an invented bucket segment.
  Future<List<Map<String, dynamic>>> _allProfiles() async {
    final out = <Map<String, dynamic>>[];
    try {
      final box = await _boxForWrite('viewer_profiles');
      for (final key in box.keys) {
        if (key is String && key.startsWith('profiles:')) {
          out.addAll(await _existingProfiles(key));
        }
      }
    } catch (_) {
      // Unreadable profile box: no bucket is proven Kids/hashed.
    }
    return out;
  }

  bool _validJournalSnapshot(
    Object? snapshot, {
    Map<String, List<Map<String, dynamic>>> existingProfilesByKey = const {},
    List<Map<String, dynamic>> knownProfiles = const [],
  }) {
    if (snapshot is! List || snapshot.length > 200000) return false;
    final seen = <String>{};
    for (final entry in snapshot) {
      if (entry is! Map) return false;
      final boxName = entry['box'];
      final key = entry['key'];
      if (boxName is! String ||
          !writableBoxes.contains(boxName) ||
          key is! String ||
          key.isEmpty ||
          key.length > 1024 ||
          entry['existed'] is! bool ||
          !seen.add('$boxName\u0000$key')) {
        return false;
      }
      if (entry['existed'] == true &&
          !_validJournalValue(entry['value'], 0)) {
        return false;
      }
      // Per-box is not enough: the key itself and the value shape
      // must be ones a real commit could have snapshotted, so a
      // crafted journal cannot restore e.g. an external-player
      // package, a forged profile list, or a row into a Kids
      // bucket under a mismatched identity.
      if (!isValidJournalRestore(
        boxName,
        key,
        entry['value'],
        existed: entry['existed'] == true,
        existingProfiles: existingProfilesByKey[key] ?? const [],
        knownProfiles: knownProfiles,
        addedProfileId: entry['addedProfileId'] is String
            ? entry['addedProfileId'] as String
            : null,
      )) {
        return false;
      }
    }
    return true;
  }

  /// [_validJournalSnapshot] with the existing-profile context
  /// loaded, so a journal restoring a list that contains a
  /// pre-existing legacy profile validates, while one inventing
  /// a legacy id does not.
  Future<bool> _checkedJournalSnapshot(Object? snapshot) async {
    final byKey = <String, List<Map<String, dynamic>>>{};
    final known = await _allProfiles();
    if (snapshot is List) {
      for (final entry in snapshot) {
        if (entry is Map &&
            entry['box'] == 'viewer_profiles' &&
            entry['key'] is String) {
          byKey[entry['key'] as String] = await _existingProfiles(
            entry['key'] as String,
          );
          // Definitions the journal itself names (the previous
          // list) also identify Kids/hashed buckets its rows
          // restore into.
          final value = entry['value'];
          if (value is List) {
            known.addAll([
              for (final profile in value)
                if (profile is Map) Map<String, dynamic>.from(profile),
            ]);
          }
        }
      }
    }
    return _validJournalSnapshot(
      snapshot,
      existingProfilesByKey: byKey,
      knownProfiles: known,
    );
  }

  Future<void> _rollback(List<dynamic> snapshot) async {
    if (!await _checkedJournalSnapshot(snapshot)) {
      throw const FormatException('journal entry');
    }
    for (final entry in snapshot.reversed) {
      final record = Map<String, dynamic>.from(entry as Map);
      final box = await _boxForWrite(record['box'] as String);
      if (record['existed'] == true) {
        await box.put(record['key'], record['value']);
      } else {
        await box.delete(record['key']);
      }
    }
  }

  /// How many applied transfer ids the journal remembers for
  /// ack-lost idempotence. Older entries are pruned at commit and
  /// recovery time so the journal cannot grow without bound.
  static const int maxAppliedEntries = 64;

  Future<void> _pruneApplied(Box journal) async {
    final applied = <(String, int)>[];
    for (final key in journal.keys) {
      final name = '$key';
      if (!name.startsWith('applied:')) continue;
      final value = journal.get(name);
      final atMs = value is Map && value['atMs'] is num
          ? (value['atMs'] as num).toInt()
          : 0;
      applied.add((name, atMs));
    }
    if (applied.length <= maxAppliedEntries) return;
    applied.sort((a, b) => a.$2.compareTo(b.$2));
    for (final entry in applied.take(applied.length - maxAppliedEntries)) {
      await journal.delete(entry.$1);
    }
  }

  /// Rolls back every journal entry left by a crash mid-commit.
  /// Returns the last recovered transfer id, or null when nothing
  /// was pending. An entry whose commit actually finished (applied
  /// mark present) is simply cleared — and never blocks recovery of
  /// a later pending entry. Called at boot (after Hive is ready)
  /// and again when the transfer screen opens.
  /// In-flight recovery per journal box, shared across instances:
  /// boot recovery that times out must not become an orphan racing
  /// the transfer screen's (or a commit's) recovery — later
  /// callers join the same run instead of starting a second one.
  static final Map<String, Future<String?>> _recoveryInFlight = {};

  /// One serial lock per journal box, shared across instances:
  /// commit and recovery can never interleave, so a recovery that
  /// starts after a commit's pending journal lands cannot roll
  /// the commit back mid-flight, and two commits cannot snapshot
  /// over each other.
  static final Map<String, Future<void>> _locks = {};

  Future<T> _withLock<T>(Future<T> Function() body) async {
    final previous = _locks[journalBoxName] ?? Future<void>.value();
    final gate = Completer<void>();
    _locks[journalBoxName] = gate.future;
    try {
      await previous;
      return await body();
    } finally {
      gate.complete();
      if (identical(_locks[journalBoxName], gate.future)) {
        _locks.remove(journalBoxName);
      }
    }
  }

  Future<String?> recoverPending() {
    final running = _recoveryInFlight[journalBoxName];
    if (running != null) return running;
    final future = _withLock(_recoverPending);
    _recoveryInFlight[journalBoxName] = future;
    return future.whenComplete(() {
      if (identical(_recoveryInFlight[journalBoxName], future)) {
        _recoveryInFlight.remove(journalBoxName);
      }
    });
  }

  Future<String?> _recoverPending() async {
    final Box journal;
    try {
      journal = await _journal();
    } catch (_) {
      // Hive not ready yet (early boot / widget tests): nothing to
      // recover through this path; commit still fails loudly.
      return null;
    }
    String? recovered;
    for (final key in journal.keys.toList()) {
      final name = '$key';
      if (!name.startsWith('pending:')) continue;
      final transferId = name.substring('pending:'.length);
      try {
        if (journal.containsKey(_appliedKey(transferId))) {
          await journal.delete(name);
          continue;
        }
        final snapshot = journal.get(name);
        if (snapshot is! List) {
          // Corrupt journal entry: it cannot be rolled back, so
          // drop it without claiming a recovery, and never let it
          // block the entries behind it.
          await journal.delete(name);
          continue;
        }
        await _rollback(snapshot);
        await journal.delete(name);
        recovered = transferId;
      } catch (_) {
        // One damaged entry (bad shape, box failure) must not
        // block recovery of the rest. A shape-corrupt entry is
        // dropped unclaimed; an entry whose rollback failed for
        // another reason stays for the next attempt, which is
        // idempotent because it restores the same snapshot.
        try {
          final snapshot = journal.get(name);
          if (!await _checkedJournalSnapshot(snapshot)) {
            await journal.delete(name);
          }
        } catch (_) {
          // Journal itself unreadable; move on to the next entry.
        }
        continue;
      }
    }
    try {
      await _pruneApplied(journal);
    } catch (_) {
      // Pruning is housekeeping; recovery already happened.
    }
    return recovered;
  }

  Map<String, dynamic> _addedProfileMarker(
    Object? previous,
    Object? next,
  ) {
    Set<String> idsOf(Object? value) => {
      if (value is List)
        for (final entry in value)
          if (entry is Map && entry['id'] is String) entry['id'] as String,
    };
    final added = idsOf(next).difference(idsOf(previous));
    return added.length == 1
        ? {'addedProfileId': added.single}
        : const {};
  }

  /// Rolls [snapshot] back and clears the pending journal entry.
  /// If rollback itself fails, the pending entry stays so the
  /// next recovery run retries it (restoring the same snapshot
  /// is idempotent).
  Future<void> _rollbackAndClear(
    Box journal,
    String transferId,
    List<Map<String, dynamic>> snapshot,
  ) async {
    try {
      await _rollback(snapshot);
    } catch (_) {
      return;
    }
    try {
      await journal.delete(_pendingKey(transferId));
    } catch (_) {
      // Leftover pending with no applied mark: recovery retries
      // the same rollback, which is a no-op by then.
    }
  }

  /// Atomically commits [plan]. Returns true when applied now,
  /// false when this transfer id had already been applied.
  /// Any failure leaves the store exactly as before and rethrows.
  ///
  /// [revalidate], when given, runs INSIDE the commit lock after
  /// recovery, and again after the snapshot/journal write,
  /// immediately before the first write: the preview the user
  /// approved must still match current state at commit time, not
  /// merely when it was checked before queueing for the lock.
  /// Each key is also re-read right before its write and compared
  /// with the snapshot. Returning false (or a key that changed
  /// since the snapshot) refuses with `preview_stale`. Honest
  /// limit: the lock serializes transfer commits/recovery only,
  /// not other app writers, so a change landing between a key's
  /// re-read and its awaited put can still be overwritten; this
  /// narrows the TOCTOU window, it does not eliminate it.
  Future<bool> commitPlan(
    TransferMergePlan plan, {
    bool Function()? revalidate,
  }) => _withLock(() => _commitPlanLocked(plan, revalidate: revalidate));

  Future<bool> _commitPlanLocked(
    TransferMergePlan plan, {
    bool Function()? revalidate,
  }) async {
    // Never race a boot/screen recovery rollback: run it first,
    // inside the same lock so nothing interleaves with the commit.
    await _recoverPending();
    if (revalidate != null && !revalidate()) {
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }
    // A plan may only write allowlisted box+key+value shapes,
    // however it was constructed; anything else is refused
    // before any snapshot.
    final existingByKey = <String, List<Map<String, dynamic>>>{};
    final knownProfiles = await _allProfiles();
    for (final write in plan.writes) {
      if (write.box == 'viewer_profiles') {
        existingByKey[write.key] = await _existingProfiles(write.key);
        // A profile this plan creates (e.g. a Kids or long-id
        // profile) identifies its own bucket for the row writes
        // landing in it.
        final value = write.value;
        if (value is List) {
          knownProfiles.addAll([
            for (final profile in value)
              if (profile is Map) Map<String, dynamic>.from(profile),
          ]);
        }
      }
    }
    if (plan.writes.any(
      (write) =>
          !writableBoxes.contains(write.box) ||
          !isValidTransferWrite(
            write.box,
            write.key,
            write.value,
            existingProfiles: existingByKey[write.key] ?? const [],
            knownProfiles: knownProfiles,
          ),
    )) {
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    final journal = await _journal();
    if (journal.containsKey(_appliedKey(plan.transferId))) return false;

    // Snapshot phase: resolve every box and record previous values
    // before the first write. A failure here aborts untouched.
    final snapshot = <Map<String, dynamic>>[];
    final boxes = <String, dynamic>{};
    final snapshotted = <String>{};
    for (final write in plan.writes) {
      final box = boxes[write.box] ??= await _boxForWrite(write.box);
      // One snapshot entry per box+key (the pre-commit value),
      // even if a plan writes the same key twice.
      if (!snapshotted.add('${write.box}\u0000${write.key}')) continue;
      final previous = box.get(write.key);
      snapshot.add({
        'box': write.box,
        'key': write.key,
        'existed': box.containsKey(write.key),
        'value': previous,
        // Record the one profile this plan adds, so a journal
        // restore may remove exactly that profile and no other.
        if (write.box == 'viewer_profiles')
          ..._addedProfileMarker(previous, write.value),
      });
    }
    await journal.put(_pendingKey(plan.transferId), snapshot);

    // Second revalidation, after the snapshot: state that moved
    // while boxes were resolved must refuse as stale before any
    // write lands.
    if (revalidate != null && !revalidate()) {
      try {
        await journal.delete(_pendingKey(plan.transferId));
      } catch (_) {
        // Leftover pending rolls back to the same snapshot.
      }
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }

    var stale = false;
    try {
      final snapshotByKey = {
        for (final entry in snapshot)
          '${entry['box']}\u0000${entry['key']}': entry,
      };
      final written = <String>{};
      var step = 0;
      for (final write in plan.writes) {
        _faultInjector?.call(step++);
        final box = boxes[write.box];
        final tag = '${write.box}\u0000${write.key}';
        if (written.add(tag)) {
          // Per-key TOCTOU narrowing: the value about to be
          // overwritten must still be the snapshotted one.
          final entry = snapshotByKey[tag];
          final unchanged =
              entry != null &&
              box.containsKey(write.key) == (entry['existed'] == true) &&
              jsonEncode(box.get(write.key)) == jsonEncode(entry['value']);
          if (!unchanged) {
            stale = true;
            throw StateError('stale key');
          }
        }
        await box.put(write.key, write.value);
      }
    } catch (_) {
      await _rollbackAndClear(journal, plan.transferId, snapshot);
      if (stale) {
        throw const TransferException(
          'preview_stale',
          'Data on this device changed during review. '
          'Nothing was changed; start the transfer again.',
        );
      }
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    // Applied mark: if it cannot be written, the commit is NOT
    // durable-idempotent, so roll back and report failure
    // honestly instead of claiming success (or leaking a raw
    // storage error). A retry then applies cleanly.
    try {
      _faultInjector?.call(plan.writes.length);
      await journal.put(_appliedKey(plan.transferId), {
        'hash': plan.planHash,
        'atMs': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
      await _rollbackAndClear(journal, plan.transferId, snapshot);
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    // Past the applied mark the commit stands: pending-cleanup or
    // pruning failure must not turn it into a reported failure.
    // Recovery clears a leftover pending entry when the applied
    // mark is present, and a retry is an idempotent no-op.
    try {
      _faultInjector?.call(plan.writes.length + 1);
      await journal.delete(_pendingKey(plan.transferId));
      await _pruneApplied(journal);
    } catch (_) {
      // Housekeeping only; the applied mark already landed.
    }
    return true;
  }

  /// Boxes a plan may write; exposed for tests and diagnostics.
  static List<String> get writableBoxes => [
    ..._libraryBoxes,
    'viewer_profiles',
    ...transferSettingsAllowlist.keys,
  ];
}
