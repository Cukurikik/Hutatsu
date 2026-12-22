import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY14 RB2: profile deletion must retire every per-profile bucket,
/// not only the boxes the sweep list happened to name when it was
/// written. Boxes whose keys are profileScopedKey-prefixed but were
/// missing from _deleteLocalProfileData (search history/prefs/
/// presets, saved links, session snapshot, download prefs and the
/// profile-scoped rows inside the shared app_prefs box) resurrected
/// when a profile id was reused. SeanimeManager.forgetProfile
/// (AY23) and SessionSnapshotStore.purgeProfile also had no caller
/// in the injector deletion sweep.
void main() {
  late Directory directory;
  late ViewerProfileStore store;

  // Box name -> whether production opens it as Box<Map>.
  const sweptBoxes = <String, bool>{
    'watch_history': false, // already swept before AY14 (sanity)
    'search_history': false,
    'search_view_prefs': false,
    'search_filter_presets': false,
    'saved_links': false,
    'session_snapshot': true,
    'download_prefs': false,
    'app_prefs': false,
    'smart_collections': false,
    'echo_library': false,
  };

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ay14_profiles');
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

  test(
    'deleting a profile sweeps every per-profile box, sparing '
    'other profiles and legacy default rows',
    () async {
      final victim = (await store.create('Victim'))!;
      final survivor = (await store.create('Survivor'))!;
      final victimId = ProfileId(victim.id);
      final survivorId = ProfileId(survivor.id);

      for (final entry in sweptBoxes.entries) {
        final Box box = entry.value
            ? await Hive.openBox<Map>(entry.key)
            : await Hive.openBox(entry.key);
        await box.put(profileScopedKey(victimId, 'row'), {'v': 'victim'});
        await box.put(profileScopedKey(survivorId, 'row'), {'v': 'survivor'});
        await box.put('row', {'v': 'legacy-default'});
        await box.put('device-key', {'v': 'device'});
      }

      expect(await store.delete(victimId), isTrue);

      for (final entry in sweptBoxes.entries) {
        final Box box = entry.value
            ? Hive.box<Map>(entry.key)
            : Hive.box(entry.key);
        expect(
          box.containsKey(profileScopedKey(victimId, 'row')),
          isFalse,
          reason: '${entry.key}: deleted profile bucket must not resurrect',
        );
        expect(
          box.containsKey(profileScopedKey(survivorId, 'row')),
          isTrue,
          reason: '${entry.key}: other profile bucket untouched',
        );
        expect(
          box.containsKey('row'),
          isTrue,
          reason: '${entry.key}: legacy default row untouched',
        );
        expect(
          box.containsKey('device-key'),
          isTrue,
          reason: '${entry.key}: device-global key untouched',
        );
      }
    },
  );

  test(
    'injector deletion sweep wires Seanime forgetProfile and '
    'session snapshot purge, guarded like its siblings',
    () {
      final injector = File('lib/core/di/injector.dart').readAsStringSync();
      expect(
        injector.contains('if (sl.isRegistered<SeanimeManager>())'),
        isTrue,
        reason: 'AY23 Seanime forgetProfile must be wired, guarded '
            'because SeanimeManager registers after ViewerProfileStore',
      );
      expect(
        injector.contains('sl<SeanimeManager>().forgetProfile(id.value)'),
        isTrue,
      );
      expect(
        injector.contains('if (sl.isRegistered<SessionSnapshotStore>())'),
        isTrue,
      );
      expect(
        injector.contains(
          'sl<SessionSnapshotStore>().purgeProfile(id.value)',
        ),
        isTrue,
        reason: 'queued snapshot saves must not resurrect after the '
            'box sweep; purge runs through the store queue',
      );
    },
  );
}
