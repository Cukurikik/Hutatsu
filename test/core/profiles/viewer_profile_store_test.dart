import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory directory;
  late ViewerProfileStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('viewer_profiles');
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

  test(
    'logout separates guest data while preserving the account cache',
    () async {
      String? owner = 'account-a';
      final profiles = ViewerProfileStore(currentUserId: () => owner);
      await profiles.loadForUser();
      expect(profiles.dataProfileId, kDefaultProfileId);
      final history = await Hive.openBox('watch_history');
      await history.put('private-title', {'title': 'Private account title'});
      owner = null;
      await profiles.loadForUser();
      expect(profiles.dataProfileId, isNot(kDefaultProfileId));
      expect(profileOwnsKey('private-title', profiles.dataProfileId), isFalse);
      final guestKey = profileScopedKey(profiles.dataProfileId, 'guest-title');
      await history.put(guestKey, {'title': 'Guest title'});
      final restarted = ViewerProfileStore(currentUserId: () => owner);
      await restarted.loadForUser();
      expect(profileOwnsKey(guestKey, restarted.dataProfileId), isTrue);
      owner = 'account-a';
      await restarted.loadForUser();
      expect(restarted.dataProfileId, kDefaultProfileId);
      expect(history.get('private-title')['title'], 'Private account title');
      expect(profileOwnsKey(guestKey, restarted.dataProfileId), isFalse);
    },
  );

  test(
    'a device that never signed in retains its existing guest history',
    () async {
      expect(store.dataProfileId, kDefaultProfileId);
      expect(
        profileOwnsKey('existing-guest-title', store.dataProfileId),
        isTrue,
      );
    },
  );

  test(
    'older account caches are hidden from guest mode without moving rows',
    () async {
      await Hive.box(ViewerProfileStore.boxName).put('profiles:old-account', [
        const ViewerProfile(id: EntityId('default'), name: 'Private account').toJson(),
      ]);
      expect(store.dataProfileId, isNot(kDefaultProfileId));
      expect(profileOwnsKey('private-title', store.dataProfileId), isFalse);
    },
  );

  test(
    'guest playback positions stay separate from the signed-in profile',
    () async {
      String? owner = 'account-a';
      final profiles = ViewerProfileStore(currentUserId: () => owner);
      await profiles.loadForUser();
      await ResumeStore.init();
      final resume = ResumeStore(
        currentProfileId: () => profiles.dataProfileId,
      );
      await resume.save(
        SourceId('source'),
        ShowId('show'),
        EpisodeId('ep'),
        const Duration(seconds: 90),
        const Duration(minutes: 24),
      );
      owner = null;
      await profiles.loadForUser();
      expect(resume.get(SourceId('source'), ShowId('show'), EpisodeId('ep')), isNull);
      await resume.save(
        SourceId('source'),
        ShowId('show'),
        EpisodeId('ep'),
        const Duration(seconds: 45),
        const Duration(minutes: 24),
      );
      owner = 'account-a';
      await profiles.loadForUser();
      expect(resume.get(SourceId('source'), ShowId('show'), EpisodeId('ep'))!.position.inSeconds, 90);
      owner = null;
      await profiles.loadForUser();
      expect(resume.get(SourceId('source'), ShowId('show'), EpisodeId('ep'))!.position.inSeconds, 45);
    },
  );

  test(
    'profile deletion retires lock metadata only after local cleanup',
    () async {
      final retired = <String>[];
      final profiles = ViewerProfileStore(
        onProfileDataDeleted: (owner, id) async {
          retired.add('$owner:$id');
        },
      );
      await profiles.loadForUser();
      final profile = (await profiles.create('Private'))!;
      expect(await profiles.delete(ProfileId(profile.id)), isTrue);
      expect(retired, ['local:${profile.id}']);
      expect(await profiles.delete(kDefaultProfileId), isFalse);
      expect(retired, hasLength(1));
    },
  );

  test('keeps Home and caps the total at four profiles', () async {
    expect(ViewerProfileStore.maxProfiles, 4);
    expect(store.profiles, hasLength(1));
    expect(store.activeProfile.id, kDefaultProfileId);

    for (var i = 1; i < ViewerProfileStore.maxProfiles; i++) {
      expect(await store.create('Profile $i'), isNotNull);
    }
    expect(await store.create('One too many'), isNull);
    expect(store.profiles, hasLength(ViewerProfileStore.maxProfiles));
  });

  test(
    'keeps the default profile first when cloud rows arrive out of order',
    () async {
      final remote = _MemoryProfileRemote()
        ..rows['custom-a'] = const ViewerProfile(
          id: EntityId('custom-a'),
          name: 'Custom A',
        )
        ..rows['custom-b'] = const ViewerProfile(
          id: EntityId('custom-b'),
          name: 'Custom B',
        )
        ..rows[kDefaultProfileId] = const ViewerProfile(
          id: EntityId(kDefaultProfileId),
          name: 'Tamananna',
        );
      final cloudStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );

      await cloudStore.loadForUser();

      expect(cloudStore.profiles.map((profile) => profile.id), [
        kDefaultProfileId,
        'custom-a',
        'custom-b',
      ]);
      expect(cloudStore.activeProfile.name, 'Tamananna');
    },
  );

  test(
    'cloud merge with legacy Kids flag stays teen, no lock', () async {
      final remote = _MemoryProfileRemote()
        ..rows[kDefaultProfileId] = const ViewerProfile(
          id: EntityId(kDefaultProfileId),
          name: 'Home',
        );
      final cloudStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await cloudStore.loadForUser();
      expect(cloudStore.activeProfile.isKids, isFalse);

      // Another device marked the SAME active profile Kids:
      // the merge must fire the context listeners (Echo gate
      // stop rides them), or an explicit track started as
      // adult keeps playing under Kids (R78 review MEDIUM).
      remote.rows[kDefaultProfileId] = const ViewerProfile(
        id: EntityId(kDefaultProfileId),
        name: 'Home',
        isKids: true,
      );
      await cloudStore.loadForUser();
      // Mode Anak dihapus: flag lama diabaikan, profil tetap remaja.
      expect(cloudStore.activeProfile.isKids, isFalse);
      expect(cloudStore.adultMetadataAllowed, isTrue);

      // Identical reload: no churn.
      final kidsContext = cloudStore.contextRevision.value;
      await cloudStore.loadForUser();
      expect(cloudStore.activeProfile.isKids, isFalse);
      expect(cloudStore.contextRevision.value, kidsContext);

      // Flipping back to adult is a context change too,
      // exactly like update(isKids:).
      remote.rows[kDefaultProfileId] = const ViewerProfile(
        id: EntityId(kDefaultProfileId),
        name: 'Home',
      );
      await cloudStore.loadForUser();
      expect(cloudStore.activeProfile.isKids, isFalse);
      expect(cloudStore.contextRevision.value, kidsContext);
    },
  );

  test(
    'keeps a previously saved fifth profile when loading old data',
    () async {
      final legacyProfiles = [
        for (var i = 0; i < 5; i++)
          ViewerProfile(
            id: EntityId(i == 0 ? kDefaultProfileId : 'legacy-$i'),
            name: i == 0 ? 'Home' : 'Legacy $i',
          ).toJson(),
      ];
      await Hive.box(
        ViewerProfileStore.boxName,
      ).put('profiles:local', legacyProfiles);

      await store.loadForUser();

      expect(store.profiles, hasLength(5));
      expect(store.profiles.last.id, 'legacy-4');
      expect(await store.create('Another'), isNull);
    },
  );

  test(
    'asks for a profile on launch by default and persists the setting',
    () async {
      expect(store.askOnLaunch, isTrue);

      await store.setAskOnLaunch(false);

      expect(ViewerProfileStore().askOnLaunch, isFalse);
    },
  );

  test('switches profiles without changing the default profile', () async {
    final kid = await store.create('Remaja', isKids: true);
    expect(kid, isNotNull);
    await store.switchTo(ProfileId(kid!.id));
    expect(store.contextRevision.value, 1);
    // Profil lama kids = remaja biasa, tidak terkunci.
    expect(store.activeProfile.isKids, isFalse);
    expect(store.adultMetadataAllowed, isTrue);

    await store.rename(ProfileId(kid.id), 'Remaja2');
    expect(store.activeProfile.name, 'Remaja2');
    expect(store.contextRevision.value, 1);
    await store.update(ProfileId(kid.id), isKids: false);
    // Flag kids lama tidak mengubah konteks remaja.
    expect(store.contextRevision.value, 1);

    await store.switchTo(kDefaultProfileId);
    expect(store.contextRevision.value, 2);
    expect(store.activeProfile.name, 'Account');
    expect(store.adultMetadataAllowed, isTrue);
    expect(await store.delete(kDefaultProfileId), isFalse);
  });

  test('appearance theme follows the profile and syncs across reloads', () async {
    final remote = _MemoryProfileRemote();
    final cloudStore = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();
    final guest = (await cloudStore.create('Guest'))!;
    final blue = ThemeController.accentPresets[1].$2;
    final violet = ThemeController.accentPresets[2].$2;

    await cloudStore.updateTheme(
      kDefaultProfileId,
      accentColor: blue.toARGB32(),
      materialYou: false,
      amoled: true,
    );
    await cloudStore.updateTheme(
      ProfileId(guest.id),
      accentColor: violet.toARGB32(),
      materialYou: true,
      amoled: false,
    );

    await cloudStore.switchTo(ProfileId(guest.id));
    expect(ThemeController.accent, violet);
    // Keep the Android choice in cloud, but never lock the picker on other OSes.
    expect(cloudStore.activeProfile.materialYou, isTrue);
    expect(ThemeController.materialYou, isFalse);
    expect(ThemeController.amoled, isFalse);
    expect(AppColors.bg, AppColors.defaultBg);

    await cloudStore.switchTo(kDefaultProfileId);
    expect(ThemeController.accent, blue);
    expect(ThemeController.materialYou, isFalse);
    expect(ThemeController.amoled, isTrue);
    expect(AppColors.bg, ThemeController.amoledBg);
    expect(Hive.box(ThemeController.boxName).get('amoled'), isFalse);

    final reloaded = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await reloaded.loadForUser();
    expect(reloaded.activeProfile.accentColor, blue.toARGB32());
    expect(reloaded.activeProfile.amoled, isTrue);
    expect(ThemeController.accent, blue);
    expect(AppColors.bg, ThemeController.amoledBg);
  });

  test(
    'appearance changes remain local while profile sync is offline',
    () async {
      final remote = _MemoryProfileRemote();
      final cloudStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await cloudStore.loadForUser();
      remote.offline = true;
      final violet = ThemeController.accentPresets[2].$2;

      expect(
        await cloudStore.updateTheme(
          kDefaultProfileId,
          accentColor: violet.toARGB32(),
          materialYou: false,
          amoled: true,
        ),
        isFalse,
      );
      expect(ThemeController.accent, violet);
      expect(AppColors.bg, ThemeController.amoledBg);
      expect(cloudStore.activeProfile.accentColor, violet.toARGB32());

      remote.offline = false;
      final resumedStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await resumedStore.loadForUser();
      expect(remote.rows[kDefaultProfileId]?.accentColor, violet.toARGB32());
      expect(remote.rows[kDefaultProfileId]?.amoled, isTrue);
      expect(
        Hive.box(ViewerProfileStore.boxName).get('pending:test-user'),
        isEmpty,
      );
    },
  );

  test(
    'ignores a profile response after the signed-in account changes',
    () async {
      UserId? userId = UserId('account-a');
      final remote = _AccountSwitchProfileRemote();
      final switchingStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => userId,
      );

      final oldLoad = switchingStore.loadForUser(displayName: 'Account A');
      await remote.accountAStarted.future;
      userId = UserId('account-b');
      await switchingStore.loadForUser(displayName: 'Account B');
      remote.accountAResult.complete([
        {'profile_id': kDefaultProfileId, 'name': 'Account A'},
        {'profile_id': 'a-private', 'name': 'Private A'},
      ]);
      await oldLoad;

      expect(switchingStore.profiles.map((profile) => profile.name), [
        'Account B',
      ]);
    },
  );

  test(
    'deleting a profile clears only its local profile-scoped rows',
    () async {
      final kid = (await store.create('Kid'))!;
      final box = await Hive.openBox('my_list');
      await box.put('p:${kid.id}::saved-title', {'title': 'Kid title'});
      await box.put('saved-title', {'title': 'Default title'});

      expect(await store.delete(ProfileId(kid.id)), isTrue);
      expect(box.containsKey('p:${kid.id}::saved-title'), isFalse);
      expect(box.containsKey('saved-title'), isTrue);
    },
  );

  test('keeps profile visible until cloud deletion completes', () async {
    final remote = _BlockingDeleteProfileRemote();
    final cloudStore = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();
    final profile = (await cloudStore.create('Guest'))!;
    final previousRevision = cloudStore.revision.value;

    final deletion = cloudStore.delete(ProfileId(profile.id));
    await remote.deleteStarted.future;

    expect(cloudStore.revision.value, previousRevision);
    expect(cloudStore.profiles.any((item) => item.id == profile.id), isTrue);

    remote.allowDelete.complete();
    expect(await deletion, isTrue);
    expect(cloudStore.revision.value, greaterThan(previousRevision));
    expect(cloudStore.profiles.any((item) => item.id == profile.id), isFalse);
  });

  test('a cloud load in flight cannot resurrect a deleted profile', () async {
    final remote = _DelayedListProfileRemote();
    final cloudStore = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();
    final profile = (await cloudStore.create('Guest'))!;

    remote.delay = true;
    final loading = cloudStore.loadForUser();
    await remote.snapshotTaken.future;
    expect(await cloudStore.delete(ProfileId(profile.id)), isTrue);
    remote.releaseSnapshot.complete();
    await loading;

    expect(cloudStore.profiles.map((item) => item.id), [kDefaultProfileId]);
    expect(cloudStore.recoverableProfiles, isEmpty);
  });

  test(
    'a cloud-deleted profile is not restored from the local cache',
    () async {
      final remote = _MemoryProfileRemote();
      final first = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await first.loadForUser();
      final guest = (await first.create('Guest'))!;
      await remote.delete(UserId('test-user'), ProfileId(guest.id)); // Deleted on another device.

      final reloaded = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await reloaded.loadForUser();

      expect(reloaded.profiles.any((p) => p.id == guest.id), isFalse);
      expect(remote.rows.containsKey(guest.id), isFalse);
      expect(reloaded.recoverableProfiles, isEmpty);
      expect(await reloaded.restoreRecoverable(ProfileId(guest.id)), isFalse);
    },
  );

  test('keeps an old offline-only profile for explicit recovery', () async {
    final remote = _MemoryProfileRemote();
    final box = Hive.box(ViewerProfileStore.boxName);
    await box.put('profiles:test-user', [
      const ViewerProfile(id: EntityId(kDefaultProfileId), name: 'Home').toJson(),
      const ViewerProfile(id: EntityId('offline-guest'), name: 'Offline Guest').toJson(),
    ]);
    remote.rows[kDefaultProfileId] = const ViewerProfile(
      id: EntityId(kDefaultProfileId),
      name: 'Home',
    );

    final cloudStore = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();

    expect(cloudStore.profiles.map((p) => p.id), [kDefaultProfileId]);
    expect(remote.rows.containsKey('offline-guest'), isFalse);
    expect(
      box.get('recoverable:test-user'),
      contains(
        predicate((value) => value is Map && value['id'] == 'offline-guest'),
      ),
    );

    remote.offline = true;
    expect(await cloudStore.restoreRecoverable(ProfileId('offline-guest')), isFalse);
    expect(cloudStore.recoverableProfiles.single.id, 'offline-guest');
    await cloudStore.dismissRecovery(ProfileId('offline-guest'), owner: 'test-user');
    remote.offline = false;
    await cloudStore.loadForUser();
    expect(cloudStore.recoverableProfiles, isEmpty);
    expect(remote.rows.containsKey('offline-guest'), isFalse);

    expect(await cloudStore.restoreRecoverable(ProfileId('offline-guest')), isTrue);
    expect(remote.rows['offline-guest']?.name, 'Offline Guest');
    expect(cloudStore.profiles.any((p) => p.id == 'offline-guest'), isTrue);
    expect(cloudStore.recoverableProfiles, isEmpty);

    final reloaded = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await reloaded.loadForUser();
    expect(reloaded.profiles.any((p) => p.id == 'offline-guest'), isTrue);
  });

  test(
    'does not revive a cloud-deleted profile after an offline edit',
    () async {
      final remote = _MemoryProfileRemote();
      final first = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await first.loadForUser();
      final guest = (await first.create('Guest'))!;

      remote.offline = true;
      expect(await first.rename(ProfileId(guest.id), 'Edited offline'), isFalse);
      remote.offline = false;
      remote.rows.remove(guest.id); // Deleted from another device.
      final listBox = await Hive.openBox('my_list');
      await listBox.put('p:${guest.id}::saved-title', {'title': 'Guest title'});

      final reloaded = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await reloaded.loadForUser();

      expect(
        reloaded.profiles.any((profile) => profile.id == guest.id),
        isFalse,
      );
      expect(remote.rows.containsKey(guest.id), isFalse);
      expect(listBox.containsKey('p:${guest.id}::saved-title'), isFalse);
    },
  );

  test(
    'retries an offline edit while the cloud profile still exists',
    () async {
      final remote = _MemoryProfileRemote();
      final first = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await first.loadForUser();
      final guest = (await first.create('Guest'))!;

      remote.offline = true;
      expect(await first.rename(ProfileId(guest.id), 'Edited offline'), isFalse);
      remote.offline = false;

      final reloaded = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await reloaded.loadForUser();

      expect(
        reloaded.profiles.firstWhere((p) => p.id == guest.id).name,
        'Edited offline',
      );
      expect(remote.rows[guest.id]?.name, 'Edited offline');
    },
  );

  test(
    'an offline profile edit is retried without reviving other rows',
    () async {
      final remote = _MemoryProfileRemote();
      final first = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await first.loadForUser();
      remote.offline = true;
      final guest = (await first.create('Offline Guest'))!;
      expect(await first.rename(ProfileId(guest.id), 'Edited before first sync'), isFalse);
      expect(remote.rows.containsKey(guest.id), isFalse);
      remote.offline = false;

      final reloaded = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await reloaded.loadForUser();

      expect(reloaded.profiles.any((p) => p.id == guest.id), isTrue);
      expect(
        reloaded.profiles.firstWhere((p) => p.id == guest.id).name,
        'Edited before first sync',
      );
      expect(remote.rows[guest.id]?.name, 'Edited before first sync');
    },
  );

  test(
    'deletes a profile avatar only after cloud profile deletion succeeds',
    () async {
      const photoUrl = 'https://cdn.example/avatars/user/photo.jpg';
      final remote = _BlockingDeleteProfileRemote();
      ImageUrl? deletedAvatarUrl;
      final cloudStore = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
        deleteAvatar: (url) async {
          deletedAvatarUrl = ImageUrl(url);
          return true;
        },
      );
      await cloudStore.loadForUser();
      final profile = (await cloudStore.create('Guest', photoUrl: ImageUrl(photoUrl)))!;

      final deletion = cloudStore.delete(ProfileId(profile.id));
      await remote.deleteStarted.future;

      expect(deletedAvatarUrl, isNull);
      expect(cloudStore.profiles.any((item) => item.id == profile.id), isTrue);

      remote.allowDelete.complete();
      expect(await deletion, isTrue);
      expect(deletedAvatarUrl, photoUrl);
    },
  );

  test('does not delete an avatar still used by another profile', () async {
    const photoUrl = 'https://cdn.example/avatars/user/shared.jpg';
    ImageUrl? deletedAvatarUrl;
    final profileStore = ViewerProfileStore(
      deleteAvatar: (url) async {
        deletedAvatarUrl = ImageUrl(url);
        return true;
      },
    );
    await profileStore.loadForUser();
    final first = (await profileStore.create('First', photoUrl: ImageUrl(photoUrl)))!;
    await profileStore.create('Second', photoUrl: ImageUrl(photoUrl));

    expect(await profileStore.delete(ProfileId(first.id)), isTrue);

    expect(deletedAvatarUrl, isNull);
    expect(
      profileStore.profiles.any((profile) => profile.photoUrl == photoUrl),
      isTrue,
    );
  });

  test('deleting a profile removes its unshared cover object', () async {
    const coverUrl = 'https://cdn.example/avatars/user/cover.jpg';
    final deleted = <String>[];
    final profileStore = ViewerProfileStore(
      deleteAvatar: (url) async {
        deleted.add(url);
        return true;
      },
    );
    await profileStore.loadForUser();
    final guest = (await profileStore.create('Guest', coverUrl: ImageUrl(coverUrl)))!;

    expect(await profileStore.delete(ProfileId(guest.id)), isTrue);
    expect(deleted, [coverUrl]);
  });

  test('keeps profile and local data when cloud deletion fails', () async {
    var avatarDeleteCalled = false;
    final cloudStore = ViewerProfileStore(
      remote: _FailingDeleteProfileRemote(),
      currentUserId: () => 'test-user',
      deleteAvatar: (_) async {
        avatarDeleteCalled = true;
        return true;
      },
    );
    await cloudStore.loadForUser();
    final guest = (await cloudStore.create(
      'Guest',
      photoUrl: ImageUrl('https://cdn.example/avatars/user/retained.jpg'),
    ))!;
    final box = await Hive.openBox('my_list');
    final key = 'p:${guest.id}::saved-title';
    await box.put(key, {'title': 'Guest title'});

    final deleted = await cloudStore.delete(ProfileId(guest.id));

    expect(deleted, isFalse);
    expect(
      cloudStore.profiles.any((profile) => profile.id == guest.id),
      isTrue,
    );
    expect(box.containsKey(key), isTrue);
    expect(avatarDeleteCalled, isFalse);
  });

  test('photoUrl round-trips through create, update, and reload', () async {
    final created = await store.create(
      'Pic',
      photoUrl: ImageUrl('https://static.klipy.com/zoro-small.gif'),
    );
    expect(created?.photoUrl, 'https://static.klipy.com/zoro-small.gif');
    await store.update(
      ProfileId(created!.id),
      photoUrl: ImageUrl('https://static.klipy.com/zoro-avatar.gif'),
    );
    expect(
      store.profiles.firstWhere((p) => p.id == created.id).photoUrl,
      'https://static.klipy.com/zoro-avatar.gif',
    );
    final again = ViewerProfileStore();
    await again.loadForUser(displayName: 'Account');
    expect(
      again.profiles.firstWhere((p) => p.id == created.id).photoUrl,
      'https://static.klipy.com/zoro-avatar.gif',
    );
  });

  test('update keeps omitted images and updateTheme keeps null settings',
      () async {
    final created = await store.create(
      'Keep',
      photoUrl: ImageUrl('https://example.com/keep.jpg'),
    );
    // Omitting photoUrl/coverUrl must not clear them.
    await store.update(ProfileId(created!.id), bio: 'Still here');
    var profile = store.profiles.firstWhere((p) => p.id == created.id);
    expect(profile.photoUrl, 'https://example.com/keep.jpg');
    // Explicit null clears.
    await store.update(ProfileId(created.id), photoUrl: null);
    profile = store.profiles.firstWhere((p) => p.id == created.id);
    expect(profile.photoUrl, isNull);
    // updateTheme: null means keep (one setting changes at a time).
    await store.updateTheme(
      ProfileId(created.id),
      accentColor: 0xFF112233,
      materialYou: true,
      amoled: true,
    );
    await store.updateTheme(ProfileId(created.id), amoled: false);
    profile = store.profiles.firstWhere((p) => p.id == created.id);
    expect(profile.accentColor, 0xFF112233);
    expect(profile.materialYou, isTrue);
    expect(profile.amoled, isFalse);
  });

  test('bio is saved locally and syncs with its own viewer profile', () async {
    final remote = _MemoryProfileRemote();
    final first = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await first.loadForUser();
    final guest = (await first.create('Guest', bio: 'Watching anime'))!;
    expect(remote.rows[guest.id]?.bio, 'Watching anime');

    await first.update(ProfileId(guest.id), bio: 'Reading manga');
    final second = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await second.loadForUser();
    expect(
      second.profiles.firstWhere((p) => p.id == guest.id).bio,
      'Reading manga',
    );
    expect(second.activeProfile.bio, isEmpty);

    await second.update(ProfileId(guest.id), bio: '');
    expect(remote.rows[guest.id]?.bio, isEmpty);
    expect(await second.update(ProfileId(guest.id), bio: 'x' * 161), isFalse);
  });

  test('old cached profiles without a bio keep loading', () {
    expect(ViewerProfile.fromJson({'id': 'old', 'name': 'Old'}).bio, isEmpty);
  });

  test('profile cover survives cloud reload and can be cleared', () async {
    final remote = _MemoryProfileRemote();
    final first = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await first.loadForUser();
    final guest = (await first.create('Guest'))!;
    await first.update(ProfileId(guest.id), coverUrl: ImageUrl('https://cdn.example/cover.jpg'));
    expect(remote.rows[guest.id]?.coverUrl, 'https://cdn.example/cover.jpg');

    final second = ViewerProfileStore(
      remote: remote,
      currentUserId: () => 'test-user',
    );
    await second.loadForUser();
    expect(
      second.profiles.firstWhere((p) => p.id == guest.id).coverUrl,
      'https://cdn.example/cover.jpg',
    );

    await second.update(ProfileId(guest.id), coverUrl: null);
    expect(remote.rows[guest.id]?.coverUrl, isNull);
    expect(
      ViewerProfile.fromJson({'id': 'old', 'name': 'Old'}).coverUrl,
      isNull,
    );
  });

  test(
    'offline cover change survives restart and retries cloud sync',
    () async {
      final remote = _MemoryProfileRemote();
      final first = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await first.loadForUser();
      final guest = (await first.create('Guest'))!;
      remote.offline = true;

      expect(
        await first.update(ProfileId(guest.id), coverUrl: ImageUrl('https://cdn.example/cover.jpg')),
        isFalse,
      );

      remote.offline = false;
      final afterRestart = ViewerProfileStore(
        remote: remote,
        currentUserId: () => 'test-user',
      );
      await afterRestart.loadForUser();

      expect(
        afterRestart.profiles
            .firstWhere((profile) => profile.id == guest.id)
            .coverUrl,
        'https://cdn.example/cover.jpg',
      );
      expect(remote.rows[guest.id]?.coverUrl, 'https://cdn.example/cover.jpg');
    },
  );

  test(
    'emoji count as one bio character, matching the database limit',
    () async {
      final emojiBio = '😀' * 81;
      final created = await store.create('Emoji', bio: emojiBio);
      expect(created?.bio, emojiBio);
      expect(await store.update(ProfileId(created!.id), bio: '😀' * 161), isFalse);
    },
  );

  test('clears a profile photo only when explicitly requested', () async {
    final created = await store.create(
      'Pic',
      photoUrl: ImageUrl('https://cdn.example/a.jpg'),
    );

    await store.update(ProfileId(created!.id), isKids: true);
    expect(
      store.profiles.firstWhere((profile) => profile.id == created.id).photoUrl,
      'https://cdn.example/a.jpg',
    );

    await store.update(ProfileId(created.id), avatar: 4, photoUrl: null);

    expect(
      store.profiles.firstWhere((profile) => profile.id == created.id).photoUrl,
      isNull,
    );
    final again = ViewerProfileStore();
    await again.loadForUser(displayName: 'Account');
    expect(
      again.profiles.firstWhere((profile) => profile.id == created.id).photoUrl,
      isNull,
    );
  });

  test('does not confirm a photo update when cloud sync fails', () async {
    final cloudStore = ViewerProfileStore(
      remote: _FailingUpsertProfileRemote(),
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();

    final synced = await cloudStore.update(
      kDefaultProfileId,
      photoUrl: ImageUrl('https://cdn.example/new.jpg'),
    );

    expect(synced, isFalse);
    expect(cloudStore.activeProfile.photoUrl, 'https://cdn.example/new.jpg');
  });

  test('reports a profile rename that did not reach the cloud', () async {
    final cloudStore = ViewerProfileStore(
      remote: _FailingUpsertProfileRemote(),
      currentUserId: () => 'test-user',
    );
    await cloudStore.loadForUser();

    final synced = await cloudStore.rename(kDefaultProfileId, 'Evening');

    expect(synced, isFalse);
    expect(cloudStore.activeProfile.name, 'Evening');
  });

  test('old rows without a photo read as icon-only', () {
    final hive = ViewerProfile.fromJson({'id': 'x', 'name': 'X'});
    expect(hive.photoUrl, isNull);
  });

  test(
    'local startup keeps the saved active profile when cloud hangs',
    () async {
      final box = Hive.box(ViewerProfileStore.boxName);
      await box.put('profiles:startup-user', [
        const ViewerProfile(id: EntityId(kDefaultProfileId), name: 'Main').toJson(),
        const ViewerProfile(id: EntityId('saved-profile'), name: 'Saved').toJson(),
      ]);
      await box.put('active:startup-user', 'saved-profile');
      final cached = ViewerProfileStore(
        remote: _HangingProfileRemote(),
        currentUserId: () => 'startup-user',
      );

      await cached.loadForUser(attemptRemote: false);

      expect(cached.isLoadedForCurrentUser, isTrue);
      expect(cached.activeId, 'saved-profile');
      expect(cached.activeProfile.name, 'Saved');
      expect(cached.profiles, hasLength(2));
    },
  );

  test(
    'attemptRemote false applies local profiles without waiting on the network',
    () async {
      String? owner = 'account-offline';
      final offline = ViewerProfileStore(
        remote: _HangingProfileRemote(),
        currentUserId: () => owner,
      );
      final sw = Stopwatch()..start();
      await offline.loadForUser(displayName: 'Account', attemptRemote: false);
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
      expect(offline.isLoadedForCurrentUser, isTrue);
      expect(offline.activeProfile.name, 'Account');
    },
  );

  test(
    'adoptTransferredProfile syncs cache, revision and bounds (M4)',
    () async {
      final before = store.revision.value;
      final adopted = await store.adoptTransferredProfile({
        'id': 'prof-transfer',
        'name': 'Bee',
        'bio': 'from the phone',
        'avatar': 99,
        'isKids': false,
        'photoUrl': 'file:///etc/passwd',
        'coverUrl': 'https://example.com/cover.jpg',
      });
      expect(adopted, isTrue);
      expect(store.profiles.map((p) => p.id), contains('prof-transfer'));
      expect(store.revision.value, greaterThan(before));
      final profile = store.profiles.firstWhere(
        (p) => p.id == 'prof-transfer',
      );
      expect(profile.avatar, 11);
      expect(profile.photoUrl, isNull);
      expect(profile.coverUrl, 'https://example.com/cover.jpg');
      // Re-adopting the same id never overwrites.
      expect(
        await store.adoptTransferredProfile({
          'id': 'prof-transfer',
          'name': 'Changed',
        }),
        isTrue,
      );
      expect(
        store.profiles.firstWhere((p) => p.id == 'prof-transfer').name,
        'Bee',
      );
      // Invalid names are refused.
      expect(
        await store.adoptTransferredProfile({
          'id': 'prof-bad',
          'name': 'N' * 25,
        }),
        isFalse,
      );
      // A later local save does not drop the transferred profile.
      await store.create('Local');
      expect(store.profiles.map((p) => p.id), contains('prof-transfer'));
      final restarted = ViewerProfileStore();
      await restarted.loadForUser();
      expect(restarted.profiles.map((p) => p.id), contains('prof-transfer'));
    },
  );
  group('pin217 box tipe asing fail-closed', () {
    late Directory dir217;

    setUp(() async {
      await Hive.close();
      dir217 = await Directory.systemTemp.createTemp('pin217plum');
      Hive.init(dir217.path);
    });

    tearDown(() async {
      await Hive.close();
      if (dir217.existsSync()) dir217.deleteSync(recursive: true);
    });

    test('pin217 box Object? sah terbaca-tertulis persisten', () async {
      final box = await Hive.openBox<Object?>(ViewerProfileStore.boxName);
      final store217 = ViewerProfileStore();
      expect(store217.askOnLaunch, isTrue);
      await store217.setAskOnLaunch(false);
      expect(store217.askOnLaunch, isFalse);
      expect(box.get(ViewerProfileStore.askOnLaunchKey), isFalse);
      await store217.loadForUser(displayName: 'Account');
      expect(store217.profiles, isNotEmpty);
      expect(store217.activeId, EntityId(kDefaultProfileId));
      expect(store217.dataProfileId, kDefaultProfileId);
    });

    test('pin217 box Object sah terbaca-tertulis', () async {
      await Hive.openBox<Object>(ViewerProfileStore.boxName);
      final store217 = ViewerProfileStore();
      await store217.setAskOnLaunch(false);
      expect(store217.askOnLaunch, isFalse);
    });

    test('pin217 box asing int default zero-write utuh', () async {
      final box = await Hive.openBox<int>(ViewerProfileStore.boxName);
      await box.put('sentinel', 7);
      final store217 = ViewerProfileStore();
      expect(store217.askOnLaunch, isTrue);
      expect(store217.dataProfileId, kDefaultProfileId);
      expect(store217.recoverableProfiles, isEmpty);
      await store217.setAskOnLaunch(false);
      expect(store217.askOnLaunch, isTrue);
      await store217.isolateGuestData();
      await store217.loadForUser(displayName: 'Account');
      expect(store217.profiles, isNotEmpty);
      expect(store217.activeId, EntityId(kDefaultProfileId));
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });

    test('pin217 mistyped default lalu tertimpa', () async {
      final box = await Hive.openBox(ViewerProfileStore.boxName);
      await box.put(ViewerProfileStore.askOnLaunchKey, 'yes');
      await box.put('active:local', 42);
      final store217 = ViewerProfileStore();
      expect(store217.askOnLaunch, isTrue);
      await store217.setAskOnLaunch(false);
      expect(store217.askOnLaunch, isFalse);
      await store217.loadForUser(displayName: 'Account');
      expect(store217.activeId, EntityId(kDefaultProfileId));
    });

    test('pin217 gate guest utuh di box Object?', () async {
      final box = await Hive.openBox<Object?>(ViewerProfileStore.boxName);
      await box.put('isolated_guest_data', true);
      await box.put('profiles:account-a', const []);
      final store217 = ViewerProfileStore();
      expect(store217.dataProfileId, kGuestProfileId);
    });
  });

}

