import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  PersonalSetupStore store() => PersonalSetupStore(
    PersonalSetupContext(
      identityOf: () =>
          const PersonalIdentity(ownerKey: 'owner1', profileId: ProfileId('p1')),
      identityLoaded: () => true,
      incognitoOn: () => false,
      signedIn: () => true,
    ),
  );

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('ps246');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<Object?> sah: saveGenres+genres+setupDone round-trip', () async {
    await Hive.openBox<Object?>(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.saveGenres(['Action']), isTrue);
    expect(s.genres, ['Action']);
    expect(s.setupDone, isTrue);
  });

  test('box asing String: kosong/false + zero-write utuh', () async {
    final box = await Hive.openBox<String>(PersonalSetupStore.boxName);
    await box.put('lain', 'utuh');
    final s = store();
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(await s.saveGenres(['Action']), isFalse);
    expect(await s.markSkipped(), isFalse);
    expect(box.get('lain'), 'utuh');
    expect(box.length, 1);
  });

  test('box asing bool: tanpa throw, utuh', () async {
    final box = await Hive.openBox<bool>(PersonalSetupStore.boxName);
    await box.put('lain', true);
    final s = store();
    expect(s.genres, isEmpty);
    expect(await s.saveGenres(['Action']), isFalse);
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
  });

  test('box tertutup: kosong/false tanpa throw', () async {
    final s = store();
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(await s.saveGenres(['Action']), isFalse);
  });
}
