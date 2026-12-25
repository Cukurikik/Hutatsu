import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer-profile-box223');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('223 Object? box askOnLaunch terbaca-tertulis', () async {
    final box = await Hive.openBox<Object?>(ViewerProfileStore.boxName);
    final store = ViewerProfileStore();
    expect(store.askOnLaunch, isTrue);
    await store.setAskOnLaunch(false);
    expect(store.askOnLaunch, isFalse);
    expect(box.get(ViewerProfileStore.askOnLaunchKey), isFalse);
    expect(store.dataProfileId.value, isNotEmpty);
  });

  test('223 Object box mistyped askOnLaunch default true', () async {
    final box = await Hive.openBox<Object>(ViewerProfileStore.boxName);
    await box.put(ViewerProfileStore.askOnLaunchKey, 'yes');
    final store = ViewerProfileStore();
    expect(store.askOnLaunch, isTrue);
    await store.setAskOnLaunch(false);
    expect(store.askOnLaunch, isFalse);
  });

  test('223 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(ViewerProfileStore.boxName);
    await foreign.put('keep', 7);
    final store = ViewerProfileStore();
    expect(store.askOnLaunch, isTrue);
    expect(store.recoverableProfiles, isEmpty);
    await store.setAskOnLaunch(false);
    await store.isolateGuestData();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ViewerProfileStore.boxName), isTrue);
  });

  test('223 tertutup inert default tanpa reopen', () async {
    final store = ViewerProfileStore();
    expect(store.askOnLaunch, isTrue);
    expect(store.recoverableProfiles, isEmpty);
    await store.setAskOnLaunch(false);
    expect(Hive.isBoxOpen(ViewerProfileStore.boxName), isFalse);
  });
}
