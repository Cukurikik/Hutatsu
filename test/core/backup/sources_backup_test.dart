import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_extension_service.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/dexgate/dex_install.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_manager.dart';
import 'package:hutatsu/core/mihon/mihon_extension_service.dart';
import 'package:hutatsu/core/mihon/mihon_manager.dart';
import 'package:hutatsu/core/mihon/mihon_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart'
    show AniyomiManager;
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Stubs ──────────────────────────────────────────────────────────────────────

/// A minimal [ProviderRepo] helper for tests.
ProviderRepo _repo(WebUrl url) => ProviderRepo(
      url: WebUrl(url),
      name: 'Test Repo',
      description: '',
      sources: const [],
      lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(0),
    );

/// A minimal [ProviderRegistryEntry] helper for tests.
ProviderRegistryEntry _entry({
  required SourceId sourceId,
  required DownloadUrl fileUrl,
  RepoUrl repoUrl = const RepoUrl('https://repo.example.com/index.json'),
}) => ProviderRegistryEntry(
      name: sourceId,
      url: WebUrl(fileUrl),
      version: '1.0.0',
      enabled: true,
      originRepoUrl: RepoUrl(repoUrl),
      displayName: sourceId,
    );

/// Stub [ProviderReposRegistry]: tracks a mutable list of repos and records
/// [fetchAndCache] calls. Throws [ProviderRepoException] when [_throwUrls]
/// contains the url.
class _StubRepos implements ProviderReposRegistry {
  _StubRepos(List<ProviderRepo> initial, {Set<WebUrl>? throwUrls})
      : _repos = List<ProviderRepo>.from(initial),
        _throwUrls = throwUrls ?? {};

  final List<ProviderRepo> _repos;
  final Set<WebUrl> _throwUrls;
  final List<WebUrl> fetchedUrls = [];

  @override
  List<ProviderRepo> getAll() => List.unmodifiable(_repos);

  @override
  List<ProviderRepo> getAllRaw() => List.unmodifiable(_repos);

  @override
  Future<ProviderRepo> fetchAndCache(
    WebUrl url, {
    String? customName,
    bool claim = true,
    bool force = false,
  }) async {
    fetchedUrls.add(url);
    if (_throwUrls.contains(url)) {
      throw ProviderRepoException('Simulated network error for $url');
    }
    final repo = _repo(url);
    _repos.add(repo);
    return repo;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Stub [ProviderRegistry]: tracks a mutable list of entries and records
/// [install] calls. Throws when [_throwSourceIds] contains the sourceId.
class _StubProviderRegistry implements ProviderRegistry {
  _StubProviderRegistry(List<ProviderRegistryEntry> initial,
      {Set<SourceId>? throwSourceIds})
      : _entries = List<ProviderRegistryEntry>.from(initial),
        _throwSourceIds = throwSourceIds ?? {};

  final List<ProviderRegistryEntry> _entries;
  final Set<SourceId> _throwSourceIds;
  final List<EntityId> installedIds = [];

  @override
  List<ProviderRegistryEntry> getAll() => List.unmodifiable(_entries);

  @override
  List<ProviderRegistryEntry> getAllInstalled() => List.unmodifiable(_entries);

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) =>
      _entries.where((e) => e.name == sourceId).firstOrNull;

  @override
  Future<ProviderRegistryEntry> install({
    required SourceId sourceId,
    required DownloadUrl fileUrl,
    RepoUrl repoUrl = const RepoUrl(''),
    String displayName = '',
    String version = '1.0.0',
    ImageUrl logoUrl = const ImageUrl(''),
    bool force = false,
    bool claim = true,
  }) async {
    installedIds.add(EntityId(sourceId));
    if (_throwSourceIds.contains(sourceId)) {
      throw Exception('Simulated install failure for $sourceId');
    }
    final entry = _entry(sourceId: sourceId, fileUrl: fileUrl, repoUrl: repoUrl);
    _entries.add(entry);
    return entry;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sources_backup_test_');
    Hive.init(dir.path);
    await Hive.openBox<Map>('provider_settings');
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  // ── (a) build collects current repos and providers ─────────────────────────

  test('build: collects jsRepoUrls from repos registry', () {
    final repos = _StubRepos([
      _repo(WebUrl('https://repo1.example.com/index.json')),
      _repo(WebUrl('https://repo2.example.com/index.json')),
    ]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    final data = backup.build();

    expect(data['jsRepoUrls'], containsAll([
      'https://repo1.example.com/index.json',
      'https://repo2.example.com/index.json',
    ]));
  });

  test(
      'build siklus77: box terbuka tipe beda tidak crash backup '
      '(pola HiveError Detail)', () async {
    // Box installed dibuka Box<String> oleh jalur lain:
    // Hive.box<dynamic> di _readAniyomiPkgs throw HiveError
    // "already open and of type Box<String>" dan seluruh
    // build() backup gagal, bukan cuma keluarga itu kosong.
    await Hive.openBox<String>('aniyomi_installed');
    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]),
        null);
    final data = backup.build();
    expect(data['aniyomiPkgs'], isEmpty);
    expect(data['jsRepoUrls'], isEmpty);
    expect(data['settings'], isA<Map>());
  });

  test(
      'merge siklus78: provider_settings terbuka tipe beda tidak '
      'crash merge, tercatat failure', () async {
    // Jalur tulis merge: Hive.box<Map> putAll tanpa try; box
    // terbuka Box<String> oleh jalur lain -> HiveError abort
    // seluruh merge, bukan cuma settings gagal.
    await Hive.box<Map>('provider_settings').close();
    await Hive.openBox<String>('provider_settings');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final failures = await backup.merge({
      'settings': {
        'src1': {'quality': '720p'},
      },
    });
    expect(failures, contains('Provider settings'));
  });

  test(
      'siklus84 jarum83: provider_settings Box<dynamic> tidak '
      'senyap di build dan tidak gagal di merge', () async {
    // Box provider_settings terbuka Box<dynamic> oleh jalur
    // lain (bukan Box<Map> codec): Hive.box<Map> throw
    // HiveError, _safeRead build senyap {} (settings hilang
    // dari backup) dan merge tercatat 'Provider settings'
    // walau box dynamic bisa menampung Map. Baca/tulis lewat
    // tipe yang benar-benar terbuka; Box<String> siklus78
    // tetap gagal jujur (tidak bisa menampung Map).
    await Hive.box<Map>('provider_settings').close();
    final dyn = await Hive.openBox<dynamic>('provider_settings');
    await dyn.put('repoUrl::src1', {'domain': 'alt.example.com'});
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect((data['settings'] as Map)['repoUrl::src1'],
        {'domain': 'alt.example.com'});
    final failures = await backup.merge({
      'settings': {
        'src2': {'quality': '720p'},
      },
    });
    expect(failures, isNot(contains('Provider settings')));
    expect(dyn.get('src2'), {'quality': '720p'});
  });

