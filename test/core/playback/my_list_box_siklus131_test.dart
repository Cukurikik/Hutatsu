// Siklus131: box my_list terbuka tipe lain jalur lain tidak
// boleh abort all/contains/remove/clearLocal; tipe asing
// fail-closed utuh, Box<dynamic> berisi Map tetap terbaca
// + tertulis, junk bukan Map dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeRemote implements MyListRemote {
  @override
  Future<void> upsert(Map<String, dynamic> row) async {}
  @override
  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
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
    dir = await Directory.systemTemp.createTemp('ml131');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('siklus131 my_list box String fail-closed utuh', () async {
    final foreign = await Hive.openBox<String>(MyListStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = MyListStore(
      SupabaseService(),
      () => 'user1',
      remote: _FakeRemote(),
    );
    expect(store.all(), isEmpty);
    expect(store.contains(_item()), isFalse);
    await store.remove(_item());
    await store.clearLocal();
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
  });

  test('siklus131 my_list box dynamic terbaca+tertulis junk dilewati',
      () async {
    final dyn = await Hive.openBox<dynamic>(MyListStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = MyListStore(
      SupabaseService(),
      () => 'user1',
      remote: _FakeRemote(),
    );
    expect(store.all(), isEmpty);
    await store.toggle(_item());
    expect(store.contains(_item()), isTrue);
    expect(store.all(), hasLength(1));
    expect(dyn.get('junk'), 'bukan-map');
  });
}
