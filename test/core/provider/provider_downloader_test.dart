import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Dio _fakeDio(String js) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response<String>(requestOptions: options, statusCode: 200, data: js),
      ),
    ),
  );
  return dio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('provider_downloader');
    Hive.init(dir.path);
    await ProviderDownloader.init();
  });

  tearDown(() async {
    await Hive.deleteBoxFromDisk(ProviderDownloader.boxName);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'a corrupt cache entry is treated as a miss, not a fatal error',
    () async {
      final box = Hive.box<Map>(ProviderDownloader.boxName);
      // Torn write / older schema: missing jsCode, url, fetchedAt.
      await box.put('broken', {'name': 'broken'});
      // Garbage date: DateTime.parse throws on this.
      await box.put('bad-date', {
        'name': 'bad-date',
        'jsCode': 'old',
        'url': 'https://example.test/bad.js',
        'fetchedAt': 'not-a-date',
      });

      final dl = ProviderDownloader(dio: _fakeDio('fresh js'));
      // Old code: _read throws (TypeError / FormatException) before the try
      // block, so the provider is bricked until the box is cleared by hand.
      // New code: the corrupt entry reads as a miss and fresh JS is fetched.
      final first = await dl.fetch(
        name: 'broken',
        url: WebUrl('https://example.test/broken.js'),
      );
      expect(first.jsCode, 'fresh js');
      final second = await dl.fetch(
        name: 'bad-date',
        url: WebUrl('https://example.test/bad.js'),
      );
      expect(second.jsCode, 'fresh js');
    },
  );
}