  test(
      'siklus85 jarum84: cs_repos Box<List> tidak senyap di build',
      () async {
    // Box cs_repos terbuka Box<List> oleh jalur lain
    // (pola Box<List> SourceOrderPrefs): Hive.box<dynamic>
    // di _readCsRepoUrlsRaw throw HiveError lalu _safeRead
    // senyap [] — csRepoUrls hilang dari backup walau
    // List repos terbaca lewat tipe yang benar-benar
    // terbuka. Entri url bukan String rusak jangan
    // di-toString jadi RepoUrl palsu (fail-closed).
    final box = await Hive.openBox<List>('cs_repos');
    await box.put('repos', [
      {'url': 'https://cs.example.com/repo.json'},
      {'url': 123},
      {'url': ['https://bogus.example.com']},
      {'name': 'tanpa url'},
    ]);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'],
        ['https://cs.example.com/repo.json']);
  });

  test(
      'siklus86 jarum85: aniyomi_installed Box<List> tidak '
      'senyap di build', () async {
    // Box installed terbuka Box<List> oleh jalur lain:
    // _installedKeys mencoba dynamic/String/Map, semua
    // throw HiveError, lalu _safeRead senyap [] — pkg
    // terpasang hilang dari backup walau keys (nama pkg)
    // terbaca lewat tipe yang benar-benar terbuka.
    final box = await Hive.openBox<List>('aniyomi_installed');
    await box.put('com.example.pkg', ['1.0']);
    await box.put('com.example.other', ['2.0']);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'],
        containsAll(['com.example.pkg', 'com.example.other']));
  });

  test(
      'siklus87 jarum86: installed Box<int>/Box<bool> tidak '
      'senyap di build', () async {
    // Keluarga berikutnya sesudah Box<List> siklus86:
    // box installed terbuka Box<int> (aniyomi) /
    // Box<bool> (mihon) oleh jalur lain membuat
    // _installedKeys (dynamic/String/Map/List) semua
    // throw HiveError lalu _safeRead senyap [] — pkg
    // terpasang hilang dari backup walau keys (nama
    // pkg) tidak bergantung tipe nilai.
    final ani = await Hive.openBox<int>('aniyomi_installed');
    await ani.put('com.example.pkg', 1);
    await ani.put('com.example.other', 2);
    final mihon = await Hive.openBox<bool>('mihon_installed');
    await mihon.put('com.example.mihon', true);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'],
        containsAll(['com.example.pkg', 'com.example.other']));
    expect(data['mihonPkgs'], containsAll(['com.example.mihon']));
  });

  test(
      'siklus88 jarum87: repo Box<List>/Box<Map> tidak '
      'senyap di build+restore', () async {
    // Box repos terbuka Box<List> (aniyomi) / Box<Map>
    // (mihon) oleh jalur lain: _repoBoxValues hanya
    // mencoba String/dynamic, semua throw HiveError
    // lalu _safeRead senyap [] — repo lama hilang dari
    // backup; _unionRepoUrls sama akar, restore
    // mencatat failure repos dan url baru tidak masuk.
    // Baca/union lewat tipe yang benar-benar terbuka;
    // entri bukan String rusak dilewati fail-closed.
    final ani = await Hive.openBox<List>('aniyomi_repos');
    await ani.put('urls', [
      'https://ani.example.com/index.json',
      123,
    ]);
    final mihon = await Hive.openBox<Map>('mihon_repos');
    await mihon.put('a', {'url': 'https://mihon.example.com/index.json'});
    await mihon.put('rusak', {'url': 123});
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiRepoUrls'],
        containsAll(['https://ani.example.com/index.json']));
    expect(data['mihonRepoUrls'],
        containsAll(['https://mihon.example.com/index.json']));
    final failures = await backup.merge({
      'aniyomiRepoUrls': ['https://ani2.example.com/index.json'],
      'mihonRepoUrls': ['https://mihon2.example.com/index.json'],
    });
    expect(failures, isNot(contains('Aniyomi repos')));
    expect(failures, isNot(contains('Mihon repos')));
    final data2 = backup.build();
    expect(data2['aniyomiRepoUrls'],
        containsAll(['https://ani2.example.com/index.json']));
    expect(data2['mihonRepoUrls'],
        containsAll(['https://mihon2.example.com/index.json']));
  });

  test(
      'siklus89 jarum88: installed Box<double> tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah Box<int>/Box<bool>
    // siklus87: box installed terbuka Box<double>
    // (aniyomi) / Box<double> (mihon) oleh jalur lain
    // membuat _installedKeys (dynamic/String/Map/List/
    // int/bool) semua throw HiveError lalu _safeRead
    // senyap [] — pkg terpasang hilang dari backup
    // walau keys (nama pkg) tidak bergantung tipe
    // nilai. Kandidat cs_repos Box<String>/Box<Map>
    // dan repo Box tipe lain belum dipilih: bentuk
    // nilainya tidak terbukti bisa membawa url.
    final ani = await Hive.openBox<double>('aniyomi_installed');
    await ani.put('com.example.pkg', 1.0);
    await ani.put('com.example.other', 2.5);
    final mihon = await Hive.openBox<double>('mihon_installed');
    await mihon.put('com.example.mihon', 3.0);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'],
        containsAll(['com.example.pkg', 'com.example.other']));
    expect(data['mihonPkgs'], containsAll(['com.example.mihon']));
  });

  test(
      'siklus90 jarum89: installed Box<DateTime> tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah Box<double> siklus89:
    // box installed terbuka Box<DateTime> oleh jalur lain
    // membuat _installedKeys (dynamic/String/Map/List/
    // int/bool/double) semua throw HiveError lalu
    // _safeRead senyap [] — pkg terpasang hilang dari
    // backup walau keys (nama pkg) tidak bergantung tipe
    // nilai. Kandidat cs_repos Box<String>/Box<Map> dan
    // repo Box tipe lain belum dipilih: bentuk nilainya
    // tidak terbukti bisa membawa url. Teks Kids di
    // encrypted_backup hanya komentar basi, enum/context
    // sudah tanpa gate umur.
    final ani = await Hive.openBox<DateTime>('aniyomi_installed');
    await ani.put('com.example.pkg', DateTime.utc(2026));
    await ani.put('com.example.other', DateTime.utc(2026, 1, 2));
    final mihon = await Hive.openBox<DateTime>('mihon_installed');
    await mihon.put('com.example.mihon', DateTime.utc(2026, 1, 3));
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'],
        containsAll(['com.example.pkg', 'com.example.other']));
    expect(data['mihonPkgs'], containsAll(['com.example.mihon']));
  });

  test(
      'siklus95 jarum94: cs_repos Box<Map>/Box<String> tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah cs_repos Box<List> siklus85:
    // box cs_repos terbuka Box<Map> oleh jalur lain, nilai
    // 'repos' = {'url': ...} terbaca; _readCsRepoUrlsRaw hanya
    // mencoba dynamic lalu List, dua-duanya throw HiveError,
    // _safeRead senyap [] — csRepoUrls hilang dari backup.
    // Entri url bukan String rusak jangan di-toString jadi
    // RepoUrl palsu (fail-closed).
    final box = await Hive.openBox<Map>('cs_repos');
    await box.put('repos', {'url': 'https://cs.example.com/repo.json'});
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs.example.com/repo.json']);
  });

  test(
      'siklus95 jarum94b: cs_repos Box<String> tidak senyap di build',
      () async {
    // Sama akar: Box<String>, nilai 'repos' = url String
    // langsung terbaca, tapi dynamic/List throw HiveError
    // lalu _safeRead senyap [].
    final box = await Hive.openBox<String>('cs_repos');
    await box.put('repos', 'https://cs2.example.com/repo.json');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs2.example.com/repo.json']);
  });

  test(
      'siklus96 jarum95: repo Box<int>/Box<bool> keys url tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah installed Box<int>/Box<bool>
    // siklus87 + cs_repos Box<Map>/Box<String> siklus95: box
    // repos terbuka Box<int>/Box<bool> oleh jalur lain dengan
    // url sebagai key (gaya key installed) membuat
    // _repoBoxValues (String/dynamic/List/Map) semua throw
    // HiveError lalu _safeRead senyap [] — repo lama hilang
    // dari backup walau keys url terbaca. Key bukan url
    // (angka polos) jangan jadi url palsu (fail-closed).
    final ani = await Hive.openBox<int>('aniyomi_repos');
    await ani.put('https://ani.example.com/index.json', 1);
    await ani.put('bukan-url', 2);
    final mihon = await Hive.openBox<bool>('mihon_repos');
    await mihon.put('https://mihon.example.com/index.json', true);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiRepoUrls'], ['https://ani.example.com/index.json']);
    expect(data['mihonRepoUrls'], ['https://mihon.example.com/index.json']);
  });

  test(
      'siklus96 jarum95b: repo Box<double>/Box<DateTime> keys url tidak '
      'senyap di build', () async {
    // Sama akar int/bool: nilai skalar tidak bisa membawa
    // url, keys yang membawanya.
    final ani = await Hive.openBox<double>('aniyomi_repos');
    await ani.put('https://ani2.example.com/index.json', 1.5);
    final mihon = await Hive.openBox<DateTime>('mihon_repos');
    await mihon.put(
        'https://mihon2.example.com/index.json', DateTime.utc(2026));
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiRepoUrls'], ['https://ani2.example.com/index.json']);
    expect(
        data['mihonRepoUrls'], ['https://mihon2.example.com/index.json']);
  });

  test(
      'siklus97 jarum96: cs_repos Box<int> keys url tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah repo skalar siklus96 +
    // cs_repos Box<Map>/Box<String> siklus95: box cs_repos
    // terbuka Box<int> (keluarga skalar int/bool/double/
    // DateTime) oleh jalur lain dengan url
    // sebagai key (gaya key installed/repo skalar) membuat
    // _readCsRepoUrlsRaw (dynamic/List/Map/String) semua
    // throw HiveError lalu _safeRead senyap [] — csRepoUrls
    // hilang dari backup walau keys url terbaca. Key bukan
    // url jangan jadi url palsu (fail-closed).
    final box = await Hive.openBox<int>('cs_repos');
    await box.put('https://cs.example.com/repo.json', 1);
    await box.put('bukan-url', 2);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs.example.com/repo.json']);
  });

  test(
      'siklus97 jarum96b: cs_repos Box<double> keys url tidak '
      'senyap di build', () async {
    // Sama akar int/bool: nilai skalar tidak bisa membawa
    // url, keys yang membawanya.
    final box = await Hive.openBox<double>('cs_repos');
    await box.put('https://cs2.example.com/repo.json', 1.5);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs2.example.com/repo.json']);
  });

  test(
      'siklus98 jarum97: provider_settings Box<String> JSON tidak senyap '
      'di build', () async {
    // Keluarga berikutnya sesudah provider_settings
    // Box<Map>/Box<dynamic> siklus84: box terbuka
    // Box<String> oleh jalur lain dengan nilai JSON map
    // membuat _readProviderSettingsRaw (Map/dynamic) throw
    // HiveError lalu _safeRead senyap {} — settings hilang
    // dari backup walau terbaca. String bukan JSON map
    // dilewati fail-closed, jangan jadi settings palsu.
    // Merge tulis ke Box<String> tetap gagal jujur
    // (siklus78, tidak bisa menampung Map).
    await Hive.box<Map>('provider_settings').close();
    final box = await Hive.openBox<String>('provider_settings');
    await box.put('repoUrl::src1', '{"domain":"alt.example.com"}');
    await box.put('repoUrl::rusak', 'bukan-json');
    await box.put('repoUrl::daftar', '["bukan","map"]');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['settings'], {
      'repoUrl::src1': {'domain': 'alt.example.com'},
    });
  });

  test(
      'siklus98 jarum97b: provider_settings Box<List> tidak senyap '
      'di build', () async {
    // Sama akar Box<String>: nilai List berisi Map
    // settings (bentuk defensif cs_repos siklus95);
    // entri List bukan Map dilewati fail-closed.
    await Hive.box<Map>('provider_settings').close();
    final box = await Hive.openBox<List>('provider_settings');
    await box.put('repoUrl::src1', [
      {'quality': '720p'},
      'sampah',
    ]);
    await box.put('repoUrl::kosong', ['sampah']);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['settings'], {
      'repoUrl::src1': {'quality': '720p'},
    });
  });

  test(
      'siklus99 jarum98: provider_settings Map kunci non-String '
      'tidak meracuni build', () async {
    // _settingsMap Map.from melempar TypeError (bukan
    // HiveError) untuk kunci non-String di Box<dynamic>,
    // lolos _safeRead dan build() crash utuh — semua
    // settings hilang, bukan cuma baris rusak. Baris sah
    // harus utuh, entri kunci non-String dilewati
    // fail-closed, nol settings palsu.
    await Hive.box<Map>('provider_settings').close();
    final box = await Hive.openBox<dynamic>('provider_settings');
    await box.put('repoUrl::src1', {'domain': 'alt.example.com'});
    await box.put('repoUrl::campur', {1: 'satu', 'quality': '720p'});
    await box.put('repoUrl::rusak', {2: 'dua'});
    await box.put('repoUrl::daftar', [
      {3: 'tiga', 'lang': 'id'},
    ]);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['settings'], {
      'repoUrl::src1': {'domain': 'alt.example.com'},
      'repoUrl::campur': {'quality': '720p'},
      'repoUrl::daftar': {'lang': 'id'},
    });
  });

  test(
      'siklus100 jarum99: provider_settings nested Map kunci '
      'non-String tidak meracuni encode backup', () async {
    // Sisa siklus99: _stringKeyedMap hanya menyaring kunci
    // tingkat atas; nested Map/list-Map kunci non-String di
    // dalam settings sah lolos mentah lalu jsonEncode
    // backup melempar JsonUnsupportedObjectError — ekspor
    // crash utuh. Entri nested kunci non-String dilewati
    // fail-closed, sah utuh, nol settings palsu.
    await Hive.box<Map>('provider_settings').close();
    final box = await Hive.openBox<dynamic>('provider_settings');
    await box.put('repoUrl::src1', {
      'domain': 'alt.example.com',
      'nested': {1: 'satu', 'quality': '720p'},
      'daftar': [
        {2: 'dua', 'lang': 'id'},
        'tetap',
      ],
      'rusak': {3: 'tiga'},
    });
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(() => jsonEncode(data), returnsNormally);
    expect(data['settings'], {
      'repoUrl::src1': {
        'domain': 'alt.example.com',
        'nested': {'quality': '720p'},
        'daftar': [
          {'lang': 'id'},
          'tetap',
        ],
      },
    });
  });

  test(
      'siklus101 jarum100: provider_settings nilai non-JSON '
      'tidak meracuni encode backup', () async {
    // Sisa siklus100: _deepSettingsValue default meloloskan
    // skalar apa pun; DateTime/NaN/Infinity (nilai Hive
    // sah) di dalam
    // settings sah (nilai Hive) lolos mentah lalu
    // jsonEncode backup melempar JsonUnsupportedObjectError
    // — ekspor crash utuh. Nilai non-JSON dilewati
    // fail-closed, sah JSON utuh, nol settings palsu.
    await Hive.box<Map>('provider_settings').close();
    final box = await Hive.openBox<dynamic>('provider_settings');
    await box.put('repoUrl::src1', {
      'domain': 'alt.example.com',
      'diperbarui': DateTime.utc(2026, 12, 23),
      'skor': double.nan,
      'batas': double.infinity,
      'daftar': ['tetap', DateTime.utc(2026), 720],
      'nested': {'quality': '720p', 'kapan': DateTime.utc(2026)},
      'aktif': true,
      'rasio': 1.5,
      'kosong': null,
    });
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(() => jsonEncode(data), returnsNormally);
    expect(data['settings'], {
      'repoUrl::src1': {
        'domain': 'alt.example.com',
        'daftar': ['tetap', 720],
        'nested': {'quality': '720p'},
        'aktif': true,
        'rasio': 1.5,
        'kosong': null,
      },
    });
  });

  test(
      'siklus102 jarum101: provider_settings Box skalar kunci '
      'composite tidak senyap di build', () async {
    // Sisa siklus101: box provider_settings terbuka
    // Box<int>/Box<bool>/Box<double>/Box<DateTime> oleh
    // jalur lain membuat Map/dynamic/String/List semua
    // throw HiveError lalu _safeRead senyap {} — settings
    // hilang dari backup walau terbaca. Nilai skalar hanya
    // bisa membawa settings lewat kunci composite
    // repoUrl::src::field; kunci bukan composite dan nilai
    // non-JSON (DateTime/Infinity) dilewati fail-closed,
    // jangan jadi settings palsu.
    await Hive.box<Map>('provider_settings').close();
    final ints = await Hive.openBox<int>('provider_settings');
    await ints.put('repoUrl::src1::retries', 3);
    await ints.put('repoUrl::src1::timeout', 30);
    await ints.put('repoUrl::src2', 5);
    await ints.put('rusak', 7);
    var backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'retries': 3, 'timeout': 30},
    });
    await ints.deleteFromDisk();
    final bools = await Hive.openBox<bool>('provider_settings');
    await bools.put('repoUrl::src1::aktif', true);
    await bools.put('repoUrl::src2', false);
    backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'aktif': true},
    });
    await bools.deleteFromDisk();
    final doubles = await Hive.openBox<double>('provider_settings');
    await doubles.put('repoUrl::src1::rasio', 1.5);
    await doubles.put('repoUrl::src1::batas', double.infinity);
    backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'rasio': 1.5},
    });
    await doubles.deleteFromDisk();
    final dates = await Hive.openBox<DateTime>('provider_settings');
    await dates.put('repoUrl::src1::kapan', DateTime.utc(2026, 12, 23));
    backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], isEmpty);
  });

  test(
      'siklus103 jarum102: provider_settings Box num/Object kunci '
      'composite tidak senyap di build', () async {
    // Sisa siklus102: box provider_settings terbuka
    // Box<num>/Box<Object> oleh jalur lain membuat
    // Map/dynamic/String/List/skalar semua throw HiveError
    // lalu _safeRead senyap {} — settings hilang dari backup
    // walau terbaca. Nilai hanya bisa membawa settings lewat
    // kunci composite repoUrl::src::field; kunci bukan
    // composite dilewati fail-closed, jangan jadi palsu.
    await Hive.box<Map>('provider_settings').close();
    final nums = await Hive.openBox<num>('provider_settings');
    await nums.put('repoUrl::src1::retries', 3);
    await nums.put('repoUrl::src1::rasio', 1.5);
    await nums.put('repoUrl::src2', 5);
    var backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'retries': 3, 'rasio': 1.5},
    });
    await nums.deleteFromDisk();
    final objects = await Hive.openBox<Object>('provider_settings');
    await objects.put('repoUrl::src1::aktif', true);
    await objects.put('rusak', 'x');
    backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'aktif': true},
    });
  });

  test(
      'siklus104 jarum103: installed Box<num>/Box<Object> tidak '
      'senyap di build', () async {
    // Sisa siklus103: box installed terbuka Box<num>
    // (aniyomi) / Box<Object> (mihon) oleh jalur lain
    // membuat _installedKeys (dynamic/String/Map/List/
    // int/bool/double/DateTime) semua throw HiveError
    // lalu _safeRead senyap [] — pkg terpasang hilang
    // dari backup walau keys (nama pkg) tidak bergantung
    // tipe nilai, pola provider_settings num/Object
    // siklus103.
    final ani = await Hive.openBox<num>('aniyomi_installed');
    await ani.put('com.example.pkg', 1);
    await ani.put('com.example.other', 2.5);
    final mihon = await Hive.openBox<Object>('mihon_installed');
    await mihon.put('com.example.mihon', '1.0');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'],
        containsAll(['com.example.pkg', 'com.example.other']));
    expect(data['mihonPkgs'], containsAll(['com.example.mihon']));
  });

  test(
      'siklus105 jarum104: repo Box<num>/Box<Object> keys url tidak senyap '
      'di build', () async {
    // Sisa siklus104: box repos terbuka Box<num> (aniyomi) /
    // Box<Object> (mihon) oleh jalur lain dengan url sebagai
    // key membuat _repoBoxValues (String/dynamic/List/Map/
    // int/bool/double/DateTime) semua throw HiveError lalu
    // _safeRead senyap [] — repo lama hilang dari backup
    // walau keys url terbaca, pola installed num/Object
    // siklus104. Key bukan url jangan jadi url palsu.
    final ani = await Hive.openBox<num>('aniyomi_repos');
    await ani.put('https://ani105.example.com/index.json', 1);
    await ani.put('bukan-url', 2.5);
    final mihon = await Hive.openBox<Object>('mihon_repos');
    await mihon.put('https://mihon105.example.com/index.json', '1');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['aniyomiRepoUrls'], ['https://ani105.example.com/index.json']);
    expect(data['mihonRepoUrls'], ['https://mihon105.example.com/index.json']);
  });

  test(
      'siklus105 jarum104b: cs_repos Box<num> keys url tidak senyap '
      'di build', () async {
    // Sama akar repo num/Object: _readCsRepoUrlsRaw belum
    // membaca Box<num>, _safeRead senyap [].
    final box = await Hive.openBox<num>('cs_repos');
    await box.put('https://cs105.example.com/repo.json', 1);
    await box.put('bukan-url', 2.5);
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs105.example.com/repo.json']);
  });

  test(
      'siklus105 jarum104c: cs_repos Box<Object> keys url tidak senyap '
      'di build', () async {
    final box = await Hive.openBox<Object>('cs_repos');
    await box.put('https://cs105b.example.com/repo.json', '1');
    await box.put('bukan-url', 'x');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs105b.example.com/repo.json']);
  });

  test('build: collects providers from registry as toJson maps', () {
    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([
      _entry(
          sourceId: SourceId('allanime'),
          fileUrl: DownloadUrl('https://cdn.example.com/allanime.js')),
    ]);
    final backup = SourcesBackup(repos, registry, null);

    final data = backup.build();

    final providers = data['providers'] as List;
    expect(providers.length, 1);
    final p = providers.first as Map;
    expect(p['name'], 'allanime');
    expect(p['url'], 'https://cdn.example.com/allanime.js');
  });

  test('build: includes provider_settings box contents in settings field',
      () async {
    final box = Hive.box<Map>('provider_settings');
    await box.put('repoUrl::src1', {'domain': 'alt.example.com'});

    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    final data = backup.build();

    final settings = data['settings'] as Map;
    expect(settings.containsKey('repoUrl::src1'), isTrue);
  });

  test('Mangayomi backup restores selected sources from saved repositories',
      () async {
    const repoUrl = 'https://repo.example.com/index.json';
    const codeUrl = 'https://cdn.example.com/source.dart';
    final manifest = {
      'id': 17,
      'name': 'Test Manga',
      'baseUrl': 'https://manga.example.com',
      'sourceCodeUrl': codeUrl,
      'version': '1.0.0',
      'itemType': 0,
      'sourceCodeLanguage': 0,
      'lang': 'en',
    };
    final source = MangayomiSource.fromManifest(manifest, Uri.parse(repoUrl));
    final client = MockClient((request) async {
      if (request.url.toString() == repoUrl) {
        return http.Response(jsonEncode([manifest]), 200);
      }
      if (request.url.toString() == codeUrl) {
        return http.Response('void main() {}', 200);
      }
      return http.Response('', 404);
    });
    final original = MangayomiManager(MangayomiExtensionService(
      Directory('${dir.path}/mangayomi_original'),
      client: client,
    ));
    await original.init();
    final sources = await original.addRepository(Uri.parse(repoUrl));
    await original.install(sources.single);
    final snapshot = SourcesBackup(
      _StubRepos([]), _StubProviderRegistry([]), null, mangayomi: original,
    ).build();
    expect(snapshot['mangayomiRepoUrls'], [repoUrl]);
    expect(snapshot['mangayomiSourceKeys'], [source.key]);
    expect(snapshot, isNot(contains('mangayomiCode')));

    final restored = MangayomiManager(MangayomiExtensionService(
      Directory('${dir.path}/mangayomi_restored'),
      client: client,
    ));
    await restored.init();
    final failures = await SourcesBackup(
      _StubRepos([]), _StubProviderRegistry([]), null, mangayomi: restored,
    ).merge(snapshot);

    expect(failures, isEmpty);
    expect(restored.repositories.map((url) => url.toString()), [repoUrl]);
    expect(restored.installed.map((item) => item.source.key), [source.key]);
    original.dispose();
    restored.dispose();
    client.close();
  });

  // ── (b) merge does NOT call fetchAndCache for already-present repos ─────────

  test('merge: skips fetchAndCache when repo url is already in getAll()',
      () async {
    const existingUrl = 'https://already-added.example.com/index.json';
    final repos = _StubRepos([_repo(WebUrl(existingUrl))]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    await backup.merge({'jsRepoUrls': [existingUrl], 'csRepoUrls': [], 'providers': [], 'settings': {}});

    expect(repos.fetchedUrls, isEmpty);
  });

  // ── (c) merge DOES call fetchAndCache once for a new repo url ──────────────

  test('merge: calls fetchAndCache once for a new repo url', () async {
    const newUrl = 'https://new-repo.example.com/index.json';
    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    final failures = await backup.merge({
      'jsRepoUrls': [newUrl],
      'csRepoUrls': [],
      'providers': [],
      'settings': {},
    });

    expect(repos.fetchedUrls, [newUrl]);
    expect(failures, isEmpty);
  });

  test('merge: a profile on the main list restores nothing', () async {
    // Restoring adds to the active profile's list; a locked profile has none of
    // its own, so it would quietly change the main profile's.
    await sl.reset();
    await Hive.openBox<dynamic>(ProfileSources.boxName);
    sl.registerSingleton<ProfileSources>(
      ProfileSources(activeProfileId: () => 'p2'), // uses primary by default
    );
    addTearDown(() => sl.reset());

    final repos = _StubRepos([]);
    final backup = SourcesBackup(repos, _StubProviderRegistry([]), null);
    final failures = await backup.merge({
      'jsRepoUrls': ['https://new-repo.example.com/index.json'],
      'providers': [],
      'settings': {},
    });

    expect(repos.fetchedUrls, isEmpty);
    expect(failures, [SourcesLockedException.message]);
  });

  group('per-profile lists', () {
    late ProfileSources lists;
    var active = 'default';

    setUp(() async {
      await sl.reset();
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      active = 'default';
      lists = ProfileSources(activeProfileId: () => active);
      sl.registerSingleton<ProfileSources>(lists);
    });
    tearDown(() => sl.reset());

    test(
      'build: carries every profile\'s list, not just the active one',
      () async {
        await lists.setUsesPrimary(ProfileId('p2'), false);
        active = 'p2';
        await lists.addOwner(
          ProfileSources.nsJs,
          'repo::mine',
          alreadyOnDevice: false,
        );
        await lists.addOwner(
          ProfileSources.nsAni,
          'pkg.mine',
          alreadyOnDevice: false,
        );
        await lists.setUsesPrimary(ProfileId('p3'), true);

        final backup = SourcesBackup(
          _StubRepos([_repo(WebUrl('https://a.example/index.json'))]),
          _StubProviderRegistry([
            _entry(sourceId: SourceId('mine'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo')),
          ]),
          null,
        );
        final data = backup.build();

        // The whole device's sources are in there, whoever is signed in...
        expect((data['providers'] as List), hasLength(1));
        // ...and so is who has what.
        final out = data['profileSources'] as Map;
        expect((out['uses'] as Map)['p2'], isFalse);
        expect(((out['owners'] as Map)['js'] as Map)['repo::mine'], ['p2']);
        expect(((out['owners'] as Map)['ani'] as Map)['pkg.mine'], ['p2']);
      },
    );

    test('merge: restoring does not hand sources to whoever restores, then '
        'applies the lists', () async {
      // The backup was made on another device: p2 had its own list.
      final data = {
        'jsRepoUrls': ['https://r.example/index.json'],
        'providers': [
          {
            'name': 'only-p2',
            'url': 'u',
            'originRepoUrl': 'https://r.example/index.json',
          },
        ],
        'settings': {},
        'profileSources': {
          'version': 1,
          'uses': {'p2': false},
          'owners': {
            'js': {
              'https://r.example/index.json::only-p2': ['p2'],
            },
            'repo': {
              'https://r.example/index.json': ['p2'],
            },
          },
          'off': {},
        },
      };
      final registry = _StubProviderRegistry([]);
      final backup = SourcesBackup(_StubRepos([]), registry, null);

      // Restored by the MAIN profile.
      final failures = await backup.merge(data);
      expect(failures, isEmpty);
      expect(registry.installedIds, ['only-p2']);

      expect(lists.usesPrimary(ProfileId('p2')), isFalse);
      active = 'p2';
      expect(
        lists.isVisible(
          ProfileSources.nsJs,
          'https://r.example/index.json::only-p2',
        ),
        isTrue,
      );
      active = 'default';
      expect(
        lists.isVisible(
          ProfileSources.nsJs,
          'https://r.example/index.json::only-p2',
        ),
        isFalse,
        reason: 'p2-only: restoring as the main profile must not claim it',
      );
      expect(
        lists.isVisible(ProfileSources.nsRepo, 'https://r.example/index.json'),
        isFalse,
      );
    });

    test(
      'merge: a restore never changes a profile that already has a choice',
      () async {
        await lists.setUsesPrimary(ProfileId('p2'), true); // chose "use primary" here
        await SourcesBackup(
          _StubRepos([]),
          _StubProviderRegistry([]),
          null,
        ).merge({
          'settings': {},
          'profileSources': {
            'version': 1,
            'uses': {'p2': false, 'default': false},
            'owners': {},
            'off': {},
          },
        });
        expect(lists.usesPrimary(ProfileId('p2')), isTrue, reason: 'existing choice kept');
      },
    );

    test('merge: junk in the lists is skipped, not trusted', () async {
      final failures =
          await SourcesBackup(
            _StubRepos([]),
            _StubProviderRegistry([]),
            null,
          ).merge({
            'settings': {},
            'profileSources': {
              'version': 1,
              'uses': {'p2': 'yes', 5: true},
              'owners': {
                'js': {
                  'k': 'not-a-list',
                  7: ['x'],
                  'ok': ['p2', 3, ''],
                },
                'nonsense': {
                  'k': ['p2'],
                },
              },
              'off': 'garbage',
            },
          });
      expect(failures, isEmpty);
      expect(lists.owners(ProfileSources.nsJs, 'ok'), ['p2']);
      expect(
        lists.owners(ProfileSources.nsJs, 'k'),
        ['default'],
        reason: 'no usable owners, so it stays the main profile\'s',
      );
    });

    test(
      'merge: an OLD backup (no lists) still goes to the active profile',
      () async {
        await lists.setUsesPrimary(ProfileId('p2'), false);
        active = 'p2';
        final registry = _StubProviderRegistry([]);
        await SourcesBackup(_StubRepos([]), registry, null).merge({
          'providers': [
            {'name': 's', 'url': 'u', 'originRepoUrl': 'repo'},
          ],
          'settings': {},
        });
        expect(registry.installedIds, ['s']);
      },
    );
  });

  // ── (d) a provider install failure is recorded and does not abort ───────────

  test('merge: install failure is recorded in failures and does not abort remaining',
      () async {
    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry(
      [],
      throwSourceIds: {SourceId('bad-provider')},
    );
    final backup = SourcesBackup(repos, registry, null);

    final providers = [
      _entry(sourceId: SourceId('bad-provider'),
          fileUrl: DownloadUrl('https://cdn.example.com/bad.js')).toJson(),
      _entry(sourceId: SourceId('good-provider'),
          fileUrl: DownloadUrl('https://cdn.example.com/good.js')).toJson(),
    ];

    final failures = await backup.merge({
      'jsRepoUrls': [],
      'csRepoUrls': [],
      'providers': providers,
      'settings': {},
    });

    // The failure is recorded.
    expect(failures.any((f) => f.contains('bad-provider')), isTrue);
    // The good provider was still installed.
    expect(registry.installedIds, contains('good-provider'));
    // Only one failure.
    expect(failures.length, 1);
  });

  // ── provider_settings round-trip ────────────────────────────────────────────

  test('merge: restores provider_settings via putAll (union)', () async {
    final box = Hive.box<Map>('provider_settings');
    // Pre-existing setting must survive.
    await box.put('repoUrl::existing', {'k': 'v'});

    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    await backup.merge({
      'jsRepoUrls': [],
      'csRepoUrls': [],
      'providers': [],
      'settings': {
        'repoUrl::new-src': {'domain': 'backup.example.com'},
      },
    });

    // Backed-up setting was added.
    expect(box.containsKey('repoUrl::new-src'), isTrue);
    // Pre-existing setting is still there.
    expect(box.containsKey('repoUrl::existing'), isTrue);
  });

  // ── _cs == null: CS repos are skipped without error ────────────────────────

  test('merge: cs repos are silently skipped when _cs is null', () async {
    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(repos, registry, null);

    final failures = await backup.merge({
      'jsRepoUrls': [],
      'csRepoUrls': ['https://cs.example.com/repo.json'],
      'providers': [],
      'settings': {},
    });

    expect(failures, isEmpty);
  });

  // ── already-installed provider is not re-installed ─────────────────────────

  test('merge: skips install for provider whose sourceId is already in registry',
      () async {
    final repos = _StubRepos([]);
    final registry = _StubProviderRegistry([
      _entry(sourceId: SourceId('already-installed'),
          fileUrl: DownloadUrl('https://cdn.example.com/alr.js')),
    ]);
    final backup = SourcesBackup(repos, registry, null);

    await backup.merge({
      'jsRepoUrls': [],
      'csRepoUrls': [],
      'providers': [
        _entry(sourceId: SourceId('already-installed'),
            fileUrl: DownloadUrl('https://cdn.example.com/alr.js')).toJson(),
      ],
      'settings': {},
    });

    expect(registry.installedIds, isEmpty);
  });

  // ── Aniyomi: build reads the repo + installed boxes ─────────────────────────

  test('build: includes aniyomi repo urls and installed pkgs', () async {
    final repoBox = await Hive.openBox<String>('aniyomi_repos');
    await repoBox.add('https://raw.githubusercontent.com/o/r/main');
    final instBox = await Hive.openBox<dynamic>(
        AniyomiExtensionService.installedBoxName);
    await instBox.put('eu.kanade.ext.animeworld', '/data/apk/a.apk');

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();

    expect(data['aniyomiRepoUrls'],
        ['https://raw.githubusercontent.com/o/r/main']);
    expect(data['aniyomiPkgs'], ['eu.kanade.ext.animeworld']);
  });

  // ── Aniyomi: merge unions repo urls into the box ────────────────────────────

  test('merge: adds missing aniyomi repo urls, skips existing', () async {
    final repoBox = await Hive.openBox<String>('aniyomi_repos');
    await repoBox.add('https://existing.example/main');

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    await backup.merge({
      'aniyomiRepoUrls': [
        'https://existing.example/main',
        'https://new.example/main',
      ],
    });

    expect(repoBox.values.toList(),
        ['https://existing.example/main', 'https://new.example/main']);
  });

  // ── Aniyomi: merge reinstalls missing extensions from repo indexes ─────────

  test('merge: reinstalls missing aniyomi pkgs, records not-found failures',
      () async {
    await Hive.openBox<dynamic>(AniyomiExtensionService.installedBoxName);
    final ani = _StubAniyomiService();
    final entry = AniyomiRepoEntry(
      name: 'AnimeWorld',
      pkg: 'eu.kanade.ext.animeworld',
      apk: 'animeworld.apk',
      lang: 'it',
      version: '1.0',
      code: 1,
      nsfw: false,
      sources: const [],
      repoBaseUrl: RepoUrl('https://repo.example/main'),
    );

    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      aniyomi: ani,
      fetchAniyomiIndex: (url) async => [entry],
    );

    final failures = await backup.merge({
      'aniyomiRepoUrls': ['https://repo.example/main'],
      'aniyomiPkgs': ['eu.kanade.ext.animeworld', 'eu.kanade.ext.ghost'],
    });

    // The known pkg was reinstalled; the unknown one is a recorded failure.
    expect(ani.installedPkgs, ['eu.kanade.ext.animeworld']);
    expect(failures, ['Aniyomi extension: eu.kanade.ext.ghost']);
  });

  test('merge: does not reinstall an already-installed aniyomi pkg', () async {
    final instBox = await Hive.openBox<dynamic>(
        AniyomiExtensionService.installedBoxName);
    await instBox.put('eu.kanade.ext.animeworld', '/data/apk/a.apk');
    final ani = _StubAniyomiService();

    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      aniyomi: ani,
      fetchAniyomiIndex: (url) async => [],
    );

    final failures = await backup.merge({
      'aniyomiPkgs': ['eu.kanade.ext.animeworld'],
    });

    expect(ani.installedPkgs, isEmpty);
    expect(failures, isEmpty);
  });

  // ── Mihon: build reads the repo + installed boxes ───────────────────────────

  test('build: includes mihon repo urls and installed pkgs', () async {
    final repoBox = await Hive.openBox<String>('mihon_repos');
    await repoBox.add('https://raw.githubusercontent.com/o/mihon-repo/main');
    final instBox =
        await Hive.openBox<dynamic>(MihonExtensionService.installedBoxName);
    await instBox.put('eu.kanade.ext.mangaworld', '/data/apk/m.apk');

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();

    expect(data['mihonRepoUrls'],
        ['https://raw.githubusercontent.com/o/mihon-repo/main']);
    expect(data['mihonPkgs'], ['eu.kanade.ext.mangaworld']);
  });

  // ── Mihon: merge unions repo urls into the box ──────────────────────────────

  test('merge: adds missing mihon repo urls, skips existing', () async {
    final repoBox = await Hive.openBox<String>('mihon_repos');
    await repoBox.add('https://existing.example/mihon');

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    await backup.merge({
      'mihonRepoUrls': [
        'https://existing.example/mihon',
        'https://new.example/mihon',
      ],
    });

    expect(repoBox.values.toList(),
        ['https://existing.example/mihon', 'https://new.example/mihon']);
  });

  // ── Mihon: merge reinstalls missing extensions from repo indexes ───────────

  test('merge: reinstalls missing mihon pkgs, records not-found failures',
      () async {
    await Hive.openBox<dynamic>(MihonExtensionService.installedBoxName);
    final mihon = _StubMihonService();
    final entry = AniyomiRepoEntry(
      name: 'MangaWorld',
      pkg: 'eu.kanade.ext.mangaworld',
      apk: 'mangaworld.apk',
      lang: 'en',
      version: '1.0',
      code: 1,
      nsfw: false,
      sources: const [],
      repoBaseUrl: RepoUrl('https://repo.example/mihon'),
    );

    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      mihon: mihon,
      fetchMihonIndex: (url) async => [entry],
    );

    final failures = await backup.merge({
      'mihonRepoUrls': ['https://repo.example/mihon'],
      'mihonPkgs': ['eu.kanade.ext.mangaworld', 'eu.kanade.ext.ghost'],
    });

    expect(mihon.installedPkgs, ['eu.kanade.ext.mangaworld']);
    expect(failures, ['Mihon extension: eu.kanade.ext.ghost']);
  });

  test('merge: does not reinstall an already-installed mihon pkg', () async {
    final instBox =
        await Hive.openBox<dynamic>(MihonExtensionService.installedBoxName);
    await instBox.put('eu.kanade.ext.mangaworld', '/data/apk/m.apk');
    final mihon = _StubMihonService();

    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      mihon: mihon,
      fetchMihonIndex: (url) async => [],
    );

    final failures =
        await backup.merge({'mihonPkgs': ['eu.kanade.ext.mangaworld']});

    expect(mihon.installedPkgs, isEmpty);
    expect(failures, isEmpty);
  });

  // ── LNReader: build reads the repo + installed-plugin boxes ────────────────

  test('build: includes lnreader repo urls and installed pkgs', () async {
    final repoBox = await Hive.openBox<String>('lnreader_repos');
    await repoBox.add('https://repo.example/lnreader/index.json');
    final box = await Hive.openBox<Map>('lnreader_plugins');
    await box.put('novelsite', {'id': 'novelsite', 'name': 'Novel Site'});

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    final data = backup.build();

    expect(data['lnreaderRepoUrls'],
        ['https://repo.example/lnreader/index.json']);
    expect(data['lnreaderPkgs'], ['novelsite']);
  });

  // ── LNReader: merge unions repo urls into the box ───────────────────────────

  test('merge: adds missing lnreader repo urls, skips existing', () async {
    final repoBox = await Hive.openBox<String>('lnreader_repos');
    await repoBox.add('https://existing.example/lnreader');

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    await backup.merge({
      'lnreaderRepoUrls': [
        'https://existing.example/lnreader',
        'https://new.example/lnreader',
      ],
    });

    expect(repoBox.values.toList(),
        ['https://existing.example/lnreader', 'https://new.example/lnreader']);
  });

  // ── LNReader: merge installs a missing plugin from a tracked repo's index ──

  test(
      'merge: installs a missing lnreader plugin from a tracked repo, '
      'records not-found failures', () async {
    await Hive.openBox<Map>('lnreader_plugins');
    final lnr = LnReaderExtensionService(httpGet: (url) async {
      if (url == 'https://repo.example/lnreader/index.json') {
        return jsonEncode([
          {
            'id': 'novelsite',
            'name': 'Novel Site',
            'site': 'https://novelsite.example',
            'lang': 'English',
            'version': '1.0.0',
            'url': 'https://novelsite.example/plugin.js',
            'iconUrl': '',
          },
        ]);
      }
      return 'js-source-code';
    });

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null,
        lnreader: lnr);

    final failures = await backup.merge({
      'lnreaderRepoUrls': ['https://repo.example/lnreader/index.json'],
      'lnreaderPkgs': ['novelsite', 'ghost'],
    });

    expect(failures, ['Novel source: ghost']);
    expect(lnr.installed().map((m) => m.id), contains('novelsite'));
    expect(lnr.jsFor(EntityId('novelsite')), 'js-source-code');
  });

  test('merge: does not reinstall an already-installed lnreader plugin',
      () async {
    final box = await Hive.openBox<Map>('lnreader_plugins');
    await box.put('novelsite', {
      'id': 'novelsite',
      'name': 'Novel Site',
      'site': '',
      'lang': '',
      'version': '',
      'url': '',
      'iconUrl': '',
      'js': 'already-here',
    });
    var fetchedIndex = false;
    final lnr = LnReaderExtensionService(httpGet: (url) async {
      fetchedIndex = true;
      return jsonEncode([]);
    });

    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null,
        lnreader: lnr);

    final failures = await backup.merge({'lnreaderPkgs': ['novelsite']});

    expect(failures, isEmpty);
    expect(fetchedIndex, isFalse); // already installed — no network call
  });

  test('merge siklus79: entri non-string/bukan List tidak abort merge',
      () async {
    // Backup rusak/asing: cast<String> lama throw TypeError
    // di luar try per-keluarga dan abort SELURUH merge.
    // Entri sah tetap jalan, entri rusak dilewati.
    final repos = _StubRepos([]);
    final backup =
        SourcesBackup(repos, _StubProviderRegistry([]), null);
    final failures = await backup.merge({
      'jsRepoUrls': [123, null, 'https://repo.example.com/index.json'],
      'aniyomiRepoUrls': 'bukan-list',
      'mihonPkgs': [42],
      'settings': {},
    });
    expect(failures, isEmpty);
    expect(repos.fetchedUrls.map((u) => u.toString()),
        ['https://repo.example.com/index.json']);
  });

  test('merge siklus80: nilai bukan List/name bukan String tidak abort',
      () async {
    // Sisa pola siklus79: cast `as List?` csPlugins/
    // nuvio/seanime/shosetsu/hayase/echo/providers dan
    // providers name `as String?` di luar try throw
    // TypeError dan abort SELURUH merge restore.
    final repos = _StubRepos([]);
    final backup =
        SourcesBackup(repos, _StubProviderRegistry([]), null);
    final failures = await backup.merge({
      'jsRepoUrls': ['https://repo.example.com/index.json'],
      'csPlugins': 'bukan-list',
      'nuvioRepos': 42,
      'seanimeRepos': {'x': 1},
      'shosetsuRepos': 'bukan-list',
      'hayaseRepos': 42,
      'echoRepos': 'bukan-list',
      'providers': [
        {'name': 123, 'url': 42},
        'bukan-map',
      ],
      'settings': {},
    });
    expect(failures, isEmpty);
    expect(repos.fetchedUrls.map((u) => u.toString()),
        ['https://repo.example.com/index.json']);
  });

  test('merge siklus81: field provider bukan String tidak gagalkan provider',
      () async {
    // url/originRepoUrl/displayName/version/logoUrl rusak
    // (bukan String) cast di dalam try tercatat failures
    // 'Provider: x' walau name sah; guard is String seperti
    // name siklus80, provider tetap terpasang default.
    final registry = _StubProviderRegistry([]);
    final backup = SourcesBackup(_StubRepos([]), registry, null);
    final failures = await backup.merge({
      'providers': [
        {
          'name': 'prov-rusak-field',
          'url': 42,
          'originRepoUrl': true,
          'displayName': 7,
          'version': 1.5,
          'logoUrl': ['x'],
        },
      ],
      'settings': {},
    });
    expect(failures, isEmpty);
    expect(registry.installedIds.map((e) => e.toString()),
        contains('prov-rusak-field'));
  });

  test('merge siklus82: box repos terbuka tipe beda tidak senyap/gagal',
      () async {
    // Box aniyomi_repos terbuka sebagai Box<dynamic> (tipe
    // beda dari Box<String>): union repo gagal 'Aniyomi
    // repos' dan _safeRead repoUrls senyap [] sehingga repo
    // lama tidak dicari index-nya, pkg tercatat gagal.
    final repoBox = await Hive.openBox<dynamic>('aniyomi_repos');
    await repoBox.add('https://existing.example/main');
    await repoBox.add(42);
    await Hive.openBox<dynamic>(AniyomiExtensionService.installedBoxName);
    final ani = _StubAniyomiService();
    final entry = AniyomiRepoEntry(
      name: 'AnimeWorld',
      pkg: 'eu.kanade.ext.animeworld',
      apk: 'animeworld.apk',
      lang: 'it',
      version: '1.0',
      code: 1,
      nsfw: false,
      sources: const [],
      repoBaseUrl: RepoUrl('https://existing.example/main'),
    );
    final fetched = <String>[];
    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      aniyomi: ani,
      fetchAniyomiIndex: (url) async {
        fetched.add(url.toString());
        return url.toString() == 'https://existing.example/main'
            ? [entry]
            : const [];
      },
    );
    final failures = await backup.merge({
      'aniyomiRepoUrls': ['https://new.example/main'],
      'aniyomiPkgs': ['eu.kanade.ext.animeworld'],
    });
    expect(failures, isEmpty);
    expect(repoBox.values, contains('https://new.example/main'));
    expect(fetched, contains('https://existing.example/main'));
    expect(ani.installedPkgs, ['eu.kanade.ext.animeworld']);
    // Build juga membaca repo lama dari box tipe beda.
    expect(backup.build()['aniyomiRepoUrls'],
        contains('https://existing.example/main'));
  });

  test('merge siklus83: box installed terbuka tipe beda tidak senyap',
      () async {
    // Box aniyomi_installed terbuka Box<String> (bukan
    // Box<dynamic> service): _readAniyomiPkgs throw HiveError
    // lalu _safeRead senyap [] — pkg sudah terpasang dianggap
    // hilang, dicari+diinstall ulang; build omit pkg. Box
    // lnreader_plugins terbuka Box<dynamic> (bukan Box<Map>)
    // sama akar untuk lnreaderPkgs.
    final aniBox =
        await Hive.openBox<String>(AniyomiExtensionService.installedBoxName);
    await aniBox.put('eu.kanade.ext.animeworld', '/tmp/animeworld.apk');
    final repoBox = await Hive.openBox<String>('aniyomi_repos');
    await repoBox.add('https://existing.example/main');
    final lnrBox = await Hive.openBox<dynamic>('lnreader_plugins');
    await lnrBox.put('novelsite', {'id': 'novelsite'});
    final ani = _StubAniyomiService();
    var fetched = false;
    final backup = SourcesBackup(
      _StubRepos([]),
      _StubProviderRegistry([]),
      null,
      aniyomi: ani,
      fetchAniyomiIndex: (url) async {
        fetched = true;
        return const [];
      },
    );
    final failures = await backup.merge({
      'aniyomiPkgs': ['eu.kanade.ext.animeworld'],
      'lnreaderPkgs': ['novelsite'],
    });
    expect(failures, isEmpty);
    expect(ani.installedPkgs, isEmpty);
    expect(fetched, isFalse);
    expect(backup.build()['aniyomiPkgs'],
        contains('eu.kanade.ext.animeworld'));
    expect(backup.build()['lnreaderPkgs'], contains('novelsite'));
  });

  // ── back-compat: an OLD backup with no manga/novel keys still imports ──────

  test('merge: an OLD-shaped payload (no mihon/lnreader keys) imports fine',
      () async {
    final backup = SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null,
        aniyomi: _StubAniyomiService(),
        mihon: _StubMihonService(),
        lnreader: LnReaderExtensionService(httpGet: (_) async => '[]'));

    // Shape of a backup taken before manga/novel support existed — no
    // aniyomiRepoUrls/aniyomiPkgs/mihonRepoUrls/mihonPkgs/lnreaderPkgs keys.
    final failures = await backup.merge({
      'jsRepoUrls': [],
      'csRepoUrls': [],
      'providers': [],
      'settings': {},
    });

    expect(failures, isEmpty);
  });

  test(
      'siklus107 jarum106: provider_settings Box<Object> bentuk Map '
      'tidak senyap di build dan tidak gagal di merge', () async {
    // Sisa siklus103/106: reader Box<Object> hanya kunci composite
    // skalar; nilai Map bentuk alami provider_settings di box
    // Object dilewati senyap {} walau terbaca, dan merge tulis
    // hanya Map/dynamic sehingga tercatat gagal walau Box<Object>
    // bisa menampung Map. Bentuk composite skalar siklus103 utuh.
    await Hive.box<Map>('provider_settings').close();
    final objects = await Hive.openBox<Object>('provider_settings');
    await objects.put('repoUrl::src1', {'domain': 'alt.example.com'});
    await objects.put('repoUrl::src2::aktif', true);
    await objects.put('rusak', 'x');
    final backup =
        SourcesBackup(_StubRepos([]), _StubProviderRegistry([]), null);
    expect(backup.build()['settings'], {
      'repoUrl::src1': {'domain': 'alt.example.com'},
      'repoUrl::src2': {'aktif': true},
    });
    final failures = await backup.merge({
      'settings': {
        'src3': {'quality': '720p'},
      },
    });
    expect(failures, isNot(contains('Provider settings')));
    expect(objects.get('src3'), {'quality': '720p'});
  });
}

