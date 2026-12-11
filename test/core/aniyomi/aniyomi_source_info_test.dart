import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';

void main() {
  group('AniyomiSourceInfo.fromJson version fields', () {
    test('parses version + versionCode when present', () {
      final info = AniyomiSourceInfo.fromJson(const {
        'id': 7,
        'name': 'HiAnime',
        'lang': 'en',
        'baseUrl': 'https://hianime.to',
        'pkg': 'eu.kanade.tachiyomi.animeextension.en.hianime',
        'nsfw': false,
        'version': '1.4.21',
        'versionCode': 21,
      });
      expect(info.version, '1.4.21');
      expect(info.versionCode, 21);
    });

    test('defaults to empty version + 0 code when keys absent', () {
      final info = AniyomiSourceInfo.fromJson(const {
        'id': 7,
        'name': 'HiAnime',
        'lang': 'en',
        'baseUrl': 'https://hianime.to',
        'pkg': 'x.y.z',
        'nsfw': false,
      });
      expect(info.version, '');
      expect(info.versionCode, 0);
    });
  });

  group('AniyomiSourceInfo pattern-matching fallback semantics (round 26)', () {
    Map<String, dynamic> base() => <String, dynamic>{
          'id': 42,
          'name': 'Source',
          'lang': 'en',
          'baseUrl': 'https://source.test',
          'pkg': 'x.y.z',
          'nsfw': true,
          'version': '1.0',
          'versionCode': 3,
          'headers': <String, dynamic>{'Referer': 'https://source.test/'},
        };

    String stringField(AniyomiSourceInfo info, String field) => switch (field) {
          'name' => info.name,
          'lang' => info.lang,
          'baseUrl' => info.baseUrl,
          'pkg' => info.pkg,
          _ => info.version,
        };

    test('double id truncates toward zero', () {
      expect(AniyomiSourceInfo.fromJson(base()..['id'] = 42.9).id, 42);
      expect(AniyomiSourceInfo.fromJson(base()..['id'] = -42.9).id, -42);
    });

    test('missing, null, or wrong-typed id throws TypeError', () {
      expect(() => AniyomiSourceInfo.fromJson(base()..remove('id')),
          throwsA(isA<TypeError>()));
      expect(() => AniyomiSourceInfo.fromJson(base()..['id'] = null),
          throwsA(isA<TypeError>()));
      expect(() => AniyomiSourceInfo.fromJson(base()..['id'] = '42'),
          throwsA(isA<TypeError>()));
    });

    for (final field in ['name', 'lang', 'baseUrl', 'pkg', 'version']) {
      test('$field missing/null defaults, wrong type throws', () {
        expect(stringField(AniyomiSourceInfo.fromJson(base()..remove(field)), field), '');
        expect(
            stringField(AniyomiSourceInfo.fromJson(base()..[field] = null), field), '');
        expect(() => AniyomiSourceInfo.fromJson(base()..[field] = 42),
            throwsA(isA<TypeError>()));
      });
    }

    test('versionCode double truncates; missing/null default 0; wrong throws',
        () {
      expect(AniyomiSourceInfo.fromJson(base()..['versionCode'] = 3.9).versionCode, 3);
      expect(
          AniyomiSourceInfo.fromJson(base()..remove('versionCode')).versionCode, 0);
      expect(AniyomiSourceInfo.fromJson(base()..['versionCode'] = null).versionCode, 0);
      expect(() => AniyomiSourceInfo.fromJson(base()..['versionCode'] = '3'),
          throwsA(isA<TypeError>()));
    });

    test('nsfw missing/null default false; wrong type throws', () {
      expect(AniyomiSourceInfo.fromJson(base()..remove('nsfw')).nsfw, isFalse);
      expect(AniyomiSourceInfo.fromJson(base()..['nsfw'] = null).nsfw, isFalse);
      expect(() => AniyomiSourceInfo.fromJson(base()..['nsfw'] = 1),
          throwsA(isA<TypeError>()));
    });

    test('headers missing/null default empty; wrong type throws', () {
      expect(AniyomiSourceInfo.fromJson(base()..remove('headers')).headers, isEmpty);
      expect(AniyomiSourceInfo.fromJson(base()..['headers'] = null).headers, isEmpty);
      expect(() => AniyomiSourceInfo.fromJson(base()..['headers'] = 'x'),
          throwsA(isA<TypeError>()));
      expect(() => AniyomiSourceInfo.fromJson(base()..['headers'] = [1]),
          throwsA(isA<TypeError>()));
    });

    test('header keys and values are stringified, including null', () {
      final info = AniyomiSourceInfo.fromJson(base()
        ..['headers'] = <dynamic, dynamic>{1: 2, 'x': null, 'y': true});
      expect(info.headers, {'1': '2', 'x': 'null', 'y': 'true'});
    });
  });
}
