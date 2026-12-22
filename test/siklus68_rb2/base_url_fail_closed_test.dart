import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';

void main() {
  group('siklus68 RB2 baseUrl kosong fail-closed (label, bukan filter)', () {
    Map<String, dynamic> src(Object? baseUrl) => {
          'id': 1,
          'lang': 'en',
          'name': 'Jellyfin-like',
          'baseUrl': baseUrl,
        };
    Map<String, dynamic> info(Object? baseUrl) => {
          'id': 1,
          'name': 'Jellyfin-like',
          'lang': 'en',
          'baseUrl': baseUrl,
          'pkg': 'x.y.z',
          'nsfw': false,
        };

    for (final bad in <Object?>[
      '',
      null,
      '   ',
      'bukan url',
      'ftp://example.com',
      'https://',
      'https:///path',
      '//example.com',
      'example.com',
      'javascript:alert(1)',
    ]) {
      test('repo baseUrl <$bad> -> kosong terlabel, entri kept', () {
        final s = AniyomiRepoSource.fromJson(src(bad));
        expect(s.baseUrl, '');
        expect(s.hasUsableBaseUrl, isFalse);
        expect(s.name, 'Jellyfin-like');
      });
      test('info baseUrl <$bad> -> kosong terlabel, entri kept', () {
        final s = AniyomiSourceInfo.fromJson(info(bad));
        expect(s.baseUrl, '');
        expect(s.hasUsableBaseUrl, isFalse);
        expect(s.name, 'Jellyfin-like');
      });
    }

    test('missing baseUrl -> kosong terlabel', () {
      expect(AniyomiRepoSource.fromJson(src(null)..remove('baseUrl')).hasUsableBaseUrl, isFalse);
      expect(AniyomiSourceInfo.fromJson(info(null)..remove('baseUrl')).hasUsableBaseUrl, isFalse);
    });

    test('valid http/https dipertahankan, whitespace di-trim', () {
      final s = AniyomiRepoSource.fromJson(src('  https://example.com/path  '));
      expect(s.baseUrl, 'https://example.com/path');
      expect(s.hasUsableBaseUrl, isTrue);
      final i = AniyomiSourceInfo.fromJson(info('http://sub.example.co.id'));
      expect(i.baseUrl, 'http://sub.example.co.id');
      expect(i.hasUsableBaseUrl, isTrue);
    });

    test('wrong-typed baseUrl tetap throws TypeError', () {
      expect(() => AniyomiRepoSource.fromJson(src(42)), throwsA(isA<TypeError>()));
      expect(() => AniyomiSourceInfo.fromJson(info(42)), throwsA(isA<TypeError>()));
    });
  });
}
