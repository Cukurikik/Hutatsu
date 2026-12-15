import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/dexgate/dex_install.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_extension_service.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_manager.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_mapping.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_provider.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_repo.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_repo_url.dart';
import 'package:hutatsu/core/logging/log_report_service.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

// Ronde 57: Kotatsu classic plugin JAR. Every fixture is
// self-made; no real plugin JAR is downloaded or executed.

const _pkg = 'org.example.kotatsu.parsers';
const _repo = 'https://raw.githubusercontent.com/skepsun/k-parsers-r/repo';

Map<String, dynamic> _src(
  String key, {
  String type = 'MANGA',
  String lang = 'en',
  String? name,
}) => {
  'runtimeKey': key,
  'name': name ?? key,
  'lang': lang,
  'contentType': type,
};

Map<String, dynamic> _indexEntry({
  String pkg = _pkg,
  String apk = 'plugin.jar',
  int code = 10,
  String version = '1.0.10',
  Object? nsfw = 1,
  Object? sha,
  bool omitSha = false,
  List<Map<String, dynamic>>? sources,
}) => {
  'name': 'Example Parsers',
  'pkg': pkg,
  'version': version,
  'code': code,
  'apk': apk,
  'lang': 'all',
  'nsfw': nsfw,
  if (!omitSha) 'sha256': sha,
  'sources':
      sources ??
      [
        _src('CLEAN_EN'),
        _src('ADULT_EN', type: 'HENTAI_MANGA'),
        _src('NOVEL_EN', type: 'NOVEL'),
      ],
};

KotatsuRepoEntry _entry({
  int code = 10,
  String version = '1.0.10',
  IntegrityField sha = const IntegrityField.absent(),
  String repo = _repo,
  List<KotatsuIndexSource>? sources,
}) => KotatsuRepoEntry(
  name: 'Example Parsers',
  pkg: _pkg,
  version: version,
  code: code,
  lang: 'all',
  nsfw: true,
  jarUrl: '$repo/apk/plugin.jar',
  sha256: sha,
  sources:
      sources ??
      const [
        KotatsuIndexSource(
          runtimeKey: 'CLEAN_EN',
          name: 'Clean',
          lang: 'en',
          contentType: 'MANGA',
          nsfw: false,
          novel: false,
        ),
        KotatsuIndexSource(
          runtimeKey: 'ADULT_EN',
          name: 'Adult',
          lang: 'en',
          contentType: 'HENTAI_MANGA',
          nsfw: true,
          novel: false,
        ),
      ],
  repoBaseUrl: RepoUrl(repo),
);

