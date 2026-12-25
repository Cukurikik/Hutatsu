import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, Object?> _payload(String title) => {
      'episodes': {
        '1': {
          'title': {'en': title},
          'overview': 'overview-$title',
          'image': 'https://x.test/1.jpg',
        },
      },
    };

class _FakeAdapter implements HttpClientAdapter {
  var requests = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      jsonEncode(_payload('Net Title')),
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
  late _FakeAdapter adapter;
  EpisodeMetadataService service() =>
      EpisodeMetadataService(Dio()..httpClientAdapter = adapter);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ep193');
    Hive.init(dir.path);
    adapter = _FakeAdapter();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed episode box fails closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(EpisodeMetadataService.boxName);
    await foreign.put('other', 'x');
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'Net Title');
    expect(adapter.requests, 1);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });

  test('mistyped episode value defaults then overwritten', () async {
    final box =
        await Hive.openBox<dynamic>(EpisodeMetadataService.boxName);
    await box.put('a:123', 42);
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'Net Title');
    expect(box.get('a:123'), isA<String>());
    final again = await service().animeEpisodeMeta(const MalId(123));
    expect(again[1]?.title, 'Net Title');
    expect(adapter.requests, 1);
  });

  test('Object episode box disk read and write', () async {
    final box = await Hive.openBox<Object>(EpisodeMetadataService.boxName);
    await box.put('a:123', jsonEncode(_payload('Disk Title')));
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'Disk Title');
    expect(adapter.requests, 0);
    final fetched = await service().animeEpisodeMeta(const MalId(456));
    expect(fetched[1]?.title, 'Net Title');
    expect(box.get('a:456'), isA<String>());
    await box.delete('a:456');
    expect(box.containsKey('a:456'), isFalse);
  });

  test('Object? episode box disk read and write', () async {
    final box = await Hive.openBox<Object?>(EpisodeMetadataService.boxName);
    await box.put('a:123', jsonEncode(_payload('Disk Title')));
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'Disk Title');
    expect(adapter.requests, 0);
    final fetched = await service().animeEpisodeMeta(const MalId(456));
    expect(fetched[1]?.title, 'Net Title');
    expect(box.get('a:456'), isA<String>());
  });

  test('closed episode box opens as before and persists', () async {
    expect(Hive.isBoxOpen(EpisodeMetadataService.boxName), isFalse);
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'Net Title');
    expect(Hive.isBoxOpen(EpisodeMetadataService.boxName), isTrue);
    final again = await service().animeEpisodeMeta(const MalId(123));
    expect(again[1]?.title, 'Net Title');
    expect(adapter.requests, 1);
  });
}
