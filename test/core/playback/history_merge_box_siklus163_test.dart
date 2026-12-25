import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/history_merge.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/zmode/match_store.dart';

void main() {
  late Directory dir;
  late WatchHistory history;
  late ResumeStore resume;
  late MatchStore matches;
  Future<int> run() => HistoryCanonicalMerge.runOnce(
        history: history,
        resume: resume,
        matches: matches,
      );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('history_merge163');
    Hive.init(dir.path);
    await Hive.openBox<Map>(WatchHistory.boxName);
    await ResumeStore.init();
    history = WatchHistory(SupabaseService(), () => 'user1');
    resume = ResumeStore();
    matches = await MatchStore.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String sync meta: never throws, zero-write', () async {
    final foreign = await Hive.openBox<String>(WatchHistory.syncMetaBox);
    await foreign.put('k', 'v');
    expect(await run(), 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(foreign.containsKey(HistoryCanonicalMerge.flagKey), isFalse);
  });
  test('foreign int sync meta: never throws, zero-write', () async {
    final foreign = await Hive.openBox<int>(WatchHistory.syncMetaBox);
    await foreign.put('k', 7);
    expect(await run(), 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('closed sync meta returns 0', () async {
    expect(await run(), 0);
  });
  test('dynamic empty runs and sets flag; second run no-op', () async {
    final box = await Hive.openBox<dynamic>(WatchHistory.syncMetaBox);
    expect(await run(), 0);
    expect(box.get(HistoryCanonicalMerge.flagKey), isTrue);
    expect(await run(), 0);
  });
  test('Object mistyped flag runs and overwrites with true', () async {
    final box = await Hive.openBox<Object>(WatchHistory.syncMetaBox);
    await box.put(HistoryCanonicalMerge.flagKey, 'yes');
    expect(await run(), 0);
    expect(box.get(HistoryCanonicalMerge.flagKey), isTrue);
  });
  test('Object? flag true is a no-op zero-write', () async {
    final box = await Hive.openBox<Object?>(WatchHistory.syncMetaBox);
    await box.put(HistoryCanonicalMerge.flagKey, true);
    await box.put('k', 'v');
    expect(await run(), 0);
    expect(box.length, 2);
    expect(box.get('k'), 'v');
  });
}
