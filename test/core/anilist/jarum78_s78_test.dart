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
    directory = await Directory.systemTemp.createTemp('anilist-s78-');
    Hive.init(directory.path);
    box = await Hive.openBox(AniListStore.boxName);
    store = AniListStore();
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S78 label viewer AniList kontrol/bidi/zero-width/overlong/non-String '
      'fail-closed di getter/save/export/import', () async {
    final bad = <Object?>[
      'evil\nadmin',
      'evil\radmin',
      'evil\u{202E}admin',
      'evil\u{2066}admin',
      'evil\u{061C}admin',
      'evil\u{200B}admin',
      'evil\u{FEFF}admin',
      'evil\u{00AD}admin',
      'a' * 65,
      42,
    ];
    for (final label in bad) {
      // Token hidup di secure storage (AY3): sesi sah lewat
      // saveSession, bukan box legacy accessToken.
      await store.saveSession(token: 'test-token', expiresAt: 0);
      await store.saveViewer(id: EntityNumericId(1), name: 'tester');
      expect(store.viewerName, 'tester');
      await box.put('viewerName', label);
      expect(store.viewerName, isNull, reason: '$label');
      await box.put('accessToken', 'test-token');
      await box.put('viewerId', 1);
      expect(store.exportSession()?['viewerName'], isNull, reason: '$label');
      await store.importSession({
        'accessToken': 'test-token',
        'viewerId': 1,
        'viewerName': label,
      });
      expect(box.get('viewerName'), isNull, reason: '$label');
      expect(store.viewerName, isNull, reason: '$label');
      if (label is String) {
        await store.saveViewer(id: EntityNumericId(1), name: label);
        expect(box.get('viewerName'), isNull, reason: label);
        expect(store.viewerName, isNull, reason: label);
      }
    }
  });

  test('S78 label sah termasuk ZWNJ/ZWJ dan 64 rune tetap lolos', () async {
    for (final label in ['tester', 'a\u{200C}b\u{200D}c', 'a' * 64]) {
      await store.importSession({
        'accessToken': 'test-token',
        'viewerId': 1,
        'viewerName': ' $label ',
      });
      expect(store.viewerName, label);
      expect(store.exportSession()?['viewerName'], label);
    }
  });
}
