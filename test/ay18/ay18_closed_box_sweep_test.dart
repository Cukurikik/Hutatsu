import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY18 RB2: jarum review AY17 P1 #2 — fail-open sapuan
/// `if (!Hive.isBoxOpen(name)) continue;` membuat box tertutup
/// saat hapus profil tidak tersapu senyap; baris profil terhapus
/// bangkit bila id dipakai ulang. Sapuan harus buka-sapu-tutup
/// box tertutup yang ada di disk (typed sesuai produksi, tanpa
/// quarantine yang mengosongkan data profil lain), tidak membuat
/// box yang belum pernah ada, dan satu box gagal tidak memotong
/// box berikutnya.
void main() {
  late Directory directory;
  late ViewerProfileStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ay18_profiles');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    await ThemeController.init();
    await ThemeController.setAccent(AppColors.defaultAccent);
    await ThemeController.setMaterialYou(false);
    await ThemeController.setAmoled(false);
    store = ViewerProfileStore();
    await store.loadForUser(displayName: 'Account');
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<(ProfileId, ProfileId)> victimAndSurvivor() async {
    final victim = (await store.create('Victim'))!;
    final survivor = (await store.create('Survivor'))!;
    return (ProfileId(victim.id), ProfileId(survivor.id));
  }

  Future<void> seedClosed(
    String name,
    ProfileId victimId,
    ProfileId survivorId, {
    required bool mapBox,
  }) async {
    final Box box = mapBox
        ? await Hive.openBox<Map>(name)
        : await Hive.openBox(name);
    await box.put(profileScopedKey(victimId, 'row'), {'v': 'victim'});
    await box.put(profileScopedKey(survivorId, 'row'), {'v': 'survivor'});
    await box.put('row', {'v': 'legacy-default'});
    await box.close();
    expect(Hive.isBoxOpen(name), isFalse, reason: '$name seeded closed');
  }

  Future<void> expectSwept(
    String name,
    ProfileId victimId,
    ProfileId survivorId, {
    required bool mapBox,
  }) async {
    // AY19 supersedes the AY18 pin 'sweep closes what it opened':
    // closing races a concurrent owner open of the same Hive
    // instance (no refcount) and breaks the owner's next write.
    // A production-typed sweep open stays open for its owner;
    // the sweep assertions below are unchanged.
    expect(
      Hive.isBoxOpen(name),
      isTrue,
      reason: '$name: sweep leaves production-typed box for owner',
    );
    final Box box = mapBox
        ? await Hive.openBox<Map>(name)
        : await Hive.openBox(name);
    expect(
      box.containsKey(profileScopedKey(victimId, 'row')),
      isFalse,
      reason: '$name: closed-box rows of deleted profile must not '
          'resurrect on id reuse',
    );
    expect(
      box.containsKey(profileScopedKey(survivorId, 'row')),
      isTrue,
      reason: '$name: other profile untouched',
    );
    expect(box.containsKey('row'), isTrue, reason: '$name: legacy kept');
    await box.close();
  }

  test(
    'deleting a profile sweeps closed Map and dynamic boxes, '
    'spares survivor/legacy, and creates no missing box',
    () async {
      final (victimId, survivorId) = await victimAndSurvivor();
      await seedClosed('watch_history', victimId, survivorId, mapBox: true);
      await seedClosed('session_snapshot', victimId, survivorId, mapBox: true);
      await seedClosed('saved_links', victimId, survivorId, mapBox: false);
      expect(await Hive.boxExists('echo_library'), isFalse);

      expect(await store.delete(victimId), isTrue);

      await expectSwept('watch_history', victimId, survivorId, mapBox: true);
      await expectSwept(
        'session_snapshot',
        victimId,
        survivorId,
        mapBox: true,
      );
      await expectSwept('saved_links', victimId, survivorId, mapBox: false);
      expect(
        await Hive.boxExists('echo_library'),
        isFalse,
        reason: 'sweep must not create boxes that never existed',
      );
      expect(Hive.isBoxOpen('echo_library'), isFalse);
    },
  );

  test(
    'a corrupt closed box neither quarantines nor cuts the '
    'sweep of the boxes after it',
    () async {
      final (victimId, survivorId) = await victimAndSurvivor();
      // search_history precedes saved_links in profileSweepBoxNames.
      await seedClosed('saved_links', victimId, survivorId, mapBox: false);
      final corrupt = File('${directory.path}/search_history.hive');
      await corrupt.writeAsBytes(List<int>.filled(64, 0xAB), flush: true);
      expect(Hive.isBoxOpen('search_history'), isFalse);

      expect(await store.delete(victimId), isTrue);

      await expectSwept('saved_links', victimId, survivorId, mapBox: false);
      expect(
        File('${directory.path}/search_history.hive.corrupt').existsSync(),
        isFalse,
        reason: 'sweep must not quarantine a box holding other '
            'profiles data',
      );
    },
  );

  test('an already-open box is swept and left open', () async {
    final (victimId, survivorId) = await victimAndSurvivor();
    final box = await Hive.openBox<Map>('my_list');
    await box.put(profileScopedKey(victimId, 'row'), {'v': 'victim'});
    await box.put(profileScopedKey(survivorId, 'row'), {'v': 'survivor'});

    expect(await store.delete(victimId), isTrue);

    expect(Hive.isBoxOpen('my_list'), isTrue);
    expect(box.containsKey(profileScopedKey(victimId, 'row')), isFalse);
    expect(box.containsKey(profileScopedKey(survivorId, 'row')), isTrue);
  });
}
