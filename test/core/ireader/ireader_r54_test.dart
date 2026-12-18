import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/ireader/ireader_extension_service.dart';
import 'package:hutatsu/core/ireader/ireader_html.dart';
import 'package:hutatsu/core/ireader/ireader_manager.dart';
import 'package:hutatsu/core/ireader/ireader_provider.dart';
import 'package:hutatsu/core/ireader/ireader_repo.dart';
import 'package:hutatsu/core/logging/log_report_service.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/mihon/mihon_extension_service.dart';
import 'package:hutatsu/core/mihon/mihon_manager.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_extension_service.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

// Ronde 54: IReader novel DEX. All fixtures are self-made; no real
// extension/APK/DEX is downloaded or executed.

const _signer =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _otherSigner =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _pkg = 'ireader.testnovel.en';

Map<String, dynamic> _indexEntry({
  String pkg = _pkg,
  String apk = 'ireader-en-testnovel-v2.3.apk',
  String name = 'TestNovel',
  int id = 4242,
  String lang = 'en',
  int code = 3,
  String version = '2.3',
  Object? nsfw = false,
  bool omitNsfw = false,
  Map<String, dynamic> extra = const {},
}) => {
  'pkg': pkg,
  'apk': apk,
  'name': name,
  'id': id,
  'lang': lang,
  'code': code,
  'version': version,
  'description': 'A test novel source',
  if (!omitNsfw) 'nsfw': nsfw,
  'sourceDir': 'main',
  ...extra,
};

AniyomiRepoEntry _entry({
  String pkg = _pkg,
  String version = '2.3',
  int code = 3,
  bool nsfw = false,
  IntegrityField signingKey = const IntegrityField.absent(),
}) => AniyomiRepoEntry(
  name: 'TestNovel',
  pkg: pkg,
  apk: 'ireader-en-testnovel-v2.3.apk',
  lang: 'en',
  version: version,
  code: code,
  nsfw: nsfw,
  sources: const [],
  repoBaseUrl: RepoUrl('https://repo.example'),
  absoluteApkUrl: DownloadUrl(
    'https://repo.example/apk/ireader-en-testnovel-v2.3.apk',
  ),
  signingKey: signingKey,
);

