// Siklus241: box my_list bisa terbuka dynamic/Object?/Object
// jalur lain, tipe asing, atau tertutup - Hive.box<Map> polos
// throw HiveError di contains/all/toggle/clearLocal.
// Asing/tertutup inert zero-write, box asing utuh tanpa reopen.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeRemote extends MyListRemote {
  @override
  Future<void> upsert(Map<String, dynamic> row) async {}
  @override
  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {}
}

MediaItem _item() => MediaItem(
  id: EntityId('mal:1735'),
  title: 'Naruto',
  url: WebUrl('zm://anime/mal:1735'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ml-box241');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  MyListStore store() =>
      MyListStore(SupabaseService(), () => 'user-1', remote: _FakeRemote());

  test('241 foreign String my_list inert zero-write intact', () async {
    final foreign = await Hive.openBox<String>(MyListStore.boxName);
    await foreign.put('keep', 'v');
    final ml = store();
    expect(ml.all(), isEmpty);
    expect(ml.contains(_item()), isFalse);
    await ml.toggle(_item());
    await ml.clearLocal();
    expect(ml.all(), isEmpty);
    expect(foreign.get('keep'), 'v');
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(MyListStore.boxName), isTrue);
  });

  test('241 closed my_list inert without reopen', () async {
    final ml = store();
    expect(ml.all(), isEmpty);
    expect(ml.contains(_item()), isFalse);
    await ml.toggle(_item());
    await ml.clearLocal();
    expect(Hive.isBoxOpen(MyListStore.boxName), isFalse);
  });

  test('241 dynamic my_list round-trips toggle', () async {
    await Hive.openBox<dynamic>(MyListStore.boxName);
    final ml = store();
    await ml.toggle(_item());
    expect(ml.contains(_item()), isTrue);
    expect(ml.all().map((e) => e.title), contains('Naruto'));
    await ml.toggle(_item());
    expect(ml.contains(_item()), isFalse);
  });

  test('241 dynamic junk non-Map rows skipped', () async {
    final box = await Hive.openBox<dynamic>(MyListStore.boxName);
    await box.put('junk', 'not-a-map');
    await box.put('junk2', 42);
    final ml = store();
    expect(ml.all(), isEmpty);
    expect(ml.contains(_item()), isFalse);
  });
}
