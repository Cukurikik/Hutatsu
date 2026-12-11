import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_extension_service.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ---------------------------------------------------------------------------
  // AniyomiRepo.parseIndex
  // ---------------------------------------------------------------------------
  group('AniyomiRepo.parseIndex', () {
    test('parses index.min.json entries + builds apk url', () {
      const json = '''
      [{"name":"HiAnime","pkg":"eu.kanade.tachiyomi.animeextension.en.hianime",
        "apk":"hianime-v1.4.5.apk","lang":"en","code":14,"version":"1.4.5","nsfw":0,
        "sources":[{"id":123,"lang":"en","name":"HiAnime","baseUrl":"https://hianime.to"}]}]''';
      final entries =
          AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl('https://x.dev/repo'));
      expect(entries, hasLength(1));
      expect(entries.first.sources.first.id, 123);
      expect(
          entries.first.apkUrl, 'https://x.dev/repo/apk/hianime-v1.4.5.apk');
      expect(entries.first.nsfw, false);
    });

    test('nsfw int 1 maps to bool true', () {
      const json =
          '[{"name":"A","pkg":"p","apk":"a.apk","lang":"en","code":1,"version":"1.0","nsfw":1,"sources":[]}]';
      final entries =
          AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl('https://x.dev/repo'));
      expect(entries, hasLength(1));
      expect(entries.first.nsfw, true);
    });

    test('nsfw int 0 maps to bool false', () {
      const json =
          '[{"name":"B","pkg":"q","apk":"b.apk","lang":"en","code":2,"version":"1.0","nsfw":0,"sources":[]}]';
      final entries =
          AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl('https://x.dev/repo'));
      expect(entries.first.nsfw, false);
    });

    test('malformed entry is skipped without throwing', () {
      // "apk":123 is an int, not a String — the cast fails and the entry is
      // skipped; the valid second entry is still parsed.
      const json = '''[
        {"name":"bad","pkg":"x","apk":123,"lang":"en","code":"oops","version":"1.0","nsfw":0,"sources":"not-a-list"},
        {"name":"Good","pkg":"com.good","apk":"good.apk","lang":"en","code":5,"version":"1.0","nsfw":0,"sources":[]}
      ]''';
      expect(
        () => AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl('https://x.dev/repo')),
        returnsNormally,
      );
    });

    test('totally malformed JSON returns empty list without throwing', () {
      final entries =
          AniyomiRepo.parseIndex('not json at all', repoBaseUrl: RepoUrl('https://x.dev/repo'));
      expect(entries, isEmpty);
    });

    test('empty JSON array returns empty list', () {
      final entries = AniyomiRepo.parseIndex('[]', repoBaseUrl: RepoUrl('https://x.dev/repo'));
      expect(entries, isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  // AniyomiExtensionService.listSources via mocked MethodChannel
  // ---------------------------------------------------------------------------
  group('AniyomiExtensionService.listSources', () {
    const channel = MethodChannel('zangetsu/aniyomi');

    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'listSources') {
          return jsonEncode([
            {
              'id': 456,
              'name': 'TestSource',
              'lang': 'en',
              'nsfw': false,
              'pkg': 'com.test.source',
              'baseUrl': 'https://test.example.com',
            }
          ]);
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('decodes JSON string into AniyomiSourceInfo list', () async {
      final service = AniyomiExtensionService();
      final sources = await service.listSources();
      expect(sources, hasLength(1));
      expect(sources.first.id, 456);
      expect(sources.first.name, 'TestSource');
      expect(sources.first.lang, 'en');
      expect(sources.first.nsfw, false);
      expect(sources.first.pkg, 'com.test.source');
      expect(sources.first.baseUrl, 'https://test.example.com');
    });

    test('returns empty list when channel returns null', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => null);
      final service = AniyomiExtensionService();
      final sources = await service.listSources();
      expect(sources, isEmpty);
    });
  });

  group('AniyomiRepoSource.fromJson fallback semantics (round 26)', () {
    test('double id truncates; missing/null/wrong id throws TypeError', () {
      expect(AniyomiRepoSource.fromJson(const {'id': 9.9}).id, 9);
      expect(() => AniyomiRepoSource.fromJson(const {}),
          throwsA(isA<TypeError>()));
      expect(() => AniyomiRepoSource.fromJson(const {'id': null}),
          throwsA(isA<TypeError>()));
      expect(() => AniyomiRepoSource.fromJson(const {'id': '9'}),
          throwsA(isA<TypeError>()));
    });

    test('string fields missing/null default empty; wrong type throws', () {
      final source = AniyomiRepoSource.fromJson(const {'id': 1});
      expect(source.lang, '');
      expect(source.name, '');
      expect(source.baseUrl, '');
      final nulled = AniyomiRepoSource.fromJson(
          const {'id': 1, 'lang': null, 'name': null, 'baseUrl': null});
      expect(nulled.name, '');
      expect(
          () => AniyomiRepoSource.fromJson(const {'id': 1, 'name': 42}),
          throwsA(isA<TypeError>()));
    });
  });

  group('AniyomiRepo.parseIndex fallback semantics (round 26)', () {
    List<AniyomiRepoEntry> parse(String json) =>
        AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl('https://x.dev/r'));

    test('non-list top level returns empty list', () {
      expect(parse('{"name":"x"}'), isEmpty);
      expect(parse('"x"'), isEmpty);
      expect(parse('42'), isEmpty);
      expect(parse('null'), isEmpty);
    });

    test('non-map entries are skipped, valid siblings kept', () {
      final entries = parse('[42,"x",null,[],{"name":"Good","pkg":"p",'
          '"apk":"a.apk","lang":"en","code":1,"version":"1","nsfw":0,'
          '"sources":[]}]');
      expect(entries, hasLength(1));
      expect(entries.single.name, 'Good');
    });

    test('missing and null entry fields default', () {
      final missing = parse('[{}]').single;
      expect(missing.name, '');
      expect(missing.pkg, '');
      expect(missing.apk, '');
      expect(missing.lang, '');
      expect(missing.version, '');
      expect(missing.code, 0);
      expect(missing.nsfw, isFalse);
      expect(missing.sources, isEmpty);
      final nulled = parse('[{"name":null,"pkg":null,"apk":null,'
              '"lang":null,"version":null,"code":null,"nsfw":null,'
              '"sources":null}]')
          .single;
      expect(nulled.name, '');
      expect(nulled.code, 0);
      expect(nulled.nsfw, isFalse);
      expect(nulled.sources, isEmpty);
    });

    test('code and nsfw doubles truncate before mapping', () {
      expect(parse('[{"code":5.9,"nsfw":0.5}]').single.code, 5);
      expect(parse('[{"nsfw":0.5}]').single.nsfw, isFalse);
      expect(parse('[{"nsfw":1.9}]').single.nsfw, isTrue);
      expect(parse('[{"nsfw":-2}]').single.nsfw, isTrue);
    });

    test('wrong-typed entry field skips only that entry', () {
      final entries = parse('[{"name":42},{"code":"x"},{"nsfw":true},'
          '{"name":"Good","sources":[]}]');
      expect(entries, hasLength(1));
      expect(entries.single.name, 'Good');
    });

    test('sources non-list defaults empty; malformed sources skipped', () {
      expect(parse('[{"name":"A","sources":"nope"}]').single.sources,
          isEmpty);
      final entry = parse('[{"name":"A","sources":[42,null,'
              '{"id":"x"},{"id":7,"lang":"en","name":"S",'
              '"baseUrl":"https://s.test"}]}]')
          .single;
      expect(entry.sources, hasLength(1));
      expect(entry.sources.single.id, 7);
    });

    test('source missing string fields default empty', () {
      final source = parse('[{"sources":[{"id":7}]}]').single.sources.single;
      expect(source.lang, '');
      expect(source.name, '');
      expect(source.baseUrl, '');
    });
  });
}
