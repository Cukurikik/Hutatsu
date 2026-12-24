import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';

class _ViewerAdapter implements HttpClientAdapter {
  _ViewerAdapter(this.viewer);
  final Object? viewer;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode({
          'data': {'Viewer': viewer}
        }),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
}

AniListApi _api(Object? viewer) =>
    AniListApi(Dio()..httpClientAdapter = _ViewerAdapter(viewer),
        () => 'test-token');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late Box box;
  late AniListStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('anilist-s82-');
    Hive.init(directory.path);
    box = await Hive.openBox(AniListStore.boxName);
    store = AniListStore();
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S82 token/expiresAt/viewerId rusak fail-closed getter/export/import',
      () async {
    for (final bad in <Object?>[42, true, ['t'], {'t': 1}, 'a b', 'a\nb',
      'a\u{202E}b', '   ']) {
      await box.put('accessToken', bad);
      await box.put('viewerId', 1);
      expect(store.token, isNull, reason: '$bad');
      expect(store.hasValidToken, isFalse, reason: '$bad');
      expect(store.exportSession(), isNull, reason: '$bad');
      await store.importSession({'accessToken': bad, 'viewerId': 1});
      expect(box.get('accessToken'), isNull, reason: '$bad');
      expect(store.token, isNull, reason: '$bad');
    }
    for (final bad in <Object?>['123', 1.5, true, [1], {'e': 1}]) {
      await store.saveSession(token: 'test-token', expiresAt: 0);
      await box.put('viewerId', 1);
      await box.put('expiresAt', bad);
      expect(store.expiresAt, -1, reason: '$bad');
      expect(store.hasValidToken, isFalse, reason: '$bad');
      expect(store.exportSession()?['expiresAt'], -1, reason: '$bad');
      await store.importSession(
          {'accessToken': 'test-token', 'viewerId': 1, 'expiresAt': bad});
      expect(box.get('expiresAt'), -1, reason: '$bad');
      expect(store.hasValidToken, isFalse, reason: '$bad');
    }
    for (final bad in <Object?>['1', 1.0, 0, -3, true, [1]]) {
      await store.saveSession(token: 'test-token', expiresAt: 0);
      await box.put('viewerId', bad);
      expect(store.viewerId, isNull, reason: '$bad');
      expect(store.exportSession(), isNull, reason: '$bad');
      await store.importSession({'accessToken': 'test-token', 'viewerId': bad});
      expect(box.get('viewerId'), isNull, reason: '$bad');
      expect(store.viewerId, isNull, reason: '$bad');
    }
  });

  test('S82 sesi sah tetap lolos semua jalur', () async {
    await store.saveSession(token: 'test-token', expiresAt: 0);
    await box.put('viewerId', 7);
    expect(store.token, 'test-token');
    expect(store.expiresAt, 0);
    expect(store.hasValidToken, isTrue);
    expect(store.viewerId, 7);
    expect(store.exportSession()?['expiresAt'], 0);
    await store.importSession(
        {'accessToken': ' test-token ', 'viewerId': 7, 'expiresAt': 0});
    expect(store.token, 'test-token');
    expect(store.viewerId, 7);
    await box.delete('expiresAt');
    expect(store.expiresAt, 0);
    expect(store.hasValidToken, isTrue);
  });

  test('S82 viewer() cast rusak fail-closed, avatar fallback medium',
      () async {
    const medium = 'https://s4.anilist.co/avatar/medium.png';
    for (final badViewer in <Object?>[
      {'id': '7', 'name': 'tester'},
      {'id': null, 'name': 'tester'},
      {'id': 0, 'name': 'tester'},
      {'id': -3, 'name': 'tester'},
      {'id': 7.5, 'name': 'tester'},
      {'id': 7, 'name': null},
      {'id': 7, 'name': 42},
      {'id': 7, 'name': '   '},
    ]) {
      expect(await _api(badViewer).viewer(), isNull, reason: '$badViewer');
    }
    // large rusak (non-String / skema) -> medium sah, bukan meledak/null.
    for (final badLarge in <Object?>[
      42,
      'http://cdn.example.com/a.png',
      'javascript:alert(1)',
      'https://user:pass@cdn.example.com/a.png',
    ]) {
      final v = await _api({
        'id': 7,
        'name': 'tester',
        'avatar': {'large': badLarge, 'medium': medium},
        'options': 'bukan-map',
      }).viewer();
      expect(v?.id, 7, reason: '$badLarge');
      expect(v?.avatar, medium, reason: '$badLarge');
      expect(v?.titleLanguage, isNull, reason: '$badLarge');
    }
    final v = await _api({
      'id': 7,
      'name': ' tester ',
      'avatar': {'large': 'https://s4.anilist.co/avatar/large.png'},
      'options': {'titleLanguage': 42},
    }).viewer();
    expect(v?.name, 'tester');
    expect(v?.avatar, 'https://s4.anilist.co/avatar/large.png');
    expect(v?.titleLanguage, isNull);
  });
}
