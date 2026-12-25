import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rh-syncmeta235');
    Hive.init(dir.path);
    await Hive.openBox<Map>(ReadHistory.boxName);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  ReadHistory store() => ReadHistory(SupabaseService(), () => 'user-1');

  test('235 Object? syncMeta pending terbaca clearLocal menghapus', () async {
    final meta = await Hive.openBox<Object?>(ReadHistory.syncMetaBox);
    await meta.put('reading_history_pending', ['a', 'b']);
    final rh = store();
    expect(rh.pendingKeys(), {'a', 'b'});
    expect(rh.hasMoreCloudPages(ProviderType.manga), isTrue);
    await rh.clearLocal();
    expect(rh.pendingKeys(), isEmpty);
    expect(meta.containsKey('reading_history_pending'), isFalse);
  });

  test('235 Object syncMeta mistyped fail-closed default', () async {
    final meta = await Hive.openBox<Object>(ReadHistory.syncMetaBox);
    await meta.put('reading_history_pending', 'junk');
    await meta.put('reading_history_lastPullMs', 'junk');
    final rh = store();
    expect(rh.pendingKeys(), isEmpty);
    expect(rh.hasMoreCloudPages(ProviderType.manga), isTrue);
    await rh.clearLocal();
    expect(meta.containsKey('reading_history_pending'), isFalse);
  });

  test('235 syncMeta asing String inert zero-write utuh tanpa reopen',
      () async {
    final foreign = await Hive.openBox<String>(ReadHistory.syncMetaBox);
    await foreign.put('keep', 'v');
    final rh = store();
    expect(rh.pendingKeys(), isEmpty);
    expect(rh.hasMoreCloudPages(ProviderType.manga), isTrue);
    await rh.clearLocal();
    expect(foreign.get('keep'), 'v');
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ReadHistory.syncMetaBox), isTrue);
  });

  test('235 syncMeta tertutup inert tanpa reopen', () async {
    final rh = store();
    expect(rh.pendingKeys(), isEmpty);
    expect(rh.hasMoreCloudPages(ProviderType.manga), isTrue);
    await rh.clearLocal();
    expect(Hive.isBoxOpen(ReadHistory.syncMetaBox), isFalse);
  });
}