class _DelayedListProfileRemote extends _MemoryProfileRemote {
  bool delay = false;
  final snapshotTaken = Completer<void>();
  final releaseSnapshot = Completer<void>();

  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) async {
    final snapshot = await super.listFor(userId);
    if (delay) {
      snapshotTaken.complete();
      await releaseSnapshot.future;
    }
    return snapshot;
  }
}

class _BlockingDeleteProfileRemote implements ViewerProfileRemote {
  final deleteStarted = Completer<void>();
  final allowDelete = Completer<void>();

  @override
  Future<void> delete(UserId userId, ProfileId profileId) {
    deleteStarted.complete();
    return allowDelete.future;
  }

  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) async => [];

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) async {}
}

class _MemoryProfileRemote implements ViewerProfileRemote {
  final Map<String, ViewerProfile> rows = {};
  final deletedIds = <String>{};
  bool offline = false;

  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) async => [
    for (final id in deletedIds) {'profile_id': id, 'deleted': true},
    for (final p in rows.values)
      {
        'profile_id': p.id,
        'name': p.name,
        'avatar': p.avatar,
        'is_kids': p.isKids,
        'photo_url': p.photoUrl,
        'cover_url': p.coverUrl,
        'bio': p.bio,
        'accent_color': p.accentColor,
        'material_you': p.materialYou,
        'amoled': p.amoled,
      },
  ];

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) async {
    if (offline) throw const SocketException('offline');
    rows[profile.id] = profile;
  }

  @override
  Future<void> delete(UserId userId, ProfileId profileId) async {
    if (offline) throw const SocketException('offline');
    if (rows.remove(profileId) != null) deletedIds.add(profileId);
  }
}

