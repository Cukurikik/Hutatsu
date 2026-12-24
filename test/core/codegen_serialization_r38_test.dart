// Round 38: byte-identical wire pins for the manual model cluster migrated
// to json_serializable. Written BEFORE the migration and verified green on
// the manual implementations, so every golden string, tolerance and throw
// below is the pre-existing behaviour the generated code must reproduce.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/stremio/stremio_manager.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/tracker/relay/tracker_blob.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/search/meta_filter_options.dart';
import 'package:hutatsu_source_bridge/stremio.dart';

String enc(Object? value) => jsonEncode(value);
Map<String, dynamic> dec(String s) =>
    jsonDecode(s) as Map<String, dynamic>;

void main() {
  group('ViewerProfile', () {
    test('full golden bytes and round trip', () {
      const golden =
          '{"id":"p1","name":"Ana","bio":"hi","avatar":3,"isKids":false,'
          '"photoUrl":"https://x/p.png","coverUrl":null,"accentColor":42,'
          '"materialYou":true,"amoled":null}';
      final p = ViewerProfile.fromJson(dec(golden));
      expect(p.id, EntityId('p1'));
      expect(p.photoUrl, ImageUrl('https://x/p.png'));
      expect(p.coverUrl, isNull);
      expect(enc(p.toJson()), golden);
    });

    test('missing fields default; doubles truncate; isKids lama diabaikan', () {
      final p = ViewerProfile.fromJson({'id': 'p2', 'name': 'Bo'});
      expect(p.bio, '');
      expect(p.avatar, 0);
      expect(p.isKids, isFalse);
      expect(p.accentColor, isNull);
      final q = ViewerProfile.fromJson({
        'id': 'p2',
        'name': 'Bo',
        'avatar': 3.9,
        'accentColor': 12.0,
        'isKids': 1,
      });
      expect(q.avatar, 3);
      expect(q.accentColor, 12);
      expect(q.isKids, isFalse);
      final r = ViewerProfile.fromJson(
          {'id': 'p2', 'name': 'Bo', 'isKids': 'true'});
      expect(r.isKids, isFalse);
    });

    test('wrong types throw TypeError', () {
      expect(() => ViewerProfile.fromJson({'name': 'Bo'}),
          throwsA(isA<TypeError>()));
      expect(() => ViewerProfile.fromJson({'id': 'p', 'name': 7}),
          throwsA(isA<TypeError>()));
      expect(
          () => ViewerProfile.fromJson(
              {'id': 'p', 'name': 'Bo', 'bio': 7}),
          throwsA(isA<TypeError>()));
      expect(
          () => ViewerProfile.fromJson(
              {'id': 'p', 'name': 'Bo', 'materialYou': 1}),
          throwsA(isA<TypeError>()));
    });
  });

  group('AuthUser', () {
    test('golden bytes with explicit null avatarPath', () {
      const golden =
          '{"id":"u1","name":"Ana","email":"a@x.io","avatarPath":null}';
      final u = AuthUser.fromJson(dec(golden));
      expect(enc(u.toJson()), golden);
    });

    test('missing email throws TypeError', () {
      expect(() => AuthUser.fromJson({'id': 'u', 'name': 'A'}),
          throwsA(isA<TypeError>()));
    });
  });

  group('CachedProvider', () {
    test('golden bytes, ISO date', () {
      final c = CachedProvider(
        name: 'src',
        jsCode: 'code',
        url: WebUrl('https://x/s.js'),
        fetchedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      );
      const golden = '{"name":"src","jsCode":"code","url":"https://x/s.js",'
          '"fetchedAt":"2026-01-02T03:04:05.000Z"}';
      expect(enc(c.toJson()), golden);
      final back = CachedProvider.fromJson(dec(golden));
      expect(back.fetchedAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
      expect(enc(back.toJson()), golden);
    });

    test('bad date throws FormatException, missing name TypeError', () {
      expect(
          () => CachedProvider.fromJson({
                'name': 's',
                'jsCode': 'c',
                'url': 'u',
                'fetchedAt': 'not-a-date',
              }),
          throwsA(isA<FormatException>()));
      expect(
          () => CachedProvider.fromJson(
              {'jsCode': 'c', 'url': 'u', 'fetchedAt': '2026-01-02'}),
          throwsA(isA<TypeError>()));
    });
  });

  group('ProviderRegistryEntry', () {
    test('full golden bytes', () {
      final e = ProviderRegistryEntry(
        name: 'src',
        url: WebUrl('https://x/s.js'),
        version: '2.0.0',
        enabled: false,
        originRepoUrl: RepoUrl('https://x/repo.json'),
        displayName: 'Source',
        logoUrl: ImageUrl('https://x/logo.png'),
      );
      expect(
          enc(e.toJson()),
          '{"name":"src","url":"https://x/s.js","version":"2.0.0",'
          '"enabled":false,"originRepoUrl":"https://x/repo.json",'
          '"displayName":"Source","logoUrl":"https://x/logo.png"}');
    });

    test('empty optionals are omitted, not null', () {
      final e = ProviderRegistryEntry(name: 'src', url: WebUrl('u'));
      expect(enc(e.toJson()),
          '{"name":"src","url":"u","version":"1.0.0","enabled":true}');
    });

    test('defaults for missing and null; wrong enabled throws', () {
      final e = ProviderRegistryEntry.fromJson(
          {'name': 'src', 'url': 'u', 'version': null, 'enabled': null});
      expect(e.version, '1.0.0');
      expect(e.enabled, isTrue);
      expect(e.originRepoUrl, RepoUrl(''));
      expect(e.displayName, '');
      expect(e.logoUrl, ImageUrl(''));
      expect(
          () => ProviderRegistryEntry.fromJson(
              {'name': 'src', 'url': 'u', 'enabled': 'yes'}),
          throwsA(isA<TypeError>()));
    });
  });

  group('RepoSource', () {
    test('full golden bytes', () {
      final s = RepoSource(
        id: EntityId('src'),
        name: 'Source',
        version: '1.2.3',
        type: 'movie',
        lang: 'id',
        file: 'src.js',
        logo: ImageUrl('https://x/l.png'),
        nsfw: true,
      );
      expect(
          enc(s.toJson()),
          '{"id":"src","name":"Source","version":"1.2.3","type":"movie",'
          '"lang":"id","file":"src.js","logo":"https://x/l.png",'
          '"nsfw":true}');
    });

    test('null logo and false nsfw are omitted', () {
      final s = RepoSource(
          id: EntityId('src'),
          name: 'S',
          version: '1',
          type: 'anime',
          lang: 'en',
          file: 's.js');
      expect(enc(s.toJson()),
          '{"id":"src","name":"S","version":"1","type":"anime",'
          '"lang":"en","file":"s.js"}');
    });

    test('id/name/file trim; defaults; wrong types throw', () {
      final s = RepoSource.fromJson(
          {'id': ' src ', 'name': ' S ', 'file': ' s.js ', 'nsfw': null});
      expect(s.id, EntityId('src'));
      expect(s.name, 'S');
      expect(s.file, 's.js');
      expect(s.version, '1.0.0');
      expect(s.type, 'anime');
      expect(s.lang, 'en');
      expect(s.nsfw, isFalse);
      expect(() => RepoSource.fromJson({'name': 'S', 'file': 'f'}),
          throwsA(isA<TypeError>()));
      expect(
          () => RepoSource.fromJson(
              {'id': 's', 'name': 'S', 'file': 'f', 'version': 3}),
          throwsA(isA<TypeError>()));
    });
  });

  group('ProviderRepo', () {
    test('full golden bytes with nested source', () {
      final r = ProviderRepo(
        url: WebUrl('https://x/repo.json'),
        name: 'Repo',
        description: 'Desc',
        sources: [
          RepoSource(
              id: EntityId('src'),
              name: 'S',
              version: '1',
              type: 'anime',
              lang: 'en',
              file: 's.js'),
        ],
        lastSyncedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
        customName: 'Mine',
      );
      expect(
          enc(r.toJson()),
          '{"url":"https://x/repo.json","name":"Repo","description":"Desc",'
          '"sources":[{"id":"src","name":"S","version":"1","type":"anime",'
          '"lang":"en","file":"s.js"}],'
          '"lastSyncedAt":"2026-01-02T03:04:05.000Z","customName":"Mine"}');
    });

    test('null customName omitted; empty sources kept', () {
      final r = ProviderRepo(
        url: WebUrl('u'),
        name: 'R',
        description: '',
        sources: const [],
        lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
      expect(
          enc(r.toJson()),
          '{"url":"u","name":"R","description":"","sources":[],'
          '"lastSyncedAt":"1970-01-01T00:00:00.000Z"}');
    });

    test('tolerant reads: skipped sources, epoch fallback, name trim', () {
      final r = ProviderRepo.fromJson({
        'url': 'u',
        'sources': [
          'junk',
          42,
          {'id': 'a', 'name': 'A', 'file': 'a.js'},
        ],
        'lastSyncedAt': 'garbage',
        'customName': '  Mine  ',
      });
      expect(r.name, 'Unnamed repo');
      expect(r.description, '');
      expect(r.sources, hasLength(1));
      expect(r.sources.single.id, EntityId('a'));
      expect(r.lastSyncedAt, DateTime.fromMillisecondsSinceEpoch(0));
      expect(r.customName, 'Mine');
      final blank = ProviderRepo.fromJson({'url': 'u', 'customName': '   '});
      expect(blank.customName, isNull);
      expect(blank.sources, isEmpty);
      expect(blank.lastSyncedAt, DateTime.fromMillisecondsSinceEpoch(0));
    });

    test('missing url and non-list sources throw TypeError', () {
      expect(() => ProviderRepo.fromJson({}), throwsA(isA<TypeError>()));
      expect(() => ProviderRepo.fromJson({'url': 'u', 'sources': 'x'}),
          throwsA(isA<TypeError>()));
    });
  });

  group('TrackerBlob', () {
    test('golden bytes via encode', () {
      final b = TrackerBlob(version: 1, trackers: {
        'anilist': {'token': 't', 'userId': 7},
      });
      expect(b.encode(),
          '{"v":1,"trackers":{"anilist":{"token":"t","userId":7}}}');
      final back = TrackerBlob.decode(b.encode());
      expect(back.version, 1);
      expect(back.trackers['anilist']?['userId'], 7);
    });

    test('missing/null default; double version truncates; inner map copied',
        () {
      final empty = TrackerBlob.fromJson({});
      expect(empty.version, 0);
      expect(empty.trackers, isEmpty);
      final b = TrackerBlob.fromJson({
        'v': 2.9,
        'trackers': <dynamic, dynamic>{
          'mal': <dynamic, dynamic>{'user': 'x'},
        },
      });
      expect(b.version, 2);
      expect(b.trackers['mal'], {'user': 'x'});
      final nul = TrackerBlob.fromJson({'v': null, 'trackers': null});
      expect(nul.version, 0);
      expect(nul.trackers, isEmpty);
    });

    test('wrong shapes throw TypeError', () {
      expect(() => TrackerBlob.fromJson({'trackers': []}),
          throwsA(isA<TypeError>()));
      expect(
          () => TrackerBlob.fromJson({
                'trackers': {'mal': 42}
              }),
          throwsA(isA<TypeError>()));
      expect(
          () => TrackerBlob.fromJson({
                'trackers': {1: {}}
              }),
          throwsA(isA<TypeError>()));
    });
  });

  group('StremioInstallation', () {
    StremioInstallation full() => StremioInstallation(
          id: EntityId('inst1'),
          name: 'Addon',
          version: '1.0.0',
          manifestId: ManifestId('org.x.addon'),
          types: const ['movie', 'series'],
          idPrefixes: const ['tt'],
          resources: const [
            StremioResourceDescriptor(
                name: 'stream', types: ['movie'], idPrefixes: ['tt']),
          ],
          catalogs: const [
            StremioCatalog(type: 'movie', id: 'top', name: 'Top', extras: [
              StremioExtra(name: 'search', isRequired: true, options: ['a']),
            ]),
          ],
          enabled: false,
          revision: 3,
          createdAt: 123,
          urlDigest: 'digest',
          hiddenCatalogs: const ['movie|top'],
          configurable: true,
          adult: true,
          configurationRequired: true,
        );

    test('full golden bytes with explicit nulls', () {
      expect(
          enc(full().toJson()),
          '{"id":"inst1","name":"Addon","version":"1.0.0",'
          '"manifestId":"org.x.addon","types":["movie","series"],'
          '"idPrefixes":["tt"],'
          '"resources":[{"name":"stream","types":["movie"],'
          '"idPrefixes":["tt"]}],'
          '"catalogs":[{"type":"movie","id":"top","name":"Top","extras":'
          '[{"name":"search","isRequired":true,"options":["a"]}]}],'
          '"enabled":false,"revision":3,"createdAt":123,'
          '"urlDigest":"digest","description":null,"logo":null,'
          '"position":null,"hiddenCatalogs":["movie|top"],'
          '"configurationUrl":null,"configurable":true,"adult":true,'
          '"configurationRequired":true}');
    });

    test('old JSON round trips byte-identical', () {
      final golden = enc(full().toJson());
      final back = StremioInstallation.fromJson(dec(golden));
      expect(enc(back.toJson()), golden);
    });

    test('tolerant reads', () {
      final i = StremioInstallation.fromJson({
        'id': 'i',
        'name': 'A',
        'version': '1',
        'manifestId': 'm',
        'enabled': 0,
        'revision': 2.9,
        'configurable': 1,
        'hiddenCatalogs': ['a', 1, null],
        'resources': [
          'junk',
          {'name': 'meta'},
        ],
        'catalogs': [
          {
            'type': 'movie',
            'id': 'top',
            'name': 'Top',
            'extras': [
              {'name': 'search', 'isRequired': 1},
            ],
          },
        ],
      });
      expect(i.types, isEmpty);
      expect(i.idPrefixes, isEmpty);
      expect(i.enabled, isTrue);
      expect(i.revision, 2);
      expect(i.createdAt, 0);
      expect(i.urlDigest, '');
      expect(i.configurable, isFalse);
      expect(i.adult, isFalse);
      expect(i.configurationRequired, isFalse);
      expect(i.hiddenCatalogs, ['a']);
      expect(i.resources, hasLength(1));
      expect(i.catalogs.single.extras.single.isRequired, isFalse);
      final off = StremioInstallation.fromJson({
        'id': 'i',
        'name': 'A',
        'version': '1',
        'manifestId': 'm',
        'enabled': false,
      });
      expect(off.enabled, isFalse);
    });

    test('wrong types throw; types list stays lazily cast', () {
      expect(() => StremioInstallation.fromJson({'name': 'A'}),
          throwsA(isA<TypeError>()));
      expect(
          () => StremioInstallation.fromJson({
                'id': 'i',
                'name': 'A',
                'version': '1',
                'manifestId': 'm',
                'types': 'movie',
              }),
          throwsA(isA<TypeError>()));
      final lazy = StremioInstallation.fromJson({
        'id': 'i',
        'name': 'A',
        'version': '1',
        'manifestId': 'm',
        'types': [1],
      });
      expect(() => lazy.types[0], throwsA(isA<TypeError>()));
    });
  });

  group('ReadEntry', () {
    test('golden bytes; showUrl written is the detail URL', () {
      final e = ReadEntry(
        sourceId: SourceId('src'),
        showId: ShowId('show1'),
        showUrl: ShowUrl('https://x/show'),
        title: 'Title',
        chapterId: ChapterId('ch1'),
        chapterNumber: 5.5,
        chapterUrl: ChapterUrl('https://x/ch1'),
        pos: 3,
        total: 10,
        updatedMs: 99,
        type: ProviderType.manga,
      );
      expect(
          enc(e.toJson()),
          '{"sourceId":"src","showId":"show1","showUrl":"https://x/show",'
          '"title":"Title","cover":null,"chapterId":"ch1",'
          '"chapterNumber":5.5,"chapterUrl":"https://x/ch1","pos":3,'
          '"total":10,"updatedMs":99,"type":"manga"}');
      final legacy = ReadEntry(
        sourceId: SourceId('src'),
        showId: ShowId('abc'),
        title: 'T',
        chapterId: ChapterId('c'),
        chapterUrl: ChapterUrl('u'),
        pos: 0,
        total: 0,
        updatedMs: 0,
        type: ProviderType.novel,
      );
      expect(legacy.toJson()['showUrl'], 'abc');
    });

    test('old JSON round trips byte-identical', () {
      const golden =
          '{"sourceId":"src","showId":"show1","showUrl":"https://x/show",'
          '"title":"Title","cover":"https://x/c.png","chapterId":"ch1",'
          '"chapterNumber":5.0,"chapterUrl":"https://x/ch1","pos":3,'
          '"total":10,"updatedMs":99,"type":"novel"}';
      final e = ReadEntry.fromJson(dec(golden));
      expect(e.chapterNumber, 5.0);
      expect(enc(e.toJson()), golden);
    });

    test('tolerant reads and type fallback', () {
      final e = ReadEntry.fromJson({'sourceId': 's', 'showId': 'sh'});
      expect(e.title, '');
      expect(e.chapterId, ChapterId(''));
      expect(e.chapterUrl, ChapterUrl(''));
      expect(e.pos, 0);
      expect(e.total, 0);
      expect(e.updatedMs, 0);
      expect(e.type, ProviderType.novel);
      final q = ReadEntry.fromJson({
        'sourceId': 's',
        'showId': 'sh',
        'pos': 3.9,
        'chapterNumber': 5,
        'type': 'manga',
      });
      expect(q.pos, 3);
      expect(q.chapterNumber, 5.0);
      expect(q.type, ProviderType.manga);
      final weird = ReadEntry.fromJson(
          {'sourceId': 's', 'showId': 'sh', 'type': 'weird'});
      expect(weird.type, ProviderType.novel);
      expect(
          () => ReadEntry.fromJson(
              {'sourceId': 's', 'showId': 'sh', 'type': 7}),
          throwsA(isA<TypeError>()));
      expect(() => ReadEntry.fromJson({'showId': 'sh'}),
          throwsA(isA<TypeError>()));
    });
  });

  group('ChapterDownload', () {
    test('golden bytes, number before archivePath, explicit nulls', () {
      final d = ChapterDownload(
        id: EntityId('src|u'),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Title',
        chapterId: ChapterId('ch'),
        chapterUrl: ChapterUrl('u'),
        chapterTitle: 'Chapter',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
        pageCount: 10,
        pagesDone: 10,
        bytes: 1234,
        createdAt: 55,
        pagePaths: const ['/a.png'],
        number: 5.5,
        archivePath: '/x.cbz',
      );
      expect(
          enc(d.toJson()),
          '{"id":"src|u","sourceId":"src","showId":"show",'
          '"showTitle":"Title","cover":null,"thumbnail":null,'
          '"chapterId":"ch","chapterUrl":"u","chapterTitle":"Chapter",'
          '"mode":"manga","status":"done","pageCount":10,"pagesDone":10,'
          '"bytes":1234,"error":null,"createdAt":55,'
          '"pagePaths":["/a.png"],"textPath":null,"number":5.5,'
          '"archivePath":"/x.cbz","origin":"manual","profileId":null,"pinned":false,"smartAttempts":0,"nextRetryAtMs":null,"finishedObservedAtMs":null,"deferredMetered":false}');
    });

    test('manual fromJson stays tolerant (not migrated)', () {
      final d = ChapterDownload.fromJson({
        'id': 'x',
        'sourceId': 7,
        'mode': 'weird',
        'status': 'downloading',
      });
      expect(d, isNotNull);
      // siklus197: sourceId mistyped (7) fail-closed ke '' — tidak
      // di-stringify jadi identitas sampah '7'.
      expect(d!.sourceId, SourceId(''));
      expect(d.mode, ContentMode.manga);
      expect(d.status, ChapterDownloadStatus.failed);
      expect(ChapterDownload.fromJson({'id': ''}), isNull);
      expect(ChapterDownload.fromJson('junk'), isNull);
    });
  });

  group('CsPluginMeta', () {
    test('golden bytes', () {
      const m = CsPluginMeta(
        internalName: 'plug',
        name: 'Plugin',
        url: WebUrl('https://x/p.cs3'),
        version: 3,
        tvTypes: ['movie'],
      );
      expect(
          enc(m.toJson()),
          // Ronde 52: integrityHash joins the golden bytes (null when the
          // plugin list declares no hash).
          '{"internalName":"plug","name":"Plugin",'
          '"url":"https://x/p.cs3","version":3,"language":null,'
          '"tvTypes":["movie"],"iconUrl":null,"integrityHash":null}');
    });

    test('manual fromMap stays tolerant (not migrated)', () {
      final m = CsPluginMeta.fromMap({
        'internalName': 'plug',
        'version': 'x',
        'language': '',
        'tvTypes': [1, 'movie'],
      });
      expect(m.name, 'plug');
      expect(m.version, 1);
      expect(m.language, isNull);
      expect(m.tvTypes, ['1', 'movie']);
    });
  });

  group('MetaFilter wire', () {
    test('golden bytes, multi before choices', () {
      const g = MetaFilterGroup('sort', 'Sort', [
        MetaFilterChoice(EntityId('popular'), 'Popular', on: true),
        MetaFilterChoice(EntityId('new'), 'New', on: false),
      ], multi: true);
      expect(
          enc(g.toJson()),
          '{"key":"sort","title":"Sort","multi":true,"choices":'
          '[{"id":"popular","label":"Popular","on":true},'
          '{"id":"new","label":"New","on":false}]}');
    });
  });
}
