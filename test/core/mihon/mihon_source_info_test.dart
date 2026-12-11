import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mihon/mihon_source_info.dart';

void main() {
  group('MihonSourceInfo.fromJson', () {
    test('parses all 9 keys when present', () {
      final info = MihonSourceInfo.fromJson(const {
        'id': 42,
        'name': 'MangaDex',
        'lang': 'en',
        'baseUrl': 'https://mangadex.org',
        'pkg': 'eu.kanade.tachiyomi.extension.en.mangadex',
        'nsfw': true,
        'version': '2.1.0',
        'versionCode': 7,
        'headers': {'Referer': 'https://mangadex.org/'},
      });
      expect(info.id, 42);
      expect(info.name, 'MangaDex');
      expect(info.lang, 'en');
      expect(info.baseUrl, 'https://mangadex.org');
      expect(info.pkg, 'eu.kanade.tachiyomi.extension.en.mangadex');
      expect(info.nsfw, isTrue);
      expect(info.version, '2.1.0');
      expect(info.versionCode, 7);
      expect(info.headers, {'Referer': 'https://mangadex.org/'});
    });

    test('defaults to empty version + 0 code + empty headers when keys absent', () {
      final info = MihonSourceInfo.fromJson(const {
        'id': 7,
        'name': 'Source',
        'lang': 'en',
        'baseUrl': 'https://source.test',
        'pkg': 'x.y.z',
        'nsfw': false,
      });
      expect(info.version, '');
      expect(info.versionCode, 0);
      expect(info.headers, isEmpty);
    });

    test('id survives a large 64-bit value without truncation', () {
      // Source.id is a Kotlin Long derived from an MD5 hash — routinely far
      // outside the 32-bit int range. Distinguishes int-vs-double coercion:
      // an accidental double round-trip through JSON would still compare
      // equal here, but a lossy int32 truncation would not.
      final info = MihonSourceInfo.fromJson(const {
        'id': 8924691234567890123,
        'name': 'Big Id',
        'lang': 'en',
        'baseUrl': '',
        'pkg': 'x',
        'nsfw': false,
      });
      expect(info.id, 8924691234567890123);
    });
  });

  group('MihonSourceInfo pattern-matching fallback semantics (round 26)', () {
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

    String stringField(MihonSourceInfo info, String field) => switch (field) {
          'name' => info.name,
          'lang' => info.lang,
          'baseUrl' => info.baseUrl,
          'pkg' => info.pkg,
          _ => info.version,
        };

    test('double id truncates toward zero', () {
      expect(MihonSourceInfo.fromJson(base()..['id'] = 42.9).id, 42);
      expect(MihonSourceInfo.fromJson(base()..['id'] = -42.9).id, -42);
    });

    test('missing, null, or wrong-typed id throws TypeError', () {
      expect(() => MihonSourceInfo.fromJson(base()..remove('id')),
          throwsA(isA<TypeError>()));
      expect(() => MihonSourceInfo.fromJson(base()..['id'] = null),
          throwsA(isA<TypeError>()));
      expect(() => MihonSourceInfo.fromJson(base()..['id'] = '42'),
          throwsA(isA<TypeError>()));
    });

    for (final field in ['name', 'lang', 'baseUrl', 'pkg', 'version']) {
      test('missing $field defaults to empty string', () {
        expect(stringField(MihonSourceInfo.fromJson(base()..remove(field)), field), '');
      });
      test('null $field defaults to empty string', () {
        expect(
            stringField(MihonSourceInfo.fromJson(base()..[field] = null), field), '');
      });
      test('wrong-typed $field throws TypeError', () {
        expect(() => MihonSourceInfo.fromJson(base()..[field] = 42),
            throwsA(isA<TypeError>()));
      });
    }

    test('empty strings are preserved, not treated as missing', () {
      final info = MihonSourceInfo.fromJson(base()
        ..['name'] = ''
        ..['baseUrl'] = '');
      expect(info.name, '');
      expect(info.baseUrl, '');
    });

    test('versionCode double truncates; missing/null default 0; wrong throws',
        () {
      expect(MihonSourceInfo.fromJson(base()..['versionCode'] = 3.9).versionCode, 3);
      expect(
          MihonSourceInfo.fromJson(base()..remove('versionCode')).versionCode, 0);
      expect(MihonSourceInfo.fromJson(base()..['versionCode'] = null).versionCode, 0);
      expect(() => MihonSourceInfo.fromJson(base()..['versionCode'] = '3'),
          throwsA(isA<TypeError>()));
    });

    test('nsfw missing/null default false; wrong type throws', () {
      expect(MihonSourceInfo.fromJson(base()..remove('nsfw')).nsfw, isFalse);
      expect(MihonSourceInfo.fromJson(base()..['nsfw'] = null).nsfw, isFalse);
      expect(() => MihonSourceInfo.fromJson(base()..['nsfw'] = 1),
          throwsA(isA<TypeError>()));
    });

    test('headers missing/null default empty; wrong type throws', () {
      expect(MihonSourceInfo.fromJson(base()..remove('headers')).headers, isEmpty);
      expect(MihonSourceInfo.fromJson(base()..['headers'] = null).headers, isEmpty);
      expect(() => MihonSourceInfo.fromJson(base()..['headers'] = 'x'),
          throwsA(isA<TypeError>()));
      expect(() => MihonSourceInfo.fromJson(base()..['headers'] = [1]),
          throwsA(isA<TypeError>()));
    });

    test('header keys and values are stringified, including null', () {
      final info = MihonSourceInfo.fromJson(base()
        ..['headers'] = <dynamic, dynamic>{1: 2, 'x': null, 'y': true});
      expect(info.headers, {'1': '2', 'x': 'null', 'y': 'true'});
    });
  });
}
