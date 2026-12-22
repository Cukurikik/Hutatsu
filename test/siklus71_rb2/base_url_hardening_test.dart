import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus71 RB2 jarum71 (review silang69 RB3): whitespace/kontrol
// di dalam baseUrl lolos verbatim ke Referer, port invalid
// dipertahankan, test konsumsi provider belum ada.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> src(Object? baseUrl) => {
        'id': 1,
        'lang': 'en',
        'name': 'Sumber',
        'baseUrl': baseUrl,
      };
  Map<String, dynamic> infoJson(Object? baseUrl) => {
        'id': 1,
        'name': 'Sumber',
        'lang': 'en',
        'baseUrl': baseUrl,
        'pkg': 'x.y.z',
        'nsfw': false,
      };

  group('siklus71 RB2 baseUrl whitespace/kontrol/port fail-closed', () {
    for (final bad in <String>[
      'https://example.com\nX-Inject: 1',
      'https://example.com\r\nX-Inject: 1',
      'https://exa mple.com',
      'https://example.com\t@evil.com',
      'https://example.com/pa th',
      r'https://example.com\@evil.com',
      'https://example.com/\u0001x',
      'https://exa\u00a0mple.com',
      'https://example.com:99999',
      'https://example.com:65536',
      'https://example.com:0',
      'https://user:pass@example.com',
    ]) {
      test('repo+info baseUrl <$bad> -> kosong terlabel, entri kept', () {
        final s = AniyomiRepoSource.fromJson(src(bad));
        expect(s.baseUrl, '');
        expect(s.hasUsableBaseUrl, isFalse);
        expect(s.name, 'Sumber');
        final i = AniyomiSourceInfo.fromJson(infoJson(bad));
        expect(i.baseUrl, '');
        expect(i.hasUsableBaseUrl, isFalse);
        expect(aniyomiBaseUrlUsable(bad), isFalse);
      });
    }

    for (final good in <String>[
      'HTTPS://example.com/path',
      'https://example.com./path',
      'https://[::1]:8080/path',
      'https://example.com:65535',
      'https://example.com:1',
      'http://sub.example.co.id',
    ]) {
      test('pin valid <$good> dipertahankan usable', () {
        expect(AniyomiRepoSource.fromJson(src(good)).baseUrl, good);
        expect(AniyomiSourceInfo.fromJson(infoJson(good)).hasUsableBaseUrl,
            isTrue);
      });
    }
  });

  group('siklus71 RB2 konsumsi provider (konstruktor langsung, '
      'parser dilewati)', () {
    const channel = MethodChannel('hutatsu/aniyomi');

    AniyomiProvider provider(String baseUrl,
            {Map<String, String> headers = const {}}) =>
        AniyomiProvider(
          info: AniyomiSourceInfo(
            id: const EntityNumericId(7),
            name: 'Sumber',
            lang: 'en',
            baseUrl: BaseUrl(baseUrl),
            pkg: 'x.y.z',
            nsfw: false,
            headers: headers,
          ),
          platform: const PlatformInfo.android(),
        );

    void mockPopular() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getPopular');
        return jsonEncode([
          {
            'url': '/a',
            'title': 'A',
            'thumbnail_url': 'https://img.example/x.jpg',
          },
        ]);
      });
    }

    void mockCloudflare() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'CLOUDFLARE', message: '');
      });
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    const bad = 'https://example.com\nX-Inject: 1';

    test('baseUrl newline: getInfo kosong, Referer dihilangkan, '
        'fallback WebUrl kosong', () async {
      final p = provider(bad);
      expect((await p.getInfo()).baseUrl, '');
      mockPopular();
      final items = await p.popular();
      expect(items, hasLength(1));
      expect(items.single.coverHeaders?['Referer'], isNull);
      mockCloudflare();
      await expectLater(
        p.popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', '')),
      );
    });

    test('baseUrl port invalid: getInfo kosong', () async {
      expect(
          (await provider('https://example.com:99999').getInfo()).baseUrl,
          '');
    });

    test('pin valid: getInfo+Referer+fallback = baseUrl', () async {
      final p = provider('https://example.com');
      expect((await p.getInfo()).baseUrl, 'https://example.com');
      mockPopular();
      final items = await p.popular();
      expect(items.single.coverHeaders?['Referer'], 'https://example.com');
      mockCloudflare();
      await expectLater(
        p.popular(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', 'https://example.com')),
      );
    });

    test('pin Referer bawaan sumber tidak ditimpa', () async {
      mockPopular();
      final p = provider('https://example.com',
          headers: const {'Referer': 'https://bawaan.example/'});
      final items = await p.popular();
      expect(items.single.coverHeaders?['Referer'],
          'https://bawaan.example/');
    });
  });
}
