import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/mihon/mihon_provider.dart';
import 'package:hutatsu/core/mihon/mihon_repo.dart';
import 'package:hutatsu/core/mihon/mihon_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus72 RB2 jarum72: fragment/query baseUrl belum diputuskan,
// permukaan Mihon belum paritas hardening siklus68/70/71.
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

  group('siklus72 RB2 fragment/query/label-kosong fail-closed', () {
    for (final bad in <String>[
      'https://example.com/#frag',
      'https://example.com/path#frag',
      'https://example.com/#',
      'https://example.com?x=1',
      'https://example.com/path?token=secret',
      'https://example.com?',
      'https://.example.com',
      'https://example..com',
    ]) {
      test('aniyomi+mihon baseUrl <$bad> -> kosong, entri kept', () {
        final s = AniyomiRepoSource.fromJson(src(bad));
        expect(s.baseUrl, '');
        expect(s.hasUsableBaseUrl, isFalse);
        expect(s.name, 'Sumber');
        expect(AniyomiSourceInfo.fromJson(infoJson(bad)).baseUrl, '');
        final m = MihonSourceInfo.fromJson(infoJson(bad));
        expect(m.baseUrl, '');
        expect(m.hasUsableBaseUrl, isFalse);
        expect(m.name, 'Sumber');
        expect(aniyomiBaseUrlUsable(bad), isFalse);
      });
    }

    for (final bad in <String>[
      'https://example.com\nX-Inject: 1',
      'https://user:pass@example.com',
      'https://example.com:99999',
      'javascript:alert(1)',
      'bukan url',
    ]) {
      test('mihon paritas lama <$bad> -> kosong, entri kept', () {
        final m = MihonSourceInfo.fromJson(infoJson(bad));
        expect(m.baseUrl, '');
        expect(m.name, 'Sumber');
      });
    }

    // Keputusan jarum72 host underscore: PIN dipertahankan usable.
    // Konten-pertama: DNS/browser dapat me-resolve host underscore
    // dan hyphen-edge, tanpa bahaya injeksi; menolaknya membunuh
    // sumber yang mungkin bekerja. Fragment/query sebaliknya
    // merusak semantik basis, jadi fail-closed di atas.
    for (final good in <String>[
      'https://my_host.example.com',
      'https://sub_domain.example.co.id/anime_path',
      'https://-bad.example.com',
      'https://bad-.example.com',
      'https://example.com./path',
      'https://[::1]:8080/path',
      'http://sub.example.co.id',
    ]) {
      test('pin valid <$good> dipertahankan usable', () {
        expect(AniyomiRepoSource.fromJson(src(good)).baseUrl, good);
        expect(MihonSourceInfo.fromJson(infoJson(good)).baseUrl, good);
        expect(MihonSourceInfo.fromJson(infoJson(good)).hasUsableBaseUrl,
            isTrue);
        expect(aniyomiBaseUrlUsable(good), isTrue);
      });
    }
  });

  group('siklus72 RB2 mihon repo homeUrl normalize', () {
    String index(String homeUrl) => jsonEncode({
          'extensionList': {
            'extensions': [
              {
                'packageName': 'x.y.z',
                'resources': {'apkUrl': 'https://repo.example/apk/x.apk'},
                'sources': [
                  {
                    'id': '42',
                    'language': 'en',
                    'name': 'Sumber',
                    'homeUrl': homeUrl,
                  },
                ],
              },
            ],
          },
        });

    test('homeUrl fragment -> kosong terlabel, entri kept', () {
      final entries = MihonRepo.parseIndex(
        index('https://example.com/#frag'),
        repoBaseUrl: const RepoUrl('https://repo.example'),
      );
      expect(entries, hasLength(1));
      expect(entries.single.sources.single.baseUrl, '');
      expect(entries.single.sources.single.hasUsableBaseUrl, isFalse);
    });

    test('pin homeUrl valid dipertahankan', () {
      final entries = MihonRepo.parseIndex(
        index('https://example.com/manga'),
        repoBaseUrl: const RepoUrl('https://repo.example'),
      );
      expect(entries.single.sources.single.baseUrl,
          'https://example.com/manga');
      expect(entries.single.sources.single.hasUsableBaseUrl, isTrue);
    });
  });

  group('siklus72 RB2 konsumsi provider mihon (konstruktor langsung)',
      () {
    const channel = MethodChannel('hutatsu/mihon');

    MihonProvider provider(String baseUrl,
            {Map<String, String> headers = const {}}) =>
        MihonProvider(
          info: MihonSourceInfo(
            id: const EntityNumericId(7),
            name: 'Sumber',
            lang: 'en',
            baseUrl: BaseUrl(baseUrl),
            pkg: 'x.y.z',
            nsfw: false,
            headers: headers,
          ),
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

    test('baseUrl newline: getInfo kosong, Referer dihilangkan, '
        'fallback WebUrl kosong', () async {
      final p = provider('https://example.com\nX-Inject: 1');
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

    test('baseUrl fragment: getInfo kosong', () async {
      expect((await provider('https://example.com/#frag').getInfo()).baseUrl,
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
