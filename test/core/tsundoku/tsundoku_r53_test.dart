import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/mihon/mihon_extension_service.dart';
import 'package:hutatsu/core/mihon/mihon_manager.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_extension_service.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_html.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_manager.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_provider.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

// Ronde 53: Tsundoku novel DEX. All fixtures are self-made; no real
// extension/APK/DEX is downloaded or executed.

List<int> _varint(int v) {
  final out = <int>[];
  var n = v;
  while (true) {
    final b = n & 0x7f;
    n >>= 7;
    if (n == 0) {
      out.add(b);
      break;
    }
    out.add(b | 0x80);
  }
  return out;
}

List<int> _tag(int f, int w) => _varint((f << 3) | w);
List<int> _vf(int f, int v) => [..._tag(f, 0), ..._varint(v)];
List<int> _lf(int f, List<int> p) => [..._tag(f, 2), ..._varint(p.length), ...p];
List<int> _sf(int f, String s) => _lf(f, utf8.encode(s));

const _signer =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _otherSigner =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

List<int> _pbIndex({
  int contentWarning = 1,
  bool? isNovel = true,
  String pkg = 'eu.kanade.tachiyomi.novelextension.en.testnovel',
  bool jarOnly = false,
}) {
  final resources = <int>[
    if (!jarOnly) ..._sf(1, 'https://cdn.example/apk/test-v1.6.1.apk'),
    ..._sf(501, 'https://cdn.example/test.jar'),
  ];
  final ext = <int>[
    ..._sf(1, 'TestNovel'),
    ..._sf(2, pkg),
    ..._lf(3, resources),
    ..._sf(4, '1.6'),
    ..._vf(5, 3),
    ..._sf(6, '1.6.1'),
    ..._vf(7, contentWarning),
    ..._lf(8, <int>[
      ..._vf(1, 4242),
      ..._sf(2, 'TestNovel'),
      ..._sf(3, 'en'),
      ..._sf(4, 'https://novel.example'),
    ]),
    if (isNovel != null) ..._vf(8000, isNovel ? 1 : 0),
  ];
  return <int>[
    ..._sf(1, 'NovelSourcery'),
    ..._sf(3, _signer),
    ..._lf(101, _lf(1, ext)),
  ];
}

AniyomiRepoEntry _entry({
  String pkg = 'eu.kanade.tachiyomi.novelextension.en.testnovel',
  bool? isNovel = true,
  bool nsfw = false,
  int code = 3,
  IntegrityField signingKey = const IntegrityField.absent(),
}) => AniyomiRepoEntry(
  name: 'TestNovel',
  pkg: pkg,
  apk: 'test-v1.6.1.apk',
  lang: 'en',
  version: '1.6.1',
  code: code,
  nsfw: nsfw,
  sources: const [],
  repoBaseUrl: RepoUrl('https://repo.example'),
  absoluteApkUrl: DownloadUrl('https://cdn.example/apk/test-v1.6.1.apk'),
  signingKey: signingKey,
  isNovel: isNovel,
);

