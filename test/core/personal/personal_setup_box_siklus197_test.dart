import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';

void main() {
  late Directory dir;
  var incognito = false;
  var loaded = true;

  PersonalSetupStore store() => PersonalSetupStore(
    PersonalSetupContext(
      identityOf: () => PersonalIdentity(
        ownerKey: 'user1',
        profileId: kDefaultProfileId,
      ),
      identityLoaded: () => loaded,
      incognitoOn: () => incognito,
      signedIn: () => true,
    ),
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('personal197');
    Hive.init(dir.path);
    incognito = false;
    loaded = true;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed zero-write', () async {
    final box = await Hive.openBox<int>(PersonalSetupStore.boxName);
    await box.put('other', 7);
    final s = store();
    final rev = PersonalSetupStore.revision.value;
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(s.importSummaryFor('FakeList'), isNull);
    expect(await s.saveGenres(['Action']), isFalse);
    expect(await s.markSkipped(), isFalse);
    await s.recordImport(
      const TrackerImportSummary(trackerName: 'FakeList', added: 1),
    );
    expect(PersonalSetupStore.revision.value, rev);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.saveGenres(['Action']), isTrue);
    for (final k in box.keys.toList()) {
      await box.put(k, 42);
    }
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(await s.saveGenres(['Comedy']), isTrue);
    expect(s.genres, ['Comedy']);
    expect(s.setupDone, isTrue);
  });

  test('Object app_prefs read write', () async {
    await Hive.openBox<Object>(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.saveGenres(['Action', 'comedy']), isTrue);
    expect(s.genres, ['Action', 'Comedy']);
    expect(s.setupDone, isTrue);
    await s.recordImport(
      const TrackerImportSummary(trackerName: 'FakeList', added: 2),
    );
    expect(s.importSummaryFor('FakeList'), isNotNull);
  });

  test('Object? app_prefs read write', () async {
    await Hive.openBox<Object?>(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.markSkipped(), isTrue);
    expect(s.setupDone, isTrue);
  });

  test('closed app_prefs defaults and gate stays closed', () async {
    final s = store();
    expect(s.genres, isEmpty);
    expect(await s.saveGenres(['Action']), isFalse);
    await Hive.openBox<dynamic>(PersonalSetupStore.boxName);
    incognito = true;
    expect(await s.saveGenres(['Action']), isFalse);
    expect(s.genres, isEmpty);
    incognito = false;
    loaded = false;
    expect(await s.markSkipped(), isFalse);
    loaded = true;
    expect(await s.saveGenres(['Action']), isTrue);
    expect(s.genres, ['Action']);
  });
}
