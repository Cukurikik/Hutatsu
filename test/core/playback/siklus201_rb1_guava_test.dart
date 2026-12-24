// siklus201: entri coverHeaders mistyped/legacy di
// watch_history + my_list tidak boleh di-stringify jadi
// header sampah ('123':'true','Referer':'[x]','X':'null')
// yang dikirim fetch cover; hanya entri String/String
// dipertahankan persis, sekelas PageImage siklus199.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';

void main() {
  late Directory tmpDir;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('siklus201_rb1');
    Hive.init(tmpDir.path);
    await WatchHistory.init();
    await MyListStore.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  });

  const bad = <dynamic, dynamic>{
    'Referer': 'https://x.test/',
    123: true,
    'X-List': ['a'],
    'X-Null': null,
    true: 'yes',
  };

  test('watch_history mistyped coverHeaders entries dropped', () async {
    await Hive.box<Map>(WatchHistory.boxName).put('src::show1', {
      'sourceId': 'src',
      'showId': 'show1',
      'showTitle': 'T',
      'coverHeaders': bad,
      'updatedAt': 1,
    });
    final history = WatchHistory(SupabaseService(), () => null);
    expect(history.all().single.coverHeaders, {
      'Referer': 'https://x.test/',
    });
  });

  test('my_list mistyped coverHeaders entries dropped', () async {
    await Hive.box<Map>(MyListStore.boxName).put('src::item1', {
      'id': 'item1',
      'title': 'T',
      'cover': 'c.png',
      'coverHeaders': bad,
      'url': 'https://x/item1',
      'type': 'anime',
      'sourceId': 'src',
    });
    final store = MyListStore(SupabaseService(), () => null);
    expect(store.all().single.coverHeaders, {
      'Referer': 'https://x.test/',
    });
  });

  test('valid/absent coverHeaders exact', () async {
    await Hive.box<Map>(WatchHistory.boxName).put('src::show2', {
      'sourceId': 'src',
      'showId': 'show2',
      'showTitle': 'T',
      'coverHeaders': <dynamic, dynamic>{'Referer': 'https://y.test/'},
      'updatedAt': 2,
    });
    await Hive.box<Map>(WatchHistory.boxName).put('src::show3', {
      'sourceId': 'src',
      'showId': 'show3',
      'showTitle': 'T',
      'updatedAt': 3,
    });
    final history = WatchHistory(SupabaseService(), () => null);
    final byId = {for (final e in history.all()) '${e.showId}': e};
    expect(byId['show2']!.coverHeaders, {'Referer': 'https://y.test/'});
    expect(byId['show3']!.coverHeaders, isNull);
  });
}
