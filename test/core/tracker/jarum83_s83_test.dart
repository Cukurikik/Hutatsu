// Siklus83 RB1 guava jarum83: avatar tracker lain
// (betaseries/mal/mangabaka/simkl) trim saja belum
// https-host fail-closed + autoSync/lastSync cast
// anilist_store. Avatar http/skema lain/userinfo/
// kontrol/bidi/>2048 tidak boleh lolos getter/import/
// export; https sah berpadding tetap trim-lolos.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';

const _badAvatars = <String>[
  'http://cdn.example/a.png',
  'javascript:alert(1)',
  'data:image/png;base64,AAAA',
  '//cdn.example/a.png',
  'https://user@cdn.example/a.png',
  'https:///a.png',
  'https://cdn.example/a b.png',
  'https://cdn.example/a\nb.png',
  'https://cdn.example/\u{202E}a.png',
  'file:///etc/passwd',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum83-');
    Hive.init(dir.path);
    await Hive.openBox(AniListStore.boxName);
    await Hive.openBox(BetaSeriesService.boxName);
    await Hive.openBox(MalService.boxName);
    await Hive.openBox(SimklService.boxName);
    await Hive.openBox(MangaBakaService.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('S83 avatar MAL/Simkl/MangaBaka non-https fail-closed',
      () async {
    final dio = Dio();
    final services = <String, dynamic>{
      'mal': MalService(dio),
      'simkl': SimklService(dio),
      'mangabaka': MangaBakaService(dio),
    };
    for (final entry in services.entries) {
      final svc = entry.value;
      for (final bad in [..._badAvatars, 'https://x/${'a' * 2050}']) {
        await svc.importSession({
          'accessToken': 'tok',
          'viewerName': 'Viewer',
          'viewerAvatar': bad,
        });
        expect(svc.viewerAvatar, isNull,
            reason: '${entry.key} import $bad');
        expect(svc.exportSession()?['viewerAvatar'], isNull,
            reason: '${entry.key} export $bad');
      }
      // Nilai rusak yang sudah terlanjur di box (getter).
      final box = Hive.box(entry.key);
      for (final bad in _badAvatars) {
        await box.put('viewerAvatar', bad);
        expect(svc.viewerAvatar, isNull,
            reason: '${entry.key} getter $bad');
        expect(svc.exportSession()?['viewerAvatar'], isNull,
            reason: '${entry.key} export-box $bad');
      }
      await svc.importSession({
        'accessToken': 'tok',
        'viewerName': 'Viewer',
        'viewerAvatar': '  https://cdn.example/a.png  ',
      });
      expect(svc.viewerAvatar, 'https://cdn.example/a.png',
          reason: '${entry.key} https sah');
      expect(svc.exportSession()?['viewerAvatar'],
          'https://cdn.example/a.png',
          reason: '${entry.key} export https sah');
    }
  });

  test('S83 avatar BetaSeries non-https fail-closed', () async {
    final svc = BetaSeriesService(
      Dio(),
      apiKey: 'test-key',
      identityLoaded: () => true,
      isKids: () => false,
      incognito: () => false,
      scopeKey: () => 'account-a|profile-1',
      listenForLinks: false,
    );
    for (final bad in [..._badAvatars, 'https://x/${'a' * 2050}']) {
      await svc.importSession({
        'accessToken': 'tok',
        'viewerName': 'viewer7',
        'viewerAvatar': bad,
      });
      expect(svc.viewerAvatar, isNull, reason: 'import $bad');
      expect(svc.exportSession()?['viewerAvatar'], isNull,
          reason: 'export $bad');
    }
    await svc.importSession({
      'accessToken': 'tok',
      'viewerName': 'viewer7',
      'viewerAvatar': '  https://cdn.example/a.png  ',
    });
    expect(svc.viewerAvatar, 'https://cdn.example/a.png');
    expect(svc.exportSession()?['viewerAvatar'],
        'https://cdn.example/a.png');
  });

  test('S83 autoSync/lastSync AniList cast fail-closed', () async {
    final store = AniListStore();
    final box = Hive.box(AniListStore.boxName);
    for (final bad in <Object?>['false', 0, 1, [true], {'a': 1}]) {
      await box.put('autoSync', bad);
      expect(store.autoSync, isTrue, reason: 'autoSync $bad');
    }
    await box.put('autoSync', false);
    expect(store.autoSync, isFalse);
    await box.put('autoSync', true);
    expect(store.autoSync, isTrue);
    await box.delete('autoSync');
    expect(store.autoSync, isTrue);

    for (final bad in <Object?>[
      42,
      true,
      ['x'],
      '   ',
      'a\nb',
      'a\u{202E}b',
      'x' * 600,
    ]) {
      await box.put('lastSync', bad);
      expect(store.lastSyncInfo, isNull, reason: 'lastSync $bad');
    }
    await store.setLastSync('  synced 3 items  ');
    expect(store.lastSyncInfo, 'synced 3 items');
    await store.setLastSync('bad\ninfo');
    expect(store.lastSyncInfo, isNull);
  });
}