IReaderProvider _provider({bool nsfw = false}) => IReaderProvider(
  info: IReaderSourceInfo(
    id: EntityNumericId(4242),
    name: 'TestNovel',
    lang: 'en',
    baseUrl: BaseUrl('https://novel.example'),
    pkg: _pkg,
    nsfw: nsfw,
    version: '2.3',
    versionCode: 3,
  ),
);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final r = handler(options.uri);
    return ResponseBody.fromString(r.body, r.status);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('zangetsu/ireader');
  late Directory tempDir;
  late List<MethodCall> log;
  Object? Function(MethodCall call)? channelHandler;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ireader_r54_');
    Hive.init(tempDir.path);
    await Hive.openBox<dynamic>(IReaderExtensionService.installedBoxName);
    log = [];
    channelHandler = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          log.add(call);
          if (channelHandler != null) return channelHandler!(call);
          switch (call.method) {
            case 'listSources':
              return jsonEncode([
                {
                  'id': 4242,
                  'name': 'TestNovel',
                  'lang': 'en',
                  'nsfw': false,
                  'pkg': _pkg,
                  'baseUrl': 'https://novel.example',
                  'version': '2.3',
                  'versionCode': 3,
                },
              ]);
            default:
              return null;
          }
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    DexQuarantine.clearEcosystem(DexEcosystem.ireader);
    await sl.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  DexTrustPinStore store() =>
      DexTrustPinStore(mirrorFile: File('${tempDir.path}/pins.json'));

  Future<void> writeApk(String path, [List<int> bytes = const [1, 2, 3]]) =>
      File(path).writeAsBytes([0x50, 0x4B, 0x03, 0x04, ...bytes]);

  Future<List<IReaderProvider>> install({
    bool nsfw = false,
    IReaderManager? manager,
  }) => IReaderExtensionService().installFromRepo(
    _entry(nsfw: nsfw),
    downloader: (url, path) => writeApk(path),
    apkDirectory: tempDir,
    manager: manager ?? IReaderManager(),
    pinStore: store(),
    confirm: (_) async => true,
    trustInfoFetcher: (_) async => null,
  );

  /// Wires the real gating surfaces (search/catalogue list +
  /// source switcher buckets) around [mgr] with the 18+ toggle
  /// off by default.
  Future<({SourceRepository repo, PlaybackPrefs prefs})> surfaces(
    IReaderManager mgr,
  ) async {
    await ProviderRegistry.init();
    await ProviderReposRegistry.init();
    await PlaybackPrefs.init();
    await CloudStreamManager.init();
    final prefs = PlaybackPrefs();
    sl.registerSingleton<ProviderRegistry>(
      ProviderRegistry(
        downloader: ProviderDownloader(dio: Dio()),
        manager: ProviderManager(dio: Dio()),
        repos: ProviderReposRegistry(dio: Dio()),
      ),
    );
    sl.registerSingleton<PlaybackPrefs>(prefs);
    sl.registerSingleton<CloudStreamManager>(CloudStreamManager());
    sl.registerSingleton<AniyomiManager>(AniyomiManager());
    sl.registerSingleton<IReaderManager>(mgr);
    final repo = SourceRepository(
      manager: ProviderManager(dio: Dio()),
      csManager: CloudStreamManager(),
      aniManager: AniyomiManager(),
      activeSource: ActiveSourceCubit(),
      prefs: prefs,
      ireaderManager: mgr,
    );
    return (repo: repo, prefs: prefs);
  }

  group('index parse', () {
    test('official shape maps fully; spaces in apk name encoded', () {
      final entries = IReaderRepo.parseIndex(
        jsonEncode([
          _indexEntry(
            apk: 'ireader-en-standard ebooks-v2.1.apk',
            extra: {'assetsDir': 'multisrc/x/assets'},
          ),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example/repov2'),
      );
      final e = entries.single;
      expect(e.pkg, _pkg);
      expect(
        e.apkUrl,
        'https://repo.example/repov2/apk/'
        'ireader-en-standard%20ebooks-v2.1.apk',
      );
      expect(e.sources.single.id, 4242);
      expect(e.description, 'A test novel source');
      expect(e.sourceDir, 'main');
      expect(e.assetsDir, 'multisrc/x/assets');
      expect(e.nsfw, isFalse);
      // No integrity declared: TOFU territory, never indexVerified.
      expect(e.signingKey.value, isNull);
      expect(e.signingKey.malformed, isFalse);
    });

    test('dedupe: highest code wins; nsfw conflict fail-closed', () {
      final entries = IReaderRepo.parseIndex(
        jsonEncode([
          _indexEntry(code: 1, version: '2.1'),
          _indexEntry(code: 9, version: '2.9'),
          _indexEntry(
            pkg: 'ireader.novelbin.en',
            name: 'NovelBin',
            code: 1,
            version: '2.1',
            nsfw: false,
          ),
          _indexEntry(
            pkg: 'ireader.novelbin.en',
            name: 'NovelBin',
            code: 1,
            version: '2.1',
            nsfw: true,
          ),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries, hasLength(2));
      expect(entries.firstWhere((e) => e.pkg == _pkg).code, 9);
      expect(
        entries.firstWhere((e) => e.pkg == 'ireader.novelbin.en').nsfw,
        isTrue,
      );
    });

    test('malformed entries skipped; non-list top level is empty', () {
      expect(
        IReaderRepo.parseIndex(
          '{"not":"a list"}',
          repoBaseUrl: RepoUrl('https://repo.example'),
        ),
        isEmpty,
      );
      expect(
        IReaderRepo.parseIndex(
          'not json',
          repoBaseUrl: RepoUrl('https://repo.example'),
        ),
        isEmpty,
      );
      final entries = IReaderRepo.parseIndex(
        jsonEncode([
          {'pkg': _pkg},
          'junk',
          _indexEntry(),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries, hasLength(1));
    });

    // Wasu meta pkgs stay unparsed here by package shape alone
    // (novelextension, not ireader.<slug>.<lang>) — type proof,
    // not the lifted nested block; they install via Tsundoku.
    test('foreign pkg shapes incl. wasu meta never parse as IReader', () {
      final entries = IReaderRepo.parseIndex(
        jsonEncode([
          _indexEntry(pkg: 'eu.kanade.tachiyomi.extension.en.manga'),
          _indexEntry(
            pkg: 'eu.kanade.tachiyomi.novelextension.all.ireader',
          ),
          _indexEntry(pkg: 'com.example.other'),
          _indexEntry(),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries.map((e) => e.pkg), [_pkg]);
    });

    test('future integrity fields forwarded; malformed stays malformed', () {
      final good = IReaderRepo.parseIndex(
        jsonEncode([
          _indexEntry(extra: {'signingKey': _signer, 'sha256': _otherSigner}),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      ).single;
      expect(good.signingKey.value, _signer);
      expect(good.apkHash.value, _otherSigner);
      final bad = IReaderRepo.parseIndex(
        jsonEncode([
          _indexEntry(extra: {'signingKey': 'not-a-fingerprint'}),
        ]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      ).single;
      expect(bad.signingKey.malformed, isTrue);
      expect(bad.signingKey.value, isNull);
    });
  });

  group('type proof (wasu installs via Tsundoku, not this door)', () {
    test('mihon/tsundoku/meta/libVersion entries refuse before download',
        () async {
      var downloaded = false;
      for (final e in [
        _entry(pkg: 'eu.kanade.tachiyomi.extension.en.manga'),
        _entry(pkg: 'eu.kanade.tachiyomi.novelextension.en.novel'),
        _entry(pkg: 'eu.kanade.tachiyomi.novelextension.all.ireader'),
        _entry(pkg: 'eu.kanade.tachiyomi.novelextension.all.shosetsu'),
        _entry(pkg: 'eu.kanade.tachiyomi.novelextension.en.tsundoku'),
        _entry(version: '3.1'),
        _entry(version: '0.9'),
      ]) {
        await expectLater(
          IReaderExtensionService().installFromRepo(
            e,
            downloader: (url, path) async => downloaded = true,
            apkDirectory: tempDir,
            manager: IReaderManager(),
            pinStore: store(),
            confirm: (_) async => true,
            trustInfoFetcher: (_) async => null,
          ),
          throwsA(isA<DexTrustRefused>()),
          reason: e.pkg,
        );
      }
      expect(downloaded, isFalse);
    });

    test('ireader entry refused by mihon and tsundoku paths', () async {
      var downloaded = false;
      await expectLater(
        MihonExtensionService().installFromRepo(
          _entry(),
          downloader: (url, path) async => downloaded = true,
          apkDirectory: tempDir,
          manager: MihonManager(),
          pinStore: store(),
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      await expectLater(
        TsundokuExtensionService().installFromRepo(
          _entry(),
          downloader: (url, path) async => downloaded = true,
          apkDirectory: tempDir,
          manager: TsundokuManager(),
          pinStore: store(),
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(downloaded, isFalse);
    });
  });

  group('DEX gate', () {
    test('TOFU: no confirm refuses, decline refuses, accept pins ireader:',
        () async {
      final s = store();
      await expectLater(
        IReaderExtensionService().installFromRepo(
          _entry(),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: IReaderManager(),
          pinStore: s,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      await expectLater(
        IReaderExtensionService().installFromRepo(
          _entry(),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: IReaderManager(),
          pinStore: s,
          confirm: (_) async => false,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      var challenged = false;
      final providers = await IReaderExtensionService().installFromRepo(
        _entry(),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: IReaderManager(),
        pinStore: s,
        confirm: (c) async {
          challenged = true;
          expect(c.ecosystem, DexEcosystem.ireader);
          expect(c.identity, 'ireader:$_pkg');
          return true;
        },
        trustInfoFetcher: (_) async => null,
      );
      expect(challenged, isTrue);
      expect(providers.single.sourceId, 'iread:4242');
      final pin = await s.pinFor('ireader:$_pkg');
      expect(pin!.origin, DexTrustOrigin.tofu);
      expect(await s.pinFor('mihon:$_pkg'), isNull);
      expect(await s.pinFor('tsundoku:$_pkg'), isNull);
    });

    test('signer mismatch vs declared signingKey is hard reject', () async {
      final s = store();
      await expectLater(
        IReaderExtensionService().installFromRepo(
          _entry(signingKey: IntegrityField.parse(_signer)),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: IReaderManager(),
          pinStore: s,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => const ApkTrustInfo(
            packageName: _pkg,
            code: 3,
            signers: [_otherSigner],
            permissions: [],
          ),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(File('${tempDir.path}/$_pkg.apk').existsSync(), isFalse);
      expect(await s.pinFor('ireader:$_pkg'), isNull);
      expect(log, isEmpty);
    });

    test('boot: unpinned file quarantined, not verified', () async {
      final dir = Directory('${tempDir.path}/ireader')..createSync();
      await writeApk('${dir.path}/$_pkg.apk');
      final verified = await IReaderExtensionService().verifyInstalled(
        dir,
        pinStore: store(),
        trustInfoFetcher: (_) async => null,
      );
      expect(verified, isEmpty);
      expect(DexQuarantine.entriesFor(DexEcosystem.ireader), isNotEmpty);
    });

    test('acceptQuarantined rejects foreign identity and unreadable',
        () async {
      final s = store();
      for (final identity in ['mihon:$_pkg', 'tsundoku:$_pkg']) {
        final providers = await IReaderExtensionService().acceptQuarantined(
          DexQuarantineEntry(
            identity: identity,
            ecosystem: DexEcosystem.ireader,
            displayName: 'TestNovel',
            filePath: '${tempDir.path}/$_pkg.apk',
            reason: DexTrustReason.legacyUnpinned,
            hash: _signer,
            signers: const [],
            code: 3,
            permissions: const [],
          ),
          pinStore: s,
          manager: IReaderManager(),
        );
        expect(providers, isEmpty, reason: identity);
        expect(await s.pinFor(identity), isNull, reason: identity);
      }
      final providers = await IReaderExtensionService().acceptQuarantined(
        DexQuarantineEntry(
          identity: 'ireader:$_pkg',
          ecosystem: DexEcosystem.ireader,
          displayName: 'TestNovel',
          filePath: '${tempDir.path}/$_pkg.apk',
          reason: DexTrustReason.unreadable,
          hash: '',
          signers: const [],
          code: 3,
          permissions: const [],
        ),
        pinStore: s,
        manager: IReaderManager(),
      );
      expect(providers, isEmpty);
      expect(await s.pinFor('ireader:$_pkg'), isNull);
    });

    test('uninstall isolation three ways', () async {
      final s = store();
      await IReaderExtensionService().installFromRepo(
        _entry(),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: IReaderManager(),
        pinStore: s,
        confirm: (_) async => true,
        trustInfoFetcher: (_) async => null,
      );
      await File('${tempDir.path}/$_pkg.apk.bak').writeAsBytes([1]);
      await File('${tempDir.path}/$_pkg.apk.part').writeAsBytes([1]);
      final shared = DexTrustPinStore.shared();
      for (final eco in ['mihon', 'tsundoku']) {
        await shared.putPin(
          DexTrustPin(
            identity: '$eco:$_pkg',
            hash: _signer,
            signers: const [],
            code: 1,
            origin: DexTrustOrigin.tofu,
            pinnedAtMs: 0,
          ),
        );
      }
      await shared.putPin(
        const DexTrustPin(
          identity: 'ireader:$_pkg',
          hash: _signer,
          signers: [],
          code: 3,
          origin: DexTrustOrigin.tofu,
          pinnedAtMs: 0,
        ),
      );
      await IReaderExtensionService.uninstall(_pkg, ireaderDir: tempDir);
      expect(File('${tempDir.path}/$_pkg.apk').existsSync(), isFalse);
      expect(File('${tempDir.path}/$_pkg.apk.bak').existsSync(), isFalse);
      expect(File('${tempDir.path}/$_pkg.apk.part').existsSync(), isFalse);
      expect(await shared.pinFor('ireader:$_pkg'), isNull);
      expect(await shared.pinFor('mihon:$_pkg'), isNotNull);
      expect(await shared.pinFor('tsundoku:$_pkg'), isNotNull);
      await shared.removePin('mihon:$_pkg');
      await shared.removePin('tsundoku:$_pkg');
    });

    test('native loader sweep: gate before DexClassLoader, manifest keys',
        () {
      final loader = File(
        'android/app/src/main/kotlin/com/hutatsu/app/ireader/'
        'IReaderExtensionLoader.kt',
      ).readAsStringSync();
      expect(loader, contains('"ireader.extension"'));
      expect(loader, contains('tachiyomix.extension.Extension'));
      expect(loader, contains('ireader-dex'));
      expect(loader, contains('setReadOnly()'));
      final gate = loader.indexOf(
        'DexTrustMirror.verify(context, "ireader:\$pkg"',
      );
      final dex = loader.indexOf('DexClassLoader(');
      expect(gate, greaterThanOrEqualTo(0));
      expect(dex, greaterThan(gate));
      final bridge = File(
        'android/app/src/main/kotlin/com/hutatsu/app/ireader/'
        'IReaderBridge.kt',
      ).readAsStringSync();
      expect(bridge, contains('"getText"'));
      expect(bridge, isNot(contains('DexClassLoader(')));
    });
  });

  group('provider', () {
    test('popular/search/detail/chapters map to novel, ascending', () async {
      channelHandler = (call) {
        switch (call.method) {
          case 'getPopular':
          case 'search':
            return jsonEncode([
              {
                'url': '/novel/a',
                'title': 'A',
                'thumbnail_url': 'https://img.example/a.jpg',
                'genre': 'Fantasy',
                'status': 1,
              },
            ]);
          case 'getDetails':
            return jsonEncode({
              'url': '/novel/a',
              'title': 'A',
              'author': 'Writer',
              'status': 1,
              'genre': 'Fantasy',
            });
          case 'getChapters':
            return jsonEncode([
              {
                'url': '/novel/a/2',
                'name': 'Chapter 2',
                'chapter_number': 2,
                'date_upload': 0,
              },
              {
                'url': '/novel/a/1',
                'name': 'Chapter 1',
                'chapter_number': 1,
                'date_upload': 0,
              },
            ]);
          default:
            return null;
        }
      };
      final p = _provider();
      final items = await p.popular();
      expect(items.single.type, ProviderType.novel);
      expect(items.single.sourceId, 'iread:4242');
      expect((await p.search('a', 1)).single.title, 'A');
      final detail = await p.getDetail(WebUrl('/novel/a'));
      expect(detail.type, ProviderType.novel);
      expect(detail.episodes.map((e) => e.number), [1.0, 2.0]);
    });

    test('getText joins Text in order, sanitises incl unquoted attrs',
        () async {
      channelHandler = (call) => jsonEncode([
        {'type': 'text', 'text': '<p onclick="x()">One</p>'},
        {
          'type': 'text',
          'text': '<p style=color:red>Two</p>'
              '<a href=javascript:evil()>l</a><script>alert(1)</script>',
        },
      ]);
      final text = await _provider().getText(ChapterUrl('/c/1'));
      expect(text.html, contains('<p>One</p>'));
      expect(text.html.indexOf('One'), lessThan(text.html.indexOf('Two')));
      expect(text.html, isNot(contains('onclick')));
      expect(text.html, isNot(contains('style=')));
      expect(text.html, isNot(contains('javascript:')));
      expect(text.html, isNot(contains('script')));
    });

    test('getText image/movie/unresolved pages error visibly', () async {
      for (final type in ['image', 'movie', 'page']) {
        channelHandler = (call) => jsonEncode([
          {'type': 'text', 'text': 'hi'},
          {'type': type, 'url': 'https://x.example/p'},
        ]);
        await expectLater(
          _provider().getText(ChapterUrl('/c/1')),
          throwsA(anything),
          reason: type,
        );
      }
    });

    test('getText failure throws, empty list is empty chapter', () async {
      channelHandler = (call) => throw PlatformException(code: 'TEXT');
      await expectLater(
        _provider().getText(ChapterUrl('/c/1')),
        throwsA(anything),
      );
      channelHandler = (call) => '[]';
      expect((await _provider().getText(ChapterUrl('/c/1'))).html, '');
      await expectLater(
        () => _provider().getPages(ChapterUrl('/c/1')),
        throwsA(isA<UnsupportedError>()),
      );
      expect(await _provider().getVideoSources(EpisodeUrl('/c/1')), isEmpty);
    });

    test('chapter cap is exactly 4 MiB and oversize errors', () {
      expect(kIReaderChapterHtmlCap, 4 * 1024 * 1024);
      expect(
        () => sanitizeIReaderChapterHtml('x' * (4 * 1024 * 1024 + 1)),
        throwsA(isA<FormatException>()),
      );
      expect(
        sanitizeIReaderChapterHtml('x' * (4 * 1024 * 1024)).length,
        4 * 1024 * 1024,
      );
    });
  });

  group('NSFW fail-closed', () {
    test('only explicit false is clean', () {
      bool nsfwOf(Map<String, dynamic> e) => IReaderRepo.parseIndex(
        jsonEncode([e]),
        repoBaseUrl: RepoUrl('https://repo.example'),
      ).single.nsfw;
      expect(nsfwOf(_indexEntry(nsfw: false)), isFalse);
      expect(nsfwOf(_indexEntry(nsfw: true)), isTrue);
      expect(nsfwOf(_indexEntry(omitNsfw: true)), isTrue);
      expect(nsfwOf(_indexEntry(nsfw: 0)), isTrue);
      expect(nsfwOf(_indexEntry(nsfw: 'false')), isTrue);
      expect(
        nsfwOf(
          _indexEntry(extra: {'contentWarning': 'MIXED'}),
        ),
        isTrue,
      );
      expect(
        nsfwOf(
          _indexEntry(extra: {'contentWarning': 'UNSPECIFIED'}),
        ),
        isTrue,
      );
      // Unknown or wrong-case warnings are not a safety claim.
      expect(
        nsfwOf(_indexEntry(extra: {'contentWarning': 'EXPLICIT'})),
        isTrue,
      );
      expect(
        nsfwOf(_indexEntry(extra: {'contentWarning': 'mixed'})),
        isTrue,
      );
      expect(nsfwOf(_indexEntry(extra: {'contentWarning': 1})), isTrue);
      // Only an explicit SAFE declaration stays clean.
      expect(
        nsfwOf(_indexEntry(extra: {'contentWarning': 'SAFE'})),
        isFalse,
      );
      expect(
        nsfwOf(
          _indexEntry(extra: {'contentWarning': 'CONTENT_WARNING_SAFE'}),
        ),
        isFalse,
      );
    });
  });

  group('review fix: NSFW union + profile forget', () {
    test('index nsfw:true + manifest false stays NSFW everywhere', () async {
      // Catalogue entry is flagged, manifest (channel mock) says
      // clean: the union must win on provider, search/catalogue
      // list and switcher while the 18+ toggle is off, and survive
      // a fresh listSources (boot) via the recorded index label.
      final mgr = IReaderManager();
      final providers = await install(nsfw: true, manager: mgr);
      expect(providers.single.info.nsfw, isTrue);
      final relisted = await IReaderExtensionService().listSources();
      expect(relisted.single.nsfw, isTrue, reason: 'boot persistence');
      final (:repo, :prefs) = await surfaces(mgr);
      expect(prefs.nsfwSources, isFalse);
      expect(
        repo.loadedSources.any((e) => e.id == 'iread:4242'),
        isFalse,
        reason: 'search/catalogue, toggle off',
      );
      expect(
        categorizedSources().novel.any((r) => r.id == 'iread:4242'),
        isFalse,
        reason: 'switcher, toggle off',
      );
      await prefs.setNsfwSources(true);
      expect(repo.loadedSources.any((e) => e.id == 'iread:4242'), isTrue);
      expect(
        categorizedSources().novel.any((r) => r.id == 'iread:4242'),
        isTrue,
      );
    });

    test('index clean + manifest nsfw:true stays NSFW everywhere', () async {
      channelHandler = (call) {
        if (call.method == 'listSources') {
          return jsonEncode([
            {
              'id': 4242,
              'name': 'TestNovel',
              'lang': 'en',
              'nsfw': true,
              'pkg': _pkg,
              'baseUrl': 'https://novel.example',
              'version': '2.3',
              'versionCode': 3,
            },
          ]);
        }
        return null;
      };
      final mgr = IReaderManager();
      final providers = await install(nsfw: false, manager: mgr);
      expect(providers.single.info.nsfw, isTrue);
      final (:repo, prefs: _) = await surfaces(mgr);
      expect(repo.loadedSources.any((e) => e.id == 'iread:4242'), isFalse);
      expect(
        categorizedSources().novel.any((r) => r.id == 'iread:4242'),
        isFalse,
      );
    });

    test('both labels clean is clean and visible, toggle off', () async {
      final mgr = IReaderManager();
      final providers = await install(nsfw: false, manager: mgr);
      expect(providers.single.info.nsfw, isFalse);
      final (:repo, prefs: _) = await surfaces(mgr);
      expect(repo.loadedSources.any((e) => e.id == 'iread:4242'), isTrue);
      expect(
        categorizedSources().novel.any((r) => r.id == 'iread:4242'),
        isTrue,
      );
    });

    test('absent or malformed signals fail closed', () async {
      // No recorded index label (legacy/quarantine install) with a
      // clean manifest flag: NSFW until an index install records
      // an explicit clean label.
      var listed = await IReaderExtensionService().listSources();
      expect(listed.single.nsfw, isTrue, reason: 'index label absent');
      await install(nsfw: false);
      listed = await IReaderExtensionService().listSources();
      expect(listed.single.nsfw, isFalse, reason: 'both explicit clean');
      // Manifest flag absent or malformed at the Dart boundary.
      for (final manifest in <Map<String, Object?>>[
        {'id': 4242, 'name': 'TestNovel', 'lang': 'en', 'pkg': _pkg},
        {
          'id': 4242,
          'name': 'TestNovel',
          'lang': 'en',
          'pkg': _pkg,
          'nsfw': 'false',
        },
        {
          'id': 4242,
          'name': 'TestNovel',
          'lang': 'en',
          'pkg': _pkg,
          'nsfw': 0,
        },
      ]) {
        channelHandler = (call) =>
            call.method == 'listSources' ? jsonEncode([manifest]) : null;
        listed = await IReaderExtensionService().listSources();
        expect(listed.single.nsfw, isTrue, reason: '$manifest');
      }
      // Malformed stored index label is NSFW too.
      channelHandler = null;
      await Hive.box<dynamic>(
        IReaderExtensionService.nsfwBoxName,
      ).put(_pkg, 'clean');
      listed = await IReaderExtensionService().listSources();
      expect(listed.single.nsfw, isTrue, reason: 'stored label malformed');
    });

    test('forgetProfile clears every namespace incl. IReader', () async {
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      var active = kDefaultProfileId;
      final sources = ProfileSources(activeProfileId: () => active);
      expect(
        ProfileSources.allNamespaces.toSet(),
        hasLength(ProfileSources.allNamespaces.length),
        reason: 'no duplicate namespace',
      );
      expect(
        ProfileSources.allNamespaces,
        containsAll([
          ProfileSources.nsIReader,
          ProfileSources.nsIReaderRepo,
          ProfileSources.nsTsundoku,
          ProfileSources.nsMihon,
          ProfileSources.nsAni,
        ]),
      );
      await sources.setUsesPrimary(ProfileId('p2'), false);
      active = ProfileId('p2');
      for (final ns in ProfileSources.allNamespaces) {
        await sources.addOwner(ns, 'key-$ns', alreadyOnDevice: false);
      }
      await sources.addOwner(
        ProfileSources.nsIReader,
        _pkg,
        alreadyOnDevice: false,
      );
      await sources.addOwner(
        ProfileSources.nsIReaderRepo,
        'https://repo.example',
        alreadyOnDevice: false,
      );
      await sources.setOff(ProfileSources.nsIReader, _pkg, true);
      // Backup carries IReader exactly once, never Stremio.
      final exported = sources.exportLists();
      final exportedOwners = exported['owners'] as Map;
      expect(exportedOwners.keys, contains(ProfileSources.nsIReader));
      expect(exportedOwners.keys, contains(ProfileSources.nsIReaderRepo));
      expect(exportedOwners.keys, isNot(contains(ProfileSources.nsStremio)));

      await sources.forgetProfile(ProfileId('p2'));
      for (final ns in ProfileSources.allNamespaces) {
        expect(
          sources.recordedOwners(ns, 'key-$ns'),
          isEmpty,
          reason: 'namespace $ns',
        );
      }
      expect(sources.recordedOwners(ProfileSources.nsIReader, _pkg), isEmpty);
      expect(
        sources.recordedOwners(
          ProfileSources.nsIReaderRepo,
          'https://repo.example',
        ),
        isEmpty,
      );
      expect(sources.isOff(ProfileSources.nsIReader, _pkg), isFalse);
      expect(jsonEncode(sources.exportLists()), isNot(contains('p2')));
      // Sole owner forgotten: the default profile can now release
      // the extension through the last-owner path (Tsundoku pola),
      // instead of it staying orphaned under the deleted profile.
      active = kDefaultProfileId;
      final mgr = IReaderManager(profiles: sources);
      expect(await mgr.releaseExtension(_pkg), isTrue);
    });
  });

  group('suggestion, anti-duplicate, health', () {
    test('one IReader suggestion, mixed, novel, total 88', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.ireader);
      expect(repos, hasLength(1));
      expect(repos.single.name, 'IReader');
      expect(repos.single.kind, SuggestedRepoKind.novel);
      expect(repos.single.nsfw, SuggestedRepoNsfw.mixed);
      expect(repos.single.url, contains('IReaderorg/IReader-extensions'));
      expect(kSuggestedRepos, hasLength(88)); // +1 wasu, +3 Shosetsu, +1 Kotatsu ronde 57, +4 Hayase ronde 58, +1 Echo ronde 59
    });

    test('anti-duplicate: index.min.json spelling equals base', () {
      const baseUrl =
          'https://raw.githubusercontent.com/IReaderorg/'
          'IReader-extensions/refs/heads/repov2';
      final base = suggestedRepoUrlKey(
        SuggestedRepoFormat.ireader,
        baseUrl,
      );
      for (final variant in [
        '$baseUrl/',
        '$baseUrl/index.min.json',
        'https://cdn.jsdelivr.net/gh/IReaderorg/IReader-extensions@repov2/index.min.json',
      ]) {
        expect(
          suggestedRepoUrlKey(SuggestedRepoFormat.ireader, variant),
          base,
          reason: variant,
        );
      }
    });

    test('health: index only, shape proven, all-nsfw broken, 429 limited',
        () async {
      final repo = suggestedReposFor(SuggestedRepoFormat.ireader).single;
      SuggestedRepoHealthChecker checkerWith(
        ({int status, String body}) Function(Uri) handler,
        _FakeAdapter adapter,
      ) => SuggestedRepoHealthChecker(
        dio: Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );

      var adapter = _FakeAdapter(
        (url) => (
          status: 200,
          body: jsonEncode([_indexEntry()]),
        ),
      );
      expect(
        await checkerWith((_) => (status: 200, body: ''), adapter)
            .check(repo),
        SuggestedRepoHealth.healthy,
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, endsWith('index.min.json'));

      adapter = _FakeAdapter(
        (url) => (
          status: 200,
          body: jsonEncode([_indexEntry(nsfw: true)]),
        ),
      );
      expect(
        await checkerWith((_) => (status: 200, body: ''), adapter)
            .check(repo),
        SuggestedRepoHealth.broken,
      );

      adapter = _FakeAdapter(
        (url) => (
          status: 200,
          body: jsonEncode([
            _indexEntry(pkg: 'eu.kanade.tachiyomi.extension.en.manga'),
          ]),
        ),
      );
      expect(
        await checkerWith((_) => (status: 200, body: ''), adapter)
            .check(repo),
        SuggestedRepoHealth.broken,
      );

      adapter = _FakeAdapter((url) => (status: 429, body: ''));
      expect(
        await checkerWith((_) => (status: 429, body: ''), adapter)
            .check(repo),
        SuggestedRepoHealth.rateLimited,
      );
    });
  });

  group('sweep prefix + search tab', () {
    test('iread: novel only, ecosystem + tab present', () {
      expect(
        sourceIdMatchesContentMode(SourceId('iread:4242'), ContentMode.novel),
        isTrue,
      );
      expect(
        sourceIdMatchesContentMode(SourceId('iread:4242'), ContentMode.manga),
        isFalse,
      );
      expect(
        sourceIdMatchesContentMode(SourceId('iread:4242'), ContentMode.anime),
        isFalse,
      );
      expect(ecosystemOf(SourceId('iread:4242')), SearchEcosystem.ireader);
      expect(
        ecosystemTabsFor([SourceId('iread:4242')]),
        contains(SearchEcosystem.ireader),
      );
      // R53 LOW-1 fixed in the same sweep.
      expect(
        ecosystemTabsFor([SourceId('tsun:4242')]),
        contains(SearchEcosystem.tsundoku),
      );
      expect(sourceTypeOf(EntityId('iread:4242')), ProviderType.novel);
    });

    test('manager isolation, observability label, log report, profile', () {
      final m = IReaderManager();
      m.register(_provider());
      expect(m.get(SourceId('iread:4242')), isNotNull);
      expect(m.get(SourceId('tsun:4242')), isNull);
      expect(m.get(SourceId('mihon:4242')), isNull);
      expect(IReaderManager.idFor(SourceNumericId(4242)), 'iread:4242');
      expect(Observability.ecosystemTagFor(SourceId('iread:4242')), 'IReader');
      expect(
        LogReportService.sourcesSummary([EntityId('iread:1')]),
        contains('iread:1'),
      );
      expect(ProfileSources.nsIReader, 'ireader');
      expect(ProfileSources.nsIReaderRepo, 'ireaderrepo');
    });
  });

  group('backup without pin', () {
    test('export carries repo+pkg, never pins', () async {
      await Hive.openBox<String>('ireader_repos');
      await Hive.box<String>('ireader_repos').add('https://repo.example');
      await Hive.box<dynamic>(
        IReaderExtensionService.installedBoxName,
      ).put(_pkg, '/path/$_pkg.apk');
      final backup = SourcesBackup(_StubRepos(), _StubRegistry(), null);
      final data = backup.build();
      expect(data['ireaderRepoUrls'], ['https://repo.example']);
      expect(data['ireaderPkgs'], [_pkg]);
      final encoded = jsonEncode(data);
      expect(encoded, isNot(contains('dex_trust_pins')));
      expect(encoded, isNot(contains('ireader:$_pkg')));
      expect(encoded, isNot(contains(_signer)));
    });

    test('restore without confirm: TOFU entry recorded as failure',
        () async {
      // The download succeeds (seam), so the ONLY thing that can
      // record the failure is the DEX gate refusing TOFU without a
      // confirm callback. Giving restore a confirm accept-all
      // must turn this red: the install would succeed instead.
      var downloads = 0;
      final s = store();
      final backup = SourcesBackup(
        _StubRepos(),
        _StubRegistry(),
        null,
        ireader: IReaderExtensionService(
          downloader: (url, path) async {
            downloads++;
            await writeApk(path);
          },
          apkDirectory: tempDir,
          pinStore: s,
          trustInfoFetcher: (_) async => null,
        ),
        fetchIReaderIndex: (url) async => [_entry()],
      );
      final failures = await backup.merge({
        'ireaderRepoUrls': ['https://repo.example'],
        'ireaderPkgs': [_pkg],
      });
      expect(downloads, 1, reason: 'reached the gate, not a network fail');
      expect(
        failures.any((f) => f.contains('IReader extension')),
        isTrue,
      );
      expect(await s.pinFor('ireader:$_pkg'), isNull);
      expect(
        Hive.box<dynamic>(
          IReaderExtensionService.installedBoxName,
        ).containsKey(_pkg),
        isFalse,
      );
      expect(File('${tempDir.path}/$_pkg.apk').existsSync(), isFalse);
    });
  });
}

class _StubRepos implements ProviderReposRegistry {
  @override
  List<ProviderRepo> getAll() => const [];
  @override
  List<ProviderRepo> getAllRaw() => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubRegistry implements ProviderRegistry {
  @override
  List<ProviderRegistryEntry> getAllInstalled() => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
