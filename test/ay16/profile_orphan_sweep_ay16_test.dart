import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_orphan_sweep.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/coach_marks.dart';

/// AY16: two-phase orphan sweep for per-profile keys.
///
/// A profile deleted on another device, a crash mid-delete, or a
/// box that was closed during delete() used to leave per-profile
/// rows behind forever: the delete path only swept the
/// `p:<id>::` prefix in 14 open boxes, and keys outside that
/// schema (`coachSeen:<id>`, `uses:`/`banner:<id>`, announcement rows
/// stamped with a profileId, scoped keys in search_history /
/// app_prefs / saved_links / session_snapshot) were never swept
/// at all. The sweep must combine every owner's live profiles,
/// mark first, delete only after a grace period, and report
/// counts without leaking keys or content.
void main() {
  late Directory directory;
  final t0 = DateTime.utc(2026, 12, 22, 10);

  Future<ProfileOrphanSweepReport> runSweep({required DateTime now}) =>
      ProfileOrphanSweep.run(
        profilesBoxName: ViewerProfileStore.boxName,
        now: now,
      );

  Future<Box> open(String name) async =>
      Hive.isBoxOpen(name) ? Hive.box(name) : Hive.openBox(name);

  Future<void> seedLive() async {
    final profiles = await open(ViewerProfileStore.boxName);
    await profiles.put('profiles:local', [
      {'id': 'default', 'name': 'Home'},
      {'id': 'alive', 'name': 'Alive'},
    ]);
    // Another account's profiles on the same device are live too.
    await profiles.put('profiles:acct-b', [
      {'id': 'other-owner', 'name': 'Other'},
    ]);
    // Deleted on another device but still recoverable: live.
    await profiles.put('recoverable:local', [
      {'id': 'recoverable-one', 'name': 'Maybe back'},
    ]);
    // Created offline, not yet uploaded: live.
    await profiles.put('pending:local', {'pending-one': 'create'});
    await profiles.put('active:local', 'alive');
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ay16_orphan');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    await seedLive();
  });

  tearDown(() async {
    CoachMarks.debugResetForTest();
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('two phases: mark first, delete after grace, live rows of '
      'every owner survive', () async {
    final myList = await open('my_list');
    await myList.put('p:gone::src::title-1', {'t': 'orphan'});
    await myList.put('p:alive::src::title-2', {'t': 'live'});
    await myList.put('p:other-owner::src::title-3', {'t': 'live'});
    await myList.put('p:recoverable-one::src::title-4', {'t': 'live'});
    await myList.put('p:pending-one::src::title-5', {'t': 'live'});
    await myList.put('legacy-default-row', {'t': 'live'});
    final uiPrefs = await open('ui_prefs');
    await uiPrefs.put('coachSeen:gone', ['settingsSearch']);
    await uiPrefs.put('coachSeen:alive', ['settingsSearch']);
    await uiPrefs.put('coachMarksEnabled', true);
    final searchHistory = await open('search_history');
    await searchHistory.put('p:gone::history', ['secret query']);
    final appPrefs = await open('app_prefs');
    await appPrefs.put('p:gone::personal_setup:local:leaf', true);
    final profileSources = await open('profile_sources');
    await profileSources.put('uses:gone', false);
    await profileSources.put('banner:gone', true);
    await profileSources.put('uses:alive', true);
    final announcements = await open('announcements');
    await announcements.put('ep-1', {
      'id': 'ep-1',
      'title': 'Gone profile episode',
      'profileId': 'gone',
    });
    await announcements.put('news-1', {'id': 'news-1', 'title': 'News'});

    final first = await runSweep(now: t0);
    expect(first.aborted, isFalse);
    expect(first.deleted, 0, reason: 'phase one only marks');
    expect(first.marked, greaterThanOrEqualTo(7));
    expect(myList.containsKey('p:gone::src::title-1'), isTrue);
    expect(uiPrefs.containsKey('coachSeen:gone'), isTrue);
    // Observability carries counts only, never keys/ids/content.
    expect(first.toString(), isNot(contains('gone')));
    expect(first.toString(), isNot(contains('secret query')));

    final early = await runSweep(
      now: t0.add(const Duration(days: 6)),
    );
    expect(early.deleted, 0, reason: 'grace period not over');
    expect(myList.containsKey('p:gone::src::title-1'), isTrue);

    final second = await runSweep(
      now: t0.add(const Duration(days: 7)),
    );
    expect(second.deleted, greaterThanOrEqualTo(7));
    expect(myList.containsKey('p:gone::src::title-1'), isFalse);
    expect(uiPrefs.containsKey('coachSeen:gone'), isFalse);
    expect(searchHistory.containsKey('p:gone::history'), isFalse);
    expect(
      appPrefs.containsKey('p:gone::personal_setup:local:leaf'),
      isFalse,
    );
    expect(profileSources.containsKey('uses:gone'), isFalse);
    expect(profileSources.containsKey('banner:gone'), isFalse);
    expect(announcements.containsKey('ep-1'), isFalse);
    // Tombstoned like AnnouncementStore.purgeProfile, so a
    // re-fetch cannot resurrect it under a recycled profile id.
    expect(announcements.containsKey('deleted:ep-1'), isTrue);

    // Everything live survived, every owner included.
    expect(myList.containsKey('p:alive::src::title-2'), isTrue);
    expect(myList.containsKey('p:other-owner::src::title-3'), isTrue);
    expect(myList.containsKey('p:recoverable-one::src::title-4'), isTrue);
    expect(myList.containsKey('p:pending-one::src::title-5'), isTrue);
    expect(myList.containsKey('legacy-default-row'), isTrue);
    expect(uiPrefs.containsKey('coachSeen:alive'), isTrue);
    expect(uiPrefs.containsKey('coachMarksEnabled'), isTrue);
    expect(profileSources.containsKey('uses:alive'), isTrue);
    expect(announcements.containsKey('news-1'), isTrue);
    expect(second.skippedClosedBoxes, greaterThan(0));
  });

  test('a profile that comes back clears its mark; the grace '
      'clock restarts from zero', () async {
    final myList = await open('my_list');
    await myList.put('p:back::src::title', {'t': 'row'});
    await runSweep(now: t0);

    final profiles = await open(ViewerProfileStore.boxName);
    await profiles.put('profiles:local', [
      {'id': 'default', 'name': 'Home'},
      {'id': 'alive', 'name': 'Alive'},
      {'id': 'back', 'name': 'Back'},
    ]);
    final revived = await runSweep(
      now: t0.add(const Duration(days: 30)),
    );
    expect(revived.deleted, 0);
    expect(myList.containsKey('p:back::src::title'), isTrue);

    // Gone again: the old mark must not delete it instantly.
    await seedLive();
    final again = await runSweep(
      now: t0.add(const Duration(days: 31)),
    );
    expect(again.deleted, 0, reason: 'mark was cleared on revival');
    expect(myList.containsKey('p:back::src::title'), isTrue);
  });

  test('fail-closed: no readable profile registry, no sweep',
      () async {
    final myList = await open('my_list');
    await myList.put('p:gone::src::title', {'t': 'row'});
    await Hive.box(ViewerProfileStore.boxName).close();

    final report = await runSweep(
      now: t0.add(const Duration(days: 365)),
    );
    expect(report.aborted, isTrue);
    expect(report.deleted, 0);
    expect(report.marked, 0);
    expect(myList.containsKey('p:gone::src::title'), isTrue);
  });

  test('a live profile id longer than the scoped-key hash limit '
      'is never mistaken for an orphan', () async {
    final longId = 'a' * 120;
    final profiles = await open(ViewerProfileStore.boxName);
    await profiles.put('profiles:local', [
      {'id': 'default', 'name': 'Home'},
      {'id': longId, 'name': 'Long'},
    ]);
    final myList = await open('my_list');
    final scoped = profileScopedKey(ProfileId(longId), 'src::title');
    await myList.put(scoped, {'t': 'live'});
    final uiPrefs = await open('ui_prefs');
    await uiPrefs.put('coachSeen:$longId', ['settingsSearch']);

    await runSweep(now: t0);
    final second = await runSweep(
      now: t0.add(const Duration(days: 30)),
    );
    expect(second.deleted, 0);
    expect(myList.containsKey(scoped), isTrue);
    expect(uiPrefs.containsKey('coachSeen:$longId'), isTrue);
  });

  test('delete() purges out-of-schema keys immediately and '
      'clears the coach-seen cache', () async {
    await ThemeController.init();
    await ThemeController.setAccent(AppColors.defaultAccent);
    await ThemeController.setMaterialYou(false);
    await ThemeController.setAmoled(false);
    final store = ViewerProfileStore();
    await store.loadForUser(displayName: 'Home');
    final profile = (await store.create('Private'))!;
    final id = profile.id.value;

    final uiPrefs = await open('ui_prefs');
    await CoachMarks.init();
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: id,
      incognito: false,
    );
    expect(uiPrefs.containsKey('coachSeen:$id'), isTrue);
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: id,
        isKids: false,
      ),
      isFalse,
    );
    final searchHistory = await open('search_history');
    await searchHistory.put('p:$id::history', ['query']);
    final announcements = await open('announcements');
    await announcements.put('ep-9', {
      'id': 'ep-9',
      'title': 'Private episode',
      'profileId': id,
    });
    final profileSources = await open('profile_sources');
    await profileSources.put('uses:$id', false);

    expect(await store.delete(ProfileId(id)), isTrue);

    expect(uiPrefs.containsKey('coachSeen:$id'), isFalse);
    expect(searchHistory.containsKey('p:$id::history'), isFalse);
    expect(announcements.containsKey('ep-9'), isFalse);
    expect(announcements.containsKey('deleted:ep-9'), isTrue);
    expect(profileSources.containsKey('uses:$id'), isFalse);
    // In-memory seen cache died with the profile too.
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: id,
        isKids: false,
      ),
      isTrue,
    );
  });
}
