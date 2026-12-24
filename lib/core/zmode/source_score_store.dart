import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// How many times each source has actually played something on this device.
///
/// Deliberately NOT part of [SourceHealthStore]: that answers "is this source
/// working right now" and is built to expire and be cleared, while this is a
/// lifetime tally that must not reset when a source has one bad afternoon.
/// Auto Resolve ranks on the two together — a source that has played 47 times
/// but is timing out today should sink for today and come back after.
///
/// Derived data, not a setting: it rebuilds itself from use, so it is not
/// worth carrying in a backup.
class SourceScoreStore {
  SourceScoreStore._(this._box);

  final Box<int> _box;

  static const String boxName = 'zmode_source_score';

  static Future<SourceScoreStore> open() async =>
      SourceScoreStore._(await openBoxSafely<int>(boxName));

  /// Successful plays recorded for [id]. Zero for a source nobody has used —
  /// never null, because the ranker treats "never played" as a real value
  /// rather than a missing one.
  int plays(EntityId id) {
    if (id.trim().isEmpty) return 0;
    final tally = _box.get(id) ?? 0;
    // A tally is a count of successful plays, so a negative value can
    // only be corruption (backup/restore); read it as never played
    // instead of sinking the source in the ranking forever.
    return tally < 0 ? 0 : tally;
  }

  /// One more successful play for [id]. A blank id is corruption, not
  /// a source: it must not enter a shared bucket every unknown source
  /// then reads back.
  Future<void> bump(EntityId id) =>
      id.trim().isEmpty ? Future<void>.value() : _box.put(id, plays(id) + 1);

  Future<void> clear() => _box.clear();
}
