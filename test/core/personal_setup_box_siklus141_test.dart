import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';

void main() {
  late Directory dir;
  PersonalSetupStore store() => PersonalSetupStore(
    PersonalSetupContext(
      identityOf: () => const PersonalIdentity(
        ownerKey: 'user1',
        profileId: kDefaultProfileId,
      ),
      identityLoaded: () => true,
      incognitoOn: () => false,
      signedIn: () => true,
    ),
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('personal141');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(PersonalSetupStore.boxName);
    await foreign.put('sentinel', ['keep']);
    final s = store();
    final rev = PersonalSetupStore.revision.value;
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(s.importSummaryFor('anilist'), isNull);
    expect(await s.saveGenres(['Action']), isFalse);
    expect(await s.markSkipped(), isFalse);
    await s.recordImport(const TrackerImportSummary(trackerName: 'anilist', added: 1));
    expect(PersonalSetupStore.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), ['keep']);
  });

  test('closed app_prefs reads empty and never throws', () async {
    final s = store();
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
    expect(s.importSummaryFor('anilist'), isNull);
    expect(await s.saveGenres(['Action']), isFalse);
    expect(await s.markSkipped(), isFalse);
    await s.recordImport(const TrackerImportSummary(trackerName: 'anilist', added: 1));
  });

  test('Object app_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.saveGenres(['Action', 'comedy']), isTrue);
    expect(s.genres, ['Action', 'Comedy']);
    expect(s.setupDone, isTrue);
    expect(box.length, 2);
    await s.recordImport(const TrackerImportSummary(trackerName: 'anilist', added: 2, alreadyListed: 1));
    expect(s.importSummaryFor('anilist')?['added'], 2);
    expect(box.length, 3);
  });

  test('mistyped stored values read empty', () async {
    final box = await Hive.openBox(PersonalSetupStore.boxName);
    final s = store();
    expect(await s.saveGenres(['Action']), isTrue);
    for (final k in box.keys.toList()) {
      await box.put(k, 42);
    }
    expect(s.genres, isEmpty);
    expect(s.setupDone, isFalse);
  });
}
