import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY19 RB2: sisa AY18 — balapan sweep-close. Sapuan AY18 membuka
/// box tertutup lalu menutupnya lagi di finally; Hive tanpa
/// refcount, jadi store pemilik yang openBox bersamaan menerima
/// instance yang sama dan ikut tertutup oleh sweep-close — put
/// pemilik sesudah hapus profil melempar box-closed. Sapuan tidak
/// boleh menutup box yang dibuka dengan tipe produksi (pemilik
/// yang datang belakangan menerima instance typed yang sama dan
/// harus tetap bisa menulis); hanya box hasil retry dynamic
/// (tipe salah untuk pemilik typed) yang tetap ditutup agar
/// open typed pemilik tidak mismatch/quarantine.
void main() {
  late Directory directory;
  late ViewerProfileStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ay19_profiles');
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

  test(
    'owner opening a box while the sweep has it open keeps a '
    'usable instance after profile delete',
    () async {
      final (victimId, survivorId) = await victimAndSurvivor();
      final seeded = await Hive.openBox<Map>('watch_history');
      for (var i = 0; i < 200; i++) {
        await seeded.put(profileScopedKey(victimId, 'row$i'), {'v': i});
      }
      await seeded.put(profileScopedKey(survivorId, 'row'), {'v': 'keep'});
      await seeded.close();
      expect(Hive.isBoxOpen('watch_history'), isFalse);

      final deleting = store.delete(victimId);
      // Owner store opens its box the moment the sweep has it open:
      // Hive hands back the very same instance (no refcount).
      while (!Hive.isBoxOpen('watch_history')) {
        await Future<void>.delayed(Duration.zero);
      }
      final ownerBox = await Hive.openBox<Map>('watch_history');
      expect(await deleting, isTrue);

      expect(
        ownerBox.isOpen,
        isTrue,
        reason: 'sweep-close must not close the owner instance',
      );
      await ownerBox.put(profileScopedKey(survivorId, 'after'), {'v': 1});
      expect(
        ownerBox.containsKey(profileScopedKey(victimId, 'row0')),
        isFalse,
        reason: 'victim rows still swept',
      );
      expect(
        ownerBox.containsKey(profileScopedKey(survivorId, 'row')),
        isTrue,
        reason: 'survivor rows untouched',
      );
    },
  );

  test(
    'a sweep-opened production-typed box stays open and usable '
    'for its owner instead of being closed under it',
    () async {
      final (victimId, survivorId) = await victimAndSurvivor();
      final seeded = await Hive.openBox<Map>('my_list');
      await seeded.put(profileScopedKey(victimId, 'row'), {'v': 'victim'});
      await seeded.put(profileScopedKey(survivorId, 'row'), {'v': 'keep'});
      await seeded.close();

      expect(await store.delete(victimId), isTrue);

      expect(
        Hive.isBoxOpen('my_list'),
        isTrue,
        reason: 'production-typed sweep open is left for the owner; '
            'closing it is what races a concurrent owner open',
      );
      final ownerBox = await Hive.openBox<Map>('my_list');
      await ownerBox.put(profileScopedKey(survivorId, 'after'), {'v': 1});
      expect(ownerBox.containsKey(profileScopedKey(victimId, 'row')), isFalse);
      expect(ownerBox.containsKey(profileScopedKey(survivorId, 'row')), isTrue);
    },
  );

  test(
    'a legacy non-Map value in a Map box is swept by key and '
    'the typed owner open still works',
    () async {
      final (victimId, survivorId) = await victimAndSurvivor();
      final seeded = await Hive.openBox('watch_history');
      await seeded.put(profileScopedKey(victimId, 'row'), 'legacy-string');
      await seeded.put(profileScopedKey(survivorId, 'row'), 'legacy-keep');
      await seeded.close();

      expect(await store.delete(victimId), isTrue);

      // Empirically Hive typed open succeeds over non-Map values
      // (cast happens on get), so no dynamic retry fires here;
      // the box stays production-typed open for its owner. The
      // wrong-type-retry close in the sweep remains a defensive
      // guard for a typed open that does throw.
      final ownerBox = await Hive.openBox<Map>('watch_history');
      expect(
        ownerBox.containsKey(profileScopedKey(victimId, 'row')),
        isFalse,
        reason: 'victim legacy row swept by key',
      );
      expect(
        ownerBox.containsKey(profileScopedKey(survivorId, 'row')),
        isTrue,
        reason: 'survivor legacy row untouched',
      );
    },
  );
}
