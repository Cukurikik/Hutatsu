import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('binding-box225');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('225 Object? box pin terbaca-tertulis-remove utuh', () async {
    await Hive.openBox<Object?>(TrackerBindingStore.boxName);
    final s = TrackerBindingStore();
    await s.set('k', 'AniList', EntityId('999'));
    expect(s.get('k'), {'AniList': '999'});
    await s.remove('k', 'AniList');
    expect(s.get('k'), isEmpty);
  });

  test('225 Object box mistyped fail-closed lalu tertimpa sah', () async {
    final box = await Hive.openBox<Object>(TrackerBindingStore.boxName);
    await box.put('k', 'bukan-map');
    final s = TrackerBindingStore();
    expect(s.get('k'), isEmpty);
    await s.set('k', 'MAL', EntityId('42'));
    expect(s.get('k'), {'MAL': '42'});
  });

  test('225 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(TrackerBindingStore.boxName);
    await foreign.put('keep', 7);
    final s = TrackerBindingStore();
    expect(s.get('k'), isEmpty);
    await expectLater(s.set('k', 'AniList', EntityId('999')), throwsStateError);
    await expectLater(s.remove('k', 'AniList'), throwsStateError);
    await expectLater(s.clear('k'), throwsStateError);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(TrackerBindingStore.boxName), isTrue);
  });

  test('225 tertutup inert kosong tanpa reopen', () async {
    final s = TrackerBindingStore();
    expect(s.get('k'), isEmpty);
    await expectLater(s.set('k', 'AniList', EntityId('999')), throwsStateError);
    await expectLater(s.clear('k'), throwsStateError);
    expect(Hive.isBoxOpen(TrackerBindingStore.boxName), isFalse);
  });
}
