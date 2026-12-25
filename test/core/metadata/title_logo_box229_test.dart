import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/title_logo_service.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _logo = 'https://image.tmdb.org/t/p/w500/title.png';
const _key = 'id:123:false';

class _Adapter implements HttpClientAdapter {
  final requests = <Uri>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests.add(options.uri);
    return ResponseBody.fromString(
      jsonEncode({
        'logos': [
          {'file_path': '/title.png', 'iso_639_1': 'en'},
        ],
        'backdrops': [
          {'file_path': '/banner.jpg'},
        ],
      }),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

MediaItem _item() => MediaItem(
  id: EntityId('movie:123'),
  title: 'Example',
  url: WebUrl('https://example.com/movie/123'),
  type: ProviderType.movie,
  sourceId: const SourceId('tmdb'),
  tmdbId: TmdbId(123),
);

void main() {
  late Directory dir;
  late _Adapter adapter;
  late TitleLogoService service;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    adapter = _Adapter();
    service = TitleLogoService(Dio()..httpClientAdapter = adapter);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('pin229 Object? logo and Object banner boxes readable', () async {
    final logo = await Hive.openBox<Object?>('logo_cache');
    await logo.put(_key, _logo);
    final banner = await Hive.openBox<Object>('tmdb_banner_cache_v4');
    await banner.put(_key, 'https://image.tmdb.org/t/p/original/banner.jpg');
    expect(service.cachedLogoFor(_item()), _logo);
    expect(await service.bannerFor(_item()),
        'https://image.tmdb.org/t/p/original/banner.jpg');
    expect(adapter.requests, isEmpty);
  });

  test('pin229 foreign int logo box inert, fetch still works', () async {
    final logo = await Hive.openBox<int>('logo_cache');
    await logo.put(_key, 7);
    expect(service.cachedLogoFor(_item()), isNull);
    expect(await service.logoFor(_item()), _logo);
    expect(logo.get(_key), 7);
  });

  test('pin229 mistyped dynamic value fail-closed then overwritten',
      () async {
    final logo = await Hive.openBox<dynamic>('logo_cache');
    await logo.put(_key, 7);
    expect(service.cachedLogoFor(_item()), isNull);
    expect(await service.logoFor(_item()), _logo);
    expect(logo.get(_key), _logo);
  });

  test('pin229 closed logo box inert without reopen', () async {
    expect(service.cachedLogoFor(_item()), isNull);
    expect(Hive.isBoxOpen('logo_cache'), isFalse);
  });
}
