import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tempDir;
  var active = kDefaultProfileId;
  TitlePrefsStore store() =>
      TitlePrefsStore(currentProfileId: () => active);

  setUp(() async {
    active = kDefaultProfileId;
    tempDir = await Directory.systemTemp.createTemp('title_prefs_purge');
    Hive.init(tempDir.path);
    await TitlePrefsStore.init();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('remembered choices do not leak across profiles', () async {
    final s = store();
    await s.setCategory(SourceId('src'), ShowUrl('show-1'), 'dub');
    await s.setQuality(SourceId('src'), ShowUrl('show-1'), '1080p');
    expect(s.category(SourceId('src'), ShowUrl('show-1')), 'dub');

    active = ProfileId('profile-b');
    expect(s.category(SourceId('src'), ShowUrl('show-1')), isNull);
    expect(s.quality(SourceId('src'), ShowUrl('show-1')), isNull);
    await s.setCategory(SourceId('src'), ShowUrl('show-1'), 'sub');

    active = kDefaultProfileId;
    expect(s.category(SourceId('src'), ShowUrl('show-1')), 'dub');
    active = ProfileId('profile-b');
    expect(s.category(SourceId('src'), ShowUrl('show-1')), 'sub');
  });

  test('legacy unprefixed rows belong to the default profile only',
      () async {
    // Row written before scoping existed.
    await Hive.box<Map>(TitlePrefsStore.boxName)
        .put('src::show-legacy', {'category': 'dub', 'favorite': true});
    final s = store();
    // Default reads its legacy row through the plain key.
    await s.setQuality(SourceId('src'), ShowUrl('show-legacy'), '720p');
    expect(s.category(SourceId('src'), ShowUrl('show-legacy')), 'dub');
    expect(s.isFavorite(SourceId('src'), ShowUrl('show-legacy')), isTrue);

    active = ProfileId('profile-b');
    expect(s.category(SourceId('src'), ShowUrl('show-legacy')), isNull);
    expect(s.isFavorite(SourceId('src'), ShowUrl('show-legacy')), isFalse);
  });

  test('purgeProfile removes only that profile rows', () async {
    final s = store();
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'dub');
    active = ProfileId('profile-b');
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'sub');
    await s.setCategory(SourceId('src'), ShowUrl('b'), 'sub');
    active = ProfileId('profile-c');
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'dub');

    expect(await s.purgeProfile(ProfileId('profile-b')), 2);
    active = ProfileId('profile-b');
    expect(s.category(SourceId('src'), ShowUrl('a')), isNull);
    active = ProfileId('profile-c');
    expect(s.category(SourceId('src'), ShowUrl('a')), 'dub');
    active = kDefaultProfileId;
    expect(s.category(SourceId('src'), ShowUrl('a')), 'dub');
  });

  test('purging default removes legacy rows, keeps scoped rows', () async {
    final s = store();
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'dub');
    active = ProfileId('profile-b');
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'sub');

    expect(await s.purgeProfile(kDefaultProfileId), 1);
    active = kDefaultProfileId;
    expect(s.category(SourceId('src'), ShowUrl('a')), isNull);
    active = ProfileId('profile-b');
    expect(s.category(SourceId('src'), ShowUrl('a')), 'sub');
  });

  test('guest bucket is isolated from default and named profiles',
      () async {
    final s = store();
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'dub');
    active = kGuestProfileId;
    expect(s.category(SourceId('src'), ShowUrl('a')), isNull);
    await s.setCategory(SourceId('src'), ShowUrl('a'), 'sub');
    expect(await s.purgeProfile(kGuestProfileId), 1);
    active = kDefaultProfileId;
    expect(s.category(SourceId('src'), ShowUrl('a')), 'dub');
  });
}