KotatsuProvider _provider({
  String runtimeKey = 'CLEAN_EN',
  bool nsfw = false,
  String artifactKey = 'tag123@$_pkg',
}) => KotatsuProvider(
  info: KotatsuSourceInfo(
    artifactKey: artifactKey,
    runtimeKey: runtimeKey,
    name: runtimeKey,
    lang: 'en',
    baseUrl: BaseUrl('https://manga.example'),
    pkg: _pkg,
    nsfw: nsfw,
    contentType: nsfw ? 'HENTAI' : 'MANGA',
    version: '1.0.10',
    versionCode: 10,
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
  const channel = MethodChannel('zangetsu/kotatsu');
  late Directory tempDir;
  late List<MethodCall> log;
  Object? Function(MethodCall call)? channelHandler;
  // The real bridge lists sources of plugins registered native
  // via installExtension/loadInstalled, whether or not Dart
  // wrote an installed record. The fake must do the same: the
  // old record-keyed fake hid review R57 MEDIUM-1.
  final nativeRegistered = <String>{};
  var nativeNsfwClean = false;
  var nativeNsfwAdult = true;

  List<Map<String, dynamic>> nativeSources(String artifactKey) => [
    {
      'artifactKey': artifactKey,
      'runtimeKey': 'CLEAN_EN',
      'name': 'Clean',
      'lang': 'en',
      'baseUrl': 'https://manga.example',
      'pkg': _pkg,
      'nsfw': nativeNsfwClean,
      'contentType': 'MANGA',
      'broken': false,
    },
    {
      'artifactKey': artifactKey,
      'runtimeKey': 'ADULT_EN',
      'name': 'Adult',
      'lang': 'en',
      'baseUrl': 'https://adult.example',
      'pkg': _pkg,
      'nsfw': nativeNsfwAdult,
      'contentType': 'HENTAI',
      'broken': false,
    },
    {
      'artifactKey': artifactKey,
      'runtimeKey': 'NOVEL_EN',
      'name': 'Novel',
      'lang': 'en',
      'baseUrl': 'https://novel.example',
      'pkg': _pkg,
      'nsfw': false,
      'contentType': 'NOVEL',
      'broken': false,
    },
    {
      'artifactKey': artifactKey,
      'runtimeKey': 'BROKEN_EN',
      'name': 'Broken',
      'lang': 'en',
      'baseUrl': 'https://broken.example',
      'pkg': _pkg,
      'nsfw': false,
      'contentType': 'MANGA',
      'broken': true,
    },
  ];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('kotatsu_r57_');
    Hive.init(tempDir.path);
    await Hive.openBox<dynamic>(KotatsuExtensionService.installedBoxName);
    await Hive.openBox<dynamic>(KotatsuExtensionService.nsfwBoxName);
    await Hive.openBox<dynamic>(KotatsuManager.enabledBoxName);
    log = [];
    channelHandler = null;
    nativeRegistered.clear();
    nativeNsfwClean = false;
    nativeNsfwAdult = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          log.add(call);
          if (channelHandler != null) return channelHandler!(call);
          switch (call.method) {
            case 'installExtension':
              nativeRegistered.add(
                (call.arguments as Map)['artifactKey'] as String,
              );
              return null;
            case 'uninstallExtension':
              nativeRegistered.remove(
                (call.arguments as Map)['artifactKey'] as String,
              );
              return null;
            case 'loadInstalled':
              final files =
                  ((call.arguments as Map)['files'] as List?) ?? const [];
              for (final f in files) {
                final name = '$f';
                nativeRegistered.add(
                  name.endsWith('.jar')
                      ? name.substring(0, name.length - 4)
                      : name,
                );
              }
              return null;
            case 'listSources':
              return jsonEncode([
                for (final k in nativeRegistered) ...nativeSources(k),
              ]);
            default:
              return null;
          }
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    DexQuarantine.clearEcosystem(DexEcosystem.kotatsu);
    DexTrustPinStore.debugSetShared(null);
    await sl.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  DexTrustPinStore store() =>
      DexTrustPinStore(mirrorFile: File('${tempDir.path}/pins.json'));

  List<int> jarBytes([int seed = 1]) => [0x50, 0x4B, 0x03, 0x04, seed, 2, 3];
  String hashOf(List<int> b) => sha256.convert(b).toString();

  Future<List<KotatsuProvider>> install({
    KotatsuRepoEntry? entry,
    KotatsuManager? manager,
    DexTrustPinStore? pinStore,
    Future<bool> Function(DexTrustChallenge)? confirm,
    int seed = 1,
    bool claim = true,
  }) => KotatsuExtensionService().installFromRepo(
    entry ?? _entry(sha: IntegrityField.valid(hashOf(jarBytes(seed)))),
    downloader: (url, path) => File(path).writeAsBytes(jarBytes(seed)),
    jarDirectory: tempDir,
    manager: manager ?? KotatsuManager(),
    pinStore: pinStore ?? store(),
    confirm: confirm ?? (_) async => true,
    claim: claim,
  );

  group('index parse + shape rejection', () {
    test('classic shape maps; jar under apk/; counts split novel', () {
      final e = KotatsuRepo.parseIndex(
        jsonEncode([_indexEntry(sha: 'a' * 64)]),
        repoBaseUrl: RepoUrl(_repo),
      ).single;
      expect(e.jarUrl, '$_repo/apk/plugin.jar');
      expect(e.mangaSourceCount, 2);
      expect(e.novelSourceCount, 1);
      expect(e.sha256.value, 'a' * 64);
      expect(e.sources[0].nsfw, isFalse);
      expect(e.sources[1].nsfw, isTrue);
      expect(e.sources[2].novel, isTrue);
      expect(e.artifactKey, contains('@$_pkg'));
    });

    test('site catalogue / parsers-v1 / object / html rejected', () {
      for (final body in [
        '{"sites":[{"name":"x"}]}',
        '{"parsers":[],"signature":"s"}',
        '{"bundle":{}}',
        '{"version":"1","signature":"s"}',
        '<html>nope</html>',
        '"just a string"',
        '',
      ]) {
        expect(
          () => KotatsuRepo.parseIndex(body, repoBaseUrl: RepoUrl(_repo)),
          throwsA(isA<KotatsuUnsupportedIndex>()),
          reason: body,
        );
      }
    });

    test('foreign entries skipped: apk traversal, non-jar, no sources', () {
      final entries = KotatsuRepo.parseIndex(
        jsonEncode([
          _indexEntry(apk: '../plugin.jar'),
          _indexEntry(apk: 'plugin.apk', pkg: 'org.example.two'),
          _indexEntry(sources: [], pkg: 'org.example.three'),
          _indexEntry(pkg: 'bad pkg!'),
          {'name': 'mihon-ish', 'pkg': 'eu.kanade.x', 'apk': 'x.apk'},
        ]),
        repoBaseUrl: RepoUrl(_repo),
      );
      expect(entries, isEmpty);
    });

    test('nsfw fail-closed per type; plugin label only 0/false clean', () {
      expect(KotatsuRepo.nsfwOfType('MANGA'), isFalse);
      expect(KotatsuRepo.nsfwOfType('MANHWA'), isFalse);
      expect(KotatsuRepo.nsfwOfType('HENTAI_MANGA'), isTrue);
      expect(KotatsuRepo.nsfwOfType(''), isTrue);
      expect(KotatsuRepo.nsfwOfType('WHATEVER'), isTrue);
      expect(KotatsuRepo.pluginNsfwOf(0), isFalse);
      expect(KotatsuRepo.pluginNsfwOf(false), isFalse);
      expect(KotatsuRepo.pluginNsfwOf(null), isTrue);
      expect(KotatsuRepo.pluginNsfwOf('0'), isTrue);
    });

    test('dedupe highest code; same-code label conflict nsfw wins', () {
      final entries = KotatsuRepo.parseIndex(
        jsonEncode([
          _indexEntry(code: 5, sources: [_src('A')]),
          _indexEntry(code: 9, sources: [_src('A')]),
          _indexEntry(
            pkg: 'org.example.two',
            code: 3,
            sources: [_src('A')],
          ),
          _indexEntry(
            pkg: 'org.example.two',
            code: 3,
            sources: [_src('A', type: 'HENTAI_MANGA')],
          ),
        ]),
        repoBaseUrl: RepoUrl(_repo),
      );
      expect(entries, hasLength(2));
      expect(entries.firstWhere((e) => e.pkg == _pkg).code, 9);
      expect(
        entries
            .firstWhere((e) => e.pkg == 'org.example.two')
            .sources
            .single
            .nsfw,
        isTrue,
      );
    });

    test('malformed sha stays malformed, absent stays absent', () {
      final bad = KotatsuRepo.parseIndex(
        jsonEncode([_indexEntry(sha: 'not-a-hash')]),
        repoBaseUrl: RepoUrl(_repo),
      ).single;
      expect(bad.sha256.malformed, isTrue);
      final none = KotatsuRepo.parseIndex(
        jsonEncode([_indexEntry(omitSha: true)]),
        repoBaseUrl: RepoUrl(_repo),
      ).single;
      expect(none.sha256.malformed, isFalse);
      expect(none.sha256.value, isNull);
    });

    test('fetchIndex validator rejects catalogue shape by name', () async {
      await expectLater(
        KotatsuRepo.fetchIndex(
          RepoUrl(_repo),
          indexCache: IndexCache(boxName: 'kotatsu_test_cache'),
          fetcher: (url, headers) async => IndexFetchResponse(
            status: 200,
            bytes: utf8.encode('{"sites":[]}'),
          ),
        ),
        throwsA(
          isA<KotatsuUnsupportedIndex>().having(
            (e) => e.shape,
            'shape',
            'site-catalogue',
          ),
        ),
      );
    });

    test('repo url key folds spellings; tag stable + distinct', () {
      final a = kotatsuRepoUrlKey('$_repo/');
      final b = kotatsuRepoUrlKey('$_repo/index.min.json');
      final c = kotatsuRepoUrlKey(
        'https://raw.githubusercontent.com/Skepsun/K-Parsers-R/refs/heads/repo',
      );
      expect(a, b);
      expect(a, c);
      expect(kotatsuRepoTag(a), kotatsuRepoTag(b));
      expect(
        kotatsuRepoTag(a),
        isNot(kotatsuRepoTag(kotatsuRepoUrlKey('https://example.com/repo'))),
      );
      expect(parseKotatsuSourceId('kota:tag/KEY')?.runtimeKey, 'KEY');
      expect(parseKotatsuSourceId('mihon:1'), isNull);
    });
  });

  group('trust gate', () {
    test('first install TOFU even when sha256 matches', () async {
      var challenged = 0;
      final providers = await install(
        confirm: (c) async {
          challenged++;
          expect(c.reason, DexTrustReason.firstInstall);
          expect(c.ecosystem, DexEcosystem.kotatsu);
          return true;
        },
      );
      expect(challenged, 1);
      expect(providers.map((p) => p.info.runtimeKey), [
        'CLEAN_EN',
        'ADULT_EN',
      ]);
      final pin = await store().pinFor(kotatsuIdentity(_entry().artifactKey));
      expect(pin?.origin, DexTrustOrigin.tofu);
    });

    test('TOFU declined / no confirm: refused, nothing installed', () async {
      await expectLater(
        install(confirm: (_) async => false),
        throwsA(isA<DexTrustRefused>()),
      );
      await expectLater(
        KotatsuExtensionService().installFromRepo(
          _entry(sha: IntegrityField.valid(hashOf(jarBytes()))),
          downloader: (url, path) => File(path).writeAsBytes(jarBytes()),
          jarDirectory: tempDir,
          manager: KotatsuManager(),
          pinStore: store(),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
      expect(
        await File('${tempDir.path}/${_entry().artifactKey}.jar').exists(),
        isFalse,
      );
    });

    test('hash mismatch + malformed are hard rejects, no challenge', () async {
      var challenged = 0;
      Future<bool> confirm(DexTrustChallenge c) async {
        challenged++;
        return true;
      }

      await expectLater(
        install(
          entry: _entry(sha: IntegrityField.valid('b' * 64)),
          confirm: confirm,
        ),
        throwsA(
          isA<DexTrustRefused>().having(
            (e) => e.reason,
            'reason',
            DexTrustReason.hashMismatchIndex,
          ),
        ),
      );
      await expectLater(
        install(
          entry: _entry(sha: const IntegrityField.malformed()),
          confirm: confirm,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(challenged, 0);
    });

    test('update hash change needs confirm; same bytes silent', () async {
      final s = store();
      await install(pinStore: s);
      // Same code, same bytes: no challenge.
      var challenged = 0;
      await install(
        pinStore: s,
        confirm: (_) async {
          challenged++;
          return true;
        },
      );
      expect(challenged, 0);
      // New code, new bytes, matching index hash: still confirm.
      final providers = await install(
        entry: _entry(
          code: 11,
          version: '1.0.11',
          sha: IntegrityField.valid(hashOf(jarBytes(9))),
        ),
        pinStore: s,
        seed: 9,
        confirm: (c) async {
          challenged++;
          expect(c.reason, DexTrustReason.hashChangedUnsignedUpdate);
          return true;
        },
      );
      expect(challenged, 1);
      expect(providers, isNotEmpty);
      // Downgrade refused.
      await expectLater(
        install(pinStore: s),
        throwsA(
          isA<DexTrustRefused>().having(
            (e) => e.reason,
            'reason',
            DexTrustReason.downgrade,
          ),
        ),
      );
    });

    test('pin identity is kotatsu-scoped repo-tag + pkg', () {
      expect(
        kotatsuIdentity('tag123@$_pkg'),
        'kotatsu:tag123:$_pkg',
      );
    });

    test('evaluate: consistency-only never indexVerified', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: 'a' * 64,
        signers: const [],
        code: 1,
        indexHash: IntegrityField.valid('a' * 64),
        indexHashConsistencyOnly: true,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.firstInstall);
    });

    test('boot verify: pinned ok, unpinned + tampered quarantined', () async {
      final s = store();
      await install(pinStore: s);
      final svc = KotatsuExtensionService(pinStore: s);
      expect(await svc.verifyInstalled(tempDir), [
        '${_entry().artifactKey}.jar',
      ]);
      // Tamper bytes: quarantined, not verified.
      await File(
        '${tempDir.path}/${_entry().artifactKey}.jar',
      ).writeAsBytes(jarBytes(77));
      expect(await svc.verifyInstalled(tempDir), isEmpty);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.kotatsu),
        isNotEmpty,
      );
      // Legacy unpinned jar in dir: quarantined too.
      await File('${tempDir.path}/othertag@org.example.x.jar')
          .writeAsBytes(jarBytes(3));
      expect(await svc.verifyInstalled(tempDir), isEmpty);
    });

    test('pin isolation: other ecosystem pin does not verify', () async {
      final s = store();
      await s.putPin(
        DexTrustPin(
          identity: 'ireader:${_entry().artifactKey}',
          hash: hashOf(jarBytes()),
          signers: const [],
          code: 10,
          origin: DexTrustOrigin.tofu,
          pinnedAtMs: 0,
        ),
      );
      await File('${tempDir.path}/${_entry().artifactKey}.jar')
          .writeAsBytes(jarBytes());
      final svc = KotatsuExtensionService(pinStore: s);
      expect(await svc.verifyInstalled(tempDir), isEmpty);
    });
  });

  group('install lifecycle', () {
    test('novel + broken filtered; nsfw union sticky', () async {
      final providers = await install();
      expect(providers, hasLength(2));
      final clean = providers.firstWhere(
        (p) => p.info.runtimeKey == 'CLEAN_EN',
      );
      final adult = providers.firstWhere(
        (p) => p.info.runtimeKey == 'ADULT_EN',
      );
      expect(clean.info.nsfw, isFalse);
      expect(adult.info.nsfw, isTrue);
      // Native later claims clean for ADULT: sticky label wins.
      final listed = await KotatsuExtensionService().listSources();
      expect(
        listed.firstWhere((s) => s.runtimeKey == 'ADULT_EN').nsfw,
        isTrue,
      );
    });

    test('sticky label: clean relabel never cleans a source', () async {
      final s = store();
      await install(pinStore: s);
      nativeNsfwAdult = false;
      // Same artifact/code/bytes, index now labels ADULT clean.
      final relabeled = _entry(
        sha: IntegrityField.valid(hashOf(jarBytes())),
        sources: const [
          KotatsuIndexSource(
            runtimeKey: 'CLEAN_EN',
            name: 'Clean',
            lang: 'en',
            contentType: 'MANGA',
            nsfw: false,
            novel: false,
          ),
          KotatsuIndexSource(
            runtimeKey: 'ADULT_EN',
            name: 'Adult',
            lang: 'en',
            contentType: 'MANGA',
            nsfw: false,
            novel: false,
          ),
        ],
      );
      await install(entry: relabeled, pinStore: s);
      final listed = await KotatsuExtensionService().listSources();
      expect(
        listed.firstWhere((x) => x.runtimeKey == 'ADULT_EN').nsfw,
        isTrue,
      );
    });

    // Reversed expectation (review R57 MEDIUM-1): this test used
    // to lock in "accept fails cleanly" through a fake that only
    // listed sources for artifacts with an installed record.
    // The real bridge lists the loaded plugin regardless, so
    // accept succeeded native but wrote no record/owner: the
    // artifact was invisible, un-uninstallable and unbacked-up.
    test('legacy accept writes record+owner, absent label = nsfw',
        () async {
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      final profiles = ProfileSources(activeProfileId: () => 'p2');
      await profiles.setUsesPrimary(ProfileId('p2'), false);
      final mgr = KotatsuManager(profiles: profiles);
      final svc = KotatsuExtensionService(pinStore: store());
      final jar = File('${tempDir.path}/${_entry().artifactKey}.jar');
      await jar.writeAsBytes(jarBytes());
      await svc.verifyInstalled(tempDir);
      final entry = DexQuarantine.entriesFor(DexEcosystem.kotatsu).single;
      expect(mgr.owns(_entry().artifactKey), isFalse);
      final providers = await svc.acceptQuarantined(
        entry,
        manager: mgr,
        profiles: profiles,
      );
      expect(providers, hasLength(2));
      expect(providers.every((p) => p.info.nsfw), isTrue);
      final record = KotatsuExtensionService.installedRecord(
        _entry().artifactKey,
      );
      expect(record, isNotNull);
      expect(record!['path'], jar.path);
      expect(record['pkg'], _pkg);
      expect(record['repoTag'], _entry().repoTag);
      expect(
        profiles.recordedOwners(
          ProfileSources.nsKotatsu,
          _entry().artifactKey,
        ),
        containsAll(['default', 'p2']),
      );
      expect(mgr.owns(_entry().artifactKey), isTrue);
      expect(mgr.allInstalled, hasLength(2));
      final data = SourcesBackup(_StubRepos(), _StubRegistry(), null).build();
      expect(data['kotatsuArtifacts'], [_entry().artifactKey]);
      // Visible means enable + uninstall work from the UI paths.
      await mgr.setEnabled(providers.first, true);
      expect(mgr.all, hasLength(1));
    });

    test('legacy accept then repo install learns the real code',
        () async {
      final s = store();
      final svc = KotatsuExtensionService(pinStore: s);
      await File('${tempDir.path}/${_entry().artifactKey}.jar')
          .writeAsBytes(jarBytes());
      await svc.verifyInstalled(tempDir);
      final entry = DexQuarantine.entriesFor(DexEcosystem.kotatsu).single;
      expect(entry.code, 0, reason: 'legacy version is unknown');
      final accepted = await svc.acceptQuarantined(
        entry,
        manager: KotatsuManager(),
      );
      expect(accepted.first.versionCode, 0);
      // Same bytes from the repo, now with a real code: pin
      // code 0 must not refuse this forever as versionMismatch.
      final providers = await install(pinStore: s);
      expect(providers, hasLength(2));
      expect(providers.first.versionCode, 10);
      expect(
        KotatsuExtensionService.installedRecord(
          _entry().artifactKey,
        )?['code'],
        10,
      );
    });

    test('accept failure rolls back registry, record and pin',
        () async {
      final s = store();
      final svc = KotatsuExtensionService(pinStore: s);
      await File('${tempDir.path}/${_entry().artifactKey}.jar')
          .writeAsBytes(jarBytes());
      await svc.verifyInstalled(tempDir);
      final entry = DexQuarantine.entriesFor(DexEcosystem.kotatsu).single;
      // Native load succeeds, then no sources: the registry
      // entry must be dropped again (MEDIUM-3).
      channelHandler = (call) =>
          call.method == 'listSources' ? '[]' : null;
      final providers = await svc.acceptQuarantined(
        entry,
        manager: KotatsuManager(),
      );
      expect(providers, isEmpty);
      final unregisters = log
          .where((c) => c.method == 'uninstallExtension')
          .toList();
      expect(unregisters, hasLength(1));
      expect(
        (unregisters.single.arguments as Map)['clearSettings'],
        isFalse,
      );
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
      expect(await s.pinFor(entry.identity), isNull);
    });

    test('pkg ending in .jar survives boot + accept', () async {
      final svc = KotatsuExtensionService(pinStore: store());
      const artifactKey = 'tag123@org.example.jar';
      await File('${tempDir.path}/$artifactKey.jar')
          .writeAsBytes(jarBytes());
      await svc.verifyInstalled(tempDir);
      final entry = DexQuarantine.entriesFor(DexEcosystem.kotatsu).single;
      expect(entry.identity, 'kotatsu:tag123:org.example.jar');
      final providers = await svc.acceptQuarantined(
        entry,
        manager: KotatsuManager(),
      );
      expect(providers, hasLength(2));
      expect(providers.first.artifactKey, artifactKey);
      expect(providers.first.pkg, 'org.example.jar');
      expect(
        KotatsuExtensionService.installedRecord(artifactKey)?['pkg'],
        'org.example.jar',
      );
    });

    test('load failure rolls back jar, pin, labels, record', () async {
      channelHandler = (call) {
        if (call.method == 'installExtension') {
          throw PlatformException(code: 'LOAD', message: 'boom');
        }
        if (call.method == 'listSources') return '[]';
        return null;
      };
      final providers = await install();
      expect(providers, isEmpty);
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
      expect(
        await File('${tempDir.path}/${_entry().artifactKey}.jar').exists(),
        isFalse,
      );
      expect(
        await store().pinFor(kotatsuIdentity(_entry().artifactKey)),
        isNull,
      );
      expect(
        log.where((c) => c.method == 'uninstallExtension'),
        hasLength(1),
      );
    });

    test('empty listSources after native load rolls back registry',
        () async {
      // installExtension registers the plugin native, then
      // listSources comes back empty: file+pin+record roll
      // back AND the native registry entry is dropped, or the
      // rolled-back code keeps running in-process (MEDIUM-3).
      channelHandler = (call) =>
          call.method == 'listSources' ? '[]' : null;
      final providers = await install();
      expect(providers, isEmpty);
      final methods = log.map((c) => c.method).toList();
      expect(methods, contains('installExtension'));
      expect(
        methods.indexOf('uninstallExtension'),
        greaterThan(methods.indexOf('installExtension')),
      );
      final unregister = log.singleWhere(
        (c) => c.method == 'uninstallExtension',
      );
      expect((unregister.arguments as Map)['clearSettings'], isFalse);
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
    });

    test('failed update reloads the restored old plugin', () async {
      final s = store();
      final mgr = KotatsuManager();
      await install(manager: mgr, pinStore: s);
      log.clear();
      channelHandler = (call) =>
          call.method == 'listSources' ? '[]' : null;
      final providers = await install(
        entry: _entry(
          code: 11,
          version: '1.0.11',
          sha: IntegrityField.valid(hashOf(jarBytes(2))),
        ),
        manager: mgr,
        pinStore: s,
        seed: 2,
      );
      expect(providers, isEmpty);
      // New plugin dropped, old JAR re-registered native.
      expect(
        log.map((c) => c.method).toList(),
        ['installExtension', 'listSources', 'uninstallExtension',
         'installExtension'],
      );
      expect(
        KotatsuExtensionService.installedRecord(
          _entry().artifactKey,
        )?['code'],
        10,
      );
      expect(
        (await s.pinFor(kotatsuIdentity(_entry().artifactKey)))?.hash,
        hashOf(jarBytes()),
      );
      expect(
        await File('${tempDir.path}/${_entry().artifactKey}.jar')
            .readAsBytes(),
        jarBytes(),
      );
    });

    test('uninstall removes jar/bak/part, pin, labels, enabled', () async {
      final s = store();
      DexTrustPinStore.debugSetShared(s);
      final mgr = KotatsuManager();
      final providers = await install(manager: mgr, pinStore: s);
      await mgr.setEnabled(providers.first, true);
      final jar = File('${tempDir.path}/${_entry().artifactKey}.jar');
      await File('${jar.path}.bak').writeAsBytes(jarBytes(5));
      await File('${jar.path}.part').writeAsBytes(jarBytes(6));
      await KotatsuExtensionService.uninstall(
        _entry().artifactKey,
        kotatsuDir: tempDir,
      );
      expect(await jar.exists(), isFalse);
      expect(await File('${jar.path}.bak').exists(), isFalse);
      expect(await File('${jar.path}.part').exists(), isFalse);
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
      expect(await s.pinFor(kotatsuIdentity(_entry().artifactKey)), isNull);
      final unregisters = log
          .where((c) => c.method == 'uninstallExtension')
          .toList();
      expect(unregisters, hasLength(1));
      expect(
        (unregisters.single.arguments as Map)['clearSettings'],
        isTrue,
        reason: 'real uninstall drops per-source settings prefs',
      );
    });

    test('enable per source opt-in; manager.all only enabled', () async {
      final mgr = KotatsuManager();
      final providers = await install(manager: mgr);
      expect(mgr.allInstalled, hasLength(2));
      expect(mgr.all, isEmpty);
      await mgr.setEnabled(providers.first, true);
      expect(mgr.all.map((p) => p.info.runtimeKey), ['CLEAN_EN']);
      await mgr.setEnabled(providers.first, false);
      expect(mgr.all, isEmpty);
    });

    test('locked profile cannot change the enabled set', () async {
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      // p2 uses the main profile's sources by default: locked.
      final profiles = ProfileSources(activeProfileId: () => 'p2');
      final mgr = KotatsuManager(profiles: profiles);
      final providers = await install(manager: mgr);
      expect(profiles.isLocked, isTrue);
      await expectLater(
        mgr.setEnabled(providers.first, true),
        throwsA(isA<SourcesLockedException>()),
      );
      expect(mgr.isEnabled(providers.first), isFalse);
      expect(mgr.all, isEmpty);
      // With its own list the same profile may enable.
      await profiles.setUsesPrimary(ProfileId('p2'), false);
      await profiles.addOwner(
        ProfileSources.nsKotatsu,
        providers.first.artifactKey,
        alreadyOnDevice: true,
      );
      await mgr.setEnabled(providers.first, true);
      expect(mgr.all, hasLength(1));
    });

    test('update check: only newer code, fetch failure throws', () async {
      final svc = KotatsuExtensionService();
      final updates = await svc.checkRepoForUpdates(
        RepoUrl(_repo),
        {_entry().artifactKey: 10},
        fetchIndex: (_) async => [_entry(code: 11, version: '1.0.11')],
      );
      expect(updates.single.availableCode, 11);
      final none = await svc.checkRepoForUpdates(
        RepoUrl(_repo),
        {_entry().artifactKey: 11},
        fetchIndex: (_) async => [_entry(code: 11)],
      );
      expect(none, isEmpty);
      await expectLater(
        svc.checkRepoForUpdates(
          RepoUrl(_repo),
          const {},
          fetchIndex: (_) async => throw StateError('net'),
        ),
        throwsStateError,
      );
    });
  });

  group('provider adapter', () {
    test('popular/latest/search args exact; marker channelKey', () async {
      final p = _provider();
      channelHandler = (call) => jsonEncode([
        {
          'url': 'k1:abc',
          'title': 'T',
          'thumbnail_url': 'https://img.example/c.jpg',
          'state': 'ONGOING',
          'genres': ['Action'],
        },
      ]);
      final items = await p.popular(page: 2);
      expect(log.last.method, 'getPopular');
      expect((log.last.arguments as Map)['sourceKey'],
          'tag123@$_pkg/CLEAN_EN');
      expect((log.last.arguments as Map)['page'], 2);
      expect(items.single.type, ProviderType.manga);
      expect(items.single.coverHeaders?['x-kota-src'],
          'tag123@$_pkg/CLEAN_EN');
      await p.latest(page: 3);
      expect(log.last.method, 'getLatest');
      await p.search('query', 1, filtersJson: '{"tags":[]}');
      expect(log.last.method, 'search');
      expect((log.last.arguments as Map)['query'], 'query');
      expect((log.last.arguments as Map)['filters'], '{"tags":[]}');
    });

    test('detail+chapters one call; branch/scanlator id distinct', () async {
      final p = _provider();
      var calls = 0;
      channelHandler = (call) {
        calls++;
        return jsonEncode({
          'url': 'k1:abc',
          'title': 'T',
          'chapters': [
            {
              'url': 'k1c:1',
              'number': 1,
              'title': 'One',
              'branch': 'EN',
              'scanlator': 'GroupA',
            },
            {
              'url': 'k1c:2',
              'number': 1,
              'title': 'One alt',
              'branch': 'ID',
              'scanlator': 'GroupB',
            },
          ],
        });
      };
      final detail = await p.getDetail(WebUrl('k1:abc'));
      expect(calls, 1);
      expect(detail.episodes, hasLength(2));
      expect(detail.episodes[0].id, isNot(detail.episodes[1].id));
      expect(detail.episodes[0].scanlator, contains('GroupA'));
    });

    test('pages failure throws, empty is empty, cap throws', () async {
      final p = _provider();
      channelHandler = (call) =>
          throw PlatformException(code: 'ERR', message: 'x');
      await expectLater(p.getPages(ChapterUrl('k1c:1')), throwsA(anything));
      channelHandler = (call) => '';
      expect(await p.getPages(ChapterUrl('k1c:1')), isEmpty);
      channelHandler = (call) => jsonEncode([
        for (var i = 0; i < kotatsuMaxPages + 1; i++)
          {'imageUrl': 'https://img.example/$i.jpg'},
      ]);
      await expectLater(p.getPages(ChapterUrl('k1c:1')), throwsA(anything));
      expect(() => p.getText(ChapterUrl('k1c:1')), throwsUnsupportedError);
      expect(await p.getVideoSources(EpisodeUrl('k1c:1')), isEmpty);
    });

    test('catalogue cap + cloudflare surfaces', () async {
      final p = _provider();
      channelHandler = (call) => jsonEncode([
        for (var i = 0; i < kotatsuMaxCatalogItems + 1; i++)
          {'url': 'k1:$i', 'title': 'T$i'},
      ]);
      await expectLater(p.popular(), throwsA(anything));
      channelHandler = (call) => throw PlatformException(
        code: 'CLOUDFLARE',
        message: 'https://manga.example',
      );
      await expectLater(p.popular(), throwsA(anything));
    });

    test('catalogue failure throws, honest empty stays empty',
        () async {
      final p = _provider();
      channelHandler = (call) =>
          throw PlatformException(code: 'ERR', message: 'boom');
      await expectLater(p.popular(), throwsA(isA<ProviderException>()));
      await expectLater(
        p.search('query', 1),
        throwsA(isA<ProviderException>()),
      );
      channelHandler = (call) => 'not json';
      await expectLater(p.latest(), throwsA(isA<ProviderException>()));
      channelHandler = (call) => '[]';
      expect(await p.popular(), isEmpty);
      expect(await p.search('query', 1), isEmpty);
    });

    test('caps are the locked absolutes', () {
      expect(kotatsuMaxChapters, 5000);
      expect(kotatsuMaxPages, 2000);
      expect(kotatsuMaxCatalogItems, 500);
    });
  });

  group('routing surfaces', () {
    final id = SourceId('kota:tag123/CLEAN_EN');
    test('mode: manga yes, anime/novel no', () {
      expect(sourceIdMatchesContentMode(id, ContentMode.manga), isTrue);
      expect(sourceIdMatchesContentMode(id, ContentMode.anime), isFalse);
      expect(sourceIdMatchesContentMode(id, ContentMode.novel), isFalse);
    });
    test('search ecosystem + tab from the start', () {
      expect(ecosystemOf(id), SearchEcosystem.kotatsu);
      expect(ecosystemTabsFor([id]), contains(SearchEcosystem.kotatsu));
    });
    test('type manga in both resolvers; ecosystem tab split', () {
      expect(sourceTypeOf(EntityId(id)), ProviderType.manga);
      final tabs = ecosystemTabs([
        (id: EntityId(id), label: 'Kotatsu · Clean', repo: 'Kotatsu', icon: null),
        (id: EntityId('jsone'), label: 'JS', repo: null, icon: null),
      ]);
      expect(tabs.map((t) => t.title), contains('Kotatsu'));
      expect(
        tabs.firstWhere((t) => t.title == 'Hutatsu').rows.single.id,
        'jsone',
      );
    });
    test('observability + log summary count kota, no id leak', () {
      expect(Observability.ecosystemTagFor(id), 'Kotatsu');
      final summary = LogReportService.sourcesSummary([EntityId(id)]);
      expect(summary, contains('kota:1'));
      expect(summary, isNot(contains('CLEAN_EN')));
    });
  });

  group('suggestion, health, anti-duplicate', () {
    test('one mixed manga suggestion, skepsun only', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.kotatsu);
      expect(repos, hasLength(1));
      expect(repos.single.url, _repo);
      expect(repos.single.kind, SuggestedRepoKind.manga);
      expect(repos.single.nsfw, SuggestedRepoNsfw.mixed);
    });
    test('url key equivalence across spellings', () {
      final k = suggestedRepoUrlKey(SuggestedRepoFormat.kotatsu, _repo);
      expect(
        suggestedRepoUrlKey(
          SuggestedRepoFormat.kotatsu,
          '$_repo/index.min.json',
        ),
        k,
      );
      expect(
        suggestedRepoUrlKey(SuggestedRepoFormat.kotatsu, '$_repo/'),
        k,
      );
    });
    test('health: classic healthy, catalogue/all-nsfw broken', () async {
      Future<SuggestedRepoHealth> check(String body) {
        final dio = Dio()
          ..httpClientAdapter = _FakeAdapter(
            (_) => (status: 200, body: body),
          );
        return SuggestedRepoHealthChecker(dio: dio).check(
          const SuggestedRepo(
            name: 'K',
            format: SuggestedRepoFormat.kotatsu,
            kind: SuggestedRepoKind.manga,
            url: _repo,
            nsfw: SuggestedRepoNsfw.mixed,
          ),
        );
      }

      expect(
        await check(jsonEncode([_indexEntry()])),
        SuggestedRepoHealth.healthy,
      );
      expect(
        await check('{"sites":[]}'),
        SuggestedRepoHealth.broken,
      );
      expect(
        await check(
          jsonEncode([
            _indexEntry(sources: [_src('A', type: 'HENTAI_MANGA')]),
          ]),
        ),
        SuggestedRepoHealth.broken,
      );
    });
  });

  group('backup + profiles', () {
    test('backup carries repos+artifacts, never pins/labels', () async {
      await install();
      await Hive.openBox<String>('kotatsu_repos');
      await Hive.box<String>('kotatsu_repos').add(_repo);
      final data = SourcesBackup(_StubRepos(), _StubRegistry(), null).build();
      expect(data['kotatsuRepoUrls'], [_repo]);
      expect(data['kotatsuArtifacts'], [_entry().artifactKey]);
      final encoded = jsonEncode(data);
      expect(encoded, isNot(contains('dex_trust_pins')));
      expect(encoded, isNot(contains('kotatsu_nsfw')));
      expect(encoded, isNot(contains('kotatsu_enabled')));
      expect(
        encoded,
        isNot(contains(kotatsuIdentity(_entry().artifactKey))),
      );
    });

    test('restore without confirm: TOFU recorded failure, pin absent',
        () async {
      var downloads = 0;
      final s = store();
      final backup = SourcesBackup(
        _StubRepos(),
        _StubRegistry(),
        null,
        kotatsu: KotatsuExtensionService(
          downloader: (url, path) async {
            downloads++;
            await File(path).writeAsBytes(jarBytes());
          },
          jarDirectory: tempDir,
          pinStore: s,
        ),
        fetchKotatsuIndex: (url) async => [
          _entry(sha: IntegrityField.valid(hashOf(jarBytes()))),
        ],
      );
      final failures = await backup.merge({
        'kotatsuRepoUrls': [_repo],
        'kotatsuArtifacts': [_entry().artifactKey],
      });
      expect(downloads, 1, reason: 'reached the gate, not a network fail');
      expect(failures.any((f) => f.contains('Kotatsu extension')), isTrue);
      expect(
        await s.pinFor(kotatsuIdentity(_entry().artifactKey)),
        isNull,
      );
      expect(KotatsuExtensionService.installedArtifactKeys(), isEmpty);
    });

    test('namespaces registered (24)', () {
      expect(ProfileSources.allNamespaces, contains('kotatsu'));
      expect(ProfileSources.allNamespaces, contains('kotatsurepo'));
      // Ronde 58: +1 hayaserepo (Hayase repo ownership).
      expect(ProfileSources.allNamespaces, contains('hayaserepo'));
      // Ronde 59: +1 echorepo (Echo index ownership).
      expect(ProfileSources.allNamespaces, contains('echorepo'));
      expect(ProfileSources.allNamespaces, hasLength(24));
    });
  });

  group('native bypass sweep', () {
    test('loader verifies kotatsu identity before DexClassLoader', () {
      final loader = File(
        'android/app/src/main/kotlin/com/hutatsu/app/kotatsu/'
        'KotatsuExtensionLoader.kt',
      ).readAsStringSync();
      final verifyAt = loader.indexOf('require(DexTrustMirror.verify');
      final dexAt = loader.indexOf('val loader = KotatsuPluginClassLoader(');
      expect(verifyAt, greaterThanOrEqualTo(0));
      expect(dexAt, greaterThan(verifyAt));
      expect(loader, contains('kotatsu-dex'));
      expect(loader, contains('kotatsu:'));
      expect(loader, isNot(contains('ireader:')));
      expect(loader, contains('setReadOnly'));
      final bridge = File(
        'android/app/src/main/kotlin/com/hutatsu/app/kotatsu/'
        'KotatsuBridge.kt',
      ).readAsStringSync();
      expect(bridge, isNot(contains('ClassLoader(')));
      // Oversize catalogue is an error native too, never a
      // silent take(500) truncation (MEDIUM-4), and a real
      // uninstall clears per-source settings prefs (LOW).
      expect(bridge, contains('require(list.size <= MAX_CATALOG)'));
      expect(bridge, isNot(contains('list.take(MAX_CATALOG)')));
      expect(bridge, contains('clearSettings'));
      expect(bridge, contains('kotatsu_prefs_'));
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
