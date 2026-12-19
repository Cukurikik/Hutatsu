import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';

// Dumb storage still has invariants worth pinning: a layout that was never
// customized must read as null (so the caller falls back to the default
// arrangement), saves must round-trip verbatim — including the hidden-row
// prefix, which this class must not interpret — and every mutation must bump
// the revision main.dart listens to.
void main() {
  late Directory dir;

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
    expect(HomeRowsPrefs.savedFor('anilist::anime'), isNull);
  });

  test('save round-trips the entries verbatim, prefixes included', () async {
    await HomeRowsPrefs.save('anilist::anime', [
      'local:continue',
      '!tracker:continue',
      'section:Trending',
    ]);
    expect(HomeRowsPrefs.savedFor('anilist::anime'), [
      'local:continue',
      '!tracker:continue',
      'section:Trending',
    ]);
  });

  test('each layout key is independent', () async {
    await HomeRowsPrefs.save('anilist::anime', ['local:continue']);
    await HomeRowsPrefs.save('tmdb::video', ['section:Trending']);
    expect(HomeRowsPrefs.savedFor('anilist::anime'), ['local:continue']);
    expect(HomeRowsPrefs.savedFor('tmdb::video'), ['section:Trending']);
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
    await HomeRowsPrefs.save('anilist::anime', ['local:continue']);
    expect(HomeRowsPrefs.revision.value, rev + 1);
    rev = HomeRowsPrefs.revision.value;
    await HomeRowsPrefs.resetFor('anilist::anime');
    expect(HomeRowsPrefs.revision.value, rev + 1);
    expect(HomeRowsPrefs.savedFor('anilist::anime'), isNull);
  });
}
