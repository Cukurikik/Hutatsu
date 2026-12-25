import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ml-syncmeta236');
    Hive.init(dir.path);
    await Hive.openBox<Map>(MyListStore.boxName);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  MyListStore store() => MyListStore(SupabaseService(), () => 'user-1');

  test('236 Object? syncMeta pending terbaca clearLocal menghapus', () async {
    final meta = await Hive.openBox<Object?>(MyListStore.syncMetaBox);
    await meta.put('mylist_pending', ['a', 'b']);
    await meta.put('mylist_pending_delete', ['c']);
    final ml = store();
    expect(ml.pendingKeys(), {'a', 'b'});
    expect(ml.pendingDeleteKeys(), {'c'});
    await ml.clearLocal();
    expect(ml.pendingKeys(), isEmpty);
    expect(ml.pendingDeleteKeys(), isEmpty);
    expect(meta.containsKey('mylist_pending'), isFalse);
  });

  test('236 Object syncMeta mistyped fail-closed default', () async {
    final meta = await Hive.openBox<Object>(MyListStore.syncMetaBox);
    await meta.put('mylist_pending', 'junk');
    await meta.put('mylist_pending_delete', 42);
    final ml = store();
    expect(ml.pendingKeys(), isEmpty);
    expect(ml.pendingDeleteKeys(), isEmpty);
    await ml.clearLocal();
    expect(meta.containsKey('mylist_pending'), isFalse);
    expect(meta.containsKey('mylist_pending_delete'), isFalse);
  });

  test('236 syncMeta asing String inert zero-write utuh tanpa reopen',
      () async {
    final foreign = await Hive.openBox<String>(MyListStore.syncMetaBox);
    await foreign.put('keep', 'v');
    final ml = store();
    expect(ml.pendingKeys(), isEmpty);
    expect(ml.pendingDeleteKeys(), isEmpty);
    await ml.clearLocal();
    expect(foreign.get('keep'), 'v');
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(MyListStore.syncMetaBox), isTrue);
  });

  test('236 syncMeta tertutup inert tanpa reopen', () async {
    final ml = store();
    expect(ml.pendingKeys(), isEmpty);
    expect(ml.pendingDeleteKeys(), isEmpty);
    await ml.clearLocal();
    expect(Hive.isBoxOpen(MyListStore.syncMetaBox), isFalse);
  });
}
