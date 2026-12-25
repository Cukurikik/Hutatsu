import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wh-syncmeta235');
    Hive.init(dir.path);
    await Hive.openBox<Map>(WatchHistory.boxName);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  WatchHistory store() => WatchHistory(SupabaseService(), () => 'user-1');

  test('235 Object? syncMeta pending terbaca clearLocal menghapus', () async {
    final meta = await Hive.openBox<Object?>(WatchHistory.syncMetaBox);
    await meta.put('watch_history_pending', ['a', 'b']);
    final wh = store();
    expect(wh.pendingKeys(), {'a', 'b'});
    expect(wh.hasMoreCloudPages(), isTrue);
    await wh.clearLocal();
    expect(wh.pendingKeys(), isEmpty);
    expect(meta.containsKey('watch_history_pending'), isFalse);
  });

  test('235 Object syncMeta mistyped fail-closed default', () async {
    final meta = await Hive.openBox<Object>(WatchHistory.syncMetaBox);
    await meta.put('watch_history_pending', 'junk');
    await meta.put('history_lastPullMs', 'junk');
    final wh = store();
    expect(wh.pendingKeys(), isEmpty);
    expect(wh.hasMoreCloudPages(), isTrue);
    await wh.clearLocal();
    expect(meta.containsKey('watch_history_pending'), isFalse);
  });

  test('235 syncMeta asing String inert zero-write utuh tanpa reopen',
      () async {
    final foreign = await Hive.openBox<String>(WatchHistory.syncMetaBox);
    await foreign.put('keep', 'v');
    final wh = store();
    expect(wh.pendingKeys(), isEmpty);
    expect(wh.hasMoreCloudPages(), isTrue);
    await wh.clearLocal();
    expect(foreign.get('keep'), 'v');
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(WatchHistory.syncMetaBox), isTrue);
  });

  test('235 syncMeta tertutup inert tanpa reopen', () async {
    final wh = store();
    expect(wh.pendingKeys(), isEmpty);
    expect(wh.hasMoreCloudPages(), isTrue);
    await wh.clearLocal();
    expect(Hive.isBoxOpen(WatchHistory.syncMetaBox), isFalse);
  });
}
