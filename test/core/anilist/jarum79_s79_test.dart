import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late Box box;
  late AniListStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('anilist-s79-');
    Hive.init(directory.path);
    box = await Hive.openBox(AniListStore.boxName);
    store = AniListStore();
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S79 avatar viewer AniList skema/kontrol/userinfo/non-String '
      'fail-closed di getter/save/export/import', () async {
    final bad = <Object?>[
      'http://cdn.example.com/a.png',
      'data:image/png;base64,AAAA',
      'javascript:alert(1)',
      'file:///etc/passwd',
      'https://user:pass@cdn.example.com/a.png',
      'https:///a.png',
      'https://cdn.example.com/a b.png',
      'https://cdn.example.com/a\u{202E}b.png',
      'https://cdn.example.com/${'a' * 2048}.png',
      42,
    ];
    for (final avatar in bad) {
      await box.put('viewerAvatar', avatar);
      expect(store.viewerAvatar, isNull, reason: '$avatar');
      await box.put('accessToken', 'test-token');
      await box.put('viewerId', 1);
      expect(store.exportSession()?['viewerAvatar'], isNull,
          reason: '$avatar');
      await store.importSession({
        'accessToken': 'test-token',
        'viewerId': 1,
        'viewerAvatar': avatar,
      });
      expect(box.get('viewerAvatar'), isNull, reason: '$avatar');
      expect(store.viewerAvatar, isNull, reason: '$avatar');
      if (avatar is String) {
        await store.saveViewer(
            id: EntityNumericId(1), name: 'tester', avatar: ImageUrl(avatar));
        expect(box.get('viewerAvatar'), isNull, reason: avatar);
        expect(store.viewerAvatar, isNull, reason: avatar);
      }
    }
  });

  test('S79 avatar https sah tetap lolos semua jalur', () async {
    const good = 'https://s4.anilist.co/file/anilistcdn/user/avatar/large/a.png';
    await store.saveViewer(
        id: EntityNumericId(1), name: 'tester', avatar: ImageUrl(good));
    expect(store.viewerAvatar, good);
    await box.put('accessToken', 'test-token');
    expect(store.exportSession()?['viewerAvatar'], good);
    await store.importSession({
      'accessToken': 'test-token',
      'viewerId': 1,
      'viewerAvatar': ' $good ',
    });
    expect(store.viewerAvatar, good);
  });
}
