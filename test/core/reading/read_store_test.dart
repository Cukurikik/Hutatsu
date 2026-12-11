import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('read_store');
    Hive.init(dir.path);
    await ReadStore.init();
    IncognitoMode.notifier.value = false;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('save/get round-trip, keyed per chapter', () async {
    final s = ReadStore();
    await s.save(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), pos: 3, total: 20);
    expect(s.get(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), (pos: 3, total: 20));
    expect(s.get(SourceId('js:m'), ShowId('show1'), ChapterId('ch2')), isNull);
  });

  test(
    'chapter bookmarks survive reads and stay scoped to their profile',
    () async {
      var profile = 'first';
      final s = ReadStore(currentProfileId: () => profile);
      await s.setBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), bookmarked: true);
      expect(s.isBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isTrue);
      expect(s.get(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isNull);
      expect(s.finished(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isFalse);
      expect(s.isBookmarked(SourceId('js:m'), ShowId('show2'), ChapterId('ch1')), isFalse);

      await s.save(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), pos: 3, total: 20);
      await s.setRead(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), read: true);
      expect(s.isBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isTrue);

      profile = 'second';
      expect(s.isBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isFalse);
      profile = 'first';
      await s.setBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), bookmarked: false);
      expect(s.isBookmarked(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isFalse);
      expect(s.get(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), (pos: 3, total: 20));
      expect(s.finished(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isTrue);
    },
  );

  test('finished: manga last page', () async {
    final s = ReadStore();
    await s.save(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), pos: 19, total: 20);
    expect(s.finished(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isTrue);
    await s.save(SourceId('js:m'), ShowId('show1'), ChapterId('ch2'), pos: 10, total: 20);
    expect(s.finished(SourceId('js:m'), ShowId('show1'), ChapterId('ch2')), isFalse);
  });

  test('finished: novel ≥95% scroll', () async {
    final s = ReadStore();
    await s.save(SourceId('js:n'), ShowId('book'), ChapterId('ch1'), pos: 960, total: 1000);
    expect(s.finished(SourceId('js:n'), ShowId('book'), ChapterId('ch1')), isTrue);
  });

  test('incognito: save is a no-op while on', () async {
    final s = ReadStore();
    IncognitoMode.notifier.value = true;
    await s.save(SourceId('js:m'), ShowId('show1'), ChapterId('ch1'), pos: 3, total: 20);
    expect(s.get(SourceId('js:m'), ShowId('show1'), ChapterId('ch1')), isNull);
    IncognitoMode.notifier.value = false;
  });
}
