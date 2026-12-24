// S109 jarum109 sisa siklus108: MangaBaka searchEntries
// masih inline (id as num)==truncate()&&>0, bukan definisi
// trackerPositiveId S91/S108. Id non-finite (JSON 1e999
// ter-decode Infinity) throw UnsupportedError dari
// truncate(), tertangkap catch search -> SELURUH hasil []
// termasuk baris sah. Fix: pakai trackerPositiveId.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

class _Adapter implements HttpClientAdapter {
  String body = '{}';
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum109_s109');
    Hive.init(dir.path);
    await MangaBakaService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum109: id 1e999/Infinity dibuang, baris sah utuh', () async {
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    adapter.body = '{"data":['
        '{"id":1e999,"title":"Inf"},'
        '{"id":12,"title":"Sah"},'
        '{"id":-1e999,"title":"NegInf"},'
        '{"id":55.0,"title":"DoubleSah"}'
        ']}';
    final out = await svc.searchEntries('judul', kind: MediaKind.manga);
    expect(out.map((e) => e.title).toList(), ['Sah', 'DoubleSah']);
    expect(out.map((e) => e.id.value).toList(), ['12', '55']);
  });

  test('jarum109 pin utuh: pecahan/negatif/nol/string dibuang', () async {
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    adapter.body = '{"data":['
        '{"id":12.5,"title":"Pecahan"},'
        '{"id":-3,"title":"Negatif"},'
        '{"id":0,"title":"Nol"},'
        '{"id":"55","title":"String"},'
        '{"id":7,"title":"Sah"}'
        ']}';
    final out = await svc.searchEntries('judul', kind: MediaKind.manga);
    expect(out.map((e) => e.title).toList(), ['Sah']);
  });
}
