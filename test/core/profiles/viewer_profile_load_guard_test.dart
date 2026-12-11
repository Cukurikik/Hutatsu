import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

/// Ronde 20 (R16 #1): `loadForUser` must never throw on a broken local box
/// (closed/corrupt Hive box) - boot falls back to the in-memory default
/// profile instead of landing on BootErrorScreen.
void main() {
  late Directory directory;
  late ViewerProfileStore store;

  setUp(() async {
    directory =
        await Directory.systemTemp.createTemp('viewer_profiles_guard');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    await ThemeController.init();
    await ThemeController.setAccent(AppColors.defaultAccent);
    await ThemeController.setMaterialYou(false);
    await ThemeController.setAmoled(false);
    await ThemeController.applyProfileTheme(
      accentColor: null,
      materialYou: null,
      amoled: null,
    );
    store = ViewerProfileStore();
    await store.loadForUser(displayName: 'Account');
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('a closed Hive box falls back to the default profile (ronde 20)',
      () async {
    await Hive.box(ViewerProfileStore.boxName).close();
    await store.loadForUser(displayName: 'Account');
    expect(store.profiles, hasLength(1));
    expect(store.profiles.single.id, kDefaultProfileId);
    expect(store.profiles.single.name, 'Account');
    expect(store.active.value?.id, kDefaultProfileId);
    expect(store.isLoadedForCurrentUser, isTrue);
  });

  test('a closed Hive box also guards the signed-in path (ronde 20)',
      () async {
    final signedIn = ViewerProfileStore(currentUserId: () => 'user-1');
    await Hive.box(ViewerProfileStore.boxName).close();
    await signedIn.loadForUser(displayName: 'Account');
    expect(signedIn.profiles, hasLength(1));
    expect(signedIn.profiles.single.id, kDefaultProfileId);
    expect(signedIn.active.value?.id, kDefaultProfileId);
    expect(signedIn.isLoadedForCurrentUser, isTrue);
  });
}
