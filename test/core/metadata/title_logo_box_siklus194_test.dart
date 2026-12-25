import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/title_logo_service.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  var requests = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests++;
    final path = options.uri.path;
    final body = path == '/3/search/multi'
        ? {
            'results': [
              {'id': 20, 'media_type': 'tv'},
            ],
          }
        : {
            'logos': [
              {'file_path': '/logo.png', 'iso_639_1': 'en'},
            ],
            'posters': [
              {'file_path': '/poster.png'},
            ],
            'backdrops': [
              {'file_path': '/plain.jpg'},
            ],
          };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

MediaItem _item({String title = 'Example Anime'}) => MediaItem(
  id: EntityId('al:1'),
  title: title,
  url: WebUrl('zm://anime/al:1'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
);

void main() {
  late Directory dir;
  late _Adapter adapter;
  TitleLogoService service() =>
      TitleLogoService(Dio()..httpClientAdapter = adapter);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('logo194');
    Hive.init(dir.path);
    adapter = _Adapter();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed logo boxes fail closed zero-write', () async {
    final logo = await Hive.openBox<int>('logo_cache');
    await logo.put('other', 7);
    final banner = await Hive.openBox<int>('tmdb_banner_cache_v4');
    await banner.put('other', 9);
    await TitleLogoService.init();
    expect(logo.get('other'), 7);
    expect(banner.get('other'), 9);
    expect(service().cachedLogoFor(_item()), isNull);
    expect(
      await service().logoFor(_item()),
      'https://image.tmdb.org/t/p/w500/logo.png',
    );
    expect(
      await service().bannerFor(_item()),
      'https://image.tmdb.org/t/p/original/plain.jpg',
    );
    expect(logo.length, 1);
    expect(banner.length, 1);
  });

  test('mistyped logo values default then overwritten', () async {
    final logo = await Hive.openBox<dynamic>('logo_cache');
    await logo.put('q:example anime', 42);
    final banner = await Hive.openBox<dynamic>('tmdb_banner_cache_v4');
    await banner.put('q:example anime', 42);
    expect(
      await service().logoFor(_item()),
      'https://image.tmdb.org/t/p/w500/logo.png',
    );
    expect(
      await service().bannerFor(_item()),
      'https://image.tmdb.org/t/p/original/plain.jpg',
    );
    expect(logo.get('q:example anime'), isA<String>());
    expect(banner.get('q:example anime'), isA<String>());
  });

  test('Object logo boxes disk read and write', () async {
    final logo = await Hive.openBox<Object>('logo_cache');
    await logo.put('q:example anime', 'https://x.test/disk-logo.png');
    final banner = await Hive.openBox<Object>('tmdb_banner_cache_v4');
    await banner.put('q:example anime', 'https://x.test/disk-banner.jpg');
    expect(await service().logoFor(_item()), 'https://x.test/disk-logo.png');
    expect(
      await service().bannerFor(_item()),
      'https://x.test/disk-banner.jpg',
    );
    expect(adapter.requests, 0);
    expect(
      await service().logoFor(_item(title: 'Other Anime')),
      'https://image.tmdb.org/t/p/w500/logo.png',
    );
    expect(logo.get('q:other anime'), isA<String>());
  });

  test('Object? logo boxes disk read and write', () async {
    final logo = await Hive.openBox<Object?>('logo_cache');
    await logo.put('q:example anime', 'https://x.test/disk-logo.png');
    final banner = await Hive.openBox<Object?>('tmdb_banner_cache_v4');
    await banner.put('q:example anime', 'https://x.test/disk-banner.jpg');
    expect(await service().logoFor(_item()), 'https://x.test/disk-logo.png');
    expect(
      await service().bannerFor(_item()),
      'https://x.test/disk-banner.jpg',
    );
    expect(adapter.requests, 0);
    expect(
      await service().bannerFor(_item(title: 'Other Anime')),
      'https://image.tmdb.org/t/p/original/plain.jpg',
    );
    expect(banner.get('q:other anime'), isA<String>());
  });

  test('closed logo boxes open as before and persist', () async {
    await TitleLogoService.init();
    expect(Hive.isBoxOpen('logo_cache'), isTrue);
    expect(
      await service().logoFor(_item()),
      'https://image.tmdb.org/t/p/w500/logo.png',
    );
    final before = adapter.requests;
    expect(
      await service().logoFor(_item()),
      'https://image.tmdb.org/t/p/w500/logo.png',
    );
    expect(adapter.requests, before);
  });
}