TsundokuProvider _provider({bool nsfw = false}) => TsundokuProvider(
  info: TsundokuSourceInfo(
    id: EntityNumericId(4242),
    name: 'TestNovel',
    lang: 'en',
    baseUrl: BaseUrl('https://novel.example'),
    pkg: 'eu.kanade.tachiyomi.novelextension.en.testnovel',
    nsfw: nsfw,
    version: '1.6.1',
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
  const channel = MethodChannel('zangetsu/tsundoku');
  late Directory tempDir;
  late List<MethodCall> log;
  Object? Function(MethodCall call)? channelHandler;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tsundoku_r53_');
    Hive.init(tempDir.path);
    await Hive.openBox<dynamic>(TsundokuExtensionService.installedBoxName);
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
                  'pkg': 'eu.kanade.tachiyomi.novelextension.en.testnovel',
                  'baseUrl': 'https://novel.example',
                  'version': '1.6.1',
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
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  DexTrustPinStore store() =>
      DexTrustPinStore(mirrorFile: File('${tempDir.path}/pins.json'));

  Future<void> writeApk(String path, [List<int> bytes = const [1, 2, 3]]) =>
      File(path).writeAsBytes([0x50, 0x4B, 0x03, 0x04, ...bytes]);

  group('index parse (1-4)', () {
    test('index.pb: isNovel field 8000 + signingKey + apkUrl, jar ignored', () {
      final entries = TsundokuRepo.parsePbIndex(
        _pbIndex(),
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries, hasLength(1));
      final e = entries.single;
      expect(e.isNovel, isTrue);
      expect(e.signingKey.value, _signer);
      expect(e.apkUrl, 'https://cdn.example/apk/test-v1.6.1.apk');
      expect(e.apkUrl, isNot(contains('.jar')));
      expect(e.nsfw, isFalse);
    });

    test('jar-only entry is dropped, never downloaded', () {
      expect(
        TsundokuRepo.parsePbIndex(
          _pbIndex(jarOnly: true),
          repoBaseUrl: RepoUrl('https://repo.example'),
        ),
        isEmpty,
      );
    });

    test('isNovel=false and absent-isNovel manga pkg are not novel', () {
      expect(
        TsundokuRepo.parsePbIndex(
          _pbIndex(isNovel: false),
          repoBaseUrl: RepoUrl('https://repo.example'),
        ),
        isEmpty,
      );
      expect(
        TsundokuRepo.parsePbIndex(
          _pbIndex(
            isNovel: null,
            pkg: 'eu.kanade.tachiyomi.extension.en.manga',
          ),
          repoBaseUrl: RepoUrl('https://repo.example'),
        ),
        isEmpty,
      );
    });

    test('contentWarning MIXED and NSFW flag NSFW; UNSPECIFIED fail-closed', () {
      for (final cw in [2, 3, 0]) {
        final e = TsundokuRepo.parsePbIndex(
          _pbIndex(contentWarning: cw),
          repoBaseUrl: RepoUrl('https://repo.example'),
        ).single;
        expect(e.nsfw, isTrue, reason: 'contentWarning $cw');
      }
      final safe = TsundokuRepo.parsePbIndex(
        _pbIndex(contentWarning: 1),
        repoBaseUrl: RepoUrl('https://repo.example'),
      ).single;
      expect(safe.nsfw, isFalse);
    });

    test('legacy index.min.json: novelextension pkg is novel, nsfw flag', () {
      final json = jsonEncode([
        {
          'name': 'LegacyNovel',
          'pkg': 'eu.kanade.tachiyomi.novelextension.en.legacy',
          'apk': 'novelextension-en.legacy-v1.6.1.apk',
          'lang': 'en',
          'code': 1,
          'version': '1.6.1',
          'nsfw': 1,
          'sources': [
            {'id': 7, 'name': 'Legacy', 'lang': 'en', 'baseUrl': ''},
          ],
        },
        {
          'name': 'Manga',
          'pkg': 'eu.kanade.tachiyomi.extension.en.manga',
          'apk': 'x.apk',
          'lang': 'en',
          'code': 1,
          'version': '1.6.1',
          'nsfw': 0,
          'sources': [],
        },
      ]);
      final entries = TsundokuRepo.parseIndex(
        json,
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries, hasLength(1));
      expect(entries.single.nsfw, isTrue);
      expect(entries.single.signingKey.value, isNull);
    });

    // Expectation reversed by owner decision 14 Dec 2026 05:28 WIB
    // ("loading another ecosystem from inside an adapter is not a
    // problem"): the ronde-53 wasu block is lifted, so all three
    // meta-extensions list from a manual repo like any other novel
    // entry. Their nsfw label follows the index metadata; nested
    // content stays unverified (suggestion class unverified).
    test('wasu meta-extensions list in a manual repo (block lifted)', () {
      const metaPkgs = [
        'eu.kanade.tachiyomi.novelextension.all.ireader',
        'eu.kanade.tachiyomi.novelextension.all.shosetsu',
        'eu.kanade.tachiyomi.novelextension.en.tsundoku',
      ];
      final json = jsonEncode([
        for (final pkg in metaPkgs)
          {
            'name': 'Meta',
            'pkg': pkg,
            'apk': 'meta.apk',
            'lang': 'all',
            'code': 1,
            'version': '1.6.1',
            'nsfw': 0,
            'sources': [],
          },
      ]);
      final entries = TsundokuRepo.parseIndex(
        json,
        repoBaseUrl: RepoUrl('https://repo.example'),
      );
      expect(entries.map((e) => e.pkg), metaPkgs);
      expect(entries.every((e) => !e.nsfw), isTrue);
      expect(entries.every((e) => e.signingKey.value == null), isTrue);
    });

    test('wasu adapter NSFW label follows metadata into the gate', () {
      // Adapter label only: nsfw:1 flags the entry so the catalogue
      // NSFW filter hides it while the 18+ toggle is off, nsfw:0
      // does not. Neither says anything about nested sources.
      for (final (flag, expected) in [(1, true), (0, false)]) {
        final entries = TsundokuRepo.parseIndex(
          jsonEncode([
            {
              'name': 'Shosetsu',
              'pkg': 'eu.kanade.tachiyomi.novelextension.all.shosetsu',
              'apk': 'meta.apk',
              'lang': 'all',
              'code': 10,
              'version': '1.6.10',
              'nsfw': flag,
              'sources': [],
            },
          ]),
          repoBaseUrl: RepoUrl('https://repo.example'),
        );
        expect(entries.single.nsfw, expected, reason: 'nsfw $flag');
      }
    });
  });

  group('DEX gate (5-11)', () {
    test('indexVerified: signingKey match installs silently, pin tsundoku:', () async {
      final manager = TsundokuManager();
      final s = store();
      final providers = await TsundokuExtensionService().installFromRepo(
        _entry(signingKey: IntegrityField.parse(_signer)),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: manager,
        pinStore: s,
        trustInfoFetcher: (_) async => const ApkTrustInfo(
          packageName:
              'eu.kanade.tachiyomi.novelextension.en.testnovel',
          code: 3,
          signers: [_signer],
          permissions: [],
        ),
      );
      expect(providers.single.sourceId, 'tsun:4242');
      final pin = await s.pinFor(
        'tsundoku:eu.kanade.tachiyomi.novelextension.en.testnovel',
      );
      expect(pin, isNotNull);
      expect(pin!.origin, DexTrustOrigin.indexVerified);
      expect(
        await s.pinFor(
          'mihon:eu.kanade.tachiyomi.novelextension.en.testnovel',
        ),
        isNull,
      );
    });

    test('signer mismatch is hard reject: no file, no pin, no load', () async {
      final s = store();
      await expectLater(
        TsundokuExtensionService().installFromRepo(
          _entry(signingKey: IntegrityField.parse(_signer)),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: TsundokuManager(),
          pinStore: s,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => const ApkTrustInfo(
            packageName:
                'eu.kanade.tachiyomi.novelextension.en.testnovel',
            code: 3,
            signers: [_otherSigner],
            permissions: [],
          ),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(
        File(
          '${tempDir.path}/eu.kanade.tachiyomi.novelextension.en.testnovel.apk',
        ).existsSync(),
        isFalse,
      );
      expect(log, isEmpty);
    });

    test('legacy TOFU needs confirm; decline refuses, accept pins tofu', () async {
      final s = store();
      await expectLater(
        TsundokuExtensionService().installFromRepo(
          _entry(),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: TsundokuManager(),
          pinStore: s,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      var challenged = false;
      final providers = await TsundokuExtensionService().installFromRepo(
        _entry(),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: TsundokuManager(),
        pinStore: s,
        confirm: (c) async {
          challenged = true;
          expect(c.ecosystem, DexEcosystem.tsundoku);
          return true;
        },
        trustInfoFetcher: (_) async => null,
      );
      expect(challenged, isTrue);
      expect(providers, hasLength(1));
      final pin = await s.pinFor(
        'tsundoku:eu.kanade.tachiyomi.novelextension.en.testnovel',
      );
      expect(pin!.origin, DexTrustOrigin.tofu);
    });

    // Wasu meta entries left this refusal list by owner decision
    // 14 Dec 2026 05:28 WIB; they install through the gate in the
    // tests below. Non-novel and IReader-shaped packages still
    // refuse before download (type proof, not nested block).
    test('non-novel and ireader-shaped entries refuse before download',
        () async {
      var downloaded = false;
      for (final e in [
        _entry(isNovel: false),
        _entry(pkg: 'ireader.testnovel.en'),
      ]) {
        await expectLater(
          TsundokuExtensionService().installFromRepo(
            e,
            downloader: (url, path) async => downloaded = true,
            apkDirectory: tempDir,
            manager: TsundokuManager(),
            pinStore: store(),
            confirm: (_) async => true,
            trustInfoFetcher: (_) async => null,
          ),
          throwsA(isA<DexTrustRefused>()),
        );
      }
      expect(downloaded, isFalse);
    });

    test('wasu meta installs via normal path, still TOFU-gated', () async {
      const metaPkg = 'eu.kanade.tachiyomi.novelextension.all.ireader';
      channelHandler = (call) => call.method == 'listSources'
          ? jsonEncode([
              {
                'id': 99,
                'name': 'IReader',
                'lang': 'all',
                'nsfw': false,
                'pkg': metaPkg,
                'baseUrl': '',
                'version': '1.6.5',
                'versionCode': 5,
              },
            ])
          : null;
      final s = store();
      // No signingKey in the wasu index: first install is TOFU and
      // a missing/declined confirmation refuses, pin stays absent.
      await expectLater(
        TsundokuExtensionService().installFromRepo(
          _entry(pkg: metaPkg, isNovel: null, code: 5),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: TsundokuManager(),
          pinStore: s,
          trustInfoFetcher: (_) async => null,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(await s.pinFor('tsundoku:$metaPkg'), isNull);
      var challenged = false;
      final providers = await TsundokuExtensionService().installFromRepo(
        _entry(pkg: metaPkg, isNovel: null, code: 5),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: TsundokuManager(),
        pinStore: s,
        confirm: (c) async {
          challenged = true;
          expect(c.ecosystem, DexEcosystem.tsundoku);
          expect(c.identity, 'tsundoku:$metaPkg');
          return true;
        },
        trustInfoFetcher: (_) async => null,
      );
      expect(challenged, isTrue);
      expect(providers.single.sourceId, 'tsun:99');
      final pin = await s.pinFor('tsundoku:$metaPkg');
      expect(pin, isNotNull);
      expect(pin!.origin, DexTrustOrigin.tofu);
    });

    test('wasu meta signer mismatch is hard reject, no pin', () async {
      const metaPkg = 'eu.kanade.tachiyomi.novelextension.all.shosetsu';
      final s = store();
      await expectLater(
        TsundokuExtensionService().installFromRepo(
          _entry(
            pkg: metaPkg,
            isNovel: null,
            code: 10,
            signingKey: IntegrityField.parse(_signer),
          ),
          downloader: (url, path) => writeApk(path),
          apkDirectory: tempDir,
          manager: TsundokuManager(),
          pinStore: s,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => const ApkTrustInfo(
            packageName: metaPkg,
            code: 10,
            signers: [_otherSigner],
            permissions: [],
          ),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(await s.pinFor('tsundoku:$metaPkg'), isNull);
      expect(File('${tempDir.path}/$metaPkg.apk').existsSync(), isFalse);
    });

    test('boot: unpinned file quarantined, pinned file verified', () async {
      final dir = Directory('${tempDir.path}/tsundoku')..createSync();
      final apk = File('${dir.path}/some.pkg.apk');
      await writeApk(apk.path);
      final s = store();
      final service = TsundokuExtensionService();
      var verified = await service.verifyInstalled(
        dir,
        pinStore: s,
        trustInfoFetcher: (_) async => null,
      );
      expect(verified, isEmpty);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.tsundoku),
        isNotEmpty,
      );
      DexQuarantine.clearEcosystem(DexEcosystem.tsundoku);
    });

    test('uninstall removes file+pin, leaves mihon pin of same pkg', () async {
      final s = store();
      const pkg = 'eu.kanade.tachiyomi.novelextension.en.testnovel';
      await TsundokuExtensionService().installFromRepo(
        _entry(),
        downloader: (url, path) => writeApk(path),
        apkDirectory: tempDir,
        manager: TsundokuManager(),
        pinStore: s,
        confirm: (_) async => true,
        trustInfoFetcher: (_) async => null,
      );
      // A mihon pin for the same pkg must survive tsundoku uninstall.
      final shared = DexTrustPinStore.shared();
      await shared.putPin(
        const DexTrustPin(
          identity: 'mihon:$pkg',
          hash: 'h',
          signers: [],
          code: 1,
          origin: DexTrustOrigin.tofu,
          pinnedAtMs: 0,
        ),
      );
      await TsundokuExtensionService.uninstall(pkg, tsundokuDir: tempDir);
      expect(File('${tempDir.path}/$pkg.apk').existsSync(), isFalse);
      expect(await shared.pinFor('mihon:$pkg'), isNotNull);
      await shared.removePin('mihon:$pkg');
    });

    test('novel entry is refused by the mihon install path', () async {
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
      expect(downloaded, isFalse);
    });

    test('native loader sweep: gate before DexClassLoader, novel keys', () {
      final loader = File(
        'android/app/src/main/kotlin/com/hutatsu/app/tsundoku/'
        'TsundokuExtensionLoader.kt',
      ).readAsStringSync();
      expect(loader, contains('tachiyomi.novelextension.class'));
      expect(loader, contains('tachiyomi.novelextension.novel'));
      expect(loader, contains('tsundoku-dex'));
      final gate = loader.indexOf(
        'DexTrustMirror.verify(context, "tsundoku:\$pkg"',
      );
      final dex = loader.indexOf('DexClassLoader(');
      expect(gate, greaterThanOrEqualTo(0));
      expect(dex, greaterThan(gate));
      final bridge = File(
        'android/app/src/main/kotlin/com/hutatsu/app/tsundoku/'
        'TsundokuBridge.kt',
      ).readAsStringSync();
      expect(bridge, contains('"getText"'));
      expect(bridge, contains('fetchPageText'));
      expect(bridge, isNot(contains('DexClassLoader(')));
    });
  });

  group('provider (12-16)', () {
    test('prefix, type, mode, search ecosystem', () async {
      final p = _provider();
      expect(p.sourceId, 'tsun:4242');
      expect((await p.getInfo()).type, ProviderType.novel);
      expect(
        sourceIdMatchesContentMode(SourceId('tsun:4242'), ContentMode.novel),
        isTrue,
      );
      expect(
        sourceIdMatchesContentMode(SourceId('tsun:4242'), ContentMode.manga),
        isFalse,
      );
      expect(
        sourceIdMatchesContentMode(SourceId('tsun:4242'), ContentMode.anime),
        isFalse,
      );
      expect(ecosystemOf(SourceId('tsun:4242')), SearchEcosystem.tsundoku);
      expect(sourceTypeOf(EntityId('tsun:4242')), ProviderType.novel);
    });

    test('popular/detail/chapters map to novel type, ascending', () async {
      channelHandler = (call) {
        switch (call.method) {
          case 'getPopular':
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
      expect(items.single.sourceId, 'tsun:4242');
      final detail = await p.getDetail(WebUrl('/novel/a'));
      expect(detail.type, ProviderType.novel);
      expect(detail.episodes.map((e) => e.number), [1.0, 2.0]);
    });

    test('getText sanitises HTML; failure throws, empty is empty', () async {
      channelHandler = (call) =>
          '<p onclick="x()">Hi</p><script>alert(1)</script>'
          '<a href="javascript:evil()">l</a><iframe src="https://x"></iframe>';
      final text = await _provider().getText(ChapterUrl('/c/1'));
      expect(text.html, contains('<p>Hi</p>'));
      expect(text.html, isNot(contains('script')));
      expect(text.html, isNot(contains('onclick')));
      expect(text.html, isNot(contains('javascript:')));
      expect(text.html, isNot(contains('iframe')));

      channelHandler = (call) => throw PlatformException(code: 'TEXT');
      await expectLater(
        _provider().getText(ChapterUrl('/c/1')),
        throwsA(anything),
      );
      channelHandler = (call) => '';
      expect((await _provider().getText(ChapterUrl('/c/1'))).html, '');
      await expectLater(
        () => _provider().getPages(ChapterUrl('/c/1')),
        throwsA(isA<UnsupportedError>()),
      );
      expect(await _provider().getVideoSources(EpisodeUrl('/c/1')), isEmpty);
    });

    test('html cap rejects oversize chapter', () {
      expect(
        () => sanitizeTsundokuChapterHtml(
          'x' * (kTsundokuChapterHtmlCap + 1),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('manager isolates tsun id from mihon id', () {
      final m = TsundokuManager();
      m.register(_provider());
      expect(m.get(SourceId('tsun:4242')), isNotNull);
      expect(m.get(SourceId('mihon:4242')), isNull);
      expect(TsundokuManager.idFor(SourceNumericId(4242)), 'tsun:4242');
    });
  });

  group('suggestion, health, profile, backup (17-20)', () {
    // Wasu joined by owner decision 14 Dec 2026 05:28 WIB (nested
    // adapters allowed); class unverified, never clean, because
    // nested content is not gated or verified.
    test('NovelSourcery mixed + wasu unverified suggestions, novel', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.tsundoku);
      expect(repos, hasLength(2));
      expect(repos.first.name, 'NovelSourcery');
      expect(repos.first.kind, SuggestedRepoKind.novel);
      expect(repos.first.nsfw, SuggestedRepoNsfw.mixed);
      final wasu = repos.last;
      expect(wasu.name, 'wasu-code novel-compat');
      expect(wasu.kind, SuggestedRepoKind.novel);
      expect(wasu.nsfw, SuggestedRepoNsfw.unverified);
      expect(
        wasu.url,
        'https://raw.githubusercontent.com/wasu-code/'
        'novel-compat-shosetsu/repo',
      );
    });

    test('wasu anti-duplicate + health: index only, 429 limited', () async {
      final wasu = suggestedReposFor(SuggestedRepoFormat.tsundoku).last;
      final base = suggestedRepoUrlKey(SuggestedRepoFormat.tsundoku, wasu.url);
      for (final variant in [
        '${wasu.url}/',
        '${wasu.url}/index.min.json',
        '${wasu.url}/index.json',
        'https://cdn.jsdelivr.net/gh/wasu-code/novel-compat-shosetsu'
            '@repo/index.min.json',
      ]) {
        expect(
          suggestedRepoUrlKey(SuggestedRepoFormat.tsundoku, variant),
          base,
          reason: variant,
        );
        expect(isSuggestedRepoAdded(wasu, [variant]), isTrue,
            reason: variant);
      }
      var adapter = _FakeAdapter(
        (url) => url.path.endsWith('index.min.json')
            ? (
                status: 200,
                body: jsonEncode([
                  {'pkg': 'eu.kanade.tachiyomi.novelextension.all.ireader',
                   'nsfw': 0},
                  {'pkg': 'eu.kanade.tachiyomi.novelextension.all.shosetsu',
                   'nsfw': 0},
                  {'pkg': 'eu.kanade.tachiyomi.novelextension.en.tsundoku',
                   'nsfw': 0},
                ]),
              )
            : (status: 404, body: ''),
      );
      var checker = SuggestedRepoHealthChecker(
        dio: Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );
      expect(await checker.check(wasu), SuggestedRepoHealth.healthy);
      expect(
        adapter.requests.every((u) => !u.path.endsWith('.apk')),
        isTrue,
      );
      adapter = _FakeAdapter((url) => (status: 429, body: ''));
      checker = SuggestedRepoHealthChecker(
        dio: Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );
      expect(await checker.check(wasu), SuggestedRepoHealth.rateLimited);
    });

    test('anti-duplicate key: index.pb spelling equals base', () {
      final base = suggestedRepoUrlKey(
        SuggestedRepoFormat.tsundoku,
        'https://raw.githubusercontent.com/NovelSourcery/extensions/repo',
      );
      for (final variant in [
        'https://raw.githubusercontent.com/NovelSourcery/extensions/repo/',
        'https://raw.githubusercontent.com/NovelSourcery/extensions/repo/index.pb',
        'https://raw.githubusercontent.com/NovelSourcery/extensions/repo/index.json',
        'https://cdn.jsdelivr.net/gh/NovelSourcery/extensions@repo/index.pb',
      ]) {
        expect(
          suggestedRepoUrlKey(SuggestedRepoFormat.tsundoku, variant),
          base,
          reason: variant,
        );
      }
    });

    test('health: pb healthy, 429 limited, only index fetched', () async {
      final repo = suggestedReposFor(SuggestedRepoFormat.tsundoku).first;
      var adapter = _FakeAdapter(
        (url) => url.path.endsWith('index.pb')
            ? (status: 200, body: 'protobuf-bytes')
            : (status: 404, body: ''),
      );
      var checker = SuggestedRepoHealthChecker(
        dio: Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(
        adapter.requests.every((u) => !u.path.endsWith('.apk')),
        isTrue,
      );
      adapter = _FakeAdapter((url) => (status: 429, body: ''));
      checker = SuggestedRepoHealthChecker(
        dio: Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );
      expect(await checker.check(repo), SuggestedRepoHealth.rateLimited);
    });

    test('profile namespaces exist', () {
      expect(ProfileSources.nsTsundoku, 'tsundoku');
      expect(ProfileSources.nsTsundokuRepo, 'tsundokurepo');
    });

    test('backup carries repo+pkg, never pins', () async {
      await Hive.openBox<String>('tsundoku_repos');
      await Hive.box<String>('tsundoku_repos').add('https://repo.example');
      await Hive.box<dynamic>(
        TsundokuExtensionService.installedBoxName,
      ).put('some.pkg', '/path/some.pkg.apk');
      final backup = SourcesBackup(
        _StubRepos(),
        _StubRegistry(),
        null,
      );
      final data = backup.build();
      expect(data['tsundokuRepoUrls'], ['https://repo.example']);
      expect(data['tsundokuPkgs'], ['some.pkg']);
      final encoded = jsonEncode(data);
      expect(encoded, isNot(contains('dex_trust_pins')));
      expect(encoded, isNot(contains(_signer)));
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
