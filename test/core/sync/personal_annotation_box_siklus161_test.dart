import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/personal_annotation_sync.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

PersonalAnnotationStore makeStore() => PersonalAnnotationStore(
      gate: () => const SyncGateState(
        userId: 'u1',
        hasAccessToken: true,
        identityLoaded: true,
        incognito: false,
        isGuest: false,
      ),
      currentProfileId: () => 'p1',
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pa161');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String box opt-in false setOptIn zero-write', () async {
    final foreign =
        await Hive.openBox<String>(PersonalAnnotationStore.boxName);
    await foreign.put('k', 'v');
    final store = makeStore();
    expect(store.isOptedIn('mylist'), isFalse);
    expect(store.originId, isNotEmpty);
    await expectLater(store.setOptIn('mylist', true), throwsA(isA<SyncException>()));
    expect(store.isOptedIn('mylist'), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int box opt-in false zero-write', () async {
    final foreign = await Hive.openBox<int>(PersonalAnnotationStore.boxName);
    await foreign.put('k', 7);
    final store = makeStore();
    expect(store.isOptedIn('mylist'), isFalse);
    await expectLater(store.setOptIn('mylist', true), throwsA(isA<SyncException>()));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object box opt-in round-trip', () async {
    await Hive.openBox<Object>(PersonalAnnotationStore.boxName);
    final store = makeStore();
    await store.setOptIn('mylist', true);
    expect(store.isOptedIn('mylist'), isTrue);
    await store.setOptIn('mylist', false);
    expect(store.isOptedIn('mylist'), isFalse);
  });
  test('dynamic box opt-in round-trip; mistyped false', () async {
    final box = await Hive.openBox<dynamic>(PersonalAnnotationStore.boxName);
    final store = makeStore();
    await store.setOptIn('mylist', true);
    expect(store.isOptedIn('mylist'), isTrue);
    await box.put('pa1:last_identity', 42);
    expect(store.isOptedIn('mylist'), isFalse);
  });
}
