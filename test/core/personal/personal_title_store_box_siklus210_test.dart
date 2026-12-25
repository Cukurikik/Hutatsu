import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
const _item = MediaItem(
  id: EntityId('show-1'),
  title: 'Test Show',
  url: WebUrl('http://test/show-1'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);
void main() {
  late Directory dir;
  var identity = 'account-a:default';
  PersonalTitleStore store() => PersonalTitleStore(
        currentIdentity: () => identity,
        nowMs: () => 1234,
      );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pt210');
    Hive.init(dir.path);
    identity = 'account-a:default';
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed personal box fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(PersonalTitleStore.boxName);
    await foreign.put('other', 'x');
    final s = store();
    expect(s.entryFor(_item), isNull);
    expect(s.all(), isEmpty);
    expect(
      await s.save(_item, const PersonalTitleEntry(rating: 8),
          stillAllowed: () => true),
      isFalse,
    );
    expect(await s.delete(_item, stillAllowed: () => true), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });
  test('mistyped personal value defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(PersonalTitleStore.boxName);
    final s = store();
    await s.save(_item, const PersonalTitleEntry(rating: 7),
        stillAllowed: () => true);
    for (final k in box.keys.toList()) {
      await box.put(k, 'bukan-map');
    }
    expect(s.entryFor(_item), isNull);
    expect(s.all(), isEmpty);
    expect(
      await s.save(_item, const PersonalTitleEntry(rating: 9, note: 'ok'),
          stillAllowed: () => true),
      isTrue,
    );
    expect(s.entryFor(_item)?.rating, 9);
  });
  test('Object personal box write read delete', () async {
    final box = await Hive.openBox<Object>(PersonalTitleStore.boxName);
    final s = store();
    expect(
      await s.save(_item, const PersonalTitleEntry(rating: 6),
          stillAllowed: () => true),
      isTrue,
    );
    expect(s.entryFor(_item)?.rating, 6);
    expect(s.all().single.rating, 6);
    expect(await s.delete(_item, stillAllowed: () => true), isTrue);
    expect(box.length, 0);
    expect(s.entryFor(_item), isNull);
  });
  test('Object? personal box gate and identity stay separate', () async {
    final box = await Hive.openBox<Object?>(PersonalTitleStore.boxName);
    final s = store();
    expect(
      await s.save(_item, const PersonalTitleEntry(rating: 5),
          stillAllowed: () => false),
      isFalse,
    );
    expect(box.length, 0);
    await s.save(_item, const PersonalTitleEntry(rating: 5),
        stillAllowed: () => true);
    identity = 'account-b:default';
    expect(s.entryFor(_item), isNull);
    expect(s.all(), isEmpty);
    identity = 'account-a:default';
    expect(s.entryFor(_item)?.rating, 5);
  });
  test('closed personal box init opens as before', () async {
    expect(Hive.isBoxOpen(PersonalTitleStore.boxName), isFalse);
    await PersonalTitleStore.init();
    expect(Hive.isBoxOpen(PersonalTitleStore.boxName), isTrue);
    final s = store();
    await s.save(_item, const PersonalTitleEntry(note: 'baru'),
        stillAllowed: () => true);
    expect(s.entryFor(_item)?.note, 'baru');
  });
}
