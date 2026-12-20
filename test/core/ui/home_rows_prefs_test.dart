import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';

// Dumb storage still has invariants worth pinning: a layout that was never
// customized must read as null (so the caller falls back to the default
// arrangement), saves must round-trip verbatim — including the hidden-row
// prefix, which this class must not interpret — and every mutation must bump
// the revision main.dart listens to. T3 adds the per-profile invariants:
// one profile's drag/hide never moves another profile's Home, the default
// profile keeps its pre-T3 legacy key, and the incognito / half-loaded
// identity gate fails closed for reads and writes alike.
void main() {
  late Directory dir;

  const defaultId = HomeRowsIdentity.loaded(kDefaultProfileId);
  const kidId = HomeRowsIdentity.loaded(ProfileId('kid'));
  const guestId = HomeRowsIdentity.loaded(kGuestProfileId);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_rows_prefs_test');
    Hive.init(dir.path);
    await HomeRowsPrefs.init();
  });

  tearDown(() async {
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a layout with nothing saved reads as null', () {
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId),
      isNull,
    );
  });

  test('save round-trips the entries verbatim, prefixes included', () async {
    expect(
      await HomeRowsPrefs.save('anilist::anime', [
        'local:continue',
        '!tracker:continue',
        'section:Trending',
      ], identity: defaultId),
      isTrue,
    );
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      'local:continue',
      '!tracker:continue',
      'section:Trending',
    ]);
  });

  test('each layout key is independent', () async {
    await HomeRowsPrefs.save('anilist::anime', [
      'local:continue',
    ], identity: defaultId);
    await HomeRowsPrefs.save('tmdb::video', [
      'section:Trending',
    ], identity: defaultId);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      'local:continue',
    ]);
    expect(HomeRowsPrefs.savedFor('tmdb::video', identity: defaultId), [
      'section:Trending',
    ]);
  });

  test('each profile keeps its own arrangement for one layout', () async {
    const alice = ProfileId('alice');
    const bob = ProfileId('bob');
    await HomeRowsPrefs.save('anilist::anime', ['local:continue'],
        profileId: alice);
    await HomeRowsPrefs.save('anilist::anime', ['!local:continue'],
        profileId: bob);
    expect(
        HomeRowsPrefs.savedFor('anilist::anime', profileId: alice),
        ['local:continue']);
    expect(HomeRowsPrefs.savedFor('anilist::anime', profileId: bob),
        ['!local:continue']);
    // Neither leaks into the default profile's legacy bucket.
    expect(HomeRowsPrefs.savedFor('anilist::anime'), isNull);
    // Resetting one profile leaves the other untouched.
    await HomeRowsPrefs.resetFor('anilist::anime', profileId: alice);
    expect(
        HomeRowsPrefs.savedFor('anilist::anime', profileId: alice), isNull);
    expect(HomeRowsPrefs.savedFor('anilist::anime', profileId: bob),
        ['!local:continue']);
  });

  test('the default profile keeps the legacy bare layout key', () async {
    await HomeRowsPrefs.save('anilist::anime', ['section:Trending']);
    expect(HomeRowsPrefs.keyFor(kDefaultProfileId, 'anilist::anime'),
        'anilist::anime');
    // A pre-scoping arrangement is the default profile's, and a
    // non-default profile does not inherit it.
    expect(
        HomeRowsPrefs.savedFor('anilist::anime',
            profileId: const ProfileId('alice')),
        isNull);
    expect(
        HomeRowsPrefs.keyFor(const ProfileId('alice'), 'anilist::anime'),
        'p:alice::anilist::anime');
    // The guest bucket is its own scope, never the account default.
    expect(
        HomeRowsPrefs.savedFor('anilist::anime',
            profileId: kGuestProfileId),
        isNull);
  });

  test('save and reset bump the revision', () async {
    var rev = HomeRowsPrefs.revision.value;
    await HomeRowsPrefs.save('anilist::anime', [
      'local:continue',
    ], identity: defaultId);
    expect(HomeRowsPrefs.revision.value, rev + 1);
    rev = HomeRowsPrefs.revision.value;
    await HomeRowsPrefs.resetFor('anilist::anime', identity: defaultId);
    expect(HomeRowsPrefs.revision.value, rev + 1);
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId),
      isNull,
    );
  });

  test('arrangements are isolated per profile, guest included', () async {
    await HomeRowsPrefs.save('anilist::anime', [
      '!section:Trending',
      'local:continue',
    ], identity: defaultId);
    // A profile with nothing saved starts from the shipped arrangement,
    // never from the default profile's choices.
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: kidId), isNull);
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: guestId),
      isNull,
    );

    await HomeRowsPrefs.save('anilist::anime', [
      'section:Trending',
      '!local:continue',
    ], identity: kidId);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      '!section:Trending',
      'local:continue',
    ]);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: kidId), [
      'section:Trending',
      '!local:continue',
    ]);

    // Resetting one profile leaves the others untouched.
    await HomeRowsPrefs.resetFor('anilist::anime', identity: kidId);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: kidId), isNull);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      '!section:Trending',
      'local:continue',
    ]);
  });

  test('the default profile keeps the pre-T3 legacy layout key', () async {
    // What an older build wrote: the plain layout key, no profile prefix.
    await Hive.box(HomeRowsPrefs.boxName).put('anilist::anime', [
      '!section:Trending',
    ]);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      '!section:Trending',
    ]);
    // ...and it is the default profile's alone, not every profile's.
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: kidId), isNull);
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: guestId),
      isNull,
    );
  });

  test('incognito fails closed: no read, no write, no reset', () async {
    await HomeRowsPrefs.save('anilist::anime', [
      '!section:Trending',
    ], identity: kidId);
    const incognito = HomeRowsIdentity(
      profileId: ProfileId('kid'),
      identityLoaded: true,
      incognito: true,
    );
    final rev = HomeRowsPrefs.revision.value;
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: incognito),
      isNull,
    );
    expect(
      await HomeRowsPrefs.save('anilist::anime', [
        'section:Popular',
      ], identity: incognito),
      isFalse,
    );
    expect(
      await HomeRowsPrefs.resetFor('anilist::anime', identity: incognito),
      isFalse,
    );
    expect(HomeRowsPrefs.revision.value, rev);
    // The stored arrangement survives untouched for when incognito ends.
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: kidId), [
      '!section:Trending',
    ]);
  });

  test('a half-loaded identity fails closed the same way', () async {
    await HomeRowsPrefs.save('anilist::anime', [
      '!section:Trending',
    ], identity: defaultId);
    const unloaded = HomeRowsIdentity(
      profileId: kDefaultProfileId,
      identityLoaded: false,
      incognito: false,
    );
    final rev = HomeRowsPrefs.revision.value;
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: unloaded),
      isNull,
    );
    expect(
      await HomeRowsPrefs.save('anilist::anime', [
        'section:Popular',
      ], identity: unloaded),
      isFalse,
    );
    expect(
      await HomeRowsPrefs.resetFor('anilist::anime', identity: unloaded),
      isFalse,
    );
    expect(
      HomeRowsPrefs.savedFor('anilist::anime', identity: const HomeRowsIdentity.blocked()),
      isNull,
    );
    expect(HomeRowsPrefs.revision.value, rev);
    expect(HomeRowsPrefs.savedFor('anilist::anime', identity: defaultId), [
      '!section:Trending',
    ]);
  });
}
