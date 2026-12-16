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

  /// Rows of [box] owned by [profileId], identity-bearing only.
  /// Metadata rows (pending-sync markers, seed flags) have no
  /// source/id identity and never travel.
  List<Map<String, dynamic>> _ownedRows(
    String boxName,
    String profileId,
    String idField,
  ) {
    final box = _openBox(boxName);
    if (box == null) return const [];
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      if (!profileOwnsKey(key, ProfileId(profileId))) continue;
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
      final remainder = '$key'.substring(prefix.length);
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
  }) {
    final box = _openBox(boxName);
    if (box == null) return const [];
    final prefix = profileId == kDefaultProfileId
        ? ''
        : profileScopePrefix(ProfileId(profileId));
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      if (!profileOwnsKey(key, ProfileId(profileId))) continue;
      final legacyKey = prefix.isEmpty
          ? '$key'
          : '$key'.substring(prefix.length);
      if (legacyKey.isEmpty || legacyKey.startsWith('p:')) continue;
      final value = box.get(key);
      if (statusOnly) {
        if (value is String) out.add({'key': legacyKey, 'status': value});
      } else if (value is Map) {
        // The real Hive key wins over any embedded `key` field:
        // a stale embedded key must not re-scope the row.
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
    return TransferSnapshot(
      profile: profile,
      myList: _ownedRows('my_list', profileId, 'id'),
      history: _ownedRows('watch_history', profileId, 'showId'),
      readHistory: _ownedRows('read_history', profileId, 'showId'),
      readPositions: _ownedKeyed('read_positions', profileId, statusOnly: false),
      listStatus: _ownedKeyed('list_status', profileId, statusOnly: true),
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

  Future<void> _rollback(List<dynamic> snapshot) async {
    for (final entry in snapshot.reversed) {
      if (entry is! Map) throw const FormatException('journal entry');
      final record = Map<String, dynamic>.from(entry);
      final boxName = record['box'];
      final key = record['key'];
      if (boxName is! String ||
          boxName.isEmpty ||
          key is! String ||
          record['existed'] is! bool) {
        throw const FormatException('journal entry');
      }
      final box = await _boxForWrite(boxName);
      if (record['existed'] == true) {
        await box.put(key, record['value']);
      } else {
        await box.delete(key);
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

  Future<String?> recoverPending() {
    final running = _recoveryInFlight[journalBoxName];
    if (running != null) return running;
    final future = _recoverPending();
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
          final shapeOk =
              snapshot is List &&
              snapshot.every(
                (e) =>
                    e is Map &&
                    e['box'] is String &&
                    e['key'] is String &&
                    e['existed'] is bool,
              );
          if (!shapeOk) await journal.delete(name);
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

  /// Atomically commits [plan]. Returns true when applied now,
  /// false when this transfer id had already been applied.
  /// Any failure leaves the store exactly as before and rethrows.
  Future<bool> commitPlan(TransferMergePlan plan) async {
    // Never race a boot/screen recovery rollback: join it first.
    await recoverPending();
    final journal = await _journal();
    if (journal.containsKey(_appliedKey(plan.transferId))) return false;

    // Snapshot phase: resolve every box and record previous values
    // before the first write. A failure here aborts untouched.
    final snapshot = <Map<String, dynamic>>[];
    final boxes = <String, dynamic>{};
    for (final write in plan.writes) {
      final box = boxes[write.box] ??= await _boxForWrite(write.box);
      snapshot.add({
        'box': write.box,
        'key': write.key,
        'existed': box.containsKey(write.key),
        'value': box.get(write.key),
      });
    }
    await journal.put(_pendingKey(plan.transferId), snapshot);

    try {
      var step = 0;
      for (final write in plan.writes) {
        _faultInjector?.call(step++);
        await boxes[write.box].put(write.key, write.value);
      }
    } catch (_) {
      await _rollback(snapshot);
      await journal.delete(_pendingKey(plan.transferId));
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    await journal.put(_appliedKey(plan.transferId), {
      'hash': plan.planHash,
      'atMs': DateTime.now().millisecondsSinceEpoch,
    });
    await journal.delete(_pendingKey(plan.transferId));
    await _pruneApplied(journal);
    return true;
  }

  /// Boxes a plan may write; exposed for tests and diagnostics.
  static List<String> get writableBoxes => [
    ..._libraryBoxes,
    'viewer_profiles',
    ...transferSettingsAllowlist.keys,
  ];
}
