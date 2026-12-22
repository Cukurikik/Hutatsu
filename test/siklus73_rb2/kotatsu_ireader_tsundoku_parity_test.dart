import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/ireader/ireader_provider.dart';
import 'package:hutatsu/core/ireader/ireader_source_info.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_extension_service.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_provider.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_provider.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus73 RB2 jarum73: paritas baseUrl siklus68/70/71/72
// (aniyomi+mihon) belum menutup kotatsu/ireader/tsundoku.
// Konstruktor langsung melewati parser, jadi provider wajib
// guard hasUsableBaseUrl di Referer/getInfo/WebUrl fallback.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('siklus73_rb2_');
    Hive.init(dir.path);
  });

  const bad = 'https://user:pass@example.com/#frag';

  KotatsuProvider kotatsu(String baseUrl) => KotatsuProvider(
        info: KotatsuSourceInfo(
          artifactKey: 'tag@x.y.z',
          runtimeKey: 'SRC',
          name: 'Sumber',
          lang: 'en',
          baseUrl: BaseUrl(baseUrl),
          pkg: 'x.y.z',
          nsfw: false,
        ),
      );
  IReaderProvider ireader(String baseUrl) => IReaderProvider(
        info: IReaderSourceInfo(
          id: const EntityNumericId(7),
          name: 'Sumber',
          lang: 'en',
          baseUrl: BaseUrl(baseUrl),
          pkg: 'x.y.z',
          nsfw: false,
        ),
      );
  TsundokuProvider tsundoku(String baseUrl) => TsundokuProvider(
        info: TsundokuSourceInfo(
          id: const EntityNumericId(7),
          name: 'Sumber',
          lang: 'en',
          baseUrl: BaseUrl(baseUrl),
          pkg: 'x.y.z',
          nsfw: false,
        ),
      );

  void mock(String channel, Object? Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(channel), (call) async {
      return handler(call);
    });
  }

  String listJson() => jsonEncode([
        {
          'url': '/a',
          'title': 'A',
          'thumbnail_url': 'https://img.example/x.jpg',
        },
      ]);

  tearDown(() {
    for (final c in ['hutatsu/kotatsu', 'hutatsu/ireader', 'hutatsu/tsundoku']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(c), null);
    }
  });

  group('siklus73 RB2 kotatsu paritas', () {
    test('getInfo baseUrl userinfo/fragment -> kosong', () async {
      expect((await kotatsu(bad).getInfo()).baseUrl, '');
    });

    test('Referer tidak bocor baseUrl buruk, x-kota-src tetap', () async {
      mock('hutatsu/kotatsu', (_) => listJson());
      final items = await kotatsu(bad).popular();
      expect(items, hasLength(1));
      expect(items.single.coverHeaders?['Referer'], isNull);
      expect(items.single.coverHeaders?['x-kota-src'], 'tag@x.y.z/SRC');
    });

    test('fallback WebUrl Cloudflare kosong untuk baseUrl buruk', () async {
      mock('hutatsu/kotatsu',
          (_) => throw PlatformException(code: 'CLOUDFLARE', message: ''));
      await expectLater(
        kotatsu(bad).popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', '')),
      );
    });

    test('pin valid: getInfo+Referer+fallback = baseUrl', () async {
      final p = kotatsu('https://example.com');
      expect((await p.getInfo()).baseUrl, 'https://example.com');
      mock('hutatsu/kotatsu', (_) => listJson());
      final items = await p.popular();
      expect(items.single.coverHeaders?['Referer'], 'https://example.com');
      mock('hutatsu/kotatsu',
          (_) => throw PlatformException(code: 'CLOUDFLARE', message: ''));
      await expectLater(
        p.popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', 'https://example.com')),
      );
    });

    test('listSources normalize: fragment/junk non-string -> kosong, '
        'entri kept; pin valid dipertahankan', () async {
      mock(
          'hutatsu/kotatsu',
          (_) => jsonEncode([
                {
                  'artifactKey': 'tag@x.y.z',
                  'runtimeKey': 'FRAG',
                  'name': 'Frag',
                  'lang': 'en',
                  'contentType': 'MANGA',
                  'baseUrl': 'https://example.com/#frag',
                },
                {
                  'artifactKey': 'tag@x.y.z',
                  'runtimeKey': 'JUNK',
                  'name': 'Junk',
                  'lang': 'en',
                  'contentType': 'MANGA',
                  'baseUrl': 123,
                },
                {
                  'artifactKey': 'tag@x.y.z',
                  'runtimeKey': 'GOOD',
                  'name': 'Good',
                  'lang': 'en',
                  'contentType': 'MANGA',
                  'baseUrl': 'https://example.com/manga',
                },
              ]));
      final sources = await KotatsuExtensionService().listSources();
      expect(sources, hasLength(3));
      final byKey = {for (final s in sources) s.runtimeKey: s};
      expect(byKey['FRAG']!.baseUrl, '');
      expect(byKey['JUNK']!.baseUrl, '');
      expect(byKey['GOOD']!.baseUrl, 'https://example.com/manga');
    });

    test('hasUsableBaseUrl label: buruk false, valid/underscore true', () {
      expect(kotatsu(bad).info.hasUsableBaseUrl, isFalse);
      expect(kotatsu('').info.hasUsableBaseUrl, isFalse);
      expect(kotatsu('https://my_host.example.com').info.hasUsableBaseUrl,
          isTrue);
    });
  });

  group('siklus73 RB2 ireader+tsundoku provider guard', () {
    test('ireader getInfo buruk -> kosong; pin valid dipertahankan',
        () async {
      expect((await ireader(bad).getInfo()).baseUrl, '');
      expect((await ireader('https://example.com').getInfo()).baseUrl,
          'https://example.com');
    });

    test('tsundoku getInfo buruk -> kosong; pin valid dipertahankan',
        () async {
      expect((await tsundoku(bad).getInfo()).baseUrl, '');
      expect((await tsundoku('https://example.com').getInfo()).baseUrl,
          'https://example.com');
    });

    test('ireader Referer tidak bocor + fallback WebUrl kosong', () async {
      mock('hutatsu/ireader', (_) => listJson());
      final items = await ireader(bad).popular();
      expect(items, hasLength(1));
      expect(items.single.coverHeaders?['Referer'], isNull);
      mock('hutatsu/ireader',
          (_) => throw PlatformException(code: 'CLOUDFLARE', message: ''));
      await expectLater(
        ireader(bad).popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', '')),
      );
    });

    test('tsundoku Referer tidak bocor + fallback WebUrl kosong', () async {
      mock('hutatsu/tsundoku', (_) => listJson());
      final items = await tsundoku(bad).popular();
      expect(items, hasLength(1));
      expect(items.single.coverHeaders?['Referer'], isNull);
      mock('hutatsu/tsundoku',
          (_) => throw PlatformException(code: 'CLOUDFLARE', message: ''));
      await expectLater(
        tsundoku(bad).popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', '')),
      );
    });

    test('pin valid ireader+tsundoku Referer = baseUrl', () async {
      mock('hutatsu/ireader', (_) => listJson());
      var items = await ireader('https://example.com').popular();
      expect(items.single.coverHeaders?['Referer'], 'https://example.com');
      mock('hutatsu/tsundoku', (_) => listJson());
      items = await tsundoku('https://example.com').popular();
      expect(items.single.coverHeaders?['Referer'], 'https://example.com');
    });
  });
}
