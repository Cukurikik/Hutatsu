import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/network/catalog_http_cache.dart';
import 'package:hutatsu/core/time/clock.dart';

class _Adapter implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode({'page': calls}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  var counter = 0;
  const url = 'https://api.themoviedb.org/3/movie/popular';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('catalog205');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  ({Dio dio, CatalogHttpCache cache, _Adapter adapter, String box})
  harness(String box) {
    final adapter = _Adapter();
    final cache = CatalogHttpCache(
      scope: () => 'owner-a:profile-1',
      clock: FakeClock(DateTime.utc(2026, 12, 24, 12)),
      boxName: box,
    );
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(cache);
    return (dio: dio, cache: cache, adapter: adapter, box: box);
  }

  String name() => 'catalog205_${counter++}';

  test('foreign box fail-closed zero-write purge safe', () async {
    final box = name();
    final foreign = await Hive.openBox<String>(box);
    await foreign.put('sentinel', 'keep');
    final h = harness(box);
    final r = await h.dio.get<dynamic>(url);
    expect(r.data['page'], 1);
    await h.cache.purgeScope('owner-a:profile-1');
    await h.cache.purgeAll();
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), 'keep');
    final r2 = await h.dio.get<dynamic>(url);
    expect(r2.data['page'], 2);
    expect(h.adapter.calls, 2);
  });

  test('Object? box readable writable hit', () async {
    final box = name();
    await Hive.openBox<Object?>(box);
    final h = harness(box);
    await h.dio.get<dynamic>(url);
    final r = await h.dio.get<dynamic>(url);
    expect(r.data['page'], 1);
    expect(h.adapter.calls, 1);
    await h.cache.purgeAll();
    final r2 = await h.dio.get<dynamic>(url);
    expect(r2.data['page'], 2);
  });

  test('Object box readable writable hit', () async {
    final box = name();
    await Hive.openBox<Object>(box);
    final h = harness(box);
    await h.dio.get<dynamic>(url);
    final r = await h.dio.get<dynamic>(url);
    expect(r.data['page'], 1);
    expect(h.adapter.calls, 1);
  });

  test('mistyped value default then overwritten', () async {
    final box = name();
    final b = await Hive.openBox<dynamic>(box);
    // Let cache write once, then junk its only entry.
    final h = harness(box);
    await h.dio.get<dynamic>(url);
    expect(b.length, 1);
    await b.put(b.keys.first, 'junk');
    final r = await h.dio.get<dynamic>(url);
    expect(r.data['page'], 2);
    final r2 = await h.dio.get<dynamic>(url);
    expect(r2.data['page'], 2);
    expect(h.adapter.calls, 2);
  });

  test('closed box degrades to no cache purge safe', () async {
    final box = name();
    final h = harness(box);
    await h.cache.purgeScope('owner-a:profile-1');
    await h.cache.purgeAll();
    final r = await h.dio.get<dynamic>(url);
    expect(r.data['page'], 1);
    final r2 = await h.dio.get<dynamic>(url);
    expect(r2.data['page'], 2);
  });
}
