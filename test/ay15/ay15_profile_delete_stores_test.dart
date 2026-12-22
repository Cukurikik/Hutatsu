import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';

/// AY15 RB2 perilaku purge: hanya bucket profil terhapus yang
/// mati — profil lain, pemilik lain dengan id profil sama, baris
/// legacy tanpa pemilik, dan profil berawalan sama (victim2)
/// utuh.
void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ay15_stores');
    Hive.init(directory.path);
    await PersonalTitleStore.init();
    await MusicLibraryStore.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('PersonalTitleStore.forgetProfile menyapu hanya identitas '
      'owner+profil terhapus', () async {
    final box = Hive.box(PersonalTitleStore.boxName);
    await box.put('o:ownerA:victim::src::1', {'a': 1});
    await box.put('o:ownerA:victim::src::2', {'a': 2});
    await box.put('o:ownerA:survivor::src::1', {'a': 3});
    await box.put('o:ownerB:victim::src::1', {'a': 4});
    await box.put('p:victim::src::1', {'a': 5});

    final store = PersonalTitleStore(currentIdentity: () => 'ownerA:victim');
    await store.forgetProfile('ownerA', 'victim');

    expect(box.containsKey('o:ownerA:victim::src::1'), isFalse);
    expect(box.containsKey('o:ownerA:victim::src::2'), isFalse);
    expect(box.containsKey('o:ownerA:survivor::src::1'), isTrue);
    expect(box.containsKey('o:ownerB:victim::src::1'), isTrue);
    expect(box.containsKey('p:victim::src::1'), isTrue);
  });

  test('MusicLibraryStore.forgetProfile menyapu hanya kind bucket '
      'profil terhapus', () async {
    final box = Hive.box(MusicLibraryStore.boxName);
    for (final kind in ['favorites', 'history', 'playlists', 'downloads']) {
      await box.put('$kind:victim', '[]');
    }
    await box.put('favorites:survivor', '[]');
    await box.put('favorites:victim2', '[]');
    await box.put('other:victim', '[]');

    final store = MusicLibraryStore(profileId: () => 'victim');
    await store.forgetProfile('victim');

    for (final kind in ['favorites', 'history', 'playlists', 'downloads']) {
      expect(box.containsKey('$kind:victim'), isFalse, reason: kind);
    }
    expect(box.containsKey('favorites:survivor'), isTrue);
    expect(box.containsKey('favorites:victim2'), isTrue);
    expect(box.containsKey('other:victim'), isTrue);
  });
}