/// Stub [AniyomiExtensionService]: records installFromRepo calls and pretends
/// each install produced one provider (success).
class _StubAniyomiService implements AniyomiExtensionService {
  final List<String> installedPkgs = [];

  @override
  Future<List<AniyomiProvider>> installFromRepo(
    AniyomiRepoEntry entry, {
    Dio? dio,
    Directory? apkDirectory,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    AniyomiManager? manager,
    bool claim = true,
    DexTrustConfirm? confirm,
    DexTrustPinStore? pinStore,
    ApkTrustInfoFetcher? trustInfoFetcher,
  }) async {
    installedPkgs.add(entry.pkg);
    // Non-empty result = success; the codec only checks isEmpty.
    return [
      AniyomiProvider(
        info: const AniyomiSourceInfo(
          id: EntityNumericId(1),
          name: 'AnimeWorld',
          lang: 'it',
          baseUrl: BaseUrl('https://animeworld.example'),
          pkg: 'eu.kanade.ext.animeworld',
          nsfw: false,
        ),
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Stub [MihonExtensionService]: the manga twin of [_StubAniyomiService].
class _StubMihonService implements MihonExtensionService {
  final List<String> installedPkgs = [];

  @override
  Future<List<MihonProvider>> installFromRepo(
    AniyomiRepoEntry entry, {
    Dio? dio,
    Directory? apkDirectory,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    MihonManager? manager,
    bool claim = true,
    DexTrustConfirm? confirm,
    DexTrustPinStore? pinStore,
    ApkTrustInfoFetcher? trustInfoFetcher,
  }) async {
    installedPkgs.add(entry.pkg);
    // Non-empty result = success; the codec only checks isEmpty.
    return [
      MihonProvider(
        info: const MihonSourceInfo(
          id: EntityNumericId(1),
          name: 'MangaWorld',
          lang: 'en',
          baseUrl: BaseUrl('https://mangaworld.example'),
          pkg: 'eu.kanade.ext.mangaworld',
          nsfw: false,
        ),
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
