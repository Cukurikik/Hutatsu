import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
DetailHandoff _h({String? profileId = 'p1', int updatedAtMs = 1000}) =>
    DetailHandoff(
      profileId: profileId,
      sourceId: 'src1',
      itemId: 'show1',
      itemUrl: 'https://example.invalid/show1',
      title: 'Show',
      type: 'anime',
      isAdult: false,
      episodeId: 'ep7',
      episodeNumber: 7,
      season: 2,
      category: 'dub',
      tab: 1,
      scrollFraction: 0.5,
      originDeviceId: 'dev1',
      origin: DetailHandoffOrigin.phone,
      updatedAtMs: updatedAtMs,
    );
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dh191');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed dismissal box fails closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(HiveDetailHandoffDismissals.boxName);
    await foreign.put('other', 'x');
    final store = HiveDetailHandoffDismissals();
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });
  test('mistyped dismissal defaults then overwritten', () async {
    final box =
        await Hive.openBox<dynamic>(HiveDetailHandoffDismissals.boxName);
    await box.put('p1|dev1|1000', 'yes');
    final store = HiveDetailHandoffDismissals();
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    expect(box.get('p1|dev1|1000'), isTrue);
    expect(await store.isDismissed(_h()), isTrue);
  });
  test('Object dismissal box write read profile separate', () async {
    final box =
        await Hive.openBox<Object>(HiveDetailHandoffDismissals.boxName);
    final store = HiveDetailHandoffDismissals();
    await store.dismiss(_h());
    expect(await store.isDismissed(_h()), isTrue);
    expect(await store.isDismissed(_h(profileId: 'p2')), isFalse);
    expect(await store.isDismissed(_h(updatedAtMs: 2000)), isFalse);
    await box.delete('p1|dev1|1000');
    expect(await store.isDismissed(_h()), isFalse);
  });
  test('Object? dismissal box write read overwrite', () async {
    final box =
        await Hive.openBox<Object?>(HiveDetailHandoffDismissals.boxName);
    final store = HiveDetailHandoffDismissals();
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    await store.dismiss(_h());
    expect(box.length, 1);
    expect(await store.isDismissed(_h()), isTrue);
  });
  test('closed dismissal box opens as before', () async {
    expect(Hive.isBoxOpen(HiveDetailHandoffDismissals.boxName), isFalse);
    final store = HiveDetailHandoffDismissals();
    expect(await store.isDismissed(_h()), isFalse);
    expect(Hive.isBoxOpen(HiveDetailHandoffDismissals.boxName), isTrue);
    await store.dismiss(_h());
    expect(await store.isDismissed(_h()), isTrue);
  });
}
