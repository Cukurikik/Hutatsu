import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/announce/announcement_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);
  final String body;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: ['text/plain'],
    },
  );
  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late AnnouncementStore store;

  setUp(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Hutatsu',
      packageName: 'com.hutatsu.app',
      version: '2.3.7',
      buildNumber: '23870',
      buildSignature: '',
    );
    dir = await Directory.systemTemp.createTemp('siklus201');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<List<String>> check(List<Map<String, Object?>> items) async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter(
        jsonEncode({'announcements': items}),
      );
    final fresh = await AnnouncementService(dio, store).check();
    return fresh.map((a) => a.id.toString()).toList();
  }

  test('junk version bounds fail closed: history only, never pop', () async {
    final fresh = await check([
      {'id': 'junk-min', 'title': 'T', 'minVersion': 'abc'},
      {'id': 'bool-max', 'title': 'T', 'maxVersion': true},
      {'id': 'map-min', 'title': 'T', 'minVersion': {'v': 1}},
      {'id': 'huge-min', 'title': 'T', 'minVersion': '999999999999999999999999'},
      {'id': 'suffix-min', 'title': 'T', 'minVersion': '2.3.x'},
      {'id': 'neg-min', 'title': 'T', 'minVersion': '-1'},
      {'id': 'range-min', 'title': 'T', 'minVersion': '>=2.0'},
    ]);
    expect(fresh, isEmpty);
    // Kept in history (stored), just never popped.
    expect(store.all().length, 7);
  });

  test('sane bounds and no bound behave exactly as before', () async {
    final fresh = await check([
      {'id': 'sane-min', 'title': 'T', 'minVersion': 'v2.3.0'},
      {'id': 'exact', 'title': 'T', 'minVersion': '2.3.7', 'maxVersion': '2.3.7'},
      {'id': 'no-bound', 'title': 'T'},
      {'id': 'empty-bound', 'title': 'T', 'minVersion': '', 'maxVersion': '  '},
      {'id': 'future-min', 'title': 'T', 'minVersion': '2.3.8'},
      {'id': 'old-max', 'title': 'T', 'maxVersion': '1.5.9'},
    ]);
    expect(fresh, ['sane-min', 'exact', 'no-bound', 'empty-bound']);
    expect(store.all().length, 6);
  });
}