class _FailingUpsertProfileRemote implements ViewerProfileRemote {
  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) async => [];

  @override
  Future<void> delete(UserId userId, ProfileId profileId) async {}

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) async {
    throw const SocketException('offline');
  }
}

class _FailingDeleteProfileRemote implements ViewerProfileRemote {
  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) async => [];

  @override
  Future<void> delete(UserId userId, ProfileId profileId) async {
    throw const SocketException('offline');
  }

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) async {}
}

class _HangingProfileRemote implements ViewerProfileRemote {
  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) =>
      Completer<List<Map<String, dynamic>>>().future;

  @override
  Future<void> delete(UserId userId, ProfileId profileId) =>
      Completer<void>().future;

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) =>
      Completer<void>().future;
}

class _AccountSwitchProfileRemote implements ViewerProfileRemote {
  final accountAStarted = Completer<void>();
  final accountAResult = Completer<List<Map<String, dynamic>>>();

  @override
  Future<List<Map<String, dynamic>>> listFor(UserId userId) {
    if (userId == 'account-a') {
      accountAStarted.complete();
      return accountAResult.future;
    }
    return Future.value([
      {'profile_id': kDefaultProfileId, 'name': 'Account B'},
    ]);
  }

  @override
  Future<void> delete(UserId userId, ProfileId profileId) async {}

  @override
  Future<void> upsert(UserId userId, ViewerProfile profile) async {}
}
